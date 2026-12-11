#!/bin/bash
# Tests for install.sh. Run: bash test/install.test.sh
# Every case runs against a throwaway HOME holding a copy of this repo at ~/.agents.
# The checks are strings run by eval, so variables look unused or unexpanded to shellcheck.
# shellcheck disable=SC2016,SC2034
set -u
SRC=$(cd "$(dirname "$0")/.." && pwd -P)
T=$(cd "$(mktemp -d)" && pwd -P); trap 'rm -rf "$T"' EXIT
PASS=0; FAIL=0
chk() { if eval "$2"; then PASS=$((PASS + 1)); else FAIL=$((FAIL + 1)); echo "FAIL: $1"; fi; }

fresh() { # $1 = case name; sets H (the fake HOME) with the repo at $H/.agents
  H="$T/$1"; mkdir -p "$H/.agents"
  (cd "$SRC" && tar -cf - --exclude .git .) | (cd "$H/.agents" && tar -xf -)
}
inst() { HOME="$H" XDG_CONFIG_HOME="$H/.config" GIT_CONFIG_GLOBAL="$H/.gitconfig" bash "$H/.agents/install.sh" "$@"; }
tree() { (cd "$H" && find . -path ./.agents -prune -o -print | sort; cat .config/git/ignore .claude/settings.json 2>/dev/null); }

# 1 fresh machine
fresh a; OUT=$(inst 2>&1); RC=$?
chk "fresh: exit 0" '[ $RC -eq 0 ]'
chk "fresh: codex link is relative and resolves" \
  '[ "$(readlink "$H/.codex/AGENTS.md")" = "../.agents/AGENTS.md" ] && cmp -s "$H/.codex/AGENTS.md" "$H/.agents/AGENTS.md"'
chk "fresh: adapter copied and imports the canonical file" \
  'cmp -s "$H/.claude/CLAUDE.md" "$H/.agents/adapters/claude-CLAUDE.md" && head -1 "$H/.claude/CLAUDE.md" | grep -qxF "@~/.agents/AGENTS.md"'
for n in hand-off pick-up project-memory; do
  chk "fresh: skill link $n resolves" \
    '[ "$(readlink "$H/.claude/skills/'"$n"'")" = "../../.agents/skills/'"$n"'" ] && [ -f "$H/.claude/skills/'"$n"'/SKILL.md" ]'
done
chk "fresh: shims are executable" '[ -x "$H/.local/bin/memory-trim" ] && [ -x "$H/.local/bin/agents-status" ]'
chk "fresh: memory-trim shim runs the script" \
  'HOME="$H" "$H/.local/bin/memory-trim" "$T/nowhere" 2>&1 | grep -q "^memory-trim:"'
chk "fresh: three exclude patterns written once each" \
  '[ "$(sort "$H/.config/git/ignore" | uniq | wc -l | tr -d " ")" -eq 3 ] && [ "$(wc -l < "$H/.config/git/ignore" | tr -d " ")" -eq 3 ]'
chk "fresh: no settings.json without --hooks" '[ ! -e "$H/.claude/settings.json" ]'
chk "fresh: prints the hook snippet" 'printf "%s" "$OUT" | grep -q "Re-run with --hooks"'

# 2 idempotent
BEFORE=$(tree); OUT=$(inst 2>&1); RC=$?
chk "second run: exit 0 and nothing changes" '[ $RC -eq 0 ] && [ "$(tree)" = "$BEFORE" ]'
chk "second run: reports no additions" '! printf "%s\n" "$OUT" | grep -q "^  + "'

# 3 dry run writes nothing
fresh b; BEFORE=$(tree); OUT=$(inst --dry-run --hooks 2>&1); RC=$?
chk "dry run: exit 0, writes nothing" '[ $RC -eq 0 ] && [ "$(tree)" = "$BEFORE" ]'
chk "dry run: still lists the additions" 'printf "%s\n" "$OUT" | grep -q "^  + .*AGENTS.md -> "'

# 4 existing files are never replaced
fresh c; mkdir -p "$H/.claude/skills/hand-off" "$H/.codex" "$H/.local/bin"
echo "my rules" > "$H/.claude/CLAUDE.md"; echo "mine" > "$H/.codex/AGENTS.md"
echo "own skill" > "$H/.claude/skills/hand-off/SKILL.md"; echo "own" > "$H/.local/bin/memory-trim"
OUT=$(inst 2>&1); RC=$?
chk "existing: exit 0" '[ $RC -eq 0 ]'
chk "existing: CLAUDE.md untouched, hand edit requested" \
  '[ "$(cat "$H/.claude/CLAUDE.md")" = "my rules" ] && printf "%s" "$OUT" | grep -q "ADD BY HAND"'
chk "existing: codex file untouched" '[ ! -L "$H/.codex/AGENTS.md" ] && [ "$(cat "$H/.codex/AGENTS.md")" = "mine" ]'
chk "existing: own skill folder untouched" '[ ! -L "$H/.claude/skills/hand-off" ] && [ "$(cat "$H/.claude/skills/hand-off/SKILL.md")" = "own skill" ]'
chk "existing: own shim untouched, the other created" '[ "$(cat "$H/.local/bin/memory-trim")" = "own" ] && [ -x "$H/.local/bin/agents-status" ]'
chk "existing: the other skills still linked" '[ -L "$H/.claude/skills/pick-up" ] && [ -L "$H/.claude/skills/project-memory" ]'

# 5 configured excludes file is used, existing lines kept
fresh d; printf '[core]\n\texcludesfile = %s/.gi\n' "$H" > "$H/.gitconfig"; printf '.DS_Store\nHANDOFF-*.md\n' > "$H/.gi"
inst >/dev/null 2>&1
chk "excludes: configured file extended, no duplicate" \
  '[ "$(cat "$H/.gi")" = "$(printf ".DS_Store\nHANDOFF-*.md\nPROJECT_MEMORY*.md\n*.pickup-*.md")" ] && [ ! -e "$H/.config/git/ignore" ]'

# 6 --hooks merges, keeps other settings, backs up, is idempotent
fresh e; mkdir -p "$H/.claude"
cat > "$H/.claude/settings.json" <<'EOF'
{"model": "keep-me", "hooks": {"PreToolUse": [{"matcher": "Bash", "hooks": [{"type": "command", "command": "other"}]}]}}
EOF
OUT=$(inst --hooks 2>&1); RC=$?
J="$H/.claude/settings.json"
q() { python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(eval(sys.argv[2]))' "$J" "$1"; }
WANTCMD='python3 "$HOME/.agents/scripts/memory-guard.py"' # literal: the hook's shell expands it
chk "hooks: exit 0" '[ $RC -eq 0 ]'
chk "hooks: other settings and hooks kept" '[ "$(q "d[\"model\"]")" = "keep-me" ] && [ "$(q "d[\"hooks\"][\"PreToolUse\"][0][\"hooks\"][0][\"command\"]")" = "other" ]'
chk "hooks: guard added to both events with the installed path" \
  '[ "$(q "d[\"hooks\"][\"PreToolUse\"][1][\"hooks\"][0][\"command\"]")" = "$WANTCMD" ] &&
   [ "$(q "d[\"hooks\"][\"PostToolUse\"][0][\"matcher\"]")" = "Edit|Write|MultiEdit" ]'
chk "hooks: one backup holding the original" \
  '[ "$(ls "$H/.claude/"settings.json.bak-agents-* | wc -l | tr -d " ")" -eq 1 ] && grep -q "keep-me" "$H/.claude/"settings.json.bak-agents-* && ! grep -q memory-guard "$H/.claude/"settings.json.bak-agents-*'
SUM=$(shasum "$J"); OUT=$(inst --hooks 2>&1)
chk "hooks: second run changes nothing, no second backup" \
  '[ "$(shasum "$J")" = "$SUM" ] && [ "$(ls "$H/.claude/"settings.json.bak-agents-* | wc -l | tr -d " ")" -eq 1 ]'
chk "hooks: the installed hook answers a real event" \
  'printf "{\"hook_event_name\":\"PostToolUse\",\"tool_input\":{\"file_path\":\"%s/x.md\"}}" "$T" | HOME="$H" sh -c "$(q "d[\"hooks\"][\"PostToolUse\"][0][\"hooks\"][0][\"command\"]")"'

OUT=$(inst --dry-run --hooks 2>&1)
chk "hooks: dry run on an installed machine reports nothing to add" '! printf "%s\n" "$OUT" | grep -q "^  + "'
fresh k; SNIP=$(inst 2>&1 | grep '"matcher"')
chk "hooks: the printed snippet is valid JSON naming the same command" \
  '[ "$(printf "%s" "$SNIP" | python3 -c "import json,sys; print(json.loads(sys.stdin.read())[\"hooks\"][0][\"command\"])")" = "$WANTCMD" ]'

# 6b --hooks keeps the file mode, a symlink and non-ASCII text
fresh h; mkdir -p "$H/.claude" "$H/dotfiles"
printf '{"note": "caf\303\251"}\n' > "$H/dotfiles/settings.json"; chmod 600 "$H/dotfiles/settings.json"
ln -s ../dotfiles/settings.json "$H/.claude/settings.json"
OUT=$(inst --hooks 2>&1); RC=$?
chk "hooks: symlinked settings stays a link, target updated" \
  '[ $RC -eq 0 ] && [ -L "$H/.claude/settings.json" ] && grep -q memory-guard "$H/dotfiles/settings.json"'
chk "hooks: mode 600 kept" '[ "$(ls -l "$H/dotfiles/settings.json" | cut -c1-10)" = "-rw-------" ]'
chk "hooks: non-ASCII text kept as written" 'grep -q "$(printf "caf\303\251")" "$H/dotfiles/settings.json"'

# 6c an excludes file without a final newline keeps its last line intact
fresh i; mkdir -p "$H/.config/git"; printf '.DS_Store' > "$H/.config/git/ignore"
inst >/dev/null 2>&1
chk "excludes: no trailing newline: last line and first pattern stay separate" \
  '[ "$(cat "$H/.config/git/ignore")" = "$(printf ".DS_Store\nPROJECT_MEMORY*.md\nHANDOFF-*.md\n*.pickup-*.md")" ]'
fresh j; mkdir -p "$H/.config/git"; printf '.DS_Store' > "$H/.config/git/ignore"
inst --dry-run >/dev/null 2>&1
chk "excludes: dry run leaves that file byte-identical" '[ "$(cat "$H/.config/git/ignore")" = ".DS_Store" ]'

# 7 invalid settings.json: refuse, leave it byte-identical
fresh f; mkdir -p "$H/.claude"; printf '{not json' > "$H/.claude/settings.json"
OUT=$(inst --hooks 2>&1); RC=$?
chk "bad settings: exit 1, file untouched, no backup" \
  '[ $RC -eq 1 ] && [ "$(cat "$H/.claude/settings.json")" = "{not json" ] && ! ls "$H/.claude/"settings.json.bak-agents-* >/dev/null 2>&1'

# 8 wrong location and bad argument
W="$T/elsewhere"; mkdir -p "$W/home" "$W/repo"; (cd "$SRC" && tar -cf - --exclude .git .) | (cd "$W/repo" && tar -xf -)
OUT=$(HOME="$W/home" bash "$W/repo/install.sh" 2>&1); RC=$?
chk "wrong location: exit 2, creates nothing in HOME" '[ $RC -eq 2 ] && [ -z "$(ls -A "$W/home")" ]'
fresh g; OUT=$(inst --nope 2>&1); RC=$?
chk "unknown argument: exit 2" '[ $RC -eq 2 ]'

echo "install.test: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]

#!/bin/bash
# install.sh — wire this repo (cloned to ~/.agents) into Claude Code and Codex.
#
#   ./install.sh             create what is missing; never replaces an existing file (it
#                            appends missing patterns to your global git excludes file)
#   ./install.sh --dry-run   print what would be done, write nothing
#   ./install.sh --hooks     also add the memory-guard hooks to ~/.claude/settings.json
#                            (a timestamped backup is written first)
#
# Creates, only where absent:
#   ~/.codex/AGENTS.md            link to ../.agents/AGENTS.md
#   ~/.claude/CLAUDE.md           copy of adapters/claude-CLAUDE.md
#   ~/.claude/skills/<name>       link to ../../.agents/skills/<name>, one per skill here
#   ~/.local/bin/memory-trim, ~/.local/bin/agents-status
#   global git excludes           PROJECT_MEMORY*.md, HANDOFF-*.md, *.pickup-*.md
# Idempotent. Anything already present is left alone and reported. bash-3.2-safe.
set -u
DRY=0 HOOKS=0
for a in "$@"; do
  case "$a" in
    --dry-run) DRY=1 ;; --hooks) HOOKS=1 ;;
    -h|--help) sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "install.sh: unknown argument $a" >&2; exit 2 ;;
  esac
done

REPO=$(cd "$(dirname "$0")" && pwd -P)
WANT=$(cd "$HOME/.agents" 2>/dev/null && pwd -P)
if [ "$REPO" != "$WANT" ]; then
  echo "install.sh: this repo must live at ~/.agents (it is at $REPO)." >&2
  echo "  The scripts and skills refer to ~/.agents by path. Move or re-clone it there." >&2
  exit 2
fi

did() { echo "  + $1"; }
kept() { echo "  = $1"; }
run() { [ "$DRY" -eq 1 ] || "$@"; }

link() { # $1 = link path, $2 = relative target
  if [ -L "$1" ] && [ "$(readlink "$1")" = "$2" ]; then kept "$1 (already linked)"
  elif [ -e "$1" ] || [ -L "$1" ]; then kept "$1 exists and is not this repo's link: left alone"
  else run mkdir -p "$(dirname "$1")"; run ln -s "$2" "$1"; did "$1 -> $2"
  fi
}

echo "Codex"
link "$HOME/.codex/AGENTS.md" "../.agents/AGENTS.md"

echo "Claude Code"
if [ -e "$HOME/.claude/CLAUDE.md" ]; then
  if grep -q '^@~/.agents/AGENTS.md' "$HOME/.claude/CLAUDE.md"; then
    kept "$HOME/.claude/CLAUDE.md (already imports ~/.agents/AGENTS.md)"
  else
    kept "$HOME/.claude/CLAUDE.md exists: left alone"
    echo "    ADD BY HAND as its first line:  @~/.agents/AGENTS.md"
    echo "    then move its rules into ~/.agents/AGENTS.md and compare adapters/claude-CLAUDE.md"
  fi
else
  run mkdir -p "$HOME/.claude"; run cp "$REPO/adapters/claude-CLAUDE.md" "$HOME/.claude/CLAUDE.md"
  did "$HOME/.claude/CLAUDE.md (from adapters/claude-CLAUDE.md)"
fi
for d in "$REPO"/skills/*/; do
  [ -f "$d/SKILL.md" ] || continue
  n=$(basename "$d")
  link "$HOME/.claude/skills/$n" "../../.agents/skills/$n"
done

echo "Commands"
shim() { # $1 = name, $2 = one-line body
  local f="$HOME/.local/bin/$1"
  if [ -e "$f" ] || [ -L "$f" ]; then kept "$f exists: left alone"; return 0; fi
  run mkdir -p "$HOME/.local/bin"
  if [ "$DRY" -eq 0 ]; then printf '#!/bin/sh\n%s\n' "$2" > "$f" && chmod 755 "$f"; fi
  did "$f"
}
# The $HOME below is expanded when the shim runs, not now.
# shellcheck disable=SC2016
shim memory-trim 'exec python3 "$HOME/.agents/scripts/memory-trim.py" "$@"'
# shellcheck disable=SC2016
shim agents-status 'exec bash "$HOME/.agents/scripts/agents-status.sh" "$@"'
case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) echo "    NOTE: ~/.local/bin is not on your PATH" ;; esac

echo "Global git excludes"
EXC=$(git config --global --get core.excludesfile 2>/dev/null || true)
EXC=${EXC/#\~/$HOME}
[ -n "$EXC" ] || EXC="${XDG_CONFIG_HOME:-$HOME/.config}/git/ignore"
# A last line without a newline would be glued to the first pattern appended below.
if [ "$DRY" -eq 0 ] && [ -s "$EXC" ] && [ -n "$(tail -c1 "$EXC")" ]; then printf '\n' >> "$EXC"; fi
for pat in 'PROJECT_MEMORY*.md' 'HANDOFF-*.md' '*.pickup-*.md'; do
  if [ -f "$EXC" ] && grep -qxF "$pat" "$EXC"; then kept "$pat (in $EXC)"
  else
    run mkdir -p "$(dirname "$EXC")"
    [ "$DRY" -eq 1 ] || printf '%s\n' "$pat" >> "$EXC"
    did "$pat >> $EXC"
  fi
done

echo "memory-guard hooks"
SET="$HOME/.claude/settings.json"
# The $HOME below is expanded by the shell that runs the hook, so a HOME with a space works.
# shellcheck disable=SC2016
CMD='python3 "$HOME/.agents/scripts/memory-guard.py"'
PRESENT=0; [ -f "$SET" ] && grep -q 'memory-guard.py' "$SET" && PRESENT=1
if [ "$HOOKS" -eq 0 ]; then
  if [ "$PRESENT" -eq 1 ]; then kept "$SET (hooks present)"
  else
    echo "    not installed. Re-run with --hooks, or add to $SET under \"hooks\","
    echo "    for both PreToolUse and PostToolUse:"
    printf '      {"matcher": "Edit|Write|MultiEdit", "hooks": [{"type": "command", "command": "%s", "timeout": 30}]}\n' \
      "$(printf '%s' "$CMD" | sed 's/"/\\"/g')"
  fi
elif [ "$DRY" -eq 1 ]; then
  if [ "$PRESENT" -eq 1 ]; then kept "$SET (hooks present)"
  else did "$SET: memory-guard on PreToolUse and PostToolUse (dry run)"; fi
else
  python3 - "$SET" "$CMD" <<'PY'
import json, os, shutil, sys, time
path, cmd = sys.argv[1], sys.argv[2]
data = {}
if os.path.exists(path):
    with open(path, encoding='utf-8') as f:
        data = json.load(f)  # invalid JSON: stop here, file untouched
if not isinstance(data, dict) or not isinstance(data.get('hooks', {}), dict):
    sys.exit('settings.json has an unexpected shape: left alone')
entry = {'matcher': 'Edit|Write|MultiEdit',
         'hooks': [{'type': 'command', 'command': cmd, 'timeout': 30}]}
added = []
hooks = data.setdefault('hooks', {})
for ev in ('PreToolUse', 'PostToolUse'):
    arr = hooks.setdefault(ev, [])
    if not isinstance(arr, list):
        sys.exit(f'settings.json hooks.{ev} is not a list: left alone')
    if 'memory-guard.py' not in json.dumps(arr):
        arr.append(entry)
        added.append(ev)
if not added:
    print(f'  = {path} (hooks present)')
    sys.exit(0)
if os.path.exists(path):
    bak = f'{path}.bak-agents-{time.strftime("%Y%m%d-%H%M%S")}'
    shutil.copy2(path, bak)
    print(f'  + backup {bak}')
real = os.path.realpath(path)  # a symlinked settings.json stays a link: write its target
os.makedirs(os.path.dirname(real), exist_ok=True)
tmp = real + '.tmp-agents'
with open(tmp, 'w', encoding='utf-8') as f:
    json.dump(data, f, indent=2, ensure_ascii=False)
    f.write('\n')
if os.path.exists(real):
    shutil.copymode(real, tmp)  # keep a 600 file 600
os.replace(tmp, real)
print(f'  + {path}: memory-guard on {", ".join(added)}')
PY
  rc=$?
  [ "$rc" -eq 0 ] || { echo "install.sh: hooks NOT installed (see the message above)" >&2; exit 1; }
fi

echo "Done. Next: edit the Personal section of ~/.agents/AGENTS.md, then start a new session."

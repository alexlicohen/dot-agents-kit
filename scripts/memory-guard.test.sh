#!/usr/bin/env bash
# Tests for memory-guard.py. Run: bash ~/.agents/scripts/memory-guard.test.sh
# shellcheck disable=SC2016,SC2034  # chk bodies are eval-ed later
set -u
HERE=$(cd "$(dirname "$0")" && pwd); MG="$HERE/memory-guard.py"
T=$(mktemp -d); trap 'chmod -R u+w "$T"; rm -rf "$T"' EXIT
export HOME="$T/home"; mkdir -p "$HOME"
PASS=0; FAIL=0
chk() { if eval "$2"; then PASS=$((PASS+1)); echo "PASS: $1"; else FAIL=$((FAIL+1)); echo "FAIL: $1"; fi; }
ev() { printf '{"hook_event_name":"%s","tool_name":"Edit","tool_input":{"file_path":"%s"}}' "$1" "$2"; }
SNAPS="$HOME/.agents/memory-snapshots/p"

P="$T/p"; mkdir -p "$P"; echo '# m' > "$P/PROJECT_MEMORY.md"
OUT=$(ev PreToolUse "$P/PROJECT_MEMORY.md" | python3 "$MG"); RC=$?
chk "pre: snapshots silently, rc 0" '[ $RC -eq 0 ] && [ -z "$OUT" ] && [ "$(ls "$SNAPS" | wc -l | tr -d " ")" -eq 1 ]'
OUT=$(ev PreToolUse "$P/PROJECT_MEMORY.md" | python3 "$MG")
chk "pre: a second edit inside 15 min adds no copy" '[ -z "$OUT" ] && [ "$(ls "$SNAPS" | wc -l | tr -d " ")" -eq 1 ]'
OUT=$(ev PreToolUse "$P/other.md" | python3 "$MG"); RC=$?
chk "other files: ignored" '[ $RC -eq 0 ] && [ -z "$OUT" ]'
OUT=$(ev PreToolUse "$P/PROJECT_MEMORY.archive.md" | python3 "$MG")
chk "archive file: ignored" '[ -z "$OUT" ]'
OUT=$(ev PreToolUse "$T/new/PROJECT_MEMORY.md" | python3 "$MG"); RC=$?
chk "pre: new file (nothing to back up): silent, rc 0" '[ $RC -eq 0 ] && [ -z "$OUT" ]'

Q="$T/q"; mkdir -p "$Q"; echo '# m' > "$Q/PROJECT_MEMORY.md"; chmod 500 "$HOME/.agents/memory-snapshots"
OUT=$(ev PreToolUse "$Q/PROJECT_MEMORY.md" | python3 "$MG"); RC=$?; chmod 700 "$HOME/.agents/memory-snapshots"
chk "pre: snapshot fails: rc 0 (edit not blocked), Claude told no backup was taken" \
  '[ $RC -eq 0 ] && printf "%s" "$OUT" | python3 -c "import json,sys;h=json.load(sys.stdin)[\"hookSpecificOutput\"];assert h[\"hookEventName\"]==\"PreToolUse\" and \"NO snapshot\" in h[\"additionalContext\"]"'

OUT=$(ev PostToolUse "$P/PROJECT_MEMORY.md" | python3 "$MG")
chk "post: under the cap: silent" '[ -z "$OUT" ]'
python3 -c "print('x'*20001)" > "$P/PROJECT_MEMORY.md"
OUT=$(ev PostToolUse "$P/PROJECT_MEMORY.md" | python3 "$MG"); RC=$?
chk "post: over the cap: rc 0, trim instruction with the byte count" \
  '[ $RC -eq 0 ] && printf "%s" "$OUT" | python3 -c "import json,sys;h=json.load(sys.stdin)[\"hookSpecificOutput\"];assert h[\"hookEventName\"]==\"PostToolUse\" and \"20002 bytes\" in h[\"additionalContext\"]"'

OUT=$(printf 'not json' | python3 "$MG"); RC=$?
chk "garbage stdin: fails open, rc 0, silent" '[ $RC -eq 0 ] && [ -z "$OUT" ]'

echo "RESULT: $PASS passed, $FAIL failed"; [ "$FAIL" -eq 0 ]

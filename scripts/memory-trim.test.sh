#!/usr/bin/env bash
# Tests for memory-trim.py. Run: bash ~/.agents/scripts/memory-trim.test.sh
# shellcheck disable=SC2016,SC2034  # chk bodies are eval-ed later
set -u
HERE=$(cd "$(dirname "$0")" && pwd); MT="$HERE/memory-trim.py"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export HOME="$T/home"; mkdir -p "$HOME"
PASS=0; FAIL=0
chk() { if eval "$2"; then PASS=$((PASS+1)); echo "PASS: $1"; else FAIL=$((FAIL+1)); echo "FAIL: $1"; fi; }
pad() { python3 -c "print('x' * $1)"; }   # one line of $1 bytes + newline

mk() {  # $1 = dir; a ~10.5 KB memory file: preamble, pinned digest, 5 dated entries
  mkdir -p "$1"
  { echo '# PROJECT_MEMORY — demo'; echo
    echo '## Standing decisions (digest)'; echo '- keep me'; echo
    for d in 2026-09-01 2026-09-02 2026-09-03 2026-09-04 2026-09-05; do
      echo "## $d [claude] entry $d"; pad 2000; [ $d = 2026-09-02 ] && echo '### Backlog'; echo; done
    echo '## 2026-08-01 [claude] [pinned] old but pinned'; echo '- pinned body'
    echo '## 2026-08-02 [claude] Standing decisions added later'; echo '- standing body'
  } > "$1/PROJECT_MEMORY.md"
}

P="$T/proj"; mk "$P"; ORIG=$(cat "$P/PROJECT_MEMORY.md"); SZ=$(wc -c < "$P/PROJECT_MEMORY.md" | tr -d " ")
OUT=$(python3 "$MT" "$P" 2>&1); RC=$?
chk "under the default limit: rc 0, nothing to do, file untouched" \
  '[ $RC -eq 0 ] && printf "%s" "$OUT" | grep -q "^OK $SZ bytes" && [ "$(cat "$P/PROJECT_MEMORY.md")" = "$ORIG" ] && [ ! -e "$P/PROJECT_MEMORY.archive.md" ]'

OUT=$(python3 "$MT" "$P" --limit 8000 --target 6500 --dry-run 2>&1); RC=$?
chk "dry-run lists the oldest dated entries only, writes nothing" \
  '[ $RC -eq 0 ] && printf "%s" "$OUT" | grep -q "would archive: 2026-09-01" && printf "%s" "$OUT" | grep -q "would archive: 2026-09-02" &&
   ! printf "%s" "$OUT" | grep -q "would archive: 2026-09-03" && printf "%s" "$OUT" | grep -q "2026-09-02 .*\[HAS BACKLOG" && printf "%s" "$OUT" | grep -q "re-run --dry-run" &&
   ! printf "%s" "$OUT" | grep -q "2026-09-01 .*\[HAS BACKLOG" && [ "$(cat "$P/PROJECT_MEMORY.md")" = "$ORIG" ] && [ ! -e "$P/PROJECT_MEMORY.archive.md" ]'

OUT=$(python3 "$MT" "$P" --limit 8000 --target 6500 2>&1); RC=$?
M=$(cat "$P/PROJECT_MEMORY.md"); A=$(cat "$P/PROJECT_MEMORY.archive.md")
chk "trim: rc 0, under target" '[ $RC -eq 0 ] && [ "$(wc -c < "$P/PROJECT_MEMORY.md")" -le 6500 ]'
chk "trim: 09-01 and 09-02 moved verbatim, in order, to the archive with a header and marker" \
  'printf "%s" "$A" | head -1 | grep -q "^# PROJECT_MEMORY archive — proj" && printf "%s" "$A" | grep -q "archived .* by memory-trim" &&
   [ "$(printf "%s" "$A" | grep -n "^## 2026-09-01" | cut -d: -f1)" -lt "$(printf "%s" "$A" | grep -n "^## 2026-09-02" | cut -d: -f1)" ] &&
   ! printf "%s" "$M" | grep -q "^## 2026-09-0[12]"'
chk "trim: preamble, pinned digest, pinned old entry and newer entries stay" \
  'printf "%s" "$M" | head -1 | grep -q "^# PROJECT_MEMORY — demo" && printf "%s" "$M" | grep -q "^## Standing decisions" &&
   printf "%s" "$M" | grep -q "\[pinned\] old but pinned" && printf "%s" "$M" | grep -q "^## 2026-08-02 .*Standing" && printf "%s" "$M" | grep -q "^## 2026-09-03" && printf "%s" "$M" | grep -q "^## 2026-09-05"'
chk "trim: no byte lost (kept + moved sections = original)" \
  '[ "$(cat "$P/PROJECT_MEMORY.md" <(sed -n "/^## /,\$p" "$P/PROJECT_MEMORY.archive.md") | grep -c "^x")" -eq 5 ]'
chk "trim: snapshot of the original under ~/.agents/memory-snapshots/proj" \
  'S=$(ls "$HOME/.agents/memory-snapshots/proj/"PROJECT_MEMORY-*.md) && [ "$(cat "$S")" = "$ORIG" ]'

P2="$T/proj2"; mk "$P2"
OUT=$(python3 "$MT" "$P2" --limit 3000 --target 1000 2>&1); RC=$?
chk "unreachable target: rc 3, the two newest dated entries are never moved, consolidate hint" \
  '[ $RC -eq 3 ] && grep -q "^## 2026-09-04" "$P2/PROJECT_MEMORY.md" && grep -q "^## 2026-09-05" "$P2/PROJECT_MEMORY.md" &&
   ! grep -q "^## 2026-09-03" "$P2/PROJECT_MEMORY.md" && printf "%s" "$OUT" | grep -q "consolidate by hand"'
chk "second run appends a second marker block to the existing archive" \
  'python3 "$MT" "$P" --force --target 1000 >/dev/null 2>&1; [ "$(grep -c "by memory-trim" "$P/PROJECT_MEMORY.archive.md")" -eq 2 ] &&
   [ "$(grep -c "^# PROJECT_MEMORY archive" "$P/PROJECT_MEMORY.archive.md")" -eq 1 ]'

P3="$T/proj3"; mkdir -p "$P3"
{ echo '# m'; echo '## 2026-09-01 a'; echo '```'; echo '## 2026-01-01 not a heading'; echo '```'; pad 3000
  echo '## 2026-09-02 b'; echo '## 2026-09-03 c'; } > "$P3/PROJECT_MEMORY.md"
OUT=$(python3 "$MT" "$P3" --limit 100 --target 50 2>&1)
chk "a ## line inside a code fence does not split a section" \
  'grep -q "not a heading" "$P3/PROJECT_MEMORY.archive.md" && ! grep -q "not a heading" "$P3/PROJECT_MEMORY.md" && ! printf "%s" "$OUT" | grep -q "archive: 2026-01-01"'

for i in $(seq 1 12); do mk "$T/s"; python3 "$MT" "$T/s" --limit 100 --target 50 >/dev/null 2>&1; rm -rf "$T/s"; sleep 1; done
chk "keeps the last ten snapshots" '[ "$(ls "$HOME/.agents/memory-snapshots/s" | wc -l | tr -d " ")" -eq 10 ]'

OUT=$(python3 "$MT" "$T/nope" 2>&1); RC=$?
chk "missing memory file: rc 2" '[ $RC -eq 2 ] && printf "%s" "$OUT" | grep -q "no PROJECT_MEMORY.md"'
OUT=$(python3 "$MT" "$P" --target 9 --limit 5 2>&1); RC=$?
chk "target above limit: rc 2" '[ $RC -eq 2 ]'

G="$T/g"; mk "$G"; git -C "$G" init -q; git -C "$G" -c user.email=t@t -c user.name=t commit -q --allow-empty -m i
git -C "$G" worktree add -q --detach "$T/gwt" 2>/dev/null
OUT=$(python3 "$MT" "$T/gwt" --dry-run --force 2>&1)
chk "from a linked worktree it targets the main worktree's memory file" 'printf "%s" "$OUT" | grep -q "^$G/PROJECT_MEMORY.md\|^$(cd "$G" && pwd -P)/PROJECT_MEMORY.md"'

P4="$T/proj4"; mk "$P4"; ORIG4=$(cat "$P4/PROJECT_MEMORY.md")
OUT=$(python3 "$MT" "$P4" --snapshot 2>&1); RC=$?
chk "--snapshot under the limit: rc 0, one snapshot equal to the file, memory untouched, no archive" \
  'S=$(ls "$HOME/.agents/memory-snapshots/proj4/"PROJECT_MEMORY-*.md) && [ "$(printf "%s\n" "$S" | wc -l | tr -d " ")" -eq 1 ] &&
   [ "$(cat "$S")" = "$ORIG4" ] && [ $RC -eq 0 ] && printf "%s" "$OUT" | grep -q "^snapshot " &&
   [ "$(cat "$P4/PROJECT_MEMORY.md")" = "$ORIG4" ] && [ ! -e "$P4/PROJECT_MEMORY.archive.md" ]'
for i in $(seq 1 12); do echo "- update $i" >> "$P4/PROJECT_MEMORY.md"; python3 "$MT" "$P4" --snapshot >/dev/null 2>&1; done
chk "--snapshot in quick succession: same-second copies never overwrite, last ten kept, newest kept" \
  '[ "$(ls "$HOME/.agents/memory-snapshots/proj4" | wc -l | tr -d " ")" -eq 10 ] &&
   L=$(for f in "$HOME/.agents/memory-snapshots/proj4/"*; do tail -n 1 "$f"; echo; done) &&
   printf "%s" "$L" | grep -qx -- "- update 12" && printf "%s" "$L" | grep -qx -- "- update 3" && ! printf "%s" "$L" | grep -qx -- "- update 2"'
OUT=$(python3 "$MT" "$T/nope" --snapshot 2>&1); RC=$?
chk "--snapshot, missing memory file: rc 2" '[ $RC -eq 2 ]'
RO="$T/rohome"; mkdir -p "$RO"; chmod 500 "$RO"
OUT=$(HOME="$RO" python3 "$MT" "$P4" --snapshot 2>&1); RC=$?; chmod 700 "$RO"
chk "--snapshot, unwritable snapshot dir: rc 1 and a plain no-snapshot warning" \
  '[ $RC -eq 1 ] && printf "%s" "$OUT" | grep -q "WARNING no snapshot taken"'

P5="$T/proj5"; mk "$P5"
python3 "$MT" "$P5" --snapshot --min-age 600 >/dev/null 2>&1; R1=$?
echo "- later" >> "$P5/PROJECT_MEMORY.md"; OUT=$(python3 "$MT" "$P5" --snapshot --min-age 600 2>&1); R2=$?
chk "--min-age: first call snapshots (none yet), a second within the window skips, rc 0 both, one copy" \
  '[ $R1 -eq 0 ] && [ $R2 -eq 0 ] && printf "%s" "$OUT" | grep -q "^snapshot skipped" && [ "$(ls "$HOME/.agents/memory-snapshots/proj5" | wc -l | tr -d " ")" -eq 1 ]'
touch -t 202001010000 "$HOME/.agents/memory-snapshots/proj5/"*
OUT=$(python3 "$MT" "$P5" --snapshot --min-age 600 2>&1); RC=$?
chk "--min-age: an older newest snapshot does not block a new one" \
  '[ $RC -eq 0 ] && printf "%s" "$OUT" | grep -q "^snapshot /" && [ "$(ls "$HOME/.agents/memory-snapshots/proj5" | wc -l | tr -d " ")" -eq 2 ]'
OUT=$(python3 "$MT" "$P5" --min-age 600 2>&1); RC=$?
chk "--min-age without --snapshot: rc 2" '[ $RC -eq 2 ]'

echo "RESULT: $PASS passed, $FAIL failed"; [ "$FAIL" -eq 0 ]

#!/bin/bash
# Tests for scripts/agents-status.sh. Run: bash test/agents-status.test.sh
# The checks are strings run by eval, so variables look unused or unexpanded to shellcheck.
# shellcheck disable=SC2016,SC2034
set -u
AS=$(cd "$(dirname "$0")/.." && pwd -P)/scripts/agents-status.sh
T=$(cd "$(mktemp -d)" && pwd -P); trap 'rm -rf "$T"' EXIT
export HOME="$T/home"; mkdir -p "$HOME/projects" "$HOME/.agents"
export GIT_CONFIG_GLOBAL="$T/gitconfig" GIT_CONFIG_NOSYSTEM=1
git config --global user.name t; git config --global user.email t@example.invalid
git config --global init.defaultBranch main
PASS=0; FAIL=0
chk() { if eval "$2"; then PASS=$((PASS + 1)); else FAIL=$((FAIL + 1)); echo "FAIL: $1"; fi; }
repo() { mkdir -p "$1" && git -C "$1" init -q && echo "kit test fixture $1" > "$1/f.txt" && git -C "$1" add f.txt && git -C "$1" commit -qm init; }

repo "$HOME/projects/clean"; repo "$HOME/projects/dirty"; repo "$HOME/projects/private-thing"
echo change >> "$HOME/projects/dirty/f.txt"; echo new > "$HOME/projects/dirty/u.txt"
echo change >> "$HOME/projects/private-thing/f.txt"
mkdir -p "$HOME/projects/not-a-repo"

OUT=$(bash "$AS" 2>&1); RC=$?
chk "open work: exit 1" '[ $RC -eq 1 ]'
chk "dirty repo reported with counts" 'printf "%s\n" "$OUT" | grep -q "^TODO  ~/projects/dirty \[main\]: 1 uncommitted, 1 untracked$"'
chk "clean repo and plain folder not listed" '! printf "%s\n" "$OUT" | grep -qE "clean|not-a-repo"'
chk "without a skip list the third repo is reported" 'printf "%s\n" "$OUT" | grep -q "^TODO  ~/projects/private-thing "'

OUT=$(AGENTS_STATUS_SKIP="private-thing other" bash "$AS" --all 2>&1); RC=$?
chk "skip list: repo skipped and named under --all" \
  'printf "%s\n" "$OUT" | grep -q "^skip  .*/private-thing (private-thing boundary)$" && ! printf "%s\n" "$OUT" | grep -q "^TODO  ~/projects/private-thing"'
chk "--all lists the clean repo" 'printf "%s\n" "$OUT" | grep -q "^ok    ~/projects/clean \[main\]$"'

git -C "$HOME/projects/dirty" stash -q -u; git -C "$HOME/projects/dirty" stash list >/dev/null
OUT=$(AGENTS_STATUS_SKIP="private-thing" bash "$AS" 2>&1); RC=$?
chk "stash is reported" '[ $RC -eq 1 ] && printf "%s\n" "$OUT" | grep -q "^TODO  ~/projects/dirty \[main\]: 1 stash$"'
git -C "$HOME/projects/dirty" stash drop -q
OUT=$(AGENTS_STATUS_SKIP="private-thing" bash "$AS" 2>&1); RC=$?
chk "nothing open: exit 0 and says so" '[ $RC -eq 0 ] && [ "$OUT" = "agents-status: nothing open." ]'

mkdir -p "$T/elsewhere"; repo "$T/elsewhere/p"; echo x >> "$T/elsewhere/p/f.txt"
OUT=$(AGENTS_PROJECTS_DIR="$T/elsewhere" bash "$AS" 2>&1); RC=$?
chk "AGENTS_PROJECTS_DIR is honoured" '[ $RC -eq 1 ] && printf "%s\n" "$OUT" | grep -q "/elsewhere/p \[main\]: 1 uncommitted$" && ! printf "%s\n" "$OUT" | grep -q "private-thing"'

touch "$T/private-thing"
OUT=$(cd "$T" && AGENTS_STATUS_SKIP="priv*" bash "$AS" 2>&1)
chk "skip entries are literal names, never globbed against the current folder" \
  'printf "%s\n" "$OUT" | grep -q "^TODO  ~/projects/private-thing "'
OUT=$(AGENTS_STATUS_SKIP="	private-thing  " bash "$AS" 2>&1); RC=$?
chk "skip list tolerates tabs and extra spaces" '[ $RC -eq 0 ]'

OUT=$(bash "$AS" --bogus 2>&1); RC=$?
chk "unknown argument: exit 2" '[ $RC -eq 2 ]'

echo "agents-status.test: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]

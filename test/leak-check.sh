#!/bin/bash
# leak-check — this repo is public: fail if a tracked or about-to-be-tracked file holds
# something that belongs to one person's machine. Run: bash test/leak-check.sh
#
# Built-in patterns are generic (home-directory paths, key-shaped strings, e-mail
# addresses). Add your own names and project names, one extended regex per line, to
# .leak-terms (git-ignored) or point LEAK_TERMS_FILE at a file outside the repo.
set -u
cd "$(dirname "$0")/.." || exit 2
TERMS=${LEAK_TERMS_FILE:-.leak-terms}
FILES=$( (git ls-files -co --exclude-standard 2>/dev/null || find . -type f -not -path './.git/*') | grep -vx 'test/leak-check.sh')
[ -n "$FILES" ] || { echo "leak-check: no files to scan" >&2; exit 2; }
BAD=0
scan() { # $1 = label, $2 = extended regex, $3 = grep flags
  local hits
  hits=$(printf '%s\n' "$FILES" | tr '\n' '\0' | xargs -0 grep -nIE"$3" -- "$2" 2>/dev/null)
  if [ -n "$hits" ]; then BAD=1; echo "LEAK ($1):"; printf '%s\n' "$hits" | cut -c1-200 | sed 's/^/  /'; fi
}
scan "home-directory path" '/(Users|home)/[A-Za-z0-9._-]+/' ''
scan "key-shaped string" '(sk-[A-Za-z0-9_-]{20,}|gh[pousr]_[A-Za-z0-9]{20,}|AKIA[0-9A-Z]{16}|-----BEGIN [A-Z ]*PRIVATE KEY)' ''
scan "e-mail address" '[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+\.(com|org|edu|net|io)\b' ''
N=0
if [ -f "$TERMS" ]; then
  while IFS= read -r t || [ -n "$t" ]; do
    case "$t" in ''|'#'*) continue ;; esac
    N=$((N + 1)); scan "personal term: $t" "$t" 'i'
  done < "$TERMS"
fi
[ "$BAD" -eq 0 ] && echo "leak-check: clean ($(printf '%s\n' "$FILES" | wc -l | tr -d ' ') files, $N personal terms)"
[ "$BAD" -eq 0 ]

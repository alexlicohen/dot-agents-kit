#!/bin/bash
# agents-status — read-only "is anything left open?" check for ~/.agents/AGENTS.md ›
# Session end. Derives everything live (no state file): for every git repo under
# ~/projects, ~/.agents and its own-repo skills, report uncommitted changes, commits
# not on the upstream, missing upstream, stashes and extra worktrees.
#
#   agents-status            repos that need attention; exit 1 if any
#   agents-status --all      every repo, clean ones too
#   agents-status --prs      also your open GitHub PRs per repo (network; slower)
#   agents-status --drift    also run a repo's ./drift.sh when it has one (this EXECUTES
#                            that repo's code; leave it off for repos you do not trust)
#
# Never fetches, never writes (--drift aside). Ahead/behind is against the last fetch.
# AGENTS_PROJECTS_DIR (default ~/projects) is the folder holding your projects.
# AGENTS_STATUS_SKIP is a space-separated list of names: a path containing one is
# skipped (a project another client must not touch, AGENTS.md). bash-3.2-safe.
set -u
ALL=0 PRS=0 DRIFT=0
for a in "$@"; do
  case "$a" in
    --all) ALL=1 ;; --prs) PRS=1 ;; --drift) DRIFT=1 ;;
    -h|--help) sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "agents-status: unknown argument $a" >&2; exit 2 ;;
  esac
done

seen=" "
issues=0
check() { # $1 = candidate dir
  local d top br dirty untracked ab ahead behind up stash wt notes pr s t
  t='~' # bash 5 tilde-expands a literal ~ in a replacement; a variable is not expanded
  d=$(cd "$1" 2>/dev/null && pwd -P) || return 0
  while IFS= read -r s; do # one name per line; read, not word splitting, so no globbing
    [ -n "$s" ] || continue
    case "$d" in *"$s"*) [ "$ALL" -eq 1 ] && echo "skip  $d ($s boundary)"; return 0 ;; esac
  done <<SKIPLIST
$(printf '%s' "${AGENTS_STATUS_SKIP:-}" | tr -s '[:blank:]' '\n')
SKIPLIST
  top=$(git -C "$d" rev-parse --show-toplevel 2>/dev/null) || return 0
  top=$(cd "$top" && pwd -P)
  case "$seen" in *" $top "*) return 0 ;; esac
  seen="$seen$top "
  notes=""
  br=$(git -C "$top" symbolic-ref --short -q HEAD || echo "(detached)")
  dirty=$(git -C "$top" status --porcelain --untracked-files=no | wc -l | tr -d ' ')
  untracked=$(git -C "$top" status --porcelain | grep -c '^??')
  [ "$dirty" -gt 0 ] && notes="$notes ${dirty} uncommitted,"
  [ "$untracked" -gt 0 ] && notes="$notes ${untracked} untracked,"
  if up=$(git -C "$top" rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>/dev/null); then
    ab=$(git -C "$top" rev-list --left-right --count "$up...HEAD" 2>/dev/null || echo "0 0")
    behind=${ab%%[[:space:]]*}; ahead=${ab##*[[:space:]]}
    [ "$ahead" -gt 0 ] && notes="$notes ${ahead} unpushed,"
    [ "$behind" -gt 0 ] && notes="$notes ${behind} behind $up,"
  elif git -C "$top" remote | grep -q .; then
    notes="$notes no upstream for $br,"
  fi
  stash=$(git -C "$top" stash list 2>/dev/null | wc -l | tr -d ' ')
  [ "$stash" -gt 0 ] && notes="$notes ${stash} stash,"
  wt=$(git -C "$top" worktree list 2>/dev/null | wc -l | tr -d ' ')
  [ "$wt" -gt 1 ] && notes="$notes $((wt - 1)) extra worktree(s),"
  if [ "$PRS" -eq 1 ] && command -v gh >/dev/null && git -C "$top" remote get-url origin 2>/dev/null | grep -q github.com; then
    pr=$(cd "$top" && gh pr list --author @me --state open --json number --jq 'map("#\(.number)") | join(" ")' 2>/dev/null)
    [ -n "$pr" ] && notes="$notes open PR $pr,"
  fi
  if [ "$DRIFT" -eq 1 ] && [ -x "$top/drift.sh" ]; then
    (cd "$top" && ./drift.sh >/dev/null 2>&1) || notes="$notes drift not clean,"
  fi
  if [ -n "$notes" ]; then
    issues=$((issues + 1))
    printf 'TODO  %s [%s]:%s\n' "${top/#"$HOME"/$t}" "$br" "${notes%,}"
  elif [ "$ALL" -eq 1 ]; then
    printf 'ok    %s [%s]\n' "${top/#"$HOME"/$t}" "$br"
  fi
}

for d in "${AGENTS_PROJECTS_DIR:-$HOME/projects}"/*/ "$HOME/.agents" "$HOME"/.agents/skills/*/ "$HOME"/.claude/skills/*/; do
  [ -d "$d" ] && check "$d"
done
[ "$issues" -eq 0 ] && echo "agents-status: nothing open."
[ "$issues" -eq 0 ]

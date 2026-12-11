@~/.agents/AGENTS.md

# Claude Code adapter: mechanisms only. Policy lives in ~/.agents/AGENTS.md.
- "Ask me first" / one upfront batch = a single AskUserQuestion call.
- Waiting = Monitor with an until-loop, or task notifications (`sleep N && check` is blocked).
  No Monitor tool: one bounded Bash loop, `for i in $(seq 1 100); do <check> && break; sleep 5; done`.
  A command that may run >2 min: pass Bash `timeout: 600000` up front.
- macOS has no `timeout` command: use the Bash tool's `timeout` parameter.
- Edit `PROJECT_MEMORY.md` with Edit/Write, not Bash: the `memory-guard` hook snapshots it
  before and size-checks it after; a Bash write skips both.
- When compacting, keep: files changed and each repo's commit/push state, pending approvals,
  running job/workflow ids, requests sent to other sessions and their status.
- In a linked worktree `@PROJECT_MEMORY.md` may be absent: read it from the main worktree.
- Claude's private cache = auto-memory under `~/.claude/projects/*/memory` (AGENTS.md › Project
  memory applies: shared location first).

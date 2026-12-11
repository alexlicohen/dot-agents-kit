---
name: project-memory
description: >-
  The procedure for writing a project's PROJECT_MEMORY.md: snapshot first, entry format,
  what may be written, the 20 KB cap and how to trim, and what to do when a write is blocked.
  Use before ANY write to a PROJECT_MEMORY.md or its archive (append, edit, trim, archive,
  consolidate), when a hook says the file is over its cap, or when a memory write fails.
---

# project-memory

Policy lives in `~/.agents/AGENTS.md` › Project memory. This is the procedure.

## Every update
1. **Re-read** the file immediately before you change it.
2. **Snapshot:** `memory-trim <root> --snapshot`. It copies the file to
   `~/.agents/memory-snapshots/<project>/` and keeps the last ten. Never hand-roll the copy
   or the `rm`. Snapshot BEFORE any archival or rewrite too. The file is untracked, so these
   copies are its only history.
   - Claude Code: the `memory-guard` hook (`~/.agents/scripts/memory-guard.py`) runs this
     before every Edit/Write of the file (at most one copy per 15 min) and checks the size
     afterwards. A Bash write skips both: snapshot by hand or use Edit/Write.
   - Exit 1 (no snapshot taken): still make the update, and tell the user plainly that no backup
     was taken. Never imply history exists.
3. **Append** a `## YYYY-MM-DD [agent] <title>` section (`memory-trim` archives only
   these). Don't rewrite others' entries.

## What belongs
- Operational facts (file names, states, decisions, hashes), style preferences, design
  rationale, the durable backlog (what, why, what gates it), as far as the project's
  boundaries permit. Resume state (in-flight items, next step) goes in a handoff instead.
- Every vendor's model reads this file, and handoffs. Where a project restricts document
  content, never include document text, quotations or summaries of confidential or
  unpublished material. "Not in git" is not "not sent to a model".
- A fact found only in a client's private memory or history: write it here, because private
  state can be lost.

## Size: 20 KB cap
- `wc -c` (line count doesn't matter). It loads every turn, and into subagents.
- Over 20 KB, trim to 15 KB without asking: `memory-trim <root> --dry-run` lists the entries
  it would archive; copy anything still binding from them into the Standing decisions
  section as one-liners (re-run `--dry-run`: those lines grow the file), then
  `memory-trim <root>`.
- Exit 3 (target unreachable): consolidate by hand into `PROJECT_MEMORY.archive.md`,
  snapshot first. Never delete.

## When the write is blocked
- Outside your write scope, or the write fails (sandbox, linked worktree): don't create a
  second memory file or park the entry anywhere else. Put the exact proposed entry in the
  handoff if the user asked for one; otherwise print it in your final message. Say whether scope
  or an observed error stopped the write.

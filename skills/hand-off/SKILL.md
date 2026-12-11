---
name: hand-off
description: Write a handoff record so another agent (Claude Code, Codex, or a later session) can resume unfinished work from shared files. Use ONLY when the user asks to hand work over, hand off, or switch agents mid-task, or when a wrap-up skill finds unfinished work. Not for an ordinary wrap-up with nothing left open.
---

# hand-off

On request only. Plain files and ordinary filesystem tools; no agent-specific transfer
service. A handoff transfers context, not files. Your agent name is your client: `claude`,
`codex`.

## Steps, in order
1. **Scope.** Infer the task being handed over from the request. Ask only if genuinely
   ambiguous. No extra approval step.
2. **Git or not, decided once.** `git rev-parse --is-inside-work-tree`. Failure: record
   "Not under git" and run no further git command. Success: gather worktree path, branch,
   `git rev-parse --short HEAD`, `git status --porcelain`.
3. **Project root.** Under git: the main worktree (`git worktree list`, first entry). Outside
   git: the top-level folder under `~/projects`; anywhere else, ask me once. `<project>` =
   that folder's name.
4. **Hash.** `shasum -a 256` for every listed document or binary and every relevant
   UNCOMMITTED code file. Unchanged HEAD and identical `git status` do not prove contents.
5. **Checks.** Run or cite the gating checks. If output could contain document text, save it
   to a file and record the path instead of pasting.
6. **Memory before the record.** Durable facts only go to `PROJECT_MEMORY.md`, by the
   canonical procedure (re-read, snapshot, append). If that write is out of scope or fails,
   the exact entries go under "Memory proposals" in the record you are about to write. Do
   this first: the record is immutable once written.
7. **Boundaries first.** Apply the project's data boundaries and the canonical content rule
   to the draft before writing: file names, states, hashes, decisions, permitted style and
   rationale. No restricted document text, quotations or summaries. No secrets.
8. **Write** `~/.agents/handoffs/<project>/<YYYYMMDD-HHMM>-<agent>-<slug>.md` using the
   template, without clobbering: if the name exists, leave it untouched and try `-2`, `-3`,
   …. Take `<YYYYMMDD-HHMM>` and the `From:` time from the clock (`date +%Y%m%d-%H%M`) at the
   moment you write, never from memory or an estimate: `pick-up` orders records by this stamp.
   Never edit a handoff after writing it.
9. **Stop editing** everything listed as handed over.
10. **Final message:** the handoff path, the pickup prompt for the user to paste (the exact
    path, plus the short form "pick up the latest handoff" from the recorded worktree), and,
    if anything was diverted, why: central folder unwritable, which names were occupied and
    whether one was a tracked file. Nothing is sent or monitored.

## Fallback when `~/.agents/handoffs/` is unwritable
Three separate steps, in this order. An occupied name is never a reason to give up.
1. **Choose a free name.** Start with `HANDOFF-<date>-<slug>.md` at the project root. While
   a file of that name exists, tracked or not, leave it untouched and move on to `-2`,
   `-3`, …. Note every occupied name and, inside git, whether it is tracked
   (`git ls-files --error-unmatch <name>` succeeds).
2. **Check the free name only.** Inside git: `git check-ignore -q <name>` must succeed and
   `git ls-files --error-unmatch <name>` must fail (a tracked file deleted from disk still
   owns its name). Outside git: no git commands; the folder must be writable.
3. **Write without clobbering.** Only if step 2 fails, print the full record in the chat
   instead, and say which check failed.

## Template
```markdown
# Handoff: <task title>
From: <agent> · <YYYY-MM-DD HH:MM> · To: <agent or "next agent">
Project: <project> · Root: <absolute project root, ~ allowed>

## Objective
## Completed
## Relevant files
- <path>
- <document or binary> · sha256 <hash>
- <uncommitted code file> · sha256 <hash>
## Branch / worktree
Worktree <path> · branch <name> · HEAD <short sha>      (or: Not under git)
Uncommitted here (exists ONLY in this worktree): <paths>
## Checks performed
`<command>` → <result>  (or path to saved output)
## Ownership
Stopped editing (yours now): <paths>
Still mine: <paths and until when>
## In flight / pending   (optional; ~/.agents/AGENTS.md › Session end)
- <job or workflow id> · how to resume · output/log path
- <result not yet applied or ingested> · where it is · the command that applies it
## Unresolved decisions
## Next steps
## Memory proposals   (optional)
## Pickup prompt
Start your session in <recorded worktree>, then:
Pick up the handoff at <absolute handoff path>
```

## Parallel tasks (only when the user assigns them)
One worktree and branch per task, ownership stated in each handoff. Only the integrating
session the user names writes shared memory; everyone else uses "Memory proposals". Documents
have one writer; reviewers save `<name>.<agent>-<date>.<ext>`.

---
name: pick-up
description: Resume work another agent or session handed over, from a handoff record under ~/.agents/handoffs. Use ONLY when the user asks to pick up, take over, or resume a handoff, or pastes a pickup prompt naming a handoff file.
---

# pick-up

On request only. Plain files and ordinary filesystem tools; no agent-specific transfer
service. Verify the record against reality before touching anything. Never edit, move or
delete the handoff.

## Steps, in order
1. **Find the record.** Read the handoff the user points to. Otherwise look only in this
   project's folder, `~/.agents/handoffs/<project>/` (`<project>` = the project root's
   folder name), and at `HANDOFF-*.md` in the project root; never list other projects'
   folders. Keep only records whose `Root` equals this checkout's project root, comparing
   resolved absolute paths (`~` expanded, symlinks resolved); the folder name alone is not
   identity. If the user asked for the latest, take the newest timestamp among those and ask
   on a tie or unclear task scope. Otherwise, several matches: ask which.
2. **Load the rules.** Read the project's `AGENTS.md` from the current worktree (an
   unmigrated project: its `CLAUDE.md`, per the canonical rule) and `PROJECT_MEMORY.md` from
   the project root (main worktree). The handoff does not replace either.
3. **Right place?** If the record names a worktree and this session was started elsewhere:
   stop and tell the user to restart the session in the recorded worktree. Do not `cd` there; a
   directory change reloads neither instructions nor the sandbox scope. If the user wants the
   work continued elsewhere, first move the state explicitly (commit and merge or
   cherry-pick, or a patch), say what moved. Never resume against files that are not present.
4. **Verify, always:** every listed file exists; `shasum -a 256` matches for every listed
   document and uncommitted code file; files marked "Still mine" were not touched by you.
5. **Verify, only if the record says the project is under git:** worktree and branch;
   `git rev-parse --short HEAD` versus recorded HEAD and `git log <recorded>..HEAD --oneline`;
   `git status --porcelain` versus the recorded uncommitted list. Record says not under git:
   run no git command.
6. **Report drift before doing anything:** hash mismatches, new commits, missing files,
   unexpected dirty files. Meaningful drift: ask how to proceed.
7. **Acknowledge before working, and again in your final message:** what you verified, any
   drift, the decisions and ownership as you understand them, what you took on.
8. **In flight / pending.** If the record lists any, re-derive each (still running? result
   still on disk? already applied or ingested?) and report drift before resuming.
9. **Resume** from Next steps, inside the stated ownership.

## Receipt
Write `<handoff-name>.pickup-<agent>-<date>.md` beside the original only if the user asks or
parallel tasks make a written receipt useful. Sequential switching leaves nothing beside the
original.

## Memory
"Memory proposals" in a handoff are folded into `PROJECT_MEMORY.md` only by the integrating
session (you, when working alone), using the canonical procedure: re-read, snapshot, append.
If the memory file is outside your write scope or the write fails: carry the exact entries
forward in your own handoff if one was asked for, otherwise print them in your final
message; never create a second memory file or park them elsewhere.

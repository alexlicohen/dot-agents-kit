# dot-agents-kit

One set of working rules, project memory and handoffs for every coding agent on your
machine. Claude Code and Codex read the same `~/.agents/AGENTS.md`; each project keeps its
own `AGENTS.md` and an untracked `PROJECT_MEMORY.md`; either agent can stop mid-task and the
other can resume from a plain-file handoff.

It is a starting point to edit, not a framework. Plain Markdown, three small scripts, no
daemon, no sync service.

## What is in it

| Path | What it is |
|---|---|
| `AGENTS.md` | The canonical rules every agent reads. Edit the Personal section first. |
| `adapters/claude-CLAUDE.md` | `~/.claude/CLAUDE.md`: imports `AGENTS.md`, adds Claude Code mechanisms only. |
| `templates/project/` | `AGENTS.md`, the two-line `CLAUDE.md` bridge and a `PROJECT_MEMORY.md` starter for a project. |
| `skills/hand-off`, `skills/pick-up` | Write and resume a handoff record under `~/.agents/handoffs/<project>/`. |
| `skills/project-memory` | The procedure for writing `PROJECT_MEMORY.md`: snapshot, entry format, 20 KB cap. |
| `scripts/memory-trim.py` | Snapshots a memory file and archives its oldest dated entries when it passes 20 KB. |
| `scripts/memory-guard.py` | Claude Code hook: snapshot before an edit of `PROJECT_MEMORY.md`, size warning after. |
| `scripts/agents-status.sh` | Read-only list of repos with uncommitted, unpushed or stashed work (`--drift` also runs each repo's `./drift.sh`). |
| `install.sh` | Creates the links, shims and git excludes below. Only `--hooks` edits `settings.json` (backup first). |

## Install

Needs git, bash and python3. The repo must live at `~/.agents`: scripts and skills refer to
that path.

1. `git clone https://github.com/alexlicohen/dot-agents-kit ~/.agents`
2. `~/.agents/install.sh --dry-run` and read what it would create.
3. `~/.agents/install.sh --hooks` (leave out `--hooks` to keep `~/.claude/settings.json` untouched).
4. Edit the Personal section at the top of `~/.agents/AGENTS.md`.
5. Start a new Claude Code or Codex session.

If `~/.agents` already exists, move it aside, clone, then move your own skills back into
`~/.agents/skills/`. If you list a one-client project under Personal, also
`export AGENTS_STATUS_SKIP="<name> ..."` in your shell profile so `agents-status` skips it.

The installer creates, only where absent: `~/.codex/AGENTS.md` (a link to the canonical
file), `~/.claude/CLAUDE.md` (the adapter), one link per skill in `~/.claude/skills/`,
`memory-trim` and `agents-status` in `~/.local/bin`, and three global git exclude patterns
(`PROJECT_MEMORY*.md`, `HANDOFF-*.md`, `*.pickup-*.md`). If you already have a
`~/.claude/CLAUDE.md` it is left alone and the installer tells you the one line to add.

To remove: delete those links and shims, `~/.claude/CLAUDE.md` if the installer created it,
the `memory-guard` entries in `~/.claude/settings.json` (and its `settings.json.bak-agents-*`
backups) and the three exclude lines. `~/.agents/handoffs/` and
`~/.agents/memory-snapshots/` hold your records; keep or delete them yourself.

## How it loads

- **Claude Code** reads `~/.claude/CLAUDE.md`, whose first line imports `~/.agents/AGENTS.md`.
  In a project it reads `CLAUDE.md`, which imports the project's `AGENTS.md` and
  `PROJECT_MEMORY.md`.
- **Codex** reads `~/.codex/AGENTS.md` (the link) and the project's `AGENTS.md`. It does not
  follow imports, so the project `AGENTS.md` tells it to read `PROJECT_MEMORY.md`.
- Rules live in `AGENTS.md` only. An adapter holds what one client needs to carry them out
  (a tool name, a timeout parameter), never a rule of its own.

## Add a project

1. Copy `templates/project/AGENTS.md` to the project root and fill in purpose, check command,
   danger zone and boundaries.
2. If the project already has a `CLAUDE.md`, move its rules and boundary section into the new
   `AGENTS.md` first. Then put `templates/project/CLAUDE.md` in its place, unchanged.
3. Copy `templates/project/PROJECT_MEMORY.md.template` to `PROJECT_MEMORY.md`.
4. In a git repo, confirm the memory file is untracked: `git check-ignore PROJECT_MEMORY.md`.

Nothing is registered anywhere else. The project root is the main git worktree, or outside
git the top-level folder under `~/projects`.

## Project memory

`PROJECT_MEMORY.md` is what the next session, or the other agent, knows about a project:
decisions and why, current state, backlog. Agents append a dated entry when a task
completes. It is untracked on purpose, so its history is the last ten snapshots in
`~/.agents/memory-snapshots/<project>/`, taken by `memory-trim <root> --snapshot` (the hook
does this for Claude Code). Past 20 KB, `memory-trim <root>` moves the oldest dated entries
to `PROJECT_MEMORY.archive.md`.

Every model you use reads this file. Do not put document text, patient data or secrets in it.

## Handoffs

Ask an agent to "hand off" and it writes a record (objective, files with hashes, branch and
HEAD, checks run, next steps) and prints a pickup prompt. Paste that prompt into the other
agent, started in the same worktree: it verifies the record against the files before
touching anything.

## Add a shared skill

Put the folder in `~/.agents/skills/` (folder name equals the frontmatter `name`, no
client-specific tools or absolute paths) and re-run `install.sh` to link it for Claude Code.
Codex reads `~/.agents/skills` directly (checked on codex-cli 0.171; confirm on yours).
A Claude-only skill stays a real folder in `~/.claude/skills/`.

## Codex settings

Two `~/.codex/config.toml` settings worth checking: `project_doc_max_bytes = 65536`, because
the global rules plus a project's `AGENTS.md` and memory can exceed what Codex loads by
default, and one `[projects."<root>"] trust_level = "trusted"` entry per project root. Check
both against your installed Codex version; Codex rewrites this file itself.

## After upgrading a client

About two minutes, by hand:

1. `codex debug prompt-input` from one project: the global rules and that project's
   `AGENTS.md` each appear once.
2. A fresh Claude Code session: `/memory` shows the canonical file, the adapter and the
   project files.
3. `find ~/.claude/skills ~/.agents -type l ! -exec test -e {} \; -print` prints nothing.

## Keeping your own copy

Your `AGENTS.md` will diverge from this one, and should. Keep the clone as your own repo:
`git remote rename origin upstream`, add a private remote of your own, commit your edits
there, and merge from `upstream` when you want changes from here. Keep it private if your
Personal section or rules name anything you would not publish.

## Optional add-ons

Separate repos, none required:

- [claude-triage-layer](https://github.com/alexlicohen/claude-triage-layer): model-tier
  routing for Claude Code (cheap tiers for mechanical work, escalation, check gates).
- [wrap-up](https://github.com/alexlicohen/wrap-up): end-of-work checkpoint skill.
- [reuse-scan](https://github.com/alexlicohen/reuse-scan): local index to check before
  writing a new script.
- [usage-guard](https://github.com/alexlicohen/usage-guard): stop a long background job
  before the usage limit.

## Checks

`make verify` runs shellcheck, the four test suites and `test/leak-check.sh`. If you
publish your copy, list your own names and project names in `.leak-terms` (git-ignored) so
the leak check fails when one slips into a tracked file.

## Tested with

macOS, Claude Code 2.1.x and codex-cli 0.171. Linux runs in CI only. The Claude adapter
lines describe Claude Code behaviour at that version; re-check them after an upgrade.

MIT licence.

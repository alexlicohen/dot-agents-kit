# Changelog

## 0.1.0 — 2026-12-11
First shareable cut of a private `~/.agents` setup.
- `AGENTS.md`: the general rules as defaults, with a Personal section to fill in.
- Claude Code adapter, project templates, `hand-off` / `pick-up` / `project-memory` skills.
- `memory-trim`, `memory-guard` hook, `agents-status` (skip list and projects folder now
  come from `AGENTS_STATUS_SKIP` / `AGENTS_PROJECTS_DIR`).
- `install.sh` (additive, `--dry-run`, `--hooks`) and `make verify`.

Not carried over: personal tools and skills, model-tier routing (see claude-triage-layer in
the README).

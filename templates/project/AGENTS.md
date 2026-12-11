# <project> — working rules

- **Purpose:** <one line: what this project is>.
- **One green gate:** `<check command, e.g. make verify>`. Run it before accepting any change;
  never assert green without its output.
- **Danger zone:** <files or modules where a quick pass is never enough, or "none">.
- **Boundaries:** <what must not leave this folder, which vendors may see it, or "none beyond
  the global rules">. A dated ruling here overrides the global list for this project only.

## Memory
Durable context: `PROJECT_MEMORY.md` at the project root (untracked).
Operational facts, decisions and rationale only. Read before editing; append dated entries.

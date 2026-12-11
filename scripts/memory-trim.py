#!/usr/bin/env python3
"""memory-trim: archive the oldest dated entries of a PROJECT_MEMORY.md.

Usage: memory-trim [<root>] [--dry-run] [--limit BYTES] [--target BYTES] [--force]
       memory-trim [<root>] --snapshot [--min-age SECONDS]
         (snapshot only, before an ordinary memory update; exit 0 taken or skipped, 1 not
          taken, 2 no memory file. --min-age skips it when the newest snapshot is younger:
          the hook's setting, so a burst of edits keeps one pre-burst copy, not ten)

Rule (AGENTS.md > Project memory): over --limit (20000 bytes), trim to --target (15000).
Movable = a `## YYYY-MM-DD ...` section, except the two newest dated sections and any
heading containing Standing / Conventions / Current state / [pinned] (case-insensitive).
An entry with a Backlog subsection/line is flagged [HAS BACKLOG] (moved all the same).
Oldest first, moved verbatim (original order) to PROJECT_MEMORY.archive.md. Snapshot
first to ~/.agents/memory-snapshots/<project>/ (last ten kept, by mtime).

Exit: 0 at/under limit, or trimmed to target; 3 target not reachable by moving dated
entries (whatever was movable is still moved, unless --dry-run): consolidate by hand;
2 usage / missing file; 1 internal failure (nothing written to the memory file).
"""
import os, re, shutil, subprocess, sys, time

PINNED = re.compile(r'standing|conventions|current state|\[pinned\]', re.I)
DATED = re.compile(r'^## +(\d{4}-\d{2}-\d{2})')
KEEP_NEWEST = 2
BACKLOG = re.compile(r'^(#{3,} *backlog|\**backlog\b)', re.I | re.M)
KEEP_SNAPSHOTS = 10


def die(msg, rc=2):
    print(f'memory-trim: {msg}', file=sys.stderr)
    sys.exit(rc)


def project_root(path):
    """Main worktree of a git repo (first `git worktree list` entry), else the path."""
    try:
        out = subprocess.run(['git', '-C', path, 'worktree', 'list', '--porcelain'],
                             capture_output=True, text=True, check=True).stdout
        for line in out.splitlines():
            if line.startswith('worktree '):
                return line[len('worktree '):]
    except (subprocess.CalledProcessError, FileNotFoundError):
        pass
    return path


def split_sections(text):
    """Preamble + `## ` sections; `## ` inside ``` fences does not split."""
    parts, cur, fence = [], [], False
    for line in text.splitlines(keepends=True):
        if line.lstrip().startswith('```'):
            fence = not fence
        if not fence and line.startswith('## '):
            parts.append(''.join(cur)); cur = []
        cur.append(line)
    parts.append(''.join(cur))
    return parts[0], parts[1:]


def size(s):
    return len(s.encode('utf-8'))


def project_name(root):
    return os.path.basename(root.rstrip('/')).lstrip('.') or 'root'


def newest_snapshot(root):
    snapdir = os.path.expanduser(f'~/.agents/memory-snapshots/{project_name(root)}')
    try:
        snaps = [os.path.join(snapdir, f) for f in os.listdir(snapdir) if re.match(r'PROJECT_MEMORY-\d', f)]
    except OSError:
        return None
    return max(snaps, key=os.path.getmtime) if snaps else None


def snapshot(root, mem, stamp):
    """Copy mem to ~/.agents/memory-snapshots/<project>/, keep the newest KEEP_SNAPSHOTS
    (by mtime). Returns the snapshot path, or None (warning printed) if none was taken."""
    snapdir = os.path.expanduser(f'~/.agents/memory-snapshots/{project_name(root)}')
    try:
        os.makedirs(snapdir, exist_ok=True)
        path, n = os.path.join(snapdir, f'PROJECT_MEMORY-{stamp}.md'), 1
        while os.path.exists(path):  # same-second snapshot: never overwrite one
            path, n = os.path.join(snapdir, f'PROJECT_MEMORY-{stamp}-{n}.md'), n + 1
        shutil.copy2(mem, path)
        os.utime(path)  # mtime = snapshot time (copy2 keeps the source's), so pruning is by age
        snaps = sorted((os.path.join(snapdir, f) for f in os.listdir(snapdir)
                        if re.match(r'PROJECT_MEMORY-\d', f)), key=os.path.getmtime)
        for old in snaps[:-KEEP_SNAPSHOTS]:
            os.remove(old)
        return path
    except OSError as e:
        print(f'memory-trim: WARNING no snapshot taken ({e})', file=sys.stderr)
        return None


def main(argv):
    root, dry, force, limit, target, snap_only, min_age = None, False, False, 20000, 15000, False, None
    it = iter(argv)
    for a in it:
        if a == '--dry-run': dry = True
        elif a == '--snapshot': snap_only = True
        elif a == '--force': force = True
        elif a == '--min-age':
            v = next(it, None)
            if v is None or not v.isdigit(): die('--min-age needs seconds')
            min_age = int(v)
        elif a in ('--limit', '--target'):
            v = next(it, None)
            if v is None or not v.isdigit(): die(f'{a} needs a byte count')
            if a == '--limit': limit = int(v)
            else: target = int(v)
        elif a in ('-h', '--help'): print(__doc__); return 0
        elif a.startswith('-') or root: die(f'bad argument: {a}')
        else: root = a
    if target > limit: die('--target must be <= --limit')
    if min_age is not None and not snap_only: die('--min-age only applies to --snapshot')
    root = project_root(os.path.abspath(root or os.getcwd()))
    mem = os.path.join(root, 'PROJECT_MEMORY.md')
    arc = os.path.join(root, 'PROJECT_MEMORY.archive.md')
    if not os.path.isfile(mem): die(f'no PROJECT_MEMORY.md in {root}')
    if snap_only:
        last = newest_snapshot(root) if min_age is not None else None
        if last and time.time() - os.path.getmtime(last) < min_age:
            print(f'snapshot skipped: newest is {int(time.time() - os.path.getmtime(last))}s old {last}')
            return 0
        snap = snapshot(root, mem, time.strftime('%Y%m%d-%H%M%S'))
        if snap: print(f'snapshot {snap}')
        return 0 if snap else 1
    text = open(mem, encoding='utf-8').read()
    total = size(text)
    if total <= limit and not force:
        print(f'OK {total} bytes <= limit {limit}: nothing to do ({mem})')
        return 0

    pre, secs = split_sections(text)
    dated = [(m.group(1), i) for i, s in enumerate(secs)
             for m in [DATED.match(s)] if m and not PINNED.search(s.splitlines()[0])]
    newest = {i for _, i in sorted(dated)[-KEEP_NEWEST:]}
    order = [i for _, i in sorted(dated) if i not in newest]  # oldest first, stable
    move, left = set(), total
    for i in order:
        if left <= target: break
        move.add(i); left -= size(secs[i])

    print(f'{mem}: {total} -> {left} bytes (limit {limit}, target {target})')
    for i in sorted(move):
        flag = '  [HAS BACKLOG: lift open items first]' if BACKLOG.search(secs[i]) else ''
        print(f'  {"would archive" if dry else "archive"}: {secs[i].splitlines()[0][3:]} ({size(secs[i])} B){flag}')
    rc = 0 if left <= target else 3
    if rc == 3:
        print(f'  target not reachable by archiving dated entries: consolidate by hand '
              f'(snapshot first), then re-run')
    if dry and move:
        print('  after adding digest lines, re-run --dry-run: they grow the file and can '
              'add entries to this list')
    if dry or not move:
        return rc

    # Snapshot, then append to the archive, verify, then rewrite the memory file.
    proj = project_name(root)
    stamp = time.strftime('%Y%m%d-%H%M%S')
    snap = snapshot(root, mem, stamp)

    moved = [secs[i] for i in sorted(move)]
    block = f'\n<!-- archived {stamp} by memory-trim from PROJECT_MEMORY.md -->\n' + \
            ''.join(s if s.endswith('\n') else s + '\n' for s in moved)
    if not os.path.exists(arc):
        block = (f'# PROJECT_MEMORY archive — {proj}\n'
                 'Entries moved verbatim from PROJECT_MEMORY.md (oldest first).\n') + block
    with open(arc, 'a', encoding='utf-8') as f:
        f.write(block)
    archived = open(arc, encoding='utf-8').read()
    if not all(s.rstrip('\n') in archived for s in moved):
        die('archive verification failed; PROJECT_MEMORY.md left unchanged', 1)
    kept = pre + ''.join(s for i, s in enumerate(secs) if i not in move)
    tmp = mem + '.memory-trim.tmp'
    with open(tmp, 'w', encoding='utf-8') as f:
        f.write(kept)
    os.replace(tmp, mem)
    print(f'archived {len(moved)} entr{"y" if len(moved) == 1 else "ies"} to {arc}; '
          f'snapshot {snap or "NOT TAKEN"}')
    return rc


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))

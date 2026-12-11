#!/usr/bin/env python3
"""memory-guard: Claude Code PreToolUse/PostToolUse hook for PROJECT_MEMORY.md edits.

Registered in ~/.claude/settings.json on Edit|Write|MultiEdit. Ignores every other file.
  PreToolUse:  memory-trim <dir> --snapshot --min-age 900 (one pre-burst copy per 15 min).
               Snapshot failure is reported to Claude, never blocks the edit.
  PostToolUse: over 20000 bytes, tells Claude to trim now (AGENTS.md > Project memory).
Covers Edit/Write only: a Bash write or another client still snapshots by hand.
Fails open: any internal error exits 0 silently.
Test: bash ~/.agents/scripts/memory-guard.test.sh
"""
import json, os, subprocess, sys

LIMIT = 20000
MIN_AGE = '900'
MT = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'memory-trim.py')


def say(event, text):
    print(json.dumps({'hookSpecificOutput': {'hookEventName': event, 'additionalContext': text}}))


def main():
    d = json.load(sys.stdin)
    path = (d.get('tool_input') or {}).get('file_path') or ''
    if os.path.basename(path) != 'PROJECT_MEMORY.md':
        return
    event = d.get('hook_event_name')
    if event == 'PreToolUse':
        if not os.path.isfile(path):
            return  # a new file: nothing to back up
        r = subprocess.run([sys.executable, MT, os.path.dirname(path), '--snapshot', '--min-age', MIN_AGE],
                           capture_output=True, text=True, timeout=30)
        if r.returncode == 1:
            say(event, f'memory-guard: NO snapshot of {path} was taken ({r.stderr.strip()}). '
                       'Still make the memory update, and tell the user plainly that no backup was taken.')
    elif event == 'PostToolUse' and os.path.isfile(path):
        n = os.path.getsize(path)
        if n > LIMIT:
            say(event, f'memory-guard: {path} is {n} bytes, over the {LIMIT}-byte cap. Trim it now '
                       'without asking (project-memory skill: memory-trim <root> --dry-run, lift '
                       'still-binding lines into the Standing decisions section, then memory-trim <root>).')


if __name__ == '__main__':
    try:
        main()
    except Exception:
        pass
    sys.exit(0)

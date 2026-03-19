# Session Mapping & Smart Tab Updates

## Overview

Add a persistent session mapping file as the single source of truth for tab names, branches, and worktree status. Tabs update via event-driven refreshes rather than blind polling.

## Session Mapping File

**Location**: `~/.claude/projects/<encoded-folder>/session-map.json`

```json
{
  "sessions": {
    "abc-123": {
      "name": "implement auth flow",
      "branch": "feature/auth",
      "worktree": "/Users/ben/Git/Project-worktrees/feature-auth",
      "lastUpdated": "2026-03-19T10:30:00Z"
    }
  }
}
```

- ContextBuddy owns this file (reads and writes).
- Data sourced from Claude's `sessions-index.json` (names) and JSONL files (branch, cwd).
- `worktree` is set when session's `cwd` differs from window's folder path; `null` otherwise.

## SessionMapStore (@Observable)

One instance per window, scoped to project directory.

**Properties**:
- `sessions: [String: SessionMapEntry]` — in-memory dictionary, drives SwiftUI

**Methods**:
- `load()` — reads file on init, populates dictionary
- `update(sessionId:name:branch:worktree:)` — updates entry, persists to disk
- `entry(for:)` — lookup for views
- `save()` — writes to disk

**Flow**: Claude files → SessionActivityMonitor detects → SessionMapStore.update() → SwiftUI redraws + disk write

## Polling Triggers

Event-driven refreshes replace the old 6s timer for session names:

1. **Tab becomes active** — refresh that tab's session
2. **App becomes active** — refresh all active sessions
3. **Spinner stops** (active → idle) — refresh that session

Each refresh reads `sessions-index.json` for name and JSONL tail for branch/cwd, then updates SessionMapStore if changed.

The 1.5s activity timer remains for spinner detection only.

## Tab UI Changes

- **Label**: driven by `SessionMapStore` entry name, fallback to folder name
- **Worktree indicator**: tree symbol next to label when worktree != nil; tooltip shows path on hover
- **Tab restore**: `SessionMapStore.load()` runs before render — immediate correct names
- **Worktree restore**: terminal `cd`s to worktree path before launching `claude -r <sessionId>`
- **No manual rename in UI**: renaming flows through Claude `/rename` → sessions-index.json → mapping → UI

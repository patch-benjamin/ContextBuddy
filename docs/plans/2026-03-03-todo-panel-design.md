# TODO Panel — Design Document

## Overview

A SwiftUI sidebar panel in ContextBuddy that displays and manages the persistent TODO state from `.claude/tickets/<id>/`. Built as a standalone Swift Package (`TodoPanel`) with zero dependencies on ContextBuddy, so it can be shared independently.

## Package Structure

```
TodoPanel/
    Package.swift
    Sources/TodoPanel/
        TodoPanelView.swift          # Main sidebar view, public entry point
        TodoListView.swift           # Scrollable TODO list
        TodoItemView.swift           # Individual TODO row
        TodoItemContextMenu.swift    # Right-click menu
        CompletedTodosView.swift     # Collapsible completed section
        TicketHeaderView.swift       # Ticket ID header + context.md preview
        TicketFilesView.swift        # File listing section
        TicketDetector.swift         # Git branch → ticket ID resolution
        TodoFileStore.swift          # Reads/writes todos.md, context.md, refs/
        Models/
            TodoItem.swift
            TicketContext.swift
            TicketFile.swift
```

`Package.swift` depends only on SwiftUI and Foundation. ContextBuddy adds it as a local package dependency.

## Public API

```swift
TodoPanelView(
    folderPath: String,
    onOpenTab: (String) -> Void
)
```

- `folderPath`: the window's working directory
- `onOpenTab`: closure to create a new tab with an injected prompt

## Data Model

### TodoItem

```swift
struct TodoItem: Identifiable {
    let id: String              // "T1", "T2a"
    var isComplete: Bool
    var description: String
    var refLinks: [String]      // ["refs/T2-api-spec.md", "refs/T2-models.md"]
    var dependencies: [String]  // ["T1"]
    var subItems: [TodoItem]
}
```

### TodoFileStore

- Parses `todos.md` line by line: `- [x]`/`- [ ]` with `T<n>:` prefix
- Extracts completion state, description, `→ refs/filename` links (multiple allowed), `(needs: Tn)` dependencies
- Sub-items detected by indentation (2 or 4 spaces)
- Builds a tree of `TodoItem` objects
- Writes back by regenerating the full file from the in-memory model (files are tiny)
- Polls file modification time every 2-3 seconds to detect external changes
- Also reads `context.md` and scans `refs/` and other subdirectories for the files listing

### Ticket Detection

1. Check current git branch for `APPS-\d+` pattern
2. Fall back to full branch name as folder ID
3. Allow manual override via dropdown

## Panel UI

### Location

Right-side toggleable sidebar at the window level (visible across all tabs). ~300px default width, resizable via drag handle. Toggled by toolbar button + keyboard shortcut.

### Layout (top to bottom)

#### 1. Ticket Header (collapsible section)

- **Collapsed (default):** Ticket ID displayed as section header. Dropdown to switch between tickets in `.claude/tickets/`, sorted by most recently modified file. Auto-detected ticket pre-selected.
- **Expanded:** Scrollable read-only text view showing the full contents of `context.md`.

#### 2. Remaining TODOs

- Scrollable list of unchecked TODO items
- Each row shows:
  - Description text
  - Ref links on their own lines below the description, tappable, showing filename (e.g., `refs/T2-api-spec.md`)
  - Sub-items indented beneath parent
- Right-click context menu on each item:
  - **Open in new tab** — calls `onOpenTab` with `/todo\nWork on: <description>` plus any relevant ref file paths
  - **Add sub-item** — appends an inline-editable sub-item below
  - **Edit item** — makes the description an inline-editable text field, enter to save
- `+ Add TODO` button at the bottom of the list
- Drag to reorder — deferred to v2

#### 3. Completed TODOs (collapsible, collapsed by default)

- Same row format as remaining TODOs but dimmed/strikethrough
- No context menu
- Shows completed work for reference

#### 4. Files

- Lists all files in the ticket folder
- `context.md` always listed first
- Files in subdirectories show relative paths (e.g., `refs/T2-api-spec.md`)
- Each entry is tappable — opens the file in the default system editor

### Interactions

- **No manual checkbox toggling** — completion is driven by Claude via the `/todo` skill. The panel is for viewing status and editing descriptions/structure.
- **Inline editing** — edit mode turns the description into a text field. Enter saves, escape cancels. Writes to disk immediately.
- **Add sub-item** — inserts an empty inline-editable row indented under the parent. Assigns next sequential letter ID (T3a, T3b, etc.).
- **Add TODO** — inserts at the bottom with next sequential number ID.

## ContextBuddy Integration

### What the package does NOT do

- Create tabs
- Know about terminals or sessions
- Import anything from ContextBuddy

### What ContextBuddy provides

- Mounts `TodoPanelView` in the window layout alongside the tab content area
- Provides the folder path from the window's selected folder
- Implements `onOpenTab` to create a new tab, launch `claude`, and inject the prompt string
- Provides the toggle button in the toolbar and keyboard shortcut

### "Open in new tab" flow

1. Package builds a prompt: `/todo\nWork on: <description>` with ref file paths if any
2. Calls `onOpenTab(prompt)`
3. ContextBuddy creates a new tab, launches `claude` in the terminal, injects the prompt as initial input

## File Watching

Polls file modification times every 2-3 seconds (consistent with existing `SessionActivityMonitor` pattern). When a change is detected, re-parses the affected files and updates the UI. Handles updates from other Claude contexts writing to the same ticket folder.

## .gitignore

The `/todo` skill handles adding `.claude/tickets/` to `.gitignore` on first ticket initialization. The panel does not manage this.

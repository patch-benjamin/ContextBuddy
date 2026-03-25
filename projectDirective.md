# ContextBuddy - Project Directive

> This file is the single source of truth for all features, requirements, and expected behavior.
> When refactoring or rebuilding the app, this file — not the code — defines what the app should do.

## Platform & Tech

- macOS app built with SwiftUI
- Swift language
- Xcode project

---

## App Concept

ContextBuddy is a macOS GUI wrapper around the Claude CLI. It provides a terminal-based interface for interacting with Claude, enhanced with additional GUI controls for Claude-specific features (e.g., settings panels, command buttons). The terminal itself is the core interaction surface; the GUI augments it.

## Windows & Folders

- Each app window represents a **single folder** on the user's computer.
- A window's folder is **permanent** — once a folder is selected for a window, it cannot be changed. To work in a different folder, the user opens a new window.
- Multiple windows may be opened for the **same folder**. This is allowed.
- The selected folder serves as the working directory for all Claude sessions (tabs) within that window.
- Recently opened folders are **persisted across app launches**.
- The window title displays the **folder name** (last path component) when a folder is selected. When no folder is selected, the title is **"ContextBuddy"**.
- When the app is relaunched, it **restores all previously open windows** with their associated folders, **including all tabs each window had open**. Each restored tab resumes the Claude context/session it was running before the app was quit.

## Tabs

- Tabs are **only available after a folder has been selected** for the window.
- Each tab is an independent **terminal view** running its own Claude context/session.
- New tabs within the same window share the window's selected folder as their working directory.
- Users can **add new tabs** to an open window.
- Users can **close individual tabs**.
- Closing a tab presents a **confirmation alert** only if the tab has an active terminal session. Tabs still on the session picker close silently.
- The **tab bar is hidden** when only one tab is open.
- Tab titles should be **descriptive** enough to identify the context at a glance.
- Users can **rename tabs**. Custom names are persisted across app launches.
- Hovering over a tab shows a **tooltip** with the same context details displayed in the session resume picker rows.
- When Claude exits (e.g., the user quits with Ctrl+C), the terminal **remains as a live shell** in the tab's working directory. The user can continue using it as a normal terminal.
- **Cmd+T** creates a new tab. A "New Tab" option is available in the File menu.

## Tab Activity Indicators

- Each tab monitors its Claude session's JSONL file (`~/.claude/projects/<encoded-folder>/<sessionId>.jsonl`) for write activity.
- When the file has been modified recently (within ~3 seconds), the tab shows a **small spinning indicator** next to its label, indicating Claude is actively working.
- When a tab transitions from active to idle while it is **not the selected tab**, a **dot badge** appears on the tab to indicate Claude finished. The badge clears when the user selects that tab.
- Monitoring uses simple file modification time polling — no JSON parsing or terminal output parsing.
- If the session ID is nil or the JSONL file cannot be found, no indicator is shown (graceful degradation).

## Session Mapping

- A **session mapping file** (`session-map.json`) in `~/.claude/projects/<encoded-folder>/` is the single source of truth for tab names, git branches, and worktree status.
- ContextBuddy owns this file. Each entry stores: `name`, `branch`, `worktree` (absolute path or null), and `lastUpdated`.
- A **SessionMapStore** (`@Observable`) per window holds the mapping in memory. All UI reads come from this store; all writes update memory then persist to disk.
- **Refresh triggers**: tab becomes active, app becomes active, and activity→idle transition (spinner stops). Each refresh reads Claude's `sessions-index.json` and JSONL files, then updates the store if changed.
- A **"Refresh Tab Names"** menu command (**Cmd+Shift+R**) manually triggers a refresh of all session names from disk. While refreshing, tabs display a **spinner** in place of their normal activity indicator.
- On **tab restore**, the mapping file is loaded before rendering so tabs immediately show correct names and worktree status.
- **Tab labels** are driven by the mapping store. Renaming happens via Claude's `/rename` command — no manual rename in the UI.

## Worktree Support

- When a session's `cwd` (from JSONL metadata) differs from the window's folder path, it is treated as a **worktree session**.
- Worktree tabs display a **tree icon** (SF Symbol) next to the tab label. Hovering the icon shows a tooltip with the full worktree path.
- When **restoring a worktree session**, the terminal navigates to the worktree directory before launching `claude -r <sessionId>`.

## Empty State (No Folder Selected)

When a new window is opened with no folder selected:

- **No tab bar is shown.** Tabs cannot be created until a folder is selected.
- The window displays:
  - An "Open Folder" button that opens a folder picker dialog.
  - A list of **recently opened folders** (persisted across app launches) for quick selection. Rows can be **individually deleted**.
  - A list of **suggested folders** — folders on the computer that have existing Claude sessions but are not in recents.
  - **Drag and drop** is supported — dragging a folder from Finder onto the window selects it.
- The view is **scrollable** if content exceeds the window height.

## Default State (Folder Selected)

Once a folder is selected for a window:

- The tab bar becomes available.
- The first tab is automatically created, presenting a **terminal view** with a new Claude context loaded, using the window's folder as the working directory.
- Additional tabs can be created, each starting a new independent Claude session in the same folder.

## Session Resume Picker

When a new tab is created (including the first tab after folder selection), it does **not** immediately launch a terminal shell. Instead, it shows a **session resume picker**:

- The picker lists past Claude sessions for the window's folder, sourced from `~/.claude/history.jsonl` and per-session conversation files in `~/.claude/projects/`.
- Each session row displays two lines of message content: the **first message** of the context on top, and the **last message** below it (both truncated). Below that: relative time ago with absolute date, context % remaining (color-coded: green >60%, yellow 31-60%, red ≤30%), and git branch badge. Metadata items are separated by | dividers.
- If a session has a **name** (from `sessions-index.json` summary field or Claude's `/rename` command), it is displayed as a **bold title line** above the message preview lines. Named sessions are easier to identify at a glance.
- Metadata subtitles are **color-coded** by type: date in one color, context remaining in another, and branch in another, for easy visual distinction.
- Hovering over a context row shows a **tooltip** with the **full last message** (not truncated) and all metadata from the row.
- An **info button** on each session row opens a **popover** listing all user-input messages from that context, displayed in chronological order in a scrollable list.
- Sessions can be **hidden** from the recent list. Hidden sessions are still visible when viewing all contexts.
- The "all sessions" view does **not** expand to the full width of the available space.
- A **search field** at the top filters sessions by text.
- A prominent **"New Session"** button is always visible at the top.
- Selecting a session launches `claude -r <sessionId>` in the terminal for that tab.
- Selecting "New Session" launches `claude` (no resume flag) in the terminal.
- The tab label updates to reflect the selected session's display text, or remains the default for new sessions.
- When a context is loaded, the terminal must be **fully scrollable** to the very beginning of the session history.

## Font Size

- **Cmd+** increases and **Cmd-** decreases the font size for both the terminal and all UI elements.
- **Cmd+0** resets to the default size (13pt).
- Font size is persisted across app launches.

## Compose Panel

- A floating **pencil button** in the bottom-right corner of the terminal view toggles a compose text entry panel.
- A **keyboard shortcut** also opens/focuses the compose panel.
- The compose panel provides a monospaced text editor for writing longer messages.
- The panel has a visible **grab bar** at its top edge for easy height adjustment.
- The panel is **vertically resizable** by dragging the grab bar.
- A **Send button** submits the text to the active Claude session in the terminal. **Enter** also submits; **Shift+Enter** and **Ctrl+Enter** insert a newline.
- A **collapse button** hides the panel.
- If the panel is dragged small enough, it **collapses into a single-line inline text field** positioned between the collapse button (left) and the send button (right).

### Draft Text Syncing

- When the compose panel is **opened**, any in-progress text typed in the terminal is grabbed and moved into the compose field, and cleared from the terminal.
- When the compose panel is **dismissed**, its contents are pasted into the terminal (but not submitted), and cleared from the compose field.
- Draft text only ever exists in **one place** — either the terminal or the compose panel — and transfers seamlessly when toggling.

### Focus Management

- Whenever a **tab becomes visible**, a **window becomes focused**, or a **tab becomes selected**, the active input for that tab is automatically focused. If the compose panel is open, the compose field is focused; otherwise the terminal is focused.
- When the compose panel is **opened**, it receives focus immediately.
- When the compose panel is **dismissed**, focus returns to the terminal.
- After a **context is loaded** from the session picker, the terminal is focused immediately.
- The user should **always be able to start typing immediately** without clicking.

## File Drop Support

- Dragging a file from Finder onto the **terminal area** inserts the file's path as plain text into the active input.
- If the compose panel is open, the path is appended to the compose text field.
- If the compose panel is closed, the path is pasted directly into the terminal.

## TODO Panel

The TODO panel is a **window-level toggleable sidebar** that displays and manages persistent ticket state from `.claude/tickets/<id>/` in the project folder. It is built as a **standalone Swift Package** (`TodoPanel`) with no dependencies on ContextBuddy, so it can be shared independently.

### Toggle & Layout

- The panel appears on the **right side** of the window, alongside the tab content area.
- Toggled via a **toolbar button** and a **keyboard shortcut**.
- Default width ~300px, **resizable via drag handle**.
- Visible across all tabs — it is a window-level concern, not tab-level.
- Only available after a folder has been selected.

### Ticket Detection

- Auto-detects the ticket by checking the current git branch for an `APPS-\d+` pattern, falling back to the branch name as a folder ID.
- A **dropdown** in the ticket header allows manual override, listing all tickets in `.claude/tickets/` sorted by most recently modified.

### Panel Sections (top to bottom)

#### Ticket Header (collapsible)

- **Collapsed (default):** Displays the ticket ID as a section header with the ticket switcher dropdown.
- **Expanded:** Shows a scrollable read-only text view of the full `context.md` file contents.

#### Remaining TODOs

- Scrollable list of unchecked TODO items.
- Each row shows the item identifier (e.g., T3) followed by the description text. The identifier is displayed in a monospaced font to distinguish it from the description.
- Each row displays all files from the ticket's `refs/<todoID>/` folder below the description, as tappable links showing the filename. Files are discovered from disk automatically — no explicit annotation needed in `todos.md`.
- Sub-items are indented beneath their parent.
- Items with sub-items show a **chevron button** on the right side of the row. Tapping the chevron toggles visibility of the sub-items (collapsed/expanded). Sub-items are expanded by default.
- **Right-click context menu on section header:**
  - **Remove All** — deletes all TODO items (both remaining and completed).
- **Right-click context menu** on each item:
  - **Start work** — If the todo has sub-items, presents an alert listing the parent item and all sub-items with checkboxes. A "Select All" checkbox toggles all items. Buttons are "Start Work" and "Cancel". If the todo has no sub-items, skips the alert. Creates a new tab and launches `claude` with the TODO context injected as initial input. The prompt includes the todo ID, description, selected sub-item IDs/names (if any), relevant refs, and a `/rename implement-<todoName>` command to auto-name the tab.
  - **Brainstorm todo item** — opens a sheet showing the todo text, file references, and a text field for additional thoughts. "Start Brainstorm" opens a new tab with the prompt `brainstorm todo item: <id> <description>` plus any references and additional context appended. The prompt includes the todo ID and a `/rename Brainstorm-<todoName>` command to auto-name the tab.
  - **Add sub-item** — appends an inline-editable sub-item below the item.
  - **Edit item** — makes the description an inline-editable text field. Enter saves.
- **Delete** — items can be deleted via right-click context menu ("Delete") or by pressing the Delete key when a row is selected. Completed items also have a context menu delete option.
- **`+ Add TODO`** button at the bottom of the list.
- **Keyboard navigation** when a row is selected:
  - **Up/Down arrow keys** move selection between items.
  - **Enter** toggles edit mode: enters editing with all text selected if not editing, dismisses editing (saving changes) if already editing.
  - Arrow keys are inactive while in edit mode.
- **No manual checkbox toggling** — completion state is driven by Claude via the `/todo` skill, not the GUI.

#### Completed TODOs (collapsible, collapsed by default)

- Same row format as remaining TODOs but dimmed with strikethrough.
- No context menu.

#### Files

- Lists all files in the ticket folder.
- `context.md` is always listed first.
- Files in subdirectories show relative paths (e.g., `refs/T2-api-spec.md`).
- Each entry is tappable — opens the file in the default system editor.

### File Watching

- Polls file modification times every 2-3 seconds (consistent with `SessionActivityMonitor` pattern).
- When changes are detected, re-parses and updates the UI.
- Handles updates from other Claude contexts writing to the same ticket folder.

### Integration

- The package exposes `TodoPanelView(folderPath:onOpenTab:)`.
- `onOpenTab` is a closure provided by ContextBuddy to create a new tab with an injected prompt.
- The package never creates tabs or knows about terminals — ContextBuddy handles that.

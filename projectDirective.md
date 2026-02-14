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
- When the app is relaunched, it **restores all previously open windows** with their associated folders. Each restored window reopens with a single new tab (terminal sessions are not preserved across launches).

## Tabs

- Tabs are **only available after a folder has been selected** for the window.
- Each tab is an independent **terminal view** running its own Claude context/session.
- New tabs within the same window share the window's selected folder as their working directory.
- Users can **add new tabs** to an open window.
- Users can **close individual tabs**.
- Closing a tab presents a **confirmation alert** only if the tab has an active terminal session. Tabs still on the session picker close silently.
- The **tab bar is hidden** when only one tab is open.
- **Cmd+T** creates a new tab. A "New Tab" option is available in the File menu.

## Empty State (No Folder Selected)

When a new window is opened with no folder selected:

- **No tab bar is shown.** Tabs cannot be created until a folder is selected.
- The window displays:
  - An "Open Folder" button that opens a folder picker dialog.
  - A list of **recently opened folders** (persisted across app launches) for quick selection.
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
- Each session row displays: the first message text (truncated), relative time ago with absolute date, context % remaining (color-coded: green >60%, yellow 31-60%, red ≤30%), and git branch badge. Metadata items are separated by | dividers.
- A **search field** at the top filters sessions by text.
- A prominent **"New Session"** button is always visible at the top.
- Selecting a session launches `claude -r <sessionId>` in the terminal for that tab.
- Selecting "New Session" launches `claude` (no resume flag) in the terminal.
- The tab label updates to reflect the selected session's display text, or remains the default for new sessions.

## Font Size

- **Cmd+** increases and **Cmd-** decreases the font size for both the terminal and all UI elements.
- **Cmd+0** resets to the default size (13pt).
- Font size is persisted across app launches.

## Compose Panel

- A floating **pencil button** in the bottom-right corner of the terminal view toggles a compose text entry panel.
- The compose panel provides a monospaced text editor for writing longer messages.
- The panel is **vertically resizable** by dragging its top edge.
- A **Send button** submits the text to the active Claude session in the terminal.
- A **collapse button** hides the panel.

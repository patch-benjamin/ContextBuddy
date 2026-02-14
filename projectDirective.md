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
- Closing a tab presents a **confirmation alert** before the tab is removed, to prevent accidental loss of a terminal session.

## Empty State (No Folder Selected)

When a new window is opened with no folder selected:

- **No tab bar is shown.** Tabs cannot be created until a folder is selected.
- The window displays:
  - An "Open Folder" button that opens a folder picker dialog.
  - A list of **recently opened folders** (persisted across app launches) for quick selection.

## Default State (Folder Selected)

Once a folder is selected for a window:

- The tab bar becomes available.
- The first tab is automatically created, presenting a **terminal view** with a new Claude context loaded, using the window's folder as the working directory.
- Additional tabs can be created, each starting a new independent Claude session in the same folder.

## Session Resume Picker

When a new tab is created (including the first tab after folder selection), it does **not** immediately launch a terminal shell. Instead, it shows a **session resume picker**:

- The picker lists past Claude sessions for the window's folder, sourced from `~/.claude/history.jsonl` and per-session conversation files in `~/.claude/projects/`.
- Each session row displays: the first message text (truncated), relative time ago, git branch badge, and context % remaining (red when below 20%).
- A **search field** at the top filters sessions by text.
- A prominent **"New Session"** button is always visible at the top.
- Selecting a session launches `claude -r <sessionId>` in the terminal for that tab.
- Selecting "New Session" launches `claude` (no resume flag) in the terminal.
- The tab label updates to reflect the selected session's display text, or remains the default for new sessions.

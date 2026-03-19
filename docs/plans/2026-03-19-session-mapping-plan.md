# Session Mapping Implementation Plan

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Add a persistent session mapping file as the single source of truth for tab names, branches, and worktree status, with event-driven refresh triggers and worktree UI indicators.

**Architecture:** A new `SessionMapStore` (@Observable) per window owns `session-map.json` in `~/.claude/projects/<encoded-folder>/`. It exposes session metadata to SwiftUI views. `SessionActivityMonitor` feeds data into the store on specific events (tab active, app active, spinner stops). `TabButtonView` reads from the store for labels and worktree icons. `TerminalSessionView` uses the store to `cd` into worktree paths on restore.

**Tech Stack:** Swift, SwiftUI, @Observable, FileManager, JSONEncoder/Decoder

---

### Task 1: SessionMapEntry Model & SessionMapStore

**Files:**
- Create: `ContextBuddy/SessionMapStore.swift`

**Step 1: Create the model and store**

```swift
import Foundation

struct SessionMapEntry: Codable, Equatable {
    var name: String?
    var branch: String?
    var worktree: String?  // absolute path, or nil if main working tree
    var lastUpdated: Date
}

struct SessionMapFile: Codable {
    var sessions: [String: SessionMapEntry]
}

@Observable
final class SessionMapStore {
    private(set) var sessions: [String: SessionMapEntry] = [:]
    private let fileURL: URL

    init(folderPath: String) {
        let encodedPath = Self.encodePath(folderPath)
        let projectsDir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude/projects")

        // Find existing project dir or use the base encoded path
        let dir: URL
        if let contents = try? FileManager.default.contentsOfDirectory(atPath: projectsDir.path),
           let match = contents.first(where: { $0 == encodedPath || $0.hasPrefix(encodedPath + "-") }) {
            dir = projectsDir.appendingPathComponent(match)
        } else {
            dir = projectsDir.appendingPathComponent(encodedPath)
        }

        fileURL = dir.appendingPathComponent("session-map.json")
        load()
    }

    func entry(for sessionId: String) -> SessionMapEntry? {
        sessions[sessionId]
    }

    func update(sessionId: String, name: String?, branch: String?, worktree: String?) {
        let existing = sessions[sessionId]
        let entry = SessionMapEntry(
            name: name ?? existing?.name,
            branch: branch ?? existing?.branch,
            worktree: worktree ?? existing?.worktree,
            lastUpdated: Date()
        )
        guard entry != existing else { return }
        sessions[sessionId] = entry
        save()
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let file = try? JSONDecoder().decode(SessionMapFile.self, from: data) else {
            return
        }
        sessions = file.sessions
    }

    private func save() {
        let file = SessionMapFile(sessions: sessions)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(file) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }

    private static func encodePath(_ path: String) -> String {
        var result = ""
        for char in path {
            if char.isLetter || char.isNumber || char == "-" {
                result.append(char)
            } else {
                result.append("-")
            }
        }
        return result
    }
}
```

Also add `dateDecodingStrategy = .iso8601` to the decoder in `load()`.

**Step 2: Commit**

```
feat: add SessionMapStore with persistent session-map.json
```

---

### Task 2: Add Refresh Method to SessionMapStore

Adds a method that reads Claude's `sessions-index.json` and a session's JSONL to extract name, branch, and cwd, then updates the store.

**Files:**
- Modify: `ContextBuddy/SessionMapStore.swift`

**Step 1: Add refresh logic**

Add to `SessionMapStore`:

```swift
/// Refresh a single session's metadata from Claude's files.
func refreshSession(sessionId: String, folderPath: String) {
    let fm = FileManager.default
    let projectsDir = fm.homeDirectoryForCurrentUser
        .appendingPathComponent(".claude/projects")
    let encodedPath = Self.encodePath(folderPath)

    guard let allDirs = try? fm.contentsOfDirectory(atPath: projectsDir.path) else { return }
    let matchingDirs = allDirs
        .filter { $0 == encodedPath || $0.hasPrefix(encodedPath + "-") }
        .map { projectsDir.appendingPathComponent($0) }

    // Get name from sessions-index.json
    var name: String?
    for dir in matchingDirs {
        let indexFile = dir.appendingPathComponent("sessions-index.json")
        guard let data = try? Data(contentsOf: indexFile),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let entries = json["entries"] as? [[String: Any]] else {
            continue
        }
        for entry in entries {
            if let eid = entry["sessionId"] as? String, eid == sessionId,
               let summary = entry["summary"] as? String, !summary.isEmpty {
                name = summary
                break
            }
        }
        if name != nil { break }
    }

    // Get branch and cwd from JSONL
    var branch: String?
    var cwd: String?
    for dir in matchingDirs {
        let file = dir.appendingPathComponent("\(sessionId).jsonl")
        guard let data = try? Data(contentsOf: file),
              let text = String(data: data, encoding: .utf8) else { continue }

        // Scan forward for gitBranch
        for line in text.components(separatedBy: .newlines) where !line.isEmpty {
            guard let ld = line.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: ld) as? [String: Any] else { continue }
            if branch == nil, let b = json["gitBranch"] as? String { branch = b }
            if cwd == nil, let c = json["cwd"] as? String { cwd = c }
            if branch != nil && cwd != nil { break }
        }
        break
    }

    // Determine worktree: if cwd differs from folderPath, it's a worktree
    let worktree: String?
    if let cwd, cwd != folderPath {
        worktree = cwd
    } else {
        worktree = nil
    }

    update(sessionId: sessionId, name: name, branch: branch, worktree: worktree)
}

/// Refresh all known sessions.
func refreshAllSessions(folderPath: String) {
    for sessionId in sessions.keys {
        refreshSession(sessionId: sessionId, folderPath: folderPath)
    }
}
```

**Step 2: Commit**

```
feat: add session refresh from Claude's files to SessionMapStore
```

---

### Task 3: Wire SessionMapStore into TabContainerView

**Files:**
- Modify: `ContextBuddy/TabContainerView.swift`

**Step 1: Add store as @State and set up refresh triggers**

Add to `TabContainerView`:

```swift
@State private var sessionMapStore: SessionMapStore?
```

In `body`, after the existing `.onChange(of: windowState.selectedTabID)`:

```swift
// Initialize store when folder is available
.onAppear {
    if sessionMapStore == nil, let folder = windowState.folderURL {
        sessionMapStore = SessionMapStore(folderPath: folder.path)
    }
}
// Refresh on tab switch
.onChange(of: windowState.selectedTabID) { _, newID in
    if let newID, let folder = windowState.folderURL {
        refreshSessionForTab(tabID: newID)
    }
}
// Refresh on app becoming active
.onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
    if let folder = windowState.folderURL {
        sessionMapStore?.refreshAllSessions(folderPath: folder.path)
    }
}
```

**Step 2: Add helper and spinner-stop hook**

```swift
private func refreshSessionForTab(tabID: UUID) {
    guard let folder = windowState.folderURL,
          let tab = windowState.tabs.first(where: { $0.id == tabID }),
          case .running(let sessionId) = tab.phase,
          let sessionId else { return }
    sessionMapStore?.refreshSession(sessionId: sessionId, folderPath: folder.path)
}
```

In the existing `.onChange(of: monitor?.isActive)` inside `TabButtonView`, the `onUnread` callback already fires on active→idle. We'll add a new `onIdleTransition` callback that also triggers a refresh. Update `tabButton(for:)` to pass a closure:

In `tabButton(for:)`, add to the existing onChange of `monitor?.sessionName` block — actually, replace the session name tracking with store-based tracking. The `onChange(of: monitor?.isActive)` in `TabButtonView` calls `onUnread` when transitioning to idle while in background. Add a parallel `onBecameIdle` callback:

```swift
// In TabButtonView, add:
let onBecameIdle: () -> Void

// In onChange(of: monitor?.isActive):
.onChange(of: monitor?.isActive) { wasActive, nowActive in
    if wasActive == true && nowActive != true {
        onBecameIdle()
        if isBackground {
            onUnread()
        }
    }
}
```

In `tabButton(for:)` in `TabContainerView`:
```swift
onBecameIdle: {
    refreshSessionForTab(tabID: tab.id)
}
```

**Step 3: Drive tab labels from the store**

Remove the existing `.onChange(of: monitor?.sessionName)` block in `tabButton(for:)`. Replace with:

```swift
.onChange(of: sessionMapStore?.sessions[resolvedSessionId]?.name) { _, newName in
    if let newName, let index = windowState.tabs.firstIndex(where: { $0.id == tab.id }) {
        windowState.tabs[index].label = newName
        windowState.changeVersion += 1
    }
}
```

Where `resolvedSessionId` is derived from the tab's phase or the monitor's resolved ID.

**Step 4: Remove timer-based name polling from SessionActivityMonitor**

In `SessionActivityMonitor.swift`, remove:
- `namePollCounter` property
- `namePollFrequency` property
- The name polling logic from `poll()`
- The `pollSessionName()` method
- The `sessionName` property

The monitor now only tracks `isActive` and `resolvedSessionId`.

**Step 5: Commit**

```
feat: wire SessionMapStore into TabContainerView with event-driven refresh
```

---

### Task 4: Add Worktree Icon to TabButtonView

**Files:**
- Modify: `ContextBuddy/TabContainerView.swift`

**Step 1: Pass worktree info to TabButtonView**

Add to `TabButtonView`:
```swift
let worktreePath: String?
```

In the `HStack` body, after the activity indicator and before `Text(tab.label)`:

```swift
if worktreePath != nil {
    Image(systemName: "tree")
        .font(.caption)
        .foregroundStyle(.secondary)
        .help("Worktree: \(worktreePath!)")
}
```

Note: The SF Symbol "tree" is available on macOS 14+. If targeting earlier, use "arrow.triangle.branch" or similar. Check availability.

**Step 2: Pass worktree from store in tabButton(for:)**

```swift
let sessionId = resolvedSessionIdForTab(tab)
let worktreePath = sessionMapStore?.entry(for: sessionId ?? "")?.worktree

// Pass to TabButtonView:
worktreePath: worktreePath
```

**Step 3: Update tooltip to include worktree**

In `tabTooltip(for:)`, add:
```swift
if let sessionId = resolvedSessionIdForTab(tab),
   let worktree = sessionMapStore?.entry(for: sessionId)?.worktree {
    parts.append("Worktree: \(worktree)")
}
```

**Step 4: Commit**

```
feat: add worktree tree icon and tooltip to tab buttons
```

---

### Task 5: Worktree-Aware Tab Restore

**Files:**
- Modify: `ContextBuddy/TerminalSessionView.swift`
- Modify: `ContextBuddy/TabContainerView.swift`

**Step 1: Add worktreePath parameter to TerminalSessionView**

```swift
struct TerminalSessionView: NSViewRepresentable {
    let folderURL: URL
    var sessionId: String?
    var worktreePath: String?  // NEW: if set, cd here before launching claude
    var onFirstOutput: (() -> Void)?
    var terminalRef: TerminalRef?
```

In `makeNSView`, change the command construction:

```swift
let workingDir: String
if let worktreePath, FileManager.default.fileExists(atPath: worktreePath) {
    workingDir = worktreePath
} else {
    workingDir = folderURL.path
}

// Start shell in the correct directory
terminalView.startProcess(
    executable: "/bin/zsh",
    args: ["-l"],
    currentDirectory: workingDir
)
```

This way the shell starts directly in the worktree directory, so claude resumes with the right git context.

**Step 2: Pass worktreePath from TabContainerView**

In `tabView(for:folderURL:)`, when constructing `TerminalSessionView`:

```swift
let worktree: String?
if let sessionId, let entry = sessionMapStore?.entry(for: sessionId) {
    worktree = entry.worktree
} else {
    worktree = nil
}

TerminalSessionView(
    folderURL: folderURL,
    sessionId: sessionId,
    worktreePath: worktree,
    onFirstOutput: { ... },
    terminalRef: ref
)
```

**Step 3: Ensure store loads before tab rendering**

The `SessionMapStore` is initialized in `onAppear` already, and `load()` is called in `init`, so restored tabs will have access to the mapping data before `TerminalSessionView.makeNSView` fires.

**Step 4: Commit**

```
feat: restore worktree sessions in correct directory
```

---

### Task 6: Ensure New Sessions Get Mapped

When a new session starts (no sessionId yet), the monitor discovers the session ID. At that point we should also refresh and map it.

**Files:**
- Modify: `ContextBuddy/TabContainerView.swift`

**Step 1: Trigger refresh when session ID is discovered**

In the existing `.onChange(of: monitor?.resolvedSessionId)` in `tabButton(for:)`:

```swift
.onChange(of: monitor?.resolvedSessionId) { _, newId in
    if let newId {
        windowState.updateSessionId(tabID: tab.id, sessionId: newId)
        // Map the new session
        if let folder = windowState.folderURL {
            sessionMapStore?.refreshSession(sessionId: newId, folderPath: folder.path)
        }
    }
}
```

**Step 2: Commit**

```
feat: auto-map newly discovered sessions
```

---

### Task 7: Initialize Tab Labels from Store on Restore

When tabs are restored from `OpenWindowsStore`, their labels come from the saved state. But the mapping file may have newer names. Override with store data after loading.

**Files:**
- Modify: `ContextBuddy/TabContainerView.swift`

**Step 1: Apply store names on appear**

After initializing `sessionMapStore` in `onAppear`:

```swift
.onAppear {
    if sessionMapStore == nil, let folder = windowState.folderURL {
        let store = SessionMapStore(folderPath: folder.path)
        sessionMapStore = store
        // Apply stored names to restored tabs
        for i in windowState.tabs.indices {
            if case .running(let sessionId) = windowState.tabs[i].phase,
               let sessionId,
               let entry = store.entry(for: sessionId),
               let name = entry.name {
                windowState.tabs[i].label = name
            }
        }
    }
}
```

**Step 2: Commit**

```
feat: initialize restored tab labels from session mapping
```

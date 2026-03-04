# TODO Panel Implementation Plan

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Add a toggleable right-side sidebar panel that displays and manages persistent TODO state from `.claude/tickets/<id>/`, built as a standalone Swift Package.

**Architecture:** A local Swift Package (`TodoPanel`) contains all models, file parsing, and SwiftUI views. ContextBuddy imports it and mounts `TodoPanelView` in `TabContainerView` alongside the terminal content. Communication is via a single `onOpenTab` closure callback. File watching uses timer-based polling consistent with existing `SessionActivityMonitor`.

**Tech Stack:** Swift, SwiftUI, Foundation. No external dependencies.

---

### Task 1: Create the TodoPanel Swift Package

**Files:**
- Create: `TodoPanel/Package.swift`
- Create: `TodoPanel/Sources/TodoPanel/TodoPanel.swift` (placeholder export)

**Step 1: Create the package directory and manifest**

```
TodoPanel/
    Package.swift
    Sources/TodoPanel/
        TodoPanel.swift
```

`Package.swift`:
```swift
// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "TodoPanel",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "TodoPanel", targets: ["TodoPanel"])
    ],
    targets: [
        .target(name: "TodoPanel")
    ]
)
```

`TodoPanel.swift`:
```swift
// TodoPanel — Persistent ticket TODO tracking panel
```

**Step 2: Add the local package to the Xcode project**

Open `ContextBuddy.xcodeproj` in Xcode, go to the project settings → Package Dependencies → Add Local → select the `TodoPanel/` directory. Then add `TodoPanel` to the ContextBuddy target's "Frameworks, Libraries, and Embedded Content."

Alternatively, this can be done by editing `project.pbxproj` directly, but Xcode is safer for package references.

**Step 3: Verify it builds**

Run: `xcodebuild -project ContextBuddy.xcodeproj -scheme ContextBuddy build`
Expected: BUILD SUCCEEDED

**Step 4: Commit**

```bash
git add TodoPanel/
git commit -m "feat: create TodoPanel Swift Package scaffold"
```

---

### Task 2: Data Models

**Files:**
- Create: `TodoPanel/Sources/TodoPanel/Models/TodoItem.swift`
- Create: `TodoPanel/Sources/TodoPanel/Models/TicketState.swift`

**Step 1: Create TodoItem model**

`TodoItem.swift`:
```swift
import Foundation

public struct TodoItem: Identifiable, Equatable {
    public let id: String              // "T1", "T2a"
    public var isComplete: Bool
    public var description: String
    public var refLinks: [String]      // ["refs/T2-api-spec.md"]
    public var dependencies: [String]  // ["T1"]
    public var subItems: [TodoItem]

    public init(id: String, isComplete: Bool, description: String, refLinks: [String] = [], dependencies: [String] = [], subItems: [TodoItem] = []) {
        self.id = id
        self.isComplete = isComplete
        self.description = description
        self.refLinks = refLinks
        self.dependencies = dependencies
        self.subItems = subItems
    }
}
```

**Step 2: Create TicketState model**

`TicketState.swift`:
```swift
import Foundation

public struct TicketState: Equatable {
    public var ticketID: String
    public var contextContent: String
    public var todos: [TodoItem]
    public var files: [TicketFile]

    public init(ticketID: String, contextContent: String = "", todos: [TodoItem] = [], files: [TicketFile] = []) {
        self.ticketID = ticketID
        self.contextContent = contextContent
        self.todos = todos
        self.files = files
    }
}

public struct TicketFile: Identifiable, Equatable {
    public var id: String { relativePath }
    public let relativePath: String  // "context.md", "refs/T2-api-spec.md"
    public let fullPath: String

    public init(relativePath: String, fullPath: String) {
        self.relativePath = relativePath
        self.fullPath = fullPath
    }
}
```

**Step 3: Verify it builds**

Run: `xcodebuild -project ContextBuddy.xcodeproj -scheme ContextBuddy build`

**Step 4: Commit**

```bash
git add TodoPanel/Sources/TodoPanel/Models/
git commit -m "feat: add TodoItem and TicketState data models"
```

---

### Task 3: TODO File Parser

**Files:**
- Create: `TodoPanel/Sources/TodoPanel/TodoFileParser.swift`

**Step 1: Create the parser**

`TodoFileParser.swift`:
```swift
import Foundation

public enum TodoFileParser {

    /// Parse todos.md content into an array of TodoItems
    public static func parseTodos(_ content: String) -> [TodoItem] {
        var topLevel: [TodoItem] = []
        var currentParent: TodoItem?

        for line in content.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("- [") else { continue }

            let indentLevel = line.prefix(while: { $0 == " " }).count
            guard let item = parseLine(trimmed) else { continue }

            if indentLevel >= 2, var parent = currentParent {
                parent.subItems.append(item)
                // Replace the parent in topLevel
                if let idx = topLevel.firstIndex(where: { $0.id == parent.id }) {
                    topLevel[idx] = parent
                }
                currentParent = topLevel.last(where: { $0.id == parent.id }) ?? parent
            } else {
                topLevel.append(item)
                currentParent = item
            }
        }

        return topLevel
    }

    /// Parse a single TODO line
    /// Format: `- [x] T1: Description text → refs/file.md (needs: T2)`
    static func parseLine(_ line: String) -> TodoItem? {
        // Check completion
        let isComplete: Bool
        let afterCheckbox: String
        if line.hasPrefix("- [x]") || line.hasPrefix("- [X]") {
            isComplete = true
            afterCheckbox = String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces)
        } else if line.hasPrefix("- [ ]") {
            isComplete = false
            afterCheckbox = String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces)
        } else {
            return nil
        }

        // Extract ID (T1, T2a, etc.)
        let id: String
        let afterID: String
        if let colonRange = afterCheckbox.range(of: ": ") {
            let candidate = String(afterCheckbox[afterCheckbox.startIndex..<colonRange.lowerBound])
            if candidate.hasPrefix("T") {
                id = candidate
                afterID = String(afterCheckbox[colonRange.upperBound...])
            } else {
                id = ""
                afterID = afterCheckbox
            }
        } else {
            id = ""
            afterID = afterCheckbox
        }

        // Extract ref links (→ refs/file.md)
        var description = afterID
        var refLinks: [String] = []
        while let arrowRange = description.range(of: "→ ") {
            let afterArrow = String(description[arrowRange.upperBound...])
            // Ref link ends at next comma, space before next →, or end of line
            let refEnd = afterArrow.firstIndex(where: { $0 == "," }) ?? afterArrow.firstIndex(where: { $0 == "(" }) ?? afterArrow.endIndex
            let ref = String(afterArrow[afterArrow.startIndex..<refEnd]).trimmingCharacters(in: .whitespaces)
            if !ref.isEmpty {
                refLinks.append(ref)
            }
            // Remove the → ref part from description
            let fullRefRange = description.startIndex..<description.index(arrowRange.lowerBound, offsetBy: 0)
            description = String(description[fullRefRange]).trimmingCharacters(in: .whitespaces)
            break  // Handle remaining refs on subsequent passes if needed
        }

        // Extract dependencies (needs: T1, T2)
        var dependencies: [String] = []
        if let needsRange = description.range(of: "(needs: ") {
            if let closeRange = description.range(of: ")", range: needsRange.upperBound..<description.endIndex) {
                let needsStr = String(description[needsRange.upperBound..<closeRange.lowerBound])
                dependencies = needsStr.components(separatedBy: ", ").map { $0.trimmingCharacters(in: .whitespaces) }
                description = String(description[description.startIndex..<needsRange.lowerBound]).trimmingCharacters(in: .whitespaces)
            }
        }

        return TodoItem(
            id: id,
            isComplete: isComplete,
            description: description,
            refLinks: refLinks,
            dependencies: dependencies,
            subItems: []
        )
    }

    /// Serialize TodoItems back to todos.md format
    public static func serialize(ticketID: String, todos: [TodoItem]) -> String {
        var lines = ["# \(ticketID) TODOs", ""]
        for item in todos {
            lines.append(serializeItem(item, indent: 0))
            for sub in item.subItems {
                lines.append(serializeItem(sub, indent: 2))
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private static func serializeItem(_ item: TodoItem, indent: Int) -> String {
        let prefix = String(repeating: " ", count: indent)
        let check = item.isComplete ? "[x]" : "[ ]"
        var line = "\(prefix)- \(check)"
        if !item.id.isEmpty {
            line += " \(item.id):"
        }
        line += " \(item.description)"
        if !item.dependencies.isEmpty {
            line += " (needs: \(item.dependencies.joined(separator: ", ")))"
        }
        for ref in item.refLinks {
            line += " → \(ref)"
        }
        return line
    }
}
```

**Step 2: Verify it builds**

Run: `xcodebuild -project ContextBuddy.xcodeproj -scheme ContextBuddy build`

**Step 3: Commit**

```bash
git add TodoPanel/Sources/TodoPanel/TodoFileParser.swift
git commit -m "feat: add TODO file parser and serializer"
```

---

### Task 4: TodoFileStore (File I/O + Polling)

**Files:**
- Create: `TodoPanel/Sources/TodoPanel/TodoFileStore.swift`

**Step 1: Create the file store**

`TodoFileStore.swift`:
```swift
import Foundation
import SwiftUI

@Observable
public final class TodoFileStore {
    public private(set) var state: TicketState
    public private(set) var availableTickets: [TicketInfo] = []

    private let folderPath: String
    private var ticketsDir: String { "\(folderPath)/.claude/tickets" }
    private var ticketDir: String { "\(ticketsDir)/\(state.ticketID)" }
    private var timer: Timer?
    private var lastTodosModDate: Date?
    private var lastContextModDate: Date?
    private let pollInterval: TimeInterval = 2.0

    public struct TicketInfo: Identifiable, Equatable {
        public var id: String { ticketID }
        public let ticketID: String
        public let lastModified: Date
    }

    public init(folderPath: String, ticketID: String) {
        self.folderPath = folderPath
        self.state = TicketState(ticketID: ticketID)
    }

    // MARK: - Polling

    public func startPolling() {
        loadState()
        scanAvailableTickets()
        timer = Timer.scheduledTimer(withTimeInterval: pollInterval, repeats: true) { [weak self] _ in
            self?.pollForChanges()
        }
    }

    public func stopPolling() {
        timer?.invalidate()
        timer = nil
    }

    private func pollForChanges() {
        let fm = FileManager.default
        let todosPath = "\(ticketDir)/todos.md"
        let contextPath = "\(ticketDir)/context.md"

        let todosModDate = (try? fm.attributesOfItem(atPath: todosPath))?[.modificationDate] as? Date
        let contextModDate = (try? fm.attributesOfItem(atPath: contextPath))?[.modificationDate] as? Date

        var changed = false
        if todosModDate != lastTodosModDate {
            changed = true
        }
        if contextModDate != lastContextModDate {
            changed = true
        }

        if changed {
            loadState()
        }

        // Also rescan available tickets periodically
        scanAvailableTickets()
    }

    // MARK: - Loading

    public func loadState() {
        let fm = FileManager.default
        let todosPath = "\(ticketDir)/todos.md"
        let contextPath = "\(ticketDir)/context.md"

        // Parse todos
        if let content = try? String(contentsOfFile: todosPath, encoding: .utf8) {
            state.todos = TodoFileParser.parseTodos(content)
        } else {
            state.todos = []
        }
        lastTodosModDate = (try? fm.attributesOfItem(atPath: todosPath))?[.modificationDate] as? Date

        // Read context
        if let content = try? String(contentsOfFile: contextPath, encoding: .utf8) {
            state.contextContent = content
        } else {
            state.contextContent = ""
        }
        lastContextModDate = (try? fm.attributesOfItem(atPath: contextPath))?[.modificationDate] as? Date

        // Scan files
        state.files = scanFiles()
    }

    public func switchTicket(_ ticketID: String) {
        state = TicketState(ticketID: ticketID)
        loadState()
    }

    // MARK: - File Scanning

    private func scanFiles() -> [TicketFile] {
        let fm = FileManager.default
        var files: [TicketFile] = []

        guard let enumerator = fm.enumerator(atPath: ticketDir) else { return [] }

        while let relativePath = enumerator.nextObject() as? String {
            let fullPath = "\(ticketDir)/\(relativePath)"
            var isDir: ObjCBool = false
            fm.fileExists(atPath: fullPath, isDirectory: &isDir)
            guard !isDir.boolValue else { continue }
            // Skip hidden files
            guard !relativePath.hasPrefix(".") else { continue }
            files.append(TicketFile(relativePath: relativePath, fullPath: fullPath))
        }

        // Sort: context.md first, then alphabetical
        files.sort { a, b in
            if a.relativePath == "context.md" { return true }
            if b.relativePath == "context.md" { return false }
            return a.relativePath < b.relativePath
        }

        return files
    }

    private func scanAvailableTickets() {
        let fm = FileManager.default
        guard let dirs = try? fm.contentsOfDirectory(atPath: ticketsDir) else {
            availableTickets = []
            return
        }

        var tickets: [TicketInfo] = []
        for dir in dirs {
            let dirPath = "\(ticketsDir)/\(dir)"
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: dirPath, isDirectory: &isDir), isDir.boolValue else { continue }
            // Use most recent modification date of any file in the ticket folder
            let modDate = mostRecentModDate(in: dirPath) ?? .distantPast
            tickets.append(TicketInfo(ticketID: dir, lastModified: modDate))
        }

        availableTickets = tickets.sorted { $0.lastModified > $1.lastModified }
    }

    private func mostRecentModDate(in dirPath: String) -> Date? {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(atPath: dirPath) else { return nil }
        var latest: Date?
        while let file = enumerator.nextObject() as? String {
            let path = "\(dirPath)/\(file)"
            if let date = (try? fm.attributesOfItem(atPath: path))?[.modificationDate] as? Date {
                if latest == nil || date > latest! {
                    latest = date
                }
            }
        }
        return latest
    }

    // MARK: - Writing

    public func saveTodos() {
        let content = TodoFileParser.serialize(ticketID: state.ticketID, todos: state.todos)
        let todosPath = "\(ticketDir)/todos.md"
        try? content.write(toFile: todosPath, atomically: true, encoding: .utf8)
        lastTodosModDate = (try? FileManager.default.attributesOfItem(atPath: todosPath))?[.modificationDate] as? Date
    }

    public func addTodo(description: String) {
        let nextID = nextTopLevelID()
        let item = TodoItem(id: nextID, isComplete: false, description: description)
        state.todos.append(item)
        saveTodos()
    }

    public func addSubItem(parentID: String, description: String) {
        guard let parentIdx = state.todos.firstIndex(where: { $0.id == parentID }) else { return }
        let nextID = nextSubItemID(parentID: parentID)
        let sub = TodoItem(id: nextID, isComplete: false, description: description)
        state.todos[parentIdx].subItems.append(sub)
        saveTodos()
    }

    public func updateDescription(id: String, description: String) {
        if let idx = state.todos.firstIndex(where: { $0.id == id }) {
            state.todos[idx].description = description
            saveTodos()
        } else {
            // Check sub-items
            for i in state.todos.indices {
                if let subIdx = state.todos[i].subItems.firstIndex(where: { $0.id == id }) {
                    state.todos[i].subItems[subIdx].description = description
                    saveTodos()
                    return
                }
            }
        }
    }

    // MARK: - ID Generation

    private func nextTopLevelID() -> String {
        let existing = state.todos.compactMap { item -> Int? in
            guard item.id.hasPrefix("T") else { return nil }
            return Int(item.id.dropFirst())
        }
        let next = (existing.max() ?? 0) + 1
        return "T\(next)"
    }

    private func nextSubItemID(parentID: String) -> String {
        guard let parent = state.todos.first(where: { $0.id == parentID }) else {
            return "\(parentID)a"
        }
        let letters = parent.subItems.compactMap { item -> Character? in
            guard item.id.hasPrefix(parentID) else { return nil }
            return item.id.dropFirst(parentID.count).first
        }
        let nextChar: Character
        if let last = letters.sorted().last {
            nextChar = Character(UnicodeScalar(last.asciiValue! + 1))
        } else {
            nextChar = "a"
        }
        return "\(parentID)\(nextChar)"
    }
}
```

**Step 2: Verify it builds**

Run: `xcodebuild -project ContextBuddy.xcodeproj -scheme ContextBuddy build`

**Step 3: Commit**

```bash
git add TodoPanel/Sources/TodoPanel/TodoFileStore.swift
git commit -m "feat: add TodoFileStore with polling and file I/O"
```

---

### Task 5: Ticket Detector (Git Branch → Ticket ID)

**Files:**
- Create: `TodoPanel/Sources/TodoPanel/TicketDetector.swift`

**Step 1: Create the detector**

`TicketDetector.swift`:
```swift
import Foundation

public enum TicketDetector {
    /// Detect ticket ID from the current git branch in the given folder
    public static func detect(in folderPath: String) -> String? {
        // Run git to get current branch
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = ["rev-parse", "--abbrev-ref", "HEAD"]
        process.currentDirectoryURL = URL(fileURLWithPath: folderPath)
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return nil
        }

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        guard let branch = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !branch.isEmpty,
              branch != "main",
              branch != "master" else {
            return nil
        }

        // Try to extract APPS-#### pattern
        if let range = branch.range(of: #"APPS-\d+"#, options: .regularExpression) {
            return String(branch[range])
        }

        // Fall back to full branch name
        return branch
    }

    /// Check if a ticket folder exists for the given ID
    public static func ticketFolderExists(in folderPath: String, ticketID: String) -> Bool {
        let ticketDir = "\(folderPath)/.claude/tickets/\(ticketID)"
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: ticketDir, isDirectory: &isDir) && isDir.boolValue
    }
}
```

**Step 2: Verify it builds**

Run: `xcodebuild -project ContextBuddy.xcodeproj -scheme ContextBuddy build`

**Step 3: Commit**

```bash
git add TodoPanel/Sources/TodoPanel/TicketDetector.swift
git commit -m "feat: add TicketDetector for git branch → ticket ID resolution"
```

---

### Task 6: TodoItemView (Individual Row)

**Files:**
- Create: `TodoPanel/Sources/TodoPanel/Views/TodoItemView.swift`

**Step 1: Create the TODO item row view**

`TodoItemView.swift`:
```swift
import SwiftUI

struct TodoItemView: View {
    let item: TodoItem
    let ticketDir: String
    let isEditing: Bool
    @Binding var editText: String
    let onCommitEdit: () -> Void
    let onCancelEdit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            // Description
            if isEditing {
                TextField("Description", text: $editText, onCommit: onCommitEdit)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .onExitCommand(perform: onCancelEdit)
            } else {
                Text(item.description)
                    .font(.system(size: 12))
                    .strikethrough(item.isComplete)
                    .foregroundStyle(item.isComplete ? .secondary : .primary)
            }

            // Ref links
            ForEach(item.refLinks, id: \.self) { ref in
                Button {
                    let fullPath = "\(ticketDir)/\(ref)"
                    NSWorkspace.shared.open(URL(fileURLWithPath: fullPath))
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "doc")
                            .font(.system(size: 9))
                        Text(ref)
                            .font(.system(size: 11))
                    }
                }
                .buttonStyle(.plain)
                .foregroundStyle(.blue)
            }

            // Dependencies
            if !item.dependencies.isEmpty {
                Text("needs: \(item.dependencies.joined(separator: ", "))")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}
```

**Step 2: Verify it builds**

Run: `xcodebuild -project ContextBuddy.xcodeproj -scheme ContextBuddy build`

**Step 3: Commit**

```bash
git add TodoPanel/Sources/TodoPanel/Views/
git commit -m "feat: add TodoItemView for individual TODO rows"
```

---

### Task 7: TodoListView (Remaining + Completed Sections)

**Files:**
- Create: `TodoPanel/Sources/TodoPanel/Views/TodoListView.swift`

**Step 1: Create the list view**

`TodoListView.swift`:
```swift
import SwiftUI

struct TodoListView: View {
    @Bindable var store: TodoFileStore
    let ticketDir: String
    let onOpenTab: (String) -> Void

    @State private var editingID: String?
    @State private var editText: String = ""
    @State private var addingSubItemParentID: String?
    @State private var newSubItemText: String = ""
    @State private var isAddingTodo = false
    @State private var newTodoText: String = ""
    @State private var completedExpanded = false

    private var remainingItems: [TodoItem] {
        store.state.todos.filter { !$0.isComplete }
    }

    private var completedItems: [TodoItem] {
        store.state.todos.filter { $0.isComplete }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Remaining TODOs
            ForEach(remainingItems) { item in
                todoRow(item: item, indent: 0)
                ForEach(item.subItems) { sub in
                    todoRow(item: sub, indent: 1)
                }
            }

            // Add TODO button
            if isAddingTodo {
                HStack {
                    TextField("New TODO", text: $newTodoText, onCommit: commitNewTodo)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .onExitCommand { isAddingTodo = false; newTodoText = "" }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
            }

            Button {
                isAddingTodo = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "plus")
                        .font(.system(size: 10))
                    Text("Add TODO")
                        .font(.system(size: 11))
                }
            }
            .buttonStyle(.plain)
            .foregroundStyle(.blue)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)

            // Completed TODOs
            if !completedItems.isEmpty {
                Divider()
                    .padding(.vertical, 4)

                DisclosureGroup(isExpanded: $completedExpanded) {
                    ForEach(completedItems) { item in
                        todoRow(item: item, indent: 0)
                        ForEach(item.subItems) { sub in
                            todoRow(item: sub, indent: 1)
                        }
                    }
                } label: {
                    Text("Completed (\(completedItems.count))")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 8)
            }
        }
    }

    @ViewBuilder
    private func todoRow(item: TodoItem, indent: Int) -> some View {
        let isEditingThis = editingID == item.id

        HStack(alignment: .top, spacing: 0) {
            if indent > 0 {
                Spacer()
                    .frame(width: CGFloat(indent) * 16)
            }

            VStack(alignment: .leading, spacing: 2) {
                TodoItemView(
                    item: item,
                    ticketDir: "\(store.state.ticketID)",
                    isEditing: isEditingThis,
                    editText: isEditingThis ? $editText : .constant(""),
                    onCommitEdit: {
                        store.updateDescription(id: item.id, description: editText)
                        editingID = nil
                    },
                    onCancelEdit: { editingID = nil }
                )

                // Inline add sub-item
                if addingSubItemParentID == item.id {
                    TextField("Sub-item", text: $newSubItemText, onCommit: {
                        if !newSubItemText.isEmpty {
                            store.addSubItem(parentID: item.id, description: newSubItemText)
                        }
                        addingSubItemParentID = nil
                        newSubItemText = ""
                    })
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .padding(.leading, 16)
                    .onExitCommand { addingSubItemParentID = nil; newSubItemText = "" }
                }
            }

            Spacer()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .contextMenu {
            if !item.isComplete {
                Button("Open in new tab") {
                    var prompt = "/todo\nWork on: \(item.description)"
                    if !item.refLinks.isEmpty {
                        prompt += "\nRelevant refs: \(item.refLinks.joined(separator: ", "))"
                    }
                    onOpenTab(prompt)
                }

                Button("Add sub-item") {
                    addingSubItemParentID = item.id
                }

                Button("Edit item") {
                    editText = item.description
                    editingID = item.id
                }
            }
        }
    }

    private func commitNewTodo() {
        guard !newTodoText.isEmpty else {
            isAddingTodo = false
            return
        }
        store.addTodo(description: newTodoText)
        newTodoText = ""
        isAddingTodo = false
    }
}
```

**Step 2: Verify it builds**

Run: `xcodebuild -project ContextBuddy.xcodeproj -scheme ContextBuddy build`

**Step 3: Commit**

```bash
git add TodoPanel/Sources/TodoPanel/Views/TodoListView.swift
git commit -m "feat: add TodoListView with remaining/completed sections and context menu"
```

---

### Task 8: TicketHeaderView + TicketFilesView

**Files:**
- Create: `TodoPanel/Sources/TodoPanel/Views/TicketHeaderView.swift`
- Create: `TodoPanel/Sources/TodoPanel/Views/TicketFilesView.swift`

**Step 1: Create TicketHeaderView**

`TicketHeaderView.swift`:
```swift
import SwiftUI

struct TicketHeaderView: View {
    let ticketID: String
    let contextContent: String
    let availableTickets: [TodoFileStore.TicketInfo]
    let onSwitchTicket: (String) -> Void

    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DisclosureGroup(isExpanded: $isExpanded) {
                if contextContent.isEmpty {
                    Text("No context.md found")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 4)
                } else {
                    ScrollView {
                        Text(contextContent)
                            .font(.system(size: 11, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 200)
                    .padding(.vertical, 4)
                }
            } label: {
                HStack {
                    Text(ticketID)
                        .font(.system(size: 13, weight: .semibold))

                    if availableTickets.count > 1 {
                        Menu {
                            ForEach(availableTickets) { ticket in
                                Button(ticket.ticketID) {
                                    onSwitchTicket(ticket.ticketID)
                                }
                            }
                        } label: {
                            Image(systemName: "chevron.down")
                                .font(.system(size: 9))
                                .foregroundStyle(.secondary)
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                    }
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
    }
}
```

**Step 2: Create TicketFilesView**

`TicketFilesView.swift`:
```swift
import SwiftUI

struct TicketFilesView: View {
    let files: [TicketFile]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Files")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)

            ForEach(files) { file in
                Button {
                    NSWorkspace.shared.open(URL(fileURLWithPath: file.fullPath))
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "doc.text")
                            .font(.system(size: 10))
                        Text(file.relativePath)
                            .font(.system(size: 11))
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.blue)
            }
        }
    }
}
```

**Step 3: Verify it builds**

Run: `xcodebuild -project ContextBuddy.xcodeproj -scheme ContextBuddy build`

**Step 4: Commit**

```bash
git add TodoPanel/Sources/TodoPanel/Views/TicketHeaderView.swift TodoPanel/Sources/TodoPanel/Views/TicketFilesView.swift
git commit -m "feat: add TicketHeaderView and TicketFilesView"
```

---

### Task 9: TodoPanelView (Main Public Entry Point)

**Files:**
- Create: `TodoPanel/Sources/TodoPanel/Views/TodoPanelView.swift`
- Modify: `TodoPanel/Sources/TodoPanel/TodoPanel.swift` (public exports)

**Step 1: Create the main panel view**

`TodoPanelView.swift`:
```swift
import SwiftUI

public struct TodoPanelView: View {
    private let folderPath: String
    private let onOpenTab: (String) -> Void

    @State private var store: TodoFileStore?
    @State private var noTicketFound = false

    public init(folderPath: String, onOpenTab: @escaping (String) -> Void) {
        self.folderPath = folderPath
        self.onOpenTab = onOpenTab
    }

    public var body: some View {
        Group {
            if let store {
                panelContent(store: store)
            } else if noTicketFound {
                emptyState
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(minWidth: 200)
        .task {
            initializeStore()
        }
    }

    @ViewBuilder
    private func panelContent(store: TodoFileStore) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // Ticket header (collapsible with context.md)
                TicketHeaderView(
                    ticketID: store.state.ticketID,
                    contextContent: store.state.contextContent,
                    availableTickets: store.availableTickets,
                    onSwitchTicket: { store.switchTicket($0) }
                )

                Divider()

                // TODO list
                TodoListView(
                    store: store,
                    ticketDir: "\(folderPath)/.claude/tickets/\(store.state.ticketID)",
                    onOpenTab: onOpenTab
                )

                Divider()
                    .padding(.vertical, 4)

                // Files
                TicketFilesView(files: store.state.files)
            }
            .padding(.vertical, 8)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "checklist")
                .font(.system(size: 24))
                .foregroundStyle(.secondary)
            Text("No ticket found")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            Text("Run /todo in a Claude session to initialize")
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func initializeStore() {
        // Try to detect ticket from git branch
        if let ticketID = TicketDetector.detect(in: folderPath),
           TicketDetector.ticketFolderExists(in: folderPath, ticketID: ticketID) {
            let s = TodoFileStore(folderPath: folderPath, ticketID: ticketID)
            s.startPolling()
            store = s
            return
        }

        // Try to find any ticket folder (most recently modified)
        let ticketsDir = "\(folderPath)/.claude/tickets"
        if let dirs = try? FileManager.default.contentsOfDirectory(atPath: ticketsDir) {
            let sorted = dirs.compactMap { dir -> (String, Date)? in
                let path = "\(ticketsDir)/\(dir)"
                var isDir: ObjCBool = false
                guard FileManager.default.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue else { return nil }
                let date = (try? FileManager.default.attributesOfItem(atPath: path))?[.modificationDate] as? Date ?? .distantPast
                return (dir, date)
            }.sorted { $0.1 > $1.1 }

            if let first = sorted.first {
                let s = TodoFileStore(folderPath: folderPath, ticketID: first.0)
                s.startPolling()
                store = s
                return
            }
        }

        noTicketFound = true
    }
}
```

**Step 2: Update TodoPanel.swift placeholder**

Replace contents of `TodoPanel/Sources/TodoPanel/TodoPanel.swift` with:
```swift
// TodoPanel — Persistent ticket TODO tracking panel
// Public API: TodoPanelView(folderPath:onOpenTab:)
```

**Step 3: Verify it builds**

Run: `xcodebuild -project ContextBuddy.xcodeproj -scheme ContextBuddy build`

**Step 4: Commit**

```bash
git add TodoPanel/Sources/TodoPanel/Views/TodoPanelView.swift TodoPanel/Sources/TodoPanel/TodoPanel.swift
git commit -m "feat: add TodoPanelView main entry point with auto-detection"
```

---

### Task 10: Integrate into ContextBuddy — TabContainerView

**Files:**
- Modify: `ContextBuddy/TabContainerView.swift`

**Step 1: Add the todo panel sidebar**

At the top of `TabContainerView`, add:
```swift
import TodoPanel
```

Add state:
```swift
@State private var showTodoPanel = false
```

Wrap the existing tab content in an `HStack` with the todo panel. In the `body` property, find where the tab content view is rendered and wrap it:

```swift
HStack(spacing: 0) {
    // Existing tab content (takes remaining space)
    existingTabContent
        .frame(maxWidth: .infinity)

    // Todo panel sidebar
    if showTodoPanel, let folderURL = windowState.folderURL {
        Divider()
        TodoPanelView(
            folderPath: folderURL.path,
            onOpenTab: { prompt in
                openTabWithPrompt(prompt)
            }
        )
        .frame(width: 300)
    }
}
```

**Step 2: Add toolbar toggle button**

Add to the toolbar:
```swift
.toolbar {
    ToolbarItem(placement: .automatic) {
        Button {
            showTodoPanel.toggle()
        } label: {
            Image(systemName: "checklist")
        }
        .help("Toggle TODO Panel")
    }
}
```

**Step 3: Implement openTabWithPrompt helper**

```swift
private func openTabWithPrompt(_ prompt: String) {
    windowState.addTab()
    guard let newTabID = windowState.selectedTabID else { return }
    // Transition to running phase with the prompt injected
    windowState.selectSession(tabID: newTabID, sessionId: nil, label: "TODO Task")
    // Store the prompt to be sent after terminal loads
    pendingPrompts[newTabID] = prompt
}
```

This requires adding `@State private var pendingPrompts: [UUID: String] = [:]` and sending the prompt to the terminal after it loads (in the `onFirstOutput` callback or similar mechanism already used for session launching).

The exact integration point depends on how `TerminalSessionView` handles the initial command. Currently it sends `claude` or `claude -r <id>` after a 0.1s delay. The prompt would be sent as additional input after claude starts:

```swift
DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
    if let prompt = pendingPrompts[tabID] {
        let data = Array("\(prompt)\r".utf8)[...]
        terminalView.send(source: terminalView, data: data)
        pendingPrompts.removeValue(forKey: tabID)
    }
}
```

**Step 4: Verify it builds**

Run: `xcodebuild -project ContextBuddy.xcodeproj -scheme ContextBuddy build`

**Step 5: Verify the panel toggles and displays**

- Launch app, select a folder
- Click the checklist toolbar button
- Panel should appear on the right showing "No ticket found" (since no ticket folder exists yet)
- Click again to hide

**Step 6: Commit**

```bash
git add ContextBuddy/TabContainerView.swift
git commit -m "feat: integrate TodoPanelView sidebar into TabContainerView"
```

---

### Task 11: Keyboard Shortcut for Toggle

**Files:**
- Modify: `ContextBuddy/TabContainerView.swift` or create a new command file

**Step 1: Add keyboard shortcut**

Add a `.keyboardShortcut` to the toolbar button or add a new command. A reasonable shortcut would be `Cmd+Shift+T` (T for TODO):

If adding via commands (similar to NewTabCommand):
```swift
// TodoPanelCommand.swift
struct TodoPanelCommand: Commands {
    @FocusedValue(\.activeWindowState) private var windowState

    var body: some Commands {
        CommandGroup(after: .sidebar) {
            Button("Toggle TODO Panel") {
                // Post notification that TabContainerView listens for
                NotificationCenter.default.post(name: .toggleTodoPanel, object: nil)
            }
            .keyboardShortcut("t", modifiers: [.command, .shift])
        }
    }
}
```

Or use the simpler approach of `.keyboardShortcut` directly on the body. The exact approach should match the existing patterns in the project.

**Step 2: Verify the shortcut works**

- Launch app, Cmd+Shift+T toggles the panel

**Step 3: Commit**

```bash
git add ContextBuddy/
git commit -m "feat: add Cmd+Shift+T shortcut for TODO panel toggle"
```

---

### Task 12: End-to-End Test

**No code changes — manual verification.**

**Step 1: Create a test ticket folder**

```bash
mkdir -p .claude/tickets/TEST-001/refs
```

Write `.claude/tickets/TEST-001/context.md`:
```markdown
# TEST-001 Context

## Ticket Description
Test ticket for TODO panel verification.

## Decisions & Architecture
- Use MVVM pattern
- Prefer reusable components
```

Write `.claude/tickets/TEST-001/todos.md`:
```markdown
# TEST-001 TODOs

- [x] T1: Set up project scaffold
- [ ] T2: Implement API client → refs/T2-api-spec.md
- [ ] T3: Build settings screen
  - [ ] T3a: Create header component
  - [ ] T3b: Add toggle controls
- [ ] T4: Write unit tests (needs: T2, T3)
```

Write `.claude/tickets/TEST-001/refs/T2-api-spec.md`:
```markdown
# API Spec

GET /api/settings → Returns user settings JSON
```

**Step 2: Verify panel behavior**

1. Open ContextBuddy, select the project folder
2. Toggle the TODO panel — should show TEST-001
3. Verify ticket header shows "TEST-001", expands to show context.md
4. Verify remaining TODOs show T2, T3 (with sub-items T3a, T3b), T4
5. Verify completed section (collapsed) shows T1
6. Verify Files section shows context.md, todos.md, refs/T2-api-spec.md
7. Right-click T2 → "Open in new tab" → verify new tab opens
8. Right-click T3 → "Add sub-item" → verify inline editor appears
9. Right-click T3 → "Edit item" → verify inline editing works
10. Click "+ Add TODO" → verify new TODO can be added
11. Click refs/T2-api-spec.md → verify file opens in editor
12. Verify Cmd+Shift+T toggles the panel

**Step 3: Clean up test data**

```bash
rm -rf .claude/tickets/TEST-001
```

**Step 4: Commit any fixes**

```bash
git commit -m "fix: address issues found in end-to-end testing"
```

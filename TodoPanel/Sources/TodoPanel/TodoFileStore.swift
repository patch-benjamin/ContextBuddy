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

    public func toggleComplete(id: String) {
        if let idx = state.todos.firstIndex(where: { $0.id == id }) {
            state.todos[idx].isComplete.toggle()
            saveTodos()
        } else {
            for i in state.todos.indices {
                if let subIdx = state.todos[i].subItems.firstIndex(where: { $0.id == id }) {
                    state.todos[i].subItems[subIdx].isComplete.toggle()
                    saveTodos()
                    return
                }
            }
        }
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

    public func deleteTodo(id: String) {
        if let idx = state.todos.firstIndex(where: { $0.id == id }) {
            state.todos.remove(at: idx)
            saveTodos()
        } else {
            for i in state.todos.indices {
                if let subIdx = state.todos[i].subItems.firstIndex(where: { $0.id == id }) {
                    state.todos[i].subItems.remove(at: subIdx)
                    saveTodos()
                    return
                }
            }
        }
    }

    public func removeAllTodos() {
        state.todos.removeAll()
        saveTodos()
    }

    public func moveTodo(fromOffsets source: IndexSet, toOffset destination: Int) {
        state.todos.move(fromOffsets: source, toOffset: destination)
        saveTodos()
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

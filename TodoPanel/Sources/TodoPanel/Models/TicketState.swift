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

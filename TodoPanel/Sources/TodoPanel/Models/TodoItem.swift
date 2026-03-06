import Foundation

public struct TodoItem: Identifiable, Equatable {
    public let id: String              // "T1", "T2a"
    public var isComplete: Bool
    public var description: String
    public var dependencies: [String]  // ["T1"]
    public var subItems: [TodoItem]

    public init(id: String, isComplete: Bool, description: String, dependencies: [String] = [], subItems: [TodoItem] = []) {
        self.id = id
        self.isComplete = isComplete
        self.description = description
        self.dependencies = dependencies
        self.subItems = subItems
    }

    /// Returns ticket files whose relative path starts with `refs/<id>/`
    public func associatedFiles(from ticketFiles: [TicketFile]) -> [TicketFile] {
        guard !id.isEmpty else { return [] }
        let prefix = "refs/\(id)/"
        return ticketFiles.filter { $0.relativePath.hasPrefix(prefix) }
    }
}

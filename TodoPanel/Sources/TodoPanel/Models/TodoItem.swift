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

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
    /// Format: `- [x] T1: Description text -> refs/file.md (needs: T2)`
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

        // Extract dependencies (needs: T1, T2)
        var description = afterID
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
        return line
    }
}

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

        // Extract ref links (-> refs/file.md)
        var description = afterID
        var refLinks: [String] = []
        if let arrowRange = description.range(of: "\u{2192} ") {
            let afterArrow = String(description[arrowRange.upperBound...])
            // Ref link ends at next comma, space before next arrow, or end of line
            let refEnd = afterArrow.firstIndex(where: { $0 == "," }) ?? afterArrow.firstIndex(where: { $0 == "(" }) ?? afterArrow.endIndex
            let ref = String(afterArrow[afterArrow.startIndex..<refEnd]).trimmingCharacters(in: .whitespaces)
            if !ref.isEmpty {
                refLinks.append(ref)
            }
            // Remove the arrow ref part from description
            let fullRefRange = description.startIndex..<description.index(arrowRange.lowerBound, offsetBy: 0)
            description = String(description[fullRefRange]).trimmingCharacters(in: .whitespaces)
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
            line += " \u{2192} \(ref)"
        }
        return line
    }
}

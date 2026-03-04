import Foundation

enum SessionLoader {
    private static let contextWindowSize = 200_000

    nonisolated static func loadSessions(for folderPath: String) -> [SessionEntry] {
        let claudeDir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude")
        let historyFile = claudeDir.appendingPathComponent("history.jsonl")

        guard let data = try? Data(contentsOf: historyFile),
              let text = String(data: data, encoding: .utf8) else {
            return []
        }

        // Parse history lines and deduplicate by sessionId (keep latest per session)
        var latestBySession: [String: (display: String, timestamp: Date)] = [:]

        for line in text.components(separatedBy: .newlines) where !line.isEmpty {
            guard let lineData = line.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                  let project = json["project"] as? String,
                  project == folderPath,
                  let sessionId = json["sessionId"] as? String,
                  let display = json["display"] as? String,
                  let timestampMs = json["timestamp"] as? Double else {
                continue
            }

            let date = Date(timeIntervalSince1970: timestampMs / 1000)

            if let existing = latestBySession[sessionId] {
                if date > existing.timestamp {
                    latestBySession[sessionId] = (display, date)
                }
            } else {
                latestBySession[sessionId] = (display, date)
            }
        }

        // Find all project directories that match (handles -2, -3 suffixes)
        let encodedPath = Self.encodePath(folderPath)
        let projectsDir = claudeDir.appendingPathComponent("projects")
        let projectDirs = findProjectDirs(base: projectsDir, encodedPath: encodedPath)

        // Load session names from sessions-index.json if available
        let sessionNames = loadSessionNames(from: projectDirs)

        var entries: [SessionEntry] = []

        for (sessionId, info) in latestBySession {
            let conversationFile = findConversationFile(sessionId: sessionId, in: projectDirs)
            let metadata: Metadata
            if let file = conversationFile {
                metadata = extractMetadata(from: file)
            } else {
                metadata = Metadata()
            }

            entries.append(SessionEntry(
                id: sessionId,
                display: info.display,
                timestamp: info.timestamp,
                gitBranch: metadata.gitBranch,
                contextPercentLeft: metadata.contextPercentLeft,
                firstMessage: metadata.firstMessage,
                lastMessage: metadata.lastMessage,
                name: sessionNames[sessionId] ?? metadata.customTitle ?? metadata.slug
            ))
        }

        return entries.sorted { $0.timestamp > $1.timestamp }
    }

    /// Load all human messages for a single session (called lazily on demand).
    nonisolated static func loadAllMessages(sessionId: String, folderPath: String) -> [String] {
        let claudeDir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude")
        let encodedPath = encodePath(folderPath)
        let projectsDir = claudeDir.appendingPathComponent("projects")
        let projectDirs = findProjectDirs(base: projectsDir, encodedPath: encodedPath)

        guard let file = findConversationFile(sessionId: sessionId, in: projectDirs),
              let data = try? Data(contentsOf: file),
              let text = String(data: data, encoding: .utf8) else {
            return []
        }

        var messages: [String] = []
        for line in text.components(separatedBy: .newlines) where !line.isEmpty {
            guard let lineData = line.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                  json["type"] as? String == "user",
                  let message = json["message"] as? [String: Any] else {
                continue
            }
            let text = extractText(from: message)
            if !text.isEmpty {
                messages.append(text)
            }
        }
        return messages
    }

    /// Extract text from a message's "content" field, handling both plain String
    /// and array-of-dicts (`[{"type":"text","text":"..."}]`) formats.
    private static func extractText(from message: [String: Any]) -> String {
        let raw: String
        if let text = message["content"] as? String {
            raw = text
        } else if let parts = message["content"] as? [[String: Any]] {
            raw = parts.compactMap { $0["text"] as? String }.joined(separator: " ")
        } else {
            return ""
        }
        return stripSystemTags(raw)
    }

    /// Strips `<local-command-caveat>...</local-command-caveat>`, `<system-reminder>...</system-reminder>`,
    /// and similar system XML tags from user message content, then trims whitespace.
    private static func stripSystemTags(_ text: String) -> String {
        let pattern = "<(?:local-command-caveat|system-reminder|command-name|command-message|command-args|local-command-stdout)>[\\s\\S]*?</(?:local-command-caveat|system-reminder|command-name|command-message|command-args|local-command-stdout)>"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let cleaned = regex.stringByReplacingMatches(
            in: text,
            range: NSRange(text.startIndex..., in: text),
            withTemplate: ""
        )
        let trimmed = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed
    }

    private static func encodePath(_ path: String) -> String {
        // Claude CLI encodes paths by replacing non-alphanumeric characters (except -) with -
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

    private static func findProjectDirs(base: URL, encodedPath: String) -> [URL] {
        guard let contents = try? FileManager.default.contentsOfDirectory(atPath: base.path) else {
            return []
        }
        return contents
            .filter { $0 == encodedPath || $0.hasPrefix(encodedPath + "-") }
            .map { base.appendingPathComponent($0) }
    }

    private static func loadSessionNames(from projectDirs: [URL]) -> [String: String] {
        var names: [String: String] = [:]
        for dir in projectDirs {
            let indexFile = dir.appendingPathComponent("sessions-index.json")
            guard let data = try? Data(contentsOf: indexFile),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let entries = json["entries"] as? [[String: Any]] else {
                continue
            }
            for entry in entries {
                if let sessionId = entry["sessionId"] as? String,
                   let summary = entry["summary"] as? String,
                   !summary.isEmpty {
                    names[sessionId] = summary
                }
            }
        }
        return names
    }

    private static func findConversationFile(sessionId: String, in dirs: [URL]) -> URL? {
        let filename = "\(sessionId).jsonl"
        for dir in dirs {
            let file = dir.appendingPathComponent(filename)
            if FileManager.default.fileExists(atPath: file.path) {
                return file
            }
        }
        return nil
    }

    private struct Metadata {
        var gitBranch: String?
        var contextPercentLeft: Int?
        var firstMessage: String?
        var lastMessage: String?
        var slug: String?
        var customTitle: String?
    }

    private static func extractMetadata(from fileURL: URL) -> Metadata {
        guard let data = try? Data(contentsOf: fileURL),
              let text = String(data: data, encoding: .utf8) else {
            return Metadata()
        }

        var result = Metadata()
        let lines = text.components(separatedBy: .newlines)

        // Scan forward for gitBranch and first human message
        for line in lines where !line.isEmpty {
            guard let lineData = line.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any] else {
                continue
            }
            if result.gitBranch == nil, let branch = json["gitBranch"] as? String {
                result.gitBranch = branch
            }
            if result.slug == nil, let slug = json["slug"] as? String, !slug.isEmpty {
                result.slug = slug
            }
            if result.firstMessage == nil,
               json["type"] as? String == "user",
               let message = json["message"] as? [String: Any] {
                let text = Self.extractText(from: message)
                if !text.isEmpty {
                    result.firstMessage = text
                }
            }
            if result.gitBranch != nil && result.firstMessage != nil && result.slug != nil { break }
        }

        // Scan backward for last human message, last assistant usage, and custom title
        var foundUsage = false
        var foundLastHuman = false
        var foundCustomTitle = false
        for line in lines.reversed() where !line.isEmpty {
            guard let lineData = line.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any] else {
                continue
            }

            if !foundCustomTitle,
               json["type"] as? String == "custom-title",
               let title = json["customTitle"] as? String, !title.isEmpty {
                result.customTitle = title
                foundCustomTitle = true
            }

            if !foundLastHuman,
               json["type"] as? String == "user",
               let message = json["message"] as? [String: Any] {
                let text = Self.extractText(from: message)
                if !text.isEmpty {
                    result.lastMessage = text
                    foundLastHuman = true
                }
            }

            if !foundUsage,
               json["type"] as? String == "assistant",
               let message = json["message"] as? [String: Any],
               let usage = message["usage"] as? [String: Any] {
                let inputTokens = (usage["input_tokens"] as? Int) ?? 0
                let cacheRead = (usage["cache_read_input_tokens"] as? Int) ?? 0
                let cacheCreation = (usage["cache_creation_input_tokens"] as? Int) ?? 0
                let totalInput = inputTokens + cacheRead + cacheCreation

                let pctUsed = Double(totalInput) / Double(contextWindowSize) * 100
                result.contextPercentLeft = max(0, min(100, 100 - Int(pctUsed)))
                foundUsage = true
            }

            if foundUsage && foundLastHuman && foundCustomTitle { break }
        }

        return result
    }
}

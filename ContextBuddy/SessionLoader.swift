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
                name: sessionNames[sessionId]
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
        if let text = message["content"] as? String {
            return text
        }
        if let parts = message["content"] as? [[String: Any]] {
            return parts.compactMap { $0["text"] as? String }.joined(separator: " ")
        }
        return ""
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
            if result.firstMessage == nil,
               json["type"] as? String == "user",
               let message = json["message"] as? [String: Any] {
                let text = Self.extractText(from: message)
                if !text.isEmpty {
                    result.firstMessage = text
                }
            }
            if result.gitBranch != nil && result.firstMessage != nil { break }
        }

        // Scan backward for last human message and last assistant usage
        var foundUsage = false
        var foundLastHuman = false
        for line in lines.reversed() where !line.isEmpty {
            guard let lineData = line.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any] else {
                continue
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

            if foundUsage && foundLastHuman { break }
        }

        return result
    }
}

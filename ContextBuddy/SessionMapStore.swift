import Foundation

// MARK: - Models

struct SessionMapEntry: Codable, Equatable {
    var name: String?
    var branch: String?
    var worktree: String?
    var lastUpdated: Date
}

struct SessionMapFile: Codable {
    var sessions: [String: SessionMapEntry]
}

// MARK: - Store

@Observable
final class SessionMapStore {
    private(set) var sessions: [String: SessionMapEntry] = [:]
    let fileURL: URL

    init(folderPath: String) {
        let fm = FileManager.default
        let projectsDir = fm.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude/projects")
        let encodedPath = Self.encodePath(folderPath)

        // Find matching project directory (handles -2, -3 suffixes)
        var matchedDir = projectsDir.appendingPathComponent(encodedPath)
        if let allDirs = try? fm.contentsOfDirectory(atPath: projectsDir.path) {
            let matching = allDirs
                .filter { $0 == encodedPath || $0.hasPrefix(encodedPath + "-") }
                .sorted()
            if let first = matching.first {
                matchedDir = projectsDir.appendingPathComponent(first)
            }
        }

        self.fileURL = matchedDir.appendingPathComponent("session-map.json")
        load()
    }

    func entry(for sessionId: String) -> SessionMapEntry? {
        sessions[sessionId]
    }

    func update(sessionId: String, name: String? = nil, branch: String? = nil, worktree: String? = nil) {
        let existing = sessions[sessionId]
        let merged = SessionMapEntry(
            name: name ?? existing?.name,
            branch: branch ?? existing?.branch,
            worktree: worktree ?? existing?.worktree,
            lastUpdated: Date()
        )
        guard merged != existing else { return }
        sessions[sessionId] = merged
        save()
    }

    func load() {
        guard let data = try? Data(contentsOf: fileURL) else {
            sessions = [:]
            return
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let file = try? decoder.decode(SessionMapFile.self, from: data) else {
            sessions = [:]
            return
        }
        sessions = file.sessions
    }

    func save() {
        let file = SessionMapFile(sessions: sessions)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(file) else { return }

        // Ensure directory exists
        let dir = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        try? data.write(to: fileURL, options: .atomic)
    }

    // MARK: - Refresh

    func refreshSession(sessionId: String, folderPath: String) {
        let name = lookupSessionName(sessionId: sessionId, folderPath: folderPath)
        let (branch, cwd) = readBranchAndCwd(sessionId: sessionId, folderPath: folderPath)

        let worktree: String?
        if let cwd, cwd != folderPath {
            worktree = cwd
        } else {
            worktree = nil
        }

        // Use direct assignment to ensure worktree can be cleared
        let existing = sessions[sessionId]
        let merged = SessionMapEntry(
            name: name ?? existing?.name,
            branch: branch ?? existing?.branch,
            worktree: worktree,  // Always overwrite — nil means not a worktree
            lastUpdated: Date()
        )
        guard merged != existing else { return }
        sessions[sessionId] = merged
        save()
    }

    func refreshAllSessions(folderPath: String) {
        for sessionId in sessions.keys {
            refreshSession(sessionId: sessionId, folderPath: folderPath)
        }
    }

    // MARK: - Private helpers

    private func lookupSessionName(sessionId: String, folderPath: String) -> String? {
        let fm = FileManager.default
        let projectsDir = fm.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude/projects")
        let encodedPath = Self.encodePath(folderPath)

        guard let allDirs = try? fm.contentsOfDirectory(atPath: projectsDir.path) else { return nil }
        let matchingDirs = allDirs.filter { $0 == encodedPath || $0.hasPrefix(encodedPath + "-") }

        // 1. Try sessions-index.json summary
        for dir in matchingDirs {
            let indexFile = projectsDir.appendingPathComponent(dir).appendingPathComponent("sessions-index.json")
            guard let data = try? Data(contentsOf: indexFile),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let entries = json["entries"] as? [[String: Any]] else {
                continue
            }
            for entry in entries {
                if let entryId = entry["sessionId"] as? String,
                   entryId == sessionId,
                   let summary = entry["summary"] as? String,
                   !summary.isEmpty {
                    return summary
                }
            }
        }

        // 2. Fall back to JSONL: customTitle (from /rename) or slug
        for dir in matchingDirs {
            let jsonlFile = projectsDir.appendingPathComponent(dir).appendingPathComponent("\(sessionId).jsonl")
            guard let data = try? Data(contentsOf: jsonlFile),
                  let text = String(data: data, encoding: .utf8) else {
                continue
            }

            var slug: String?
            var customTitle: String?
            // Scan forward for slug
            for line in text.components(separatedBy: .newlines) where !line.isEmpty {
                guard let lineData = line.data(using: .utf8),
                      let json = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any] else {
                    continue
                }
                if slug == nil, let s = json["slug"] as? String, !s.isEmpty {
                    slug = s
                    break
                }
            }
            // Scan backward for customTitle (most recent rename)
            for line in text.components(separatedBy: .newlines).reversed() where !line.isEmpty {
                guard let lineData = line.data(using: .utf8),
                      let json = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any] else {
                    continue
                }
                if json["type"] as? String == "custom-title",
                   let title = json["customTitle"] as? String, !title.isEmpty {
                    customTitle = title
                    break
                }
            }

            if let name = customTitle ?? slug {
                return name
            }
        }

        return nil
    }

    private func readBranchAndCwd(sessionId: String, folderPath: String) -> (branch: String?, cwd: String?) {
        let fm = FileManager.default
        let projectsDir = fm.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude/projects")
        let encodedPath = Self.encodePath(folderPath)

        guard let allDirs = try? fm.contentsOfDirectory(atPath: projectsDir.path) else {
            return (nil, nil)
        }
        let matchingDirs = allDirs.filter { $0 == encodedPath || $0.hasPrefix(encodedPath + "-") }

        // Find the JSONL file
        var jsonlURL: URL?
        for dir in matchingDirs {
            let candidate = projectsDir.appendingPathComponent(dir).appendingPathComponent("\(sessionId).jsonl")
            if fm.fileExists(atPath: candidate.path) {
                jsonlURL = candidate
                break
            }
        }

        guard let url = jsonlURL,
              let data = try? Data(contentsOf: url),
              let text = String(data: data, encoding: .utf8) else {
            return (nil, nil)
        }

        var branch: String?
        var cwd: String?

        for line in text.components(separatedBy: .newlines) where !line.isEmpty {
            guard let lineData = line.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any] else {
                continue
            }
            if branch == nil, let b = json["gitBranch"] as? String {
                branch = b
            }
            if cwd == nil, let c = json["cwd"] as? String {
                cwd = c
            }
            if branch != nil && cwd != nil { break }
        }

        return (branch, cwd)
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

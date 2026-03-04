import Foundation

/// Monitors a Claude session's JSONL file for write activity to determine
/// if Claude is actively working. Uses simple file modification time polling.
///
/// Supports two modes:
/// - Known session: watches a specific `<sessionId>.jsonl` file
/// - Unknown session (new): watches project directories for the most recently
///   modified JSONL file, then locks onto it once found
@Observable
final class SessionActivityMonitor {
    private(set) var isActive = false
    /// The resolved session ID, extracted from the JSONL filename once found.
    /// For known sessions this equals the initial sessionId; for new sessions
    /// it is discovered by watching for the most recently modified file.
    private(set) var resolvedSessionId: String?
    /// The session name from sessions-index.json, updated periodically.
    private(set) var sessionName: String?

    private let sessionId: String?
    private let folderPath: String
    private var timer: Timer?
    private var resolvedPath: String?
    private let activeThreshold: TimeInterval = 3.0
    private let pollInterval: TimeInterval = 1.5
    private var namePollCounter = 0
    private let namePollFrequency = 4 // check name every ~6 seconds (4 × 1.5s)

    init(sessionId: String?, folderPath: String) {
        self.sessionId = sessionId
        self.folderPath = folderPath
    }

    func start() {
        resolvedPath = findSessionFile()
        updateResolvedSessionId()
        timer = Timer.scheduledTimer(withTimeInterval: pollInterval, repeats: true) { [weak self] _ in
            self?.poll()
        }
        poll()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        isActive = false
    }

    private func poll() {
        guard let path = resolvedPath ?? findSessionFile() else {
            isActive = false
            return
        }
        if resolvedPath == nil {
            resolvedPath = path
            updateResolvedSessionId()
        }

        guard let attrs = try? FileManager.default.attributesOfItem(atPath: path),
              let modDate = attrs[.modificationDate] as? Date else {
            isActive = false
            return
        }

        let age = Date().timeIntervalSince(modDate)
        isActive = age < activeThreshold

        // Periodically check for session name changes
        namePollCounter += 1
        if namePollCounter >= namePollFrequency {
            namePollCounter = 0
            pollSessionName()
        }
    }

    private func pollSessionName() {
        guard let sid = resolvedSessionId ?? sessionId else { return }
        let fm = FileManager.default
        let projectsDir = fm.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude/projects")
        let encodedPath = Self.encodePath(folderPath)

        guard let allDirs = try? fm.contentsOfDirectory(atPath: projectsDir.path) else { return }
        let matchingDirs = allDirs.filter { $0 == encodedPath || $0.hasPrefix(encodedPath + "-") }

        for dir in matchingDirs {
            let indexFile = projectsDir.appendingPathComponent(dir).appendingPathComponent("sessions-index.json")
            guard let data = try? Data(contentsOf: indexFile),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let entries = json["entries"] as? [[String: Any]] else {
                continue
            }
            for entry in entries {
                if let entryId = entry["sessionId"] as? String,
                   entryId == sid,
                   let summary = entry["summary"] as? String,
                   !summary.isEmpty {
                    if sessionName != summary {
                        sessionName = summary
                    }
                    return
                }
            }
        }
    }

    private func updateResolvedSessionId() {
        guard resolvedSessionId == nil, let path = resolvedPath else { return }
        // Extract session ID from path like ".../projects/<dir>/<sessionId>.jsonl"
        let filename = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
        if !filename.isEmpty {
            resolvedSessionId = filename
        }
    }

    private func findSessionFile() -> String? {
        if let sessionId {
            return findBySessionId(sessionId)
        } else {
            return findMostRecentlyModified()
        }
    }

    /// Find a specific session file by ID across all project directories.
    private func findBySessionId(_ id: String) -> String? {
        let projectsDir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude/projects").path
        guard let dirs = try? FileManager.default.contentsOfDirectory(atPath: projectsDir) else {
            return nil
        }
        for dir in dirs {
            let candidate = "\(projectsDir)/\(dir)/\(id).jsonl"
            if FileManager.default.fileExists(atPath: candidate) {
                return candidate
            }
        }
        return nil
    }

    /// For new sessions where we don't know the session ID yet: find the most
    /// recently modified JSONL file in project directories matching our folder path.
    private func findMostRecentlyModified() -> String? {
        let fm = FileManager.default
        let projectsDir = fm.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude/projects")
        let encodedPath = Self.encodePath(folderPath)

        guard let allDirs = try? fm.contentsOfDirectory(atPath: projectsDir.path) else {
            return nil
        }

        let matchingDirs = allDirs.filter { $0 == encodedPath || $0.hasPrefix(encodedPath + "-") }

        var bestPath: String?
        var bestDate: Date = .distantPast

        for dir in matchingDirs {
            let dirPath = projectsDir.appendingPathComponent(dir).path
            guard let files = try? fm.contentsOfDirectory(atPath: dirPath) else { continue }
            for file in files where file.hasSuffix(".jsonl") {
                let fullPath = "\(dirPath)/\(file)"
                guard let attrs = try? fm.attributesOfItem(atPath: fullPath),
                      let modDate = attrs[.modificationDate] as? Date else { continue }
                if modDate > bestDate {
                    bestDate = modDate
                    bestPath = fullPath
                }
            }
        }

        // Only return if the file was modified very recently (within the threshold),
        // so we don't lock onto a stale file from a previous session.
        guard bestPath != nil, Date().timeIntervalSince(bestDate) < activeThreshold else {
            return nil
        }
        return bestPath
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

    deinit {
        timer?.invalidate()
    }
}

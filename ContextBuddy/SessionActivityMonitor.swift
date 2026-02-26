import Foundation

/// Monitors a Claude session's JSONL file for write activity to determine
/// if Claude is actively working. Uses simple file modification time polling.
@Observable
final class SessionActivityMonitor {
    private(set) var isActive = false

    private let sessionId: String
    private var timer: Timer?
    private var resolvedPath: String?
    private let activeThreshold: TimeInterval = 3.0
    private let pollInterval: TimeInterval = 1.5

    init(sessionId: String) {
        self.sessionId = sessionId
    }

    func start() {
        resolvedPath = findSessionFile()
        timer = Timer.scheduledTimer(withTimeInterval: pollInterval, repeats: true) { [weak self] _ in
            self?.poll()
        }
        // Run immediately on start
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
        // Cache the resolved path once found
        if resolvedPath == nil {
            resolvedPath = path
        }

        guard let attrs = try? FileManager.default.attributesOfItem(atPath: path),
              let modDate = attrs[.modificationDate] as? Date else {
            isActive = false
            return
        }

        let age = Date().timeIntervalSince(modDate)
        isActive = age < activeThreshold
    }

    /// Glob for the session JSONL file to avoid reimplementing Claude's path encoding.
    private func findSessionFile() -> String? {
        let claudeDir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude/projects").path
        guard let projectDirs = try? FileManager.default.contentsOfDirectory(atPath: claudeDir) else {
            return nil
        }
        for dir in projectDirs {
            let candidate = "\(claudeDir)/\(dir)/\(sessionId).jsonl"
            if FileManager.default.fileExists(atPath: candidate) {
                return candidate
            }
        }
        return nil
    }

    deinit {
        timer?.invalidate()
    }
}

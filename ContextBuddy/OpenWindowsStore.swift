import Foundation
import AppKit

@Observable
final class OpenWindowsStore {
    static let shared = OpenWindowsStore()

    private static let key = "openWindowFolderPaths"

    private var activeWindows: [UUID: URL] = [:]
    private var restorationQueue: [URL] = []
    private var isTerminating = false
    private var hasOpenedExtraWindows = false

    var pendingRestorationCount: Int { restorationQueue.count }
    private(set) var restorationComplete: Bool

    private init() {
        let folders = Self.loadPaths()
        restorationQueue = folders
        restorationComplete = folders.isEmpty
        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.isTerminating = true
        }
    }

    func claimRestorationFolder() -> URL? {
        guard !restorationQueue.isEmpty else {
            restorationComplete = true
            return nil
        }
        let url = restorationQueue.removeFirst()
        if restorationQueue.isEmpty {
            restorationComplete = true
        }
        return url
    }

    /// Returns true only once — the first caller becomes responsible for opening extra windows.
    func shouldOpenExtraWindows() -> Bool {
        guard !hasOpenedExtraWindows else { return false }
        hasOpenedExtraWindows = true
        return true
    }

    func registerWindow(id: UUID, folder: URL) {
        activeWindows[id] = folder
        save()
    }

    func deregisterWindow(id: UUID) {
        guard !isTerminating else { return }
        activeWindows.removeValue(forKey: id)
        save()
    }

    private func save() {
        let paths = Array(activeWindows.values).map(\.path)
        UserDefaults.standard.set(paths, forKey: Self.key)
    }

    private static func loadPaths() -> [URL] {
        guard let paths = UserDefaults.standard.stringArray(forKey: key) else { return [] }
        return paths
            .map { URL(fileURLWithPath: $0) }
            .filter { FileManager.default.fileExists(atPath: $0.path) }
    }
}

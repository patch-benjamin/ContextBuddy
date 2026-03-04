import Foundation
import AppKit

/// Snapshot of a single tab for persistence.
struct SavedTab: Codable {
    var label: String
    var sessionId: String?   // nil = picker tab or new session
    var isRunning: Bool       // true = was in .running phase
}

/// Snapshot of a single window for persistence.
struct SavedWindow: Codable {
    var folderPath: String
    var tabs: [SavedTab]
    var selectedTabIndex: Int?
}

@Observable
final class OpenWindowsStore {
    static let shared = OpenWindowsStore()

    private static let key = "openWindowState"

    private var activeWindows: [UUID: SavedWindow] = [:]
    private var restorationQueue: [SavedWindow] = []
    private var isTerminating = false
    private var hasOpenedExtraWindows = false

    var pendingRestorationCount: Int { restorationQueue.count }
    private(set) var restorationComplete: Bool

    private init() {
        let windows = Self.loadWindows()
        restorationQueue = windows
        restorationComplete = windows.isEmpty
        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.isTerminating = true
        }
    }

    func claimRestorationWindow() -> SavedWindow? {
        guard !restorationQueue.isEmpty else {
            restorationComplete = true
            return nil
        }
        let window = restorationQueue.removeFirst()
        if restorationQueue.isEmpty {
            restorationComplete = true
        }
        return window
    }

    /// Returns true only once — the first caller becomes responsible for opening extra windows.
    func shouldOpenExtraWindows() -> Bool {
        guard !hasOpenedExtraWindows else { return false }
        hasOpenedExtraWindows = true
        return true
    }

    func registerWindow(id: UUID, folder: URL) {
        activeWindows[id] = SavedWindow(
            folderPath: folder.path,
            tabs: [],
            selectedTabIndex: nil
        )
        save()
    }

    func updateWindowTabs(id: UUID, tabs: [SavedTab], selectedTabIndex: Int?) {
        guard activeWindows[id] != nil else { return }
        activeWindows[id]?.tabs = tabs
        activeWindows[id]?.selectedTabIndex = selectedTabIndex
        save()
    }

    /// Mark the store as terminating so deregisterWindow becomes a no-op.
    /// Called from AppDelegate.applicationShouldTerminate, which fires
    /// BEFORE windows close (and thus before onDisappear triggers deregister).
    func prepareForTermination() {
        isTerminating = true
    }

    func deregisterWindow(id: UUID) {
        guard !isTerminating else { return }
        activeWindows.removeValue(forKey: id)
        save()
    }

    private func save() {
        let windows = Array(activeWindows.values)
        guard let data = try? JSONEncoder().encode(windows) else { return }
        UserDefaults.standard.set(data, forKey: Self.key)
        UserDefaults.standard.synchronize()
    }

    private static func loadWindows() -> [SavedWindow] {
        // Try new format first
        if let data = UserDefaults.standard.data(forKey: key),
           let windows = try? JSONDecoder().decode([SavedWindow].self, from: data) {
            return windows.filter {
                FileManager.default.fileExists(atPath: $0.folderPath)
            }
        }
        // Migrate from legacy format (plain path strings)
        if let paths = UserDefaults.standard.stringArray(forKey: "openWindowFolderPaths") {
            UserDefaults.standard.removeObject(forKey: "openWindowFolderPaths")
            return paths
                .filter { FileManager.default.fileExists(atPath: $0) }
                .map { SavedWindow(folderPath: $0, tabs: [], selectedTabIndex: nil) }
        }
        return []
    }
}

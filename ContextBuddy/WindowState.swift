import Foundation

enum TabPhase {
    case pickingSession
    case running(sessionId: String?)
}

struct TabInfo: Identifiable {
    let id: UUID
    var label: String
    var phase: TabPhase = .pickingSession
    var sessionEntry: SessionEntry?
}

@Observable
final class WindowState {
    let id = UUID()
    private(set) var folderURL: URL?
    var tabs: [TabInfo] = []
    var selectedTabID: UUID?
    /// Bumped on every mutation that should trigger a save.
    var changeVersion: Int = 0

    /// Called when user picks a folder for a new window. Creates one fresh picker tab.
    func selectFolder(_ url: URL) {
        guard folderURL == nil else { return }
        folderURL = url
        addTab()
    }

    /// Restore from saved state: sets folder and recreates tabs from snapshots.
    func restoreFromSaved(_ saved: SavedWindow) {
        guard folderURL == nil else { return }
        folderURL = URL(fileURLWithPath: saved.folderPath)

        if saved.tabs.isEmpty {
            addTab()
            return
        }

        for savedTab in saved.tabs {
            let tab: TabInfo
            if savedTab.isRunning, let sessionId = savedTab.sessionId {
                // Only restore as running if we have a session ID to resume.
                // Without one, claude would start a fresh session instead of
                // resuming, so fall back to the picker.
                tab = TabInfo(
                    id: UUID(),
                    label: savedTab.label,
                    phase: .running(sessionId: sessionId)
                )
            } else {
                tab = TabInfo(
                    id: UUID(),
                    label: savedTab.label,
                    phase: .pickingSession
                )
            }
            tabs.append(tab)
        }

        // Restore selected tab
        if let idx = saved.selectedTabIndex, idx >= 0, idx < tabs.count {
            selectedTabID = tabs[idx].id
        } else {
            selectedTabID = tabs.first?.id
        }
    }

    func addTab() {
        let label = folderURL?.lastPathComponent ?? "New Tab"
        let tab = TabInfo(id: UUID(), label: label)
        tabs.append(tab)
        selectedTabID = tab.id
        changeVersion += 1
    }

    func closeTab(id: UUID) {
        tabs.removeAll { $0.id == id }
        if selectedTabID == id {
            selectedTabID = tabs.last?.id
        }
        changeVersion += 1
    }

    func updateSessionId(tabID: UUID, sessionId: String) {
        guard let index = tabs.firstIndex(where: { $0.id == tabID }) else { return }
        if case .running(let existing) = tabs[index].phase, existing == nil {
            tabs[index].phase = .running(sessionId: sessionId)
            changeVersion += 1
        }
    }

    func selectSession(tabID: UUID, sessionId: String?, label: String, session: SessionEntry? = nil) {
        guard let index = tabs.firstIndex(where: { $0.id == tabID }) else { return }
        tabs[index].phase = .running(sessionId: sessionId)
        tabs[index].label = label
        tabs[index].sessionEntry = session
        changeVersion += 1
    }

    /// Create a snapshot of current tabs for persistence.
    func tabSnapshots() -> ([SavedTab], Int?) {
        let saved = tabs.map { tab -> SavedTab in
            switch tab.phase {
            case .pickingSession:
                return SavedTab(label: tab.label, sessionId: nil, isRunning: false)
            case .running(let sessionId):
                // Only mark as running if we have a session ID to resume.
                // Without one, restoring as running would start a blank session.
                return SavedTab(label: tab.label, sessionId: sessionId, isRunning: sessionId != nil)
            }
        }
        let selectedIndex = tabs.firstIndex(where: { $0.id == selectedTabID })
        return (saved, selectedIndex)
    }
}

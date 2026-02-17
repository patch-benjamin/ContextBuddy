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

    func selectFolder(_ url: URL) {
        guard folderURL == nil else { return }
        folderURL = url
        addTab()
    }

    func addTab() {
        let label = folderURL?.lastPathComponent ?? "New Tab"
        let tab = TabInfo(id: UUID(), label: label)
        tabs.append(tab)
        selectedTabID = tab.id
    }

    func closeTab(id: UUID) {
        tabs.removeAll { $0.id == id }
        if selectedTabID == id {
            selectedTabID = tabs.last?.id
        }
    }

    func selectSession(tabID: UUID, sessionId: String?, label: String, session: SessionEntry? = nil) {
        guard let index = tabs.firstIndex(where: { $0.id == tabID }) else { return }
        tabs[index].phase = .running(sessionId: sessionId)
        tabs[index].label = label
        tabs[index].sessionEntry = session
    }
}

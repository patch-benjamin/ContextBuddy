import Foundation

struct TabInfo: Identifiable {
    let id: UUID
    var label: String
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
        let tab = TabInfo(id: UUID(), label: "Tab \(tabs.count + 1)")
        tabs.append(tab)
        selectedTabID = tab.id
    }

    func closeTab(id: UUID) {
        tabs.removeAll { $0.id == id }
        if selectedTabID == id {
            selectedTabID = tabs.last?.id
        }
    }
}

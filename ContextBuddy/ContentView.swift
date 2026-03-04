import SwiftUI

struct ContentView: View {
    @State private var windowState = WindowState()
    var recentFoldersStore: RecentFoldersStore
    var openWindowsStore: OpenWindowsStore
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismiss) private var dismiss
    @AppStorage("terminalFontSize") private var fontSize: Double = 13

    private var uiFontSize: CGFloat {
        CGFloat(fontSize)
    }

    var body: some View {
        Group {
            if windowState.folderURL == nil {
                FolderSelectionView(
                    windowState: windowState,
                    recentFoldersStore: recentFoldersStore
                )
            } else {
                TabContainerView(windowState: windowState)
            }
        }
        .font(.system(size: uiFontSize))
        .focusedSceneValue(\.activeWindowState, windowState)
        .navigationTitle(windowState.folderURL?.lastPathComponent ?? "ContextBuddy")
        .toolbarRole(.editor)
        .frame(minWidth: 600, minHeight: 400)
        .task {
            guard windowState.folderURL == nil else { return }

            if let saved = openWindowsStore.claimRestorationWindow() {
                recentFoldersStore.addFolder(URL(fileURLWithPath: saved.folderPath))
                windowState.restoreFromSaved(saved)

                // Wait for other OS-restored windows to claim their slots
                try? await Task.sleep(for: .milliseconds(300))

                // Only one window opens extras (in case OS didn't restore enough)
                if openWindowsStore.shouldOpenExtraWindows() {
                    let remaining = openWindowsStore.pendingRestorationCount
                    for _ in 0..<remaining {
                        openWindow(id: "main")
                    }
                }
            } else if !openWindowsStore.restorationComplete {
                // No folder to claim but restoration was expected — extra window
                try? await Task.sleep(for: .milliseconds(500))
                if windowState.folderURL == nil {
                    dismiss()
                }
            }
        }
        .onChange(of: windowState.folderURL) {
            if let url = windowState.folderURL {
                openWindowsStore.registerWindow(id: windowState.id, folder: url)
                saveTabState()
            }
        }
        .onChange(of: windowState.changeVersion) {
            saveTabState()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            saveTabState()
        }
        .onDisappear {
            openWindowsStore.deregisterWindow(id: windowState.id)
        }
    }

    private func saveTabState() {
        guard windowState.folderURL != nil else { return }
        let (tabs, selectedIndex) = windowState.tabSnapshots()
        openWindowsStore.updateWindowTabs(
            id: windowState.id,
            tabs: tabs,
            selectedTabIndex: selectedIndex
        )
    }
}

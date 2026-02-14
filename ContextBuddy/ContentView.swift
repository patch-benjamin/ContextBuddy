import SwiftUI

struct ContentView: View {
    @State private var windowState = WindowState()
    var recentFoldersStore: RecentFoldersStore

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
        .navigationTitle(windowState.folderURL?.lastPathComponent ?? "ContextBuddy")
        .frame(minWidth: 600, minHeight: 400)
    }
}

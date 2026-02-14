import SwiftUI

@main
struct ContextBuddyApp: App {
    @State private var recentFoldersStore = RecentFoldersStore.shared
    @State private var openWindowsStore = OpenWindowsStore.shared

    init() {
        UserDefaults.standard.set(false, forKey: "NSQuitAlwaysKeepsWindows")
    }

    var body: some Scene {
        WindowGroup(id: "main") {
            ContentView(
                recentFoldersStore: recentFoldersStore,
                openWindowsStore: openWindowsStore
            )
        }
        .commands {
            NewTabCommand()
            FontSizeCommands()
        }
    }
}

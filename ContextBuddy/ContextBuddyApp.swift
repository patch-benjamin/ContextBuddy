import SwiftUI

@main
struct ContextBuddyApp: App {
    @State private var recentFoldersStore = RecentFoldersStore.shared

    var body: some Scene {
        WindowGroup {
            ContentView(recentFoldersStore: recentFoldersStore)
        }
    }
}

import SwiftUI

class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        // Set terminating flag BEFORE windows close, so deregisterWindow
        // (triggered by onDisappear) becomes a no-op and doesn't wipe saved state.
        OpenWindowsStore.shared.prepareForTermination()
        return .terminateNow
    }
}

@main
struct ContextBuddyApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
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

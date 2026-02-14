import SwiftUI

struct NewTabCommand: Commands {
    @FocusedValue(\.activeWindowState) private var windowState

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Button("New Tab") {
                windowState?.addTab()
            }
            .keyboardShortcut("t", modifiers: .command)
            .disabled(windowState?.folderURL == nil)
        }
    }
}

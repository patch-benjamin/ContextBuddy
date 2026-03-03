import SwiftUI

struct NewTabCommand: Commands {
    @FocusedValue(\.activeWindowState) private var windowState
    @FocusedValue(\.toggleCompose) private var toggleCompose
    @FocusedValue(\.toggleTodoPanel) private var toggleTodoPanel

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Button("New Tab") {
                windowState?.addTab()
            }
            .keyboardShortcut("t", modifiers: .command)
            .disabled(windowState?.folderURL == nil)

            Button("Toggle Compose") {
                toggleCompose?()
            }
            .keyboardShortcut("l", modifiers: .command)
            .disabled(toggleCompose == nil)

            Button("Toggle TODO Panel") {
                toggleTodoPanel?()
            }
            .keyboardShortcut("t", modifiers: [.command, .shift])
            .disabled(toggleTodoPanel == nil)
        }
    }
}

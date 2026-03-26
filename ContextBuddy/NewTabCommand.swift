import SwiftUI

struct NewTabCommand: Commands {
    @FocusedValue(\.activeWindowState) private var windowState
    @FocusedValue(\.toggleCompose) private var toggleCompose
    @FocusedValue(\.toggleTodoPanel) private var toggleTodoPanel
    @FocusedValue(\.refreshTabNames) private var refreshTabNames
    @FocusedValue(\.debugResize) private var debugResize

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

            Divider()

            Button("Refresh Tab Names") {
                refreshTabNames?()
            }
            .keyboardShortcut("r", modifiers: [.command, .shift])
            .disabled(refreshTabNames == nil)

            Button("Debug Resize") {
                debugResize?()
            }
            .keyboardShortcut("d", modifiers: [.command, .shift])
            .disabled(debugResize == nil)
        }
    }
}

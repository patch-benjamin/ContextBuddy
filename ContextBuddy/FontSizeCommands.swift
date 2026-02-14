import SwiftUI

struct FontSizeCommands: Commands {
    @AppStorage("terminalFontSize") private var fontSize: Double = 13

    var body: some Commands {
        CommandGroup(after: .toolbar) {
            Button("Increase Font Size") {
                fontSize = min(fontSize + 1, 36)
            }
            .keyboardShortcut("+", modifiers: .command)

            Button("Decrease Font Size") {
                fontSize = max(fontSize - 1, 8)
            }
            .keyboardShortcut("-", modifiers: .command)

            Button("Reset Font Size") {
                fontSize = 13
            }
            .keyboardShortcut("0", modifiers: .command)
        }
    }
}

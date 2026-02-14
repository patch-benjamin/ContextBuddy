import SwiftUI
import SwiftTerm

struct TerminalSessionView: NSViewRepresentable {
    let folderURL: URL

    func makeNSView(context: Context) -> LocalProcessTerminalView {
        let terminalView = LocalProcessTerminalView(frame: .zero)
        let shell = "/bin/zsh"
        let path = folderURL.path
        terminalView.startProcess(executable: shell, args: ["-c", "cd '\(path)' && exec /bin/zsh"])
        return terminalView
    }

    func updateNSView(_ nsView: LocalProcessTerminalView, context: Context) {}
}

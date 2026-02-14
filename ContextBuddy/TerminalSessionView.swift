import SwiftUI
import SwiftTerm

struct TerminalSessionView: NSViewRepresentable {
    let folderURL: URL
    var sessionId: String?

    func makeNSView(context: Context) -> LocalProcessTerminalView {
        let terminalView = LocalProcessTerminalView(frame: .zero)
        let path = folderURL.path

        let cmd: String
        if let sessionId {
            cmd = "claude -r \(sessionId)"
        } else {
            cmd = "claude"
        }

        terminalView.startProcess(executable: "/bin/zsh", args: ["-lc", "cd '\(path)' && \(cmd)"])
        return terminalView
    }

    func updateNSView(_ nsView: LocalProcessTerminalView, context: Context) {}
}

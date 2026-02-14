import SwiftUI
import SwiftTerm

class TerminalRef {
    weak var terminalView: ObservableTerminalView?

    func sendText(_ text: String) {
        terminalView?.sendText(text)
    }

    func focusTerminal() {
        guard let terminalView else { return }
        terminalView.window?.makeFirstResponder(terminalView)
    }

    func pasteText(_ text: String) {
        guard let terminalView else { return }
        let data = Array(text.utf8)[...]
        terminalView.send(source: terminalView, data: data)
    }
}

struct TerminalSessionView: NSViewRepresentable {
    let folderURL: URL
    var sessionId: String?
    var onFirstOutput: (() -> Void)?
    var terminalRef: TerminalRef?
    @AppStorage("terminalFontSize") private var fontSize: Double = 13

    func makeCoordinator() -> Coordinator {
        Coordinator(onFirstOutput: onFirstOutput)
    }

    func makeNSView(context: Context) -> ObservableTerminalView {
        let terminalView = ObservableTerminalView(frame: .zero)
        terminalView.outputObserver = context.coordinator
        terminalRef?.terminalView = terminalView
        context.coordinator.terminalView = terminalView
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

    func updateNSView(_ nsView: ObservableTerminalView, context: Context) {
        // Keep terminalRef updated in case it was set after makeNSView
        if terminalRef?.terminalView == nil {
            terminalRef?.terminalView = nsView
        }

        let newFont = NSFont.monospacedSystemFont(ofSize: CGFloat(fontSize), weight: .regular)
        if nsView.font.pointSize != newFont.pointSize {
            nsView.font = newFont
        }
    }

    class Coordinator {
        var onFirstOutput: (() -> Void)?
        weak var terminalView: ObservableTerminalView?
        private var fired = false

        init(onFirstOutput: (() -> Void)?) {
            self.onFirstOutput = onFirstOutput
        }

        func didReceiveData() {
            guard !fired else { return }
            fired = true
            onFirstOutput?()
        }
    }
}

class ObservableTerminalView: LocalProcessTerminalView {
    weak var outputObserver: TerminalSessionView.Coordinator?

    func sendText(_ text: String) {
        // Send the text first
        let textData = Array(text.utf8)[...]
        send(source: self, data: textData)

        // Send Enter separately after a brief delay
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            guard let self else { return }
            let enter: [UInt8] = [0x0D]
            self.send(source: self, data: enter[...])
        }
    }

    override func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()
        for subview in subviews where subview is NSScroller {
            subview.isHidden = true
        }
    }

    override func dataReceived(slice: ArraySlice<UInt8>) {
        super.dataReceived(slice: slice)
        DispatchQueue.main.async { [weak self] in
            self?.outputObserver?.didReceiveData()
        }
    }
}

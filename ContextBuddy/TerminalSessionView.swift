import SwiftUI
import SwiftTerm

struct TerminalSessionView: NSViewRepresentable {
    let folderURL: URL
    var sessionId: String?
    var onFirstOutput: (() -> Void)?
    @AppStorage("terminalFontSize") private var fontSize: Double = 13

    func makeCoordinator() -> Coordinator {
        Coordinator(onFirstOutput: onFirstOutput)
    }

    func makeNSView(context: Context) -> ObservableTerminalView {
        let terminalView = ObservableTerminalView(frame: .zero)
        terminalView.outputObserver = context.coordinator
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
        let newFont = NSFont.monospacedSystemFont(ofSize: CGFloat(fontSize), weight: .regular)
        if nsView.font.pointSize != newFont.pointSize {
            nsView.font = newFont
        }
    }

    class Coordinator {
        var onFirstOutput: (() -> Void)?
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

    override func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()
        // Hide SwiftTerm's built-in legacy scroller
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

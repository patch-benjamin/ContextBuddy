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

    /// Read the current input text from the terminal and clear it.
    /// Scans the terminal buffer for Claude CLI's input prompt (❯).
    /// Returns the text that was grabbed, or nil if nothing found.
    func grabInputText() -> String? {
        guard let terminalView else { return nil }
        let terminal = terminalView.getTerminal()

        // Claude CLI's TUI hides the real cursor; scan the buffer for the prompt line.
        // Input may wrap across multiple lines between ─── dividers.
        // Find the input area: it's between the last two ─── divider lines.
        // The active prompt (❯) is on the first line after the top divider.
        var dividerRows: [Int] = []
        for row in 0..<terminal.rows {
            guard let line = terminal.getLine(row: row) else { continue }
            let text = line.translateToString(trimRight: true)
            if text.hasPrefix("─") && text.count > 10 {
                dividerRows.append(row)
            }
        }

        // We need at least 2 dividers to identify the input area
        guard dividerRows.count >= 2 else { return nil }
        let topDivider = dividerRows[dividerRows.count - 2]
        let bottomDivider = dividerRows[dividerRows.count - 1]

        // Collect lines between the dividers, respecting terminal line wrapping.
        // Null bytes (code 0) in the buffer represent empty cells — the TUI may
        // render spaces as cursor movements, leaving nulls where spaces belong.
        // Replace \0 with space so round-tripping through paste preserves whitespace.
        var logicalLines: [String] = []
        var foundPrompt = false
        for row in (topDivider + 1)..<bottomDivider {
            guard let line = terminal.getLine(row: row) else { continue }
            let text = line.translateToString(trimRight: true)
                .replacingOccurrences(of: "\0", with: " ")

            if !foundPrompt {
                // First meaningful line should have the ❯ prompt
                if let idx = text.firstIndex(of: "\u{276F}") {
                    let afterSymbol = text[text.index(after: idx)...]
                        .trimmingCharacters(in: .whitespaces)
                    if !afterSymbol.isEmpty {
                        logicalLines.append(afterSymbol)
                    }
                    foundPrompt = true
                }
            } else if line.isWrapped {
                // Wrapped continuation of the previous logical line — concatenate directly
                let content = text.trimmingCharacters(in: .whitespaces)
                if !content.isEmpty, !logicalLines.isEmpty {
                    logicalLines[logicalLines.count - 1] += content
                }
            } else {
                // New logical line (not wrapped)
                let trimmed = text.trimmingCharacters(in: .whitespaces)
                if !trimmed.isEmpty {
                    logicalLines.append(trimmed)
                }
            }
        }

        let grabbed = logicalLines.joined(separator: "\n")

        guard !grabbed.isEmpty else { return nil }

        // Clear input with Ctrl+C — works regardless of cursor position or text length
        let ctrlC: [UInt8] = [0x03]
        terminalView.send(source: terminalView, data: ctrlC[...])

        return grabbed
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
        terminalView.getTerminal().buffer.changeHistorySize(10_000)
        terminalView.outputObserver = context.coordinator
        terminalRef?.terminalView = terminalView
        context.coordinator.terminalView = terminalView
        // Use full path to claude since login shells may not have ~/.local/bin in PATH
        let claudePath = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".local/bin/claude").path
        let cmd: String
        if let sessionId {
            cmd = "\(claudePath) -r \(sessionId)"
        } else {
            cmd = claudePath
        }

        // Start an interactive login shell so that when Claude exits (e.g. Ctrl+C),
        // the user drops into a live shell instead of a dead terminal.
        terminalView.startProcess(
            executable: "/bin/zsh",
            args: ["-l"],
            currentDirectory: folderURL.path
        )

        // Send the claude command to the shell after it starts
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            let data = Array("\(cmd)\r".utf8)[...]
            terminalView.send(source: terminalView, data: data)
        }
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
        // Check if user is scrolled away from the bottom before processing.
        // If so, save yDisp and restore it after super auto-scrolls to bottom.
        let userScrolledUp = canScroll && scrollPosition < 1.0
        let savedYDisp = userScrolledUp ? getTerminal().buffer.yDisp : nil

        super.dataReceived(slice: slice)

        // Restore scroll position before the queued display update fires.
        if let savedYDisp {
            getTerminal().buffer.yDisp = savedYDisp
        }

        DispatchQueue.main.async { [weak self] in
            self?.outputObserver?.didReceiveData()
        }
    }
}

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

    /// Force a PTY resize cycle so Claude CLI redraws its TUI correctly.
    /// Shrinking the frame by 1px triggers SIGWINCH; restoring it triggers another.
    func nudgeResize() {
        guard let terminalView else { return }
        let original = terminalView.frame
        terminalView.frame = CGRect(
            x: original.origin.x, y: original.origin.y,
            width: original.width - 1, height: original.height
        )
        terminalView.layoutSubtreeIfNeeded()
        DispatchQueue.main.async {
            terminalView.frame = original
            terminalView.layoutSubtreeIfNeeded()
        }
    }

    /// Debug: log terminal dimensions, PTY state, cursor, and buffer contents.
    func debugResize() {
        guard let terminalView else { print("[debugResize] no terminalView"); return }
        let terminal = terminalView.getTerminal()
        let buf = terminal.buffer
        let pid = terminalView.process.shellPid
        let childfd = terminalView.process.childfd
        let frame = terminalView.frame

        print("[debugResize] === DIAGNOSTICS ===")
        print("[debugResize] frame: \(frame.width) x \(frame.height) pts")
        print("[debugResize] terminal: \(terminal.cols)x\(terminal.rows)")
        print("[debugResize] font: \(terminalView.font.pointSize)pt")
        print("[debugResize] isAltBuffer: \(terminal.isCurrentBufferAlternate)")
        print("[debugResize] cursor: row=\(buf.y) col=\(buf.x)")
        print("[debugResize] buffer.yDisp: \(buf.yDisp)")
        print("[debugResize] scrollPosition: \(terminalView.scrollPosition), canScroll: \(terminalView.canScroll)")
        print("[debugResize] shellPid: \(pid), childfd: \(childfd), running: \(terminalView.process.running)")

        // PTY winsize
        var ws = winsize()
        if ioctl(childfd, TIOCGWINSZ, &ws) == 0 {
            print("[debugResize] PTY winsize: \(ws.ws_col)x\(ws.ws_row)")
        }

        // Dump visible buffer rows using getLine (public API)
        print("[debugResize] --- visible rows ---")
        for row in 0..<terminal.rows {
            guard let line = terminal.getLine(row: row) else { continue }
            let text = line.translateToString(trimRight: true)
            let marker = (row == buf.y) ? " <-- CURSOR" : ""
            if !text.isEmpty || row == buf.y {
                print("[debugResize] row \(row): \"\(text.prefix(80))\"\(marker)")
            }
        }

        print("[debugResize] === END ===")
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
            } else {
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
    var worktreePath: String?
    var onFirstOutput: (() -> Void)?
    var terminalRef: TerminalRef?
    @AppStorage("terminalFontSize") private var fontSize: Double = 13

    func makeCoordinator() -> Coordinator {
        Coordinator(onFirstOutput: onFirstOutput)
    }

    func makeNSView(context: Context) -> ObservableTerminalView {
        let terminalView = ObservableTerminalView(frame: .zero)
        // Set font BEFORE anything else so cell dimensions (and thus rows/cols)
        // are correct from the start. Without this, the terminal initializes with
        // the default 13pt font, calculates rows for that size, then updateNSView
        // changes to the user's font — causing a rows mismatch that the CLI may
        // never recover from.
        terminalView.font = NSFont.monospacedSystemFont(ofSize: CGFloat(fontSize), weight: .regular)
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

        // If this session was on a worktree, start the shell there so claude
        // resumes with the correct git context.
        let workingDir: String
        if let worktreePath, FileManager.default.fileExists(atPath: worktreePath) {
            workingDir = worktreePath
        } else {
            workingDir = folderURL.path
        }

        // Defer process start until layout() gives us a real frame.
        // Starting with frame .zero causes the PTY to report wrong dimensions
        // and the CLI renders the prompt at the wrong row.
        terminalView.pendingLaunch = { [weak terminalView] in
            guard let terminalView else { return }
            terminalView.startProcess(
                executable: "/bin/zsh",
                args: ["-l"],
                currentDirectory: workingDir
            )
            // Send the claude command to the shell after it starts
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                let data = Array("\(cmd)\r".utf8)[...]
                terminalView.send(source: terminalView, data: data)
            }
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
    var pendingLaunch: (() -> Void)?
    private var hasLaunched = false

    override func layout() {
        super.layout()
        // Wait until SwiftUI gives us a real frame before starting the process.
        // Starting with frame .zero causes the PTY to report wrong dimensions
        // and the CLI places the prompt at the wrong row.
        if !hasLaunched, frame.width > 0, frame.height > 0, let launch = pendingLaunch {
            hasLaunched = true
            pendingLaunch = nil
            launch()
        }
    }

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
        let wasAlt = getTerminal().isCurrentBufferAlternate
        let userScrolledUp = canScroll && scrollPosition < 1.0
        let savedYDisp = userScrolledUp ? getTerminal().buffer.yDisp : nil

        if userScrolledUp {
            print("[dataReceived] SCROLL LOCK: scrollPos=\(scrollPosition) yDisp=\(savedYDisp!) canScroll=\(canScroll) isAlt=\(wasAlt)")
        }

        super.dataReceived(slice: slice)

        let isAlt = getTerminal().isCurrentBufferAlternate
        if wasAlt != isAlt {
            print("[dataReceived] BUFFER SWITCH: \(wasAlt ? "alt→normal" : "normal→alt") savedYDisp=\(savedYDisp as Any)")
        }

        // Restore scroll position — but ONLY if the buffer didn't switch.
        // If the buffer changed (e.g. alt screen activated), restoring yDisp
        // from the old buffer onto the new one corrupts the display.
        if let savedYDisp, wasAlt == isAlt {
            getTerminal().buffer.yDisp = savedYDisp
        } else if let savedYDisp, wasAlt != isAlt {
            print("[dataReceived] SKIPPED yDisp restore (buffer switched, would corrupt \(isAlt ? "alt" : "normal") buffer)")
        }

        DispatchQueue.main.async { [weak self] in
            self?.outputObserver?.didReceiveData()
        }
    }
}

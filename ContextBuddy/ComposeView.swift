import SwiftUI

struct ComposeView: View {
    let onSubmit: (String) -> Void
    var onDismiss: ((String) -> Void)?
    @Binding var isExpanded: Bool
    @Binding var text: String
    @Binding var isDragging: Bool
    @State private var contentHeight: CGFloat = 60
    @State private var userSetHeight: CGFloat?
    @State private var dragStartHeight: CGFloat = 0

    private let minHeight: CGFloat = 44
    private let maxHeight: CGFloat = 400
    private let compactThreshold: CGFloat = 70
    private let buttonBarHeight: CGFloat = 44
    private let dragHandleHeight: CGFloat = 15 // 5pt padding + 4pt capsule + 5pt padding + 1pt divider

    private let minEditorHeight: CGFloat = 60

    private var editorAreaHeight: CGFloat {
        let editorHeight = max(minEditorHeight, contentHeight)
        return editorHeight + buttonBarHeight
    }

    private var effectiveEditorAreaHeight: CGFloat {
        if let userSetHeight { return userSetHeight }
        return min(maxHeight, editorAreaHeight)
    }

    private var totalHeight: CGFloat {
        if isCompact {
            return dragHandleHeight + minHeight
        }
        return dragHandleHeight + effectiveEditorAreaHeight
    }

    private var isCompact: Bool {
        if let userSetHeight { return userSetHeight < compactThreshold }
        return editorAreaHeight < compactThreshold
    }

    var body: some View {
        VStack(spacing: 0) {
            dragHandle
            Divider()
            if !isCompact {
                editorArea
            } else {
                compactBar
            }
        }
        .frame(height: totalHeight)
    }

    private var dragHandle: some View {
        VStack(spacing: 0) {
            Capsule()
                .fill(Color.secondary.opacity(0.5))
                .frame(width: 36, height: 4)
                .padding(.vertical, 5)
        }
        .frame(maxWidth: .infinity)
        .background(ResizeCursorView())
        .contentShape(Rectangle())
        .gesture(
            DragGesture(coordinateSpace: .global)
                .onChanged { value in
                    if !isDragging {
                        dragStartHeight = effectiveEditorAreaHeight
                        isDragging = true
                    }
                    let newHeight = max(minHeight, min(maxHeight, dragStartHeight - value.translation.height))
                    userSetHeight = newHeight
                }
                .onEnded { _ in
                    isDragging = false
                }
        )
    }

    private func submit() {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        onSubmit(trimmed)
        text = ""
        userSetHeight = nil
        contentHeight = 100
        withAnimation(.easeInOut(duration: 0.2)) {
            isExpanded = false
        }
    }

    private func dismiss() {
        let current = text
        text = ""
        userSetHeight = nil
        contentHeight = 100
        withAnimation(.easeInOut(duration: 0.2)) {
            isExpanded = false
        }
        if !current.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            onDismiss?(current)
        }
    }

    private var compactBar: some View {
        HStack(spacing: 4) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.down")
                    .font(.body)
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)

            ComposeTextEditor(text: $text, onDismiss: dismiss, onSubmit: submit, singleLine: true)

            Button(action: submit) {
                Image(systemName: "paperplane.fill")
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.borderedProminent)
            .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
    }

    private var editorArea: some View {
        VStack(spacing: 0) {
            ComposeTextEditor(text: $text, onDismiss: dismiss, onSubmit: submit, onContentHeightChange: { newHeight in
                    contentHeight = newHeight
                })
                .padding(.horizontal, 8)

            HStack {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.body)
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)

                Spacer()

                Button(action: submit) {
                    HStack(spacing: 4) {
                        Text("Send")
                        Image(systemName: "paperplane.fill")
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(8)
        }
    }
}

// MARK: - NSTextView wrapper

struct ComposeTextEditor: NSViewRepresentable {
    @Binding var text: String
    var onDismiss: (() -> Void)?
    var onSubmit: (() -> Void)?
    var onContentHeightChange: ((CGFloat) -> Void)?
    var singleLine: Bool = false

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text, onContentHeightChange: onContentHeightChange)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        let textView = SubmittableTextView()
        textView.delegate = context.coordinator
        textView.dismissHandler = onDismiss
        textView.submitHandler = onSubmit
        textView.isRichText = false
        textView.font = NSFont.monospacedSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.allowsUndo = true
        textView.textContainerInset = NSSize(width: 0, height: 2)
        textView.backgroundColor = .clear
        textView.drawsBackground = false
        textView.insertionPointColor = .white
        textView.textColor = .white
        textView.autoresizingMask = [.width, .height]

        scrollView.documentView = textView
        scrollView.hasVerticalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.hasHorizontalScroller = false
        scrollView.drawsBackground = false

        if singleLine {
            textView.isVerticallyResizable = false
            textView.textContainer?.maximumNumberOfLines = 1
            textView.textContainer?.widthTracksTextView = true
        }

        // Set initial text and cursor at end
        if !text.isEmpty {
            textView.string = text
            textView.setSelectedRange(NSRange(location: text.utf16.count, length: 0))
        }

        // Report initial content height after layout
        DispatchQueue.main.async {
            context.coordinator.reportContentHeight(textView)
        }

        // Auto-focus
        DispatchQueue.main.async {
            textView.window?.makeFirstResponder(textView)
        }

        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? SubmittableTextView else { return }
        if textView.string != text {
            textView.string = text
            // Place cursor at end when text changes externally
            textView.setSelectedRange(NSRange(location: text.utf16.count, length: 0))
            textView.scrollRangeToVisible(NSRange(location: text.utf16.count, length: 0))
        }
        textView.dismissHandler = onDismiss
        textView.submitHandler = onSubmit

        // Show scroller only when content exceeds max height
        if !singleLine {
            let contentH = context.coordinator.lastContentHeight
            scrollView.hasVerticalScroller = contentH > 360 // ~maxHeight minus chrome
        }
    }

    class Coordinator: NSObject, NSTextViewDelegate {
        @Binding var text: String
        var onContentHeightChange: ((CGFloat) -> Void)?
        var lastContentHeight: CGFloat = 0

        init(text: Binding<String>, onContentHeightChange: ((CGFloat) -> Void)?) {
            _text = text
            self.onContentHeightChange = onContentHeightChange
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            text = textView.string
            reportContentHeight(textView)
        }

        func reportContentHeight(_ textView: NSTextView) {
            guard let layoutManager = textView.layoutManager,
                  let textContainer = textView.textContainer else { return }
            layoutManager.ensureLayout(for: textContainer)
            let contentHeight = layoutManager.usedRect(for: textContainer).height + textView.textContainerInset.height * 2
            lastContentHeight = contentHeight
            onContentHeightChange?(contentHeight)
        }
    }
}

class SubmittableTextView: NSTextView {
    var dismissHandler: (() -> Void)?
    var submitHandler: (() -> Void)?

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // Escape
            dismissHandler?()
            return
        }

        if event.keyCode == 36 { // Return/Enter
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            if flags.contains(.shift) || flags.contains(.control) {
                // Shift+Enter or Ctrl+Enter → insert newline
                super.keyDown(with: event)
            } else {
                // Plain Enter → submit
                submitHandler?()
            }
            return
        }

        super.keyDown(with: event)
    }
}

extension View {
    func cursor(_ cursor: NSCursor) -> some View {
        onHover { inside in
            if inside { cursor.push() } else { NSCursor.pop() }
        }
    }
}

struct ResizeCursorView: NSViewRepresentable {
    func makeNSView(context: Context) -> CursorRectView {
        CursorRectView()
    }

    func updateNSView(_ nsView: CursorRectView, context: Context) {
        nsView.discardCursorRects()
        nsView.resetCursorRects()
    }

    class CursorRectView: NSView {
        override func resetCursorRects() {
            addCursorRect(bounds, cursor: .resizeUpDown)
        }
    }
}

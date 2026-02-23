import SwiftUI

struct ComposeView: View {
    let onSubmit: (String) -> Void
    var onDismiss: ((String) -> Void)?
    @Binding var isExpanded: Bool
    @Binding var text: String
    @Binding var isDragging: Bool
    @State private var height: CGFloat = 120
    @State private var dragStartHeight: CGFloat = 0

    private let minHeight: CGFloat = 44
    private let maxHeight: CGFloat = 400
    private let compactThreshold: CGFloat = 70

    private var isCompact: Bool { height < compactThreshold }

    var body: some View {
        VStack(spacing: 0) {
            if !isCompact {
                dragHandle
                Divider()
                editorArea
            } else {
                dragHandle
                Divider()
                compactBar
            }
        }
        .frame(height: isCompact ? minHeight : height)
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
                        dragStartHeight = height
                        isDragging = true
                    }
                    height = max(minHeight, min(maxHeight, dragStartHeight - value.translation.height))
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
    }

    private func dismiss() {
        let current = text
        text = ""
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

            ComposeTextEditor(text: $text, onSubmit: submit, singleLine: true)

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
            ComposeTextEditor(text: $text, onSubmit: submit)
                .padding(8)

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

// MARK: - NSTextView wrapper with Enter-to-submit

struct ComposeTextEditor: NSViewRepresentable {
    @Binding var text: String
    var onSubmit: () -> Void
    var singleLine: Bool = false

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text, onSubmit: onSubmit)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        let textView = SubmittableTextView()
        textView.delegate = context.coordinator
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
        scrollView.hasVerticalScroller = !singleLine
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
        textView.submitHandler = onSubmit
    }

    class Coordinator: NSObject, NSTextViewDelegate {
        @Binding var text: String
        var onSubmit: () -> Void

        init(text: Binding<String>, onSubmit: @escaping () -> Void) {
            _text = text
            self.onSubmit = onSubmit
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            text = textView.string
        }
    }
}

class SubmittableTextView: NSTextView {
    var submitHandler: (() -> Void)?

    override func keyDown(with event: NSEvent) {
        let isEnter = event.keyCode == 36
        let hasModifier = event.modifierFlags.contains(.shift) || event.modifierFlags.contains(.control)

        if isEnter && !hasModifier {
            submitHandler?()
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

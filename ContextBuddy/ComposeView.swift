import SwiftUI

struct ComposeView: View {
    let onSubmit: (String) -> Void
    @Binding var isExpanded: Bool
    @State private var text = ""
    @State private var height: CGFloat = 120
    @GestureState private var dragOffset: CGFloat = 0

    private let minHeight: CGFloat = 60
    private let maxHeight: CGFloat = 400

    var body: some View {
        VStack(spacing: 0) {
            dragHandle
            Divider()
            editorArea
        }
        .frame(height: max(minHeight, min(maxHeight, height + dragOffset)))
    }

    private var dragHandle: some View {
        Rectangle()
            .fill(Color.clear)
            .frame(height: 6)
            .contentShape(Rectangle())
            .cursor(.resizeUpDown)
            .gesture(
                DragGesture()
                    .updating($dragOffset) { value, state, _ in
                        state = -value.translation.height
                    }
                    .onEnded { value in
                        height = max(minHeight, min(maxHeight, height - value.translation.height))
                    }
            )
    }

    private var editorArea: some View {
        VStack(spacing: 0) {
            TextEditor(text: $text)
                .font(.system(.body, design: .monospaced))
                .scrollContentBackground(.hidden)
                .padding(8)

            HStack {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isExpanded = false
                    }
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.body)
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)

                Spacer()

                Button {
                    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else { return }
                    onSubmit(trimmed)
                    text = ""
                } label: {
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

extension View {
    func cursor(_ cursor: NSCursor) -> some View {
        onHover { inside in
            if inside { cursor.push() } else { NSCursor.pop() }
        }
    }
}

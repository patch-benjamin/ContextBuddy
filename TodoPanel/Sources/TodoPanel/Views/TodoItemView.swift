import SwiftUI

struct TodoItemView: View {
    let item: TodoItem
    let ticketFiles: [TicketFile]
    let isEditing: Bool
    @Binding var editText: String
    let onCommitEdit: () -> Void
    let onCancelEdit: () -> Void

    private var associatedFiles: [TicketFile] {
        item.associatedFiles(from: ticketFiles)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            // Description
            if isEditing {
                FocusedTextField(text: $editText, onCommit: onCommitEdit)
                    .font(.system(size: 16))
                    .onExitCommand(perform: onCancelEdit)
            } else {
                HStack(spacing: 4) {
                    Text(item.id)
                        .font(.system(size: 14, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                    Text(item.description)
                        .font(.system(size: 16))
                        .strikethrough(item.isComplete)
                        .foregroundStyle(item.isComplete ? .secondary : .primary)
                }
            }

            // Associated files from refs/<todoID>/
            ForEach(associatedFiles) { file in
                Button {
                    NSWorkspace.shared.open(URL(fileURLWithPath: file.fullPath))
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "doc")
                            .font(.system(size: 12))
                        Text(file.relativePath)
                            .font(.system(size: 15))
                    }
                }
                .buttonStyle(.plain)
                .foregroundStyle(.blue)
            }

            // Dependencies
            if !item.dependencies.isEmpty {
                Text("needs: \(item.dependencies.joined(separator: ", "))")
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

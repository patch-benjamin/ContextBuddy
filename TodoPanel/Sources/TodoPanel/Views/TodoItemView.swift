import SwiftUI

struct TodoItemView: View {
    let item: TodoItem
    let ticketDir: String
    let isEditing: Bool
    @Binding var editText: String
    let onCommitEdit: () -> Void
    let onCancelEdit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            // Description
            if isEditing {
                TextField("Description", text: $editText, onCommit: onCommitEdit)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 16))
                    .onExitCommand(perform: onCancelEdit)
            } else {
                Text(item.description)
                    .font(.system(size: 16))
                    .strikethrough(item.isComplete)
                    .foregroundStyle(item.isComplete ? .secondary : .primary)
            }

            // Ref links
            ForEach(item.refLinks, id: \.self) { ref in
                Button {
                    let fullPath = "\(ticketDir)/\(ref)"
                    NSWorkspace.shared.open(URL(fileURLWithPath: fullPath))
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "doc")
                            .font(.system(size: 12))
                        Text(ref)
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

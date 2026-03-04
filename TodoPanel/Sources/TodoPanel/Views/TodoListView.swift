import SwiftUI

struct TodoListView: View {
    @Bindable var store: TodoFileStore
    let ticketDir: String
    let onOpenTab: (String) -> Void

    @State private var editingID: String?
    @State private var editText: String = ""
    @State private var addingSubItemParentID: String?
    @State private var newSubItemText: String = ""
    @State private var isAddingTodo = false
    @State private var newTodoText: String = ""
    @State private var completedExpanded = false

    private var remainingItems: [TodoItem] {
        store.state.todos.filter { !$0.isComplete }
    }

    private var completedItems: [TodoItem] {
        store.state.todos.filter { $0.isComplete }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Remaining TODOs
            ForEach(remainingItems) { item in
                todoRow(item: item, indent: 0)
                ForEach(item.subItems) { sub in
                    todoRow(item: sub, indent: 1)
                }
            }

            // Add TODO button
            if isAddingTodo {
                HStack {
                    TextField("New TODO", text: $newTodoText, onCommit: commitNewTodo)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .onExitCommand { isAddingTodo = false; newTodoText = "" }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
            }

            Button {
                isAddingTodo = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "plus")
                        .font(.system(size: 10))
                    Text("Add TODO")
                        .font(.system(size: 11))
                }
            }
            .buttonStyle(.plain)
            .foregroundStyle(.blue)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)

            // Completed TODOs
            if !completedItems.isEmpty {
                Divider()
                    .padding(.vertical, 4)

                DisclosureGroup(isExpanded: $completedExpanded) {
                    ForEach(completedItems) { item in
                        todoRow(item: item, indent: 0)
                        ForEach(item.subItems) { sub in
                            todoRow(item: sub, indent: 1)
                        }
                    }
                } label: {
                    Text("Completed (\(completedItems.count))")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 8)
            }
        }
    }

    @ViewBuilder
    private func todoRow(item: TodoItem, indent: Int) -> some View {
        let isEditingThis = editingID == item.id

        HStack(alignment: .top, spacing: 0) {
            if indent > 0 {
                Spacer()
                    .frame(width: CGFloat(indent) * 16)
            }

            Button {
                store.toggleComplete(id: item.id)
            } label: {
                Image(systemName: item.isComplete ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 14))
                    .foregroundStyle(item.isComplete ? .secondary : .primary)
            }
            .buttonStyle(.plain)
            .padding(.top, 1)
            .padding(.trailing, 6)

            VStack(alignment: .leading, spacing: 2) {
                TodoItemView(
                    item: item,
                    ticketDir: ticketDir,
                    isEditing: isEditingThis,
                    editText: isEditingThis ? $editText : .constant(""),
                    onCommitEdit: {
                        store.updateDescription(id: item.id, description: editText)
                        editingID = nil
                    },
                    onCancelEdit: { editingID = nil }
                )

                // Inline add sub-item
                if addingSubItemParentID == item.id {
                    TextField("Sub-item", text: $newSubItemText, onCommit: {
                        if !newSubItemText.isEmpty {
                            store.addSubItem(parentID: item.id, description: newSubItemText)
                        }
                        addingSubItemParentID = nil
                        newSubItemText = ""
                    })
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .padding(.leading, 16)
                    .onExitCommand { addingSubItemParentID = nil; newSubItemText = "" }
                }
            }

            Spacer()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .overlay(alignment: .bottom) {
            Divider()
        }
        .contextMenu {
            if !item.isComplete {
                Button("Edit item") {
                    editText = item.description
                    editingID = item.id
                }

                Button("Open in new tab") {
                    var prompt = "/todo\nWork on: \(item.description)"
                    if !item.refLinks.isEmpty {
                        prompt += "\nRelevant refs: \(item.refLinks.joined(separator: ", "))"
                    }
                    onOpenTab(prompt)
                }

                Button("Add sub-item") {
                    addingSubItemParentID = item.id
                }
            }
        }
    }

    private func commitNewTodo() {
        guard !newTodoText.isEmpty else {
            isAddingTodo = false
            return
        }
        store.addTodo(description: newTodoText)
        newTodoText = ""
        isAddingTodo = false
    }
}

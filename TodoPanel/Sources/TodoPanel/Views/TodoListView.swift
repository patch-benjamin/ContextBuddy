import SwiftUI

struct TodoListView: View {
    @Bindable var store: TodoFileStore
    let ticketDir: String
    let onOpenTab: (String) -> Void

    @State private var selectedID: String?
    @State private var editingID: String?
    @State private var editText: String = ""
    @State private var addingSubItemParentID: String?
    @State private var newSubItemText: String = ""
    @State private var isAddingTodo = false
    @State private var newTodoText: String = ""
    @State private var tasksExpanded = true
    @State private var completedExpanded = false
    @State private var draggingItemID: String?

    private var remainingItems: [TodoItem] {
        store.state.todos.filter { !$0.isComplete }
    }

    private var completedItems: [TodoItem] {
        store.state.todos.filter { $0.isComplete }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeaderView("Tasks", isExpandable: true, isExpanded: $tasksExpanded)

            if tasksExpanded {
                // Remaining TODOs
                ForEach(remainingItems) { item in
                    todoRow(item: item, indent: 0)
                        .onDrag {
                            draggingItemID = item.id
                            return NSItemProvider(object: item.id as NSString)
                        }
                        .onDrop(of: [.text], delegate: TodoDropDelegate(
                            item: item,
                            store: store,
                            draggingItemID: $draggingItemID
                        ))
                    ForEach(item.subItems) { sub in
                        todoRow(item: sub, indent: 1)
                    }
                }

                // Add TODO button
                if isAddingTodo {
                    HStack {
                        TextField("New TODO", text: $newTodoText, onCommit: commitNewTodo)
                            .textFieldStyle(.plain)
                            .font(.system(size: 16))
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
                            .font(.system(size: 13))
                        Text("Add TODO")
                            .font(.system(size: 15))
                    }
                }
                .buttonStyle(.plain)
                .foregroundStyle(.blue)
                .padding(.horizontal, 8)
                .padding(.vertical, 10)
            }

            // Completed TODOs
            if !completedItems.isEmpty {
                SectionHeaderView(
                    "Completed (\(completedItems.count))",
                    isExpandable: true,
                    isExpanded: $completedExpanded
                )

                if completedExpanded {
                    ForEach(completedItems) { item in
                        todoRow(item: item, indent: 0)
                        ForEach(item.subItems) { sub in
                            todoRow(item: sub, indent: 1)
                        }
                    }
                }
            }

            Spacer().frame(height: 8)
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
                    .font(.system(size: 18))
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
                    .font(.system(size: 16))
                    .padding(.leading, 16)
                    .onExitCommand { addingSubItemParentID = nil; newSubItemText = "" }
                }
            }

            Spacer()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 10)
        .background(selectedID == item.id && !item.isComplete ? Color.accentColor.opacity(0.1) : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture {
            if !item.isComplete {
                if editingID == item.id {
                    // Already editing, do nothing
                } else if selectedID == item.id {
                    // Second click on selected row → enter edit mode
                    editText = item.description
                    editingID = item.id
                } else {
                    // First click → select only
                    editingID = nil
                    selectedID = item.id
                }
            } else {
                editingID = nil
                selectedID = nil
            }
        }
        .opacity(draggingItemID == item.id ? 0.4 : 1.0)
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

// MARK: - Drop Delegate

private struct TodoDropDelegate: DropDelegate {
    let item: TodoItem
    let store: TodoFileStore
    @Binding var draggingItemID: String?

    func performDrop(info: DropInfo) -> Bool {
        draggingItemID = nil
        return true
    }

    func dropEntered(info: DropInfo) {
        guard let draggingID = draggingItemID,
              draggingID != item.id else { return }

        let todos = store.state.todos
        guard let fromIndex = todos.firstIndex(where: { $0.id == draggingID }),
              let toIndex = todos.firstIndex(where: { $0.id == item.id }) else { return }

        guard fromIndex != toIndex else { return }

        withAnimation(.easeInOut(duration: 0.15)) {
            store.moveTodo(
                fromOffsets: IndexSet(integer: fromIndex),
                toOffset: toIndex > fromIndex ? toIndex + 1 : toIndex
            )
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }
}

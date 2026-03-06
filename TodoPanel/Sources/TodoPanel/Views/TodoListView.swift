import SwiftUI

struct TodoListView: View {
    @Bindable var store: TodoFileStore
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
    @State private var brainstormItem: TodoItem?
    @State private var brainstormText: String = ""
    @State private var startWorkItem: TodoItem?
    @State private var selectedSubItemIDs: Set<String> = []
    @State private var collapsedItemIDs: Set<String> = []

    private var remainingItems: [TodoItem] {
        store.state.todos.filter { !$0.isComplete }
    }

    private var completedItems: [TodoItem] {
        store.state.todos.filter { $0.isComplete }
    }

    /// Flat list of navigable (non-complete) item IDs in display order.
    private var navigableIDs: [String] {
        var ids: [String] = []
        for item in remainingItems {
            ids.append(item.id)
            if !collapsedItemIDs.contains(item.id) {
                for sub in item.subItems {
                    ids.append(sub.id)
                }
            }
        }
        return ids
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeaderView("Tasks", isExpandable: true, isExpanded: $tasksExpanded)
                .contextMenu {
                    Button("Remove All", role: .destructive) {
                        withAnimation { store.removeAllTodos() }
                    }
                }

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
                    if !collapsedItemIDs.contains(item.id) {
                        ForEach(item.subItems) { sub in
                            todoRow(item: sub, indent: 1)
                        }
                    }

                    // Inline add sub-item row
                    if addingSubItemParentID == item.id {
                        HStack(alignment: .top, spacing: 0) {
                            Spacer().frame(width: 16)

                            Image(systemName: "circle")
                                .font(.system(size: 18))
                                .foregroundStyle(.primary)
                                .padding(.top, 1)
                                .padding(.trailing, 6)

                            TextField("Sub-item", text: $newSubItemText, onCommit: {
                                if !newSubItemText.isEmpty {
                                    store.addSubItem(parentID: item.id, description: newSubItemText)
                                }
                                addingSubItemParentID = nil
                                newSubItemText = ""
                            })
                            .textFieldStyle(.plain)
                            .font(.system(size: 16))
                            .onExitCommand { addingSubItemParentID = nil; newSubItemText = "" }

                            Spacer()
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 10)
                        .overlay(alignment: .bottom) { Divider() }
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
                Spacer().frame(height: 12)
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
        .onKeyPress(.upArrow) {
            guard editingID == nil, let current = selectedID,
                  let idx = navigableIDs.firstIndex(of: current), idx > 0 else { return .ignored }
            selectedID = navigableIDs[idx - 1]
            return .handled
        }
        .onKeyPress(.downArrow) {
            guard editingID == nil, let current = selectedID,
                  let idx = navigableIDs.firstIndex(of: current), idx < navigableIDs.count - 1 else { return .ignored }
            selectedID = navigableIDs[idx + 1]
            return .handled
        }
        .onKeyPress(.return) {
            guard let current = selectedID else { return .ignored }
            if editingID == current {
                // Already editing — commit and dismiss
                store.updateDescription(id: current, description: editText)
                editingID = nil
                return .handled
            } else if editingID == nil {
                // Not editing — enter edit mode
                let allItems = remainingItems.flatMap { [$0] + $0.subItems }
                if let item = allItems.first(where: { $0.id == current }), !item.isComplete {
                    editText = item.description
                    editingID = current
                    return .handled
                }
            }
            return .ignored
        }
        .onDeleteCommand {
            guard editingID == nil, let current = selectedID else { return }
            withAnimation { store.deleteTodo(id: current) }
            selectedID = nil
        }
        .focusable(selectedID != nil && editingID == nil)
        .sheet(item: $brainstormItem) { item in
            BrainstormSheet(
                item: item,
                ticketFiles: store.state.files,
                additionalContext: $brainstormText,
                onStart: { prompt in
                    onOpenTab(prompt)
                    brainstormItem = nil
                    brainstormText = ""
                },
                onCancel: {
                    brainstormItem = nil
                    brainstormText = ""
                }
            )
        }
        .sheet(item: $startWorkItem) { item in
            StartWorkSubItemSheet(
                item: item,
                selectedSubItemIDs: $selectedSubItemIDs,
                onStart: {
                    onOpenTab(buildStartWorkPrompt(item: item, selectedSubIDs: selectedSubItemIDs))
                    startWorkItem = nil
                    selectedSubItemIDs = []
                },
                onCancel: {
                    startWorkItem = nil
                    selectedSubItemIDs = []
                }
            )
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
                    ticketFiles: store.state.files,
                    isEditing: isEditingThis,
                    editText: isEditingThis ? $editText : .constant(""),
                    onCommitEdit: {
                        store.updateDescription(id: item.id, description: editText)
                        editingID = nil
                    },
                    onCancelEdit: { editingID = nil }
                )
            }
            .contentShape(Rectangle())
            .onTapGesture(count: 2) {
                if !item.isComplete {
                    editText = item.description
                    editingID = item.id
                    selectedID = item.id
                }
            }
            .onTapGesture(count: 1) {
                // Single tap on the text area does nothing extra;
                // row-level single tap handles selection & collapse
            }

            Spacer()

            if indent == 0 && !item.subItems.isEmpty && !item.isComplete {
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        if collapsedItemIDs.contains(item.id) {
                            collapsedItemIDs.remove(item.id)
                        } else {
                            collapsedItemIDs.insert(item.id)
                        }
                    }
                } label: {
                    Image(systemName: collapsedItemIDs.contains(item.id) ? "chevron.right" : "chevron.down")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .contentShape(Rectangle())
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 10)
        .background(selectedID == item.id && !item.isComplete ? Color.accentColor.opacity(0.1) : Color.clear)
        .contentShape(Rectangle())
        .onTapGesture(count: 1) {
            if !item.isComplete {
                if editingID != item.id {
                    editingID = nil
                    selectedID = item.id
                    // Collapse/expand if item has sub-items
                    if indent == 0 && !item.subItems.isEmpty {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            if collapsedItemIDs.contains(item.id) {
                                collapsedItemIDs.remove(item.id)
                            } else {
                                collapsedItemIDs.insert(item.id)
                            }
                        }
                    }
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

                Button("Start work") {
                    if item.subItems.isEmpty {
                        onOpenTab(buildStartWorkPrompt(item: item, selectedSubIDs: []))
                    } else {
                        selectedSubItemIDs = Set(item.subItems.map(\.id))
                        startWorkItem = item
                    }
                }

                Button("Brainstorm todo item") {
                    brainstormText = ""
                    brainstormItem = item
                }

                Button("Add sub-item") {
                    newSubItemText = ""
                    addingSubItemParentID = item.id
                }

                Divider()

                Button("Delete", role: .destructive) {
                    withAnimation { store.deleteTodo(id: item.id) }
                }
            } else {
                Button("Delete", role: .destructive) {
                    withAnimation { store.deleteTodo(id: item.id) }
                }
            }
        }
    }

    private func buildStartWorkPrompt(item: TodoItem, selectedSubIDs: Set<String>) -> String {
        let slug = todoSlug(item.description)
        var prompt = "/todo\nWork on \(item.id): \(item.description)"
        if !selectedSubIDs.isEmpty {
            let selected = item.subItems.filter { selectedSubIDs.contains($0.id) }
            let subList = selected.map { "\($0.id): \($0.description)" }.joined(separator: ", ")
            prompt += "\nSub-items: \(subList)"
        }
        let refs = item.associatedFiles(from: store.state.files)
        if !refs.isEmpty {
            prompt += "\nRelevant refs: \(refs.map(\.relativePath).joined(separator: ", "))"
        }
        prompt += "\n/rename implement-\(slug)"
        return prompt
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

// MARK: - Brainstorm Sheet

private struct BrainstormSheet: View {
    let item: TodoItem
    let ticketFiles: [TicketFile]
    @Binding var additionalContext: String
    let onStart: (String) -> Void
    let onCancel: () -> Void

    private var refs: [TicketFile] {
        item.associatedFiles(from: ticketFiles)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Brainstorm Todo Item")
                .font(.headline)

            VStack(alignment: .leading, spacing: 4) {
                Text("Todo")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(item.description)
                    .font(.system(size: 14))
            }

            if !refs.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("References")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    ForEach(refs) { file in
                        Text(file.relativePath)
                            .font(.system(size: 13, design: .monospaced))
                            .foregroundStyle(.blue)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Additional thoughts")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                TextEditor(text: $additionalContext)
                    .font(.system(size: 14))
                    .frame(minHeight: 80, maxHeight: 160)
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(Color.secondary.opacity(0.3))
                    )
            }

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { onCancel() }
                    .keyboardShortcut(.cancelAction)
                Button("Start Brainstorm") {
                    let slug = todoSlug(item.description)
                    var prompt = "brainstorm todo item \(item.id): \(item.description)"
                    if !refs.isEmpty {
                        prompt += "\nRelevant refs: \(refs.map(\.relativePath).joined(separator: ", "))"
                    }
                    let trimmed = additionalContext.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        prompt += "\nContext: \(trimmed)"
                    }
                    prompt += "\n/rename Brainstorm-\(slug)"
                    onStart(prompt)
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 400)
    }
}

// MARK: - Start Work Sub-Item Sheet

private struct StartWorkSubItemSheet: View {
    let item: TodoItem
    @Binding var selectedSubItemIDs: Set<String>
    let onStart: () -> Void
    let onCancel: () -> Void

    private var allSelected: Bool {
        item.subItems.allSatisfy { selectedSubItemIDs.contains($0.id) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Start Work")
                .font(.headline)

            Text(item.description)
                .font(.system(size: 14))

            Divider()

            Text("Select sub-items to include:")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Toggle("Select All", isOn: Binding(
                get: { allSelected },
                set: { selectAll in
                    if selectAll {
                        selectedSubItemIDs = Set(item.subItems.map(\.id))
                    } else {
                        selectedSubItemIDs.removeAll()
                    }
                }
            ))
            .toggleStyle(.checkbox)
            .font(.system(size: 14, weight: .medium))

            ForEach(item.subItems) { sub in
                Toggle(
                    "\(sub.id): \(sub.description)",
                    isOn: Binding(
                        get: { selectedSubItemIDs.contains(sub.id) },
                        set: { isOn in
                            if isOn {
                                selectedSubItemIDs.insert(sub.id)
                            } else {
                                selectedSubItemIDs.remove(sub.id)
                            }
                        }
                    )
                )
                .toggleStyle(.checkbox)
                .font(.system(size: 14))
                .padding(.leading, 16)
            }

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { onCancel() }
                    .keyboardShortcut(.cancelAction)
                Button("Start Work") { onStart() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 400)
    }
}

// MARK: - Helpers

private func todoSlug(_ description: String) -> String {
    let words = description
        .components(separatedBy: .whitespacesAndNewlines)
        .filter { !$0.isEmpty }
        .prefix(4)
        .map { $0.lowercased().filter { $0.isLetter || $0.isNumber } }
        .filter { !$0.isEmpty }
    return words.joined(separator: "-")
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

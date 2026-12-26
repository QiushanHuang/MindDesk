import MindDeskCore
import SwiftData
import SwiftUI

@MainActor
private struct TodoUndoTarget {
    let context: ModelContext
    let status: (String) -> Void
    let selectedGroup: Binding<String?>
}

enum WorkspaceTodoBoardPresentation {
    case canvasPanel
    case fullHeightTab

    var usesFixedHeight: Bool {
        self == .canvasPanel
    }

    var showsCollapseControl: Bool {
        self == .canvasPanel
    }

    var usesPanelChrome: Bool {
        self == .canvasPanel
    }
}

private struct TodoEditorSelection: Identifiable {
    let todo: WorkspaceTodoModel
    let isNew: Bool
    var id: String { todo.id }
}

private enum TodoEditorSaveError: LocalizedError {
    case groupUnavailable

    var errorDescription: String? {
        "Could not create a task group. Please try again."
    }
}

struct WorkspaceTodoBoardView: View {
    @Environment(\.taskDueDays) private var taskDays
    @Environment(\.modelContext) private var modelContext
    @Environment(\.undoManager) private var undoManager

    let workspaceId: String
    let resources: [ResourcePinModel]
    let todos: [WorkspaceTodoModel]
    let groups: [WorkspaceTodoGroupModel]
    @Binding var isOpen: Bool
    @Binding var isDoneColumnOpen: Bool
    let onStatus: (String) -> Void
    var expandedHeight: CGFloat = 300
    var collapsedHeight: CGFloat = 42
    var presentation: WorkspaceTodoBoardPresentation = .canvasPanel
    var initialTaskID: String? = nil
    var onInitialTaskHandled: (String) -> Void = { _ in }

    @State private var selectedGroupId: String?
    @State private var defaultGroupId: String?
    @State private var isAddingGroup = false
    @State private var editingGroupId: String?
    @State private var editingGroupTitle = ""
    @State private var editingTodo: TodoEditorSelection?
    @State private var highlightedTaskID: String?
    @State private var handledTaskID: String?
    @FocusState private var focusedGroupRenameId: String?

    private var taskGroups: TodoBoardGroups {
        TodoBoardGroups(groups, selectedID: selectedGroupId, defaultID: defaultGroupId)
    }

    private var isEffectivelyOpen: Bool {
        presentation.showsCollapseControl ? isOpen : true
    }

    var body: some View {
        let board = isEffectivelyOpen ? TodoBoardProjection(
            groups: groups, todos: todos, resources: resources, selectedID: selectedGroupId, defaultID: defaultGroupId,
            showsDone: isDoneColumnOpen, targetTaskID: handledTaskID == initialTaskID ? nil : initialTaskID
        ) : nil
        VStack(spacing: 8) {
            header(completedCount: board?.completedCount ?? todos.count(where: \.isCompleted))
            if let board { columns(board) }
        }
        .padding(isEffectivelyOpen ? 10 : 8)
        .frame(maxWidth: .infinity)
        .frame(height: presentation.usesFixedHeight ? (isEffectivelyOpen ? expandedHeight : collapsedHeight) : nil)
        .background {
            if presentation.usesPanelChrome {
                Rectangle().fill(.thinMaterial)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: presentation.usesPanelChrome ? 10 : 0))
        .onChange(of: workspaceId) { _, _ in
            selectedGroupId = nil
            defaultGroupId = nil
            highlightedTaskID = nil
            handledTaskID = nil
            editingTodo = nil
            isAddingGroup = false
        }
        .onChange(of: initialTaskID) { _, id in
            if id == nil { handledTaskID = nil }
        }
        .onChange(of: focusedGroupRenameId) { oldValue, newValue in
            guard let oldValue, oldValue != newValue else { return }
            commitEditingGroupIfNeeded(id: oldValue)
        }
        .onDisappear { commitEditingGroupIfNeeded() }
        .sheet(isPresented: $isAddingGroup) {
            NewTaskGroupSheet(create: addGroup)
        }
        .sheet(item: $editingTodo) { selection in
            WorkspaceTodoDetailView(todo: selection.todo, resources: resources, isNew: selection.isNew) {
                try saveEditor(selection)
            }
        }
    }

    private func columns(_ board: TodoBoardProjection) -> some View {
        TodoBoardColumns(showsDone: isDoneColumnOpen) {
            openTaskArea(board)
        } done: { narrow in
            taskList(board, completed: true, narrow: narrow)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
        }
        .onChange(of: board.groups.fallback?.id, initial: true) { _, id in
            defaultGroupId = id
        }
        .onChange(of: board.groups.selected?.id, initial: true) { _, id in
            selectedGroupId = id
        }
        .onChange(of: board.target?.id, initial: true) { _, id in
            guard let id, handledTaskID != id else { return }
            handledTaskID = id
            selectedGroupId = board.groups.selected?.id
            highlightedTaskID = id
            if board.target?.isCompleted == true { isDoneColumnOpen = true }
            onInitialTaskHandled(id)
        }
    }

    private func saveEditor(_ selection: TodoEditorSelection) throws {
        let todo = selection.todo
        if selection.isNew {
            let group = todo.groupId.flatMap { id in groups.first { $0.id == id } }
                ?? ensureDefaultGroup(trigger: .addTask)
            guard let group else { throw TodoEditorSaveError.groupUnavailable }
            let savedTodo = WorkspaceTodoModel(
                id: todo.id, workspaceId: todo.workspaceId, groupId: group.id,
                title: todo.title, details: todo.details, isCompleted: todo.isCompleted,
                isPinned: todo.isPinned, sortIndex: nextTodoSortIndex(groupId: group.id, isCompleted: false),
                createdAt: todo.createdAt, updatedAt: todo.updatedAt, completedAt: todo.completedAt,
                dueAt: todo.dueAt, linkedResourceId: todo.linkedResourceId
            )
            modelContext.insert(savedTodo)
        }
        do {
            try modelContext.save()
            onStatus(selection.isNew ? "Added task" : "Updated task")
        } catch {
            modelContext.rollback()
            onStatus(error.localizedDescription)
            throw error
        }
    }

    private func header(completedCount: Int) -> some View {
        HStack(spacing: 10) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    Label("Tasks", systemImage: "checklist").font(.headline)
                    Text("\(todos.count - completedCount) open · \(completedCount) done")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                .fixedSize()
                Text("Tasks").font(.headline)
            }
            Spacer(minLength: 4)
            if isEffectivelyOpen {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { headerActions }
                    HStack(spacing: 8) { headerActions }.labelStyle(.iconOnly)
                }
                .layoutPriority(1)
            } else {
                Button { isOpen = true } label: { Label("Open Tasks", systemImage: "chevron.up") }
            }
        }
        .buttonStyle(.bordered)
    }

    @ViewBuilder
    private var headerActions: some View {
        Button { isAddingGroup = true } label: {
            Label("New Group", systemImage: "folder.badge.plus")
        }
        .help("New group")

        Button(action: addTodo) {
            Label("New Task", systemImage: "plus")
        }
        .buttonStyle(.borderedProminent)
        .keyboardShortcut("t", modifiers: [.command, .shift])
        .help("New task (⇧⌘T)")

        Button { isDoneColumnOpen.toggle() } label: {
            Label(isDoneColumnOpen ? "Hide Done" : "Show Done", systemImage: "sidebar.right")
        }
        .help(isDoneColumnOpen ? "Hide completed tasks" : "Show completed tasks")

        if presentation.showsCollapseControl {
            Button { isOpen = false } label: {
                Label("Close Tasks", systemImage: "chevron.down")
            }
            .help("Close tasks")
        }
    }

    private func openTaskArea(_ board: TodoBoardProjection) -> some View {
        GeometryReader { proxy in
            let useMenu = TodoBoardSplitLayout.usesGroupMenu(openContentWidth: proxy.size.width)
            HStack(spacing: 10) {
                if !useMenu && !board.groups.ordered.isEmpty {
                    groupList(board)
                        .frame(width: min(202, max(134, proxy.size.width * 0.32)))
                    Divider()
                }
                taskList(board, completed: false, useMenu: useMenu)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
    }

    private func groupList(_ board: TodoBoardProjection) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Groups", systemImage: "folder")
                .font(.subheadline.weight(.semibold))

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(board.groups.ordered) { group in
                            groupRow(group, board: board)
                                .id(group.id)
                        }
                    }
                    .padding(.trailing, 4)
                }
                .onChange(of: board.groups.selected?.id, initial: true) { _, id in
                    if let id { proxy.scrollTo(id) }
                }
            }
        }
    }

    private func selectGroup(_ id: String) {
        selectedGroupId = id
        highlightedTaskID = nil
    }

    private func groupNameField(_ group: WorkspaceTodoGroupModel) -> some View {
        TextField("Group name", text: $editingGroupTitle)
            .textFieldStyle(.roundedBorder)
            .focused($focusedGroupRenameId, equals: group.id)
            .onSubmit { commitGroupRename(group) }
            .onExitCommand {
                editingGroupId = nil
                editingGroupTitle = ""
                focusedGroupRenameId = nil
            }
            .onDisappear { commitEditingGroupIfNeeded(id: group.id) }
    }

    private func groupRow(_ group: WorkspaceTodoGroupModel, board: TodoBoardProjection) -> some View {
        let selected = board.groups.selected?.id == group.id
        let count = board.openCounts[group.id, default: 0]
        return Group {
            if editingGroupId == group.id {
                groupNameField(group)
            } else {
                Button { selectGroup(group.id) } label: {
                    HStack(spacing: 6) {
                        Image(systemName: group.isPinned ? "pin.fill" : "folder")
                            .foregroundStyle(group.isPinned || selected ? Color.accentColor : Color.secondary)
                            .frame(width: 15)
                        Text(group.title)
                            .lineLimit(1)
                            .fontWeight(selected ? .medium : .regular)
                        Spacer(minLength: 0)
                        Text("\(count)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .fixedSize()
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 6)
                    .background(selected ? Color.accentColor.opacity(0.14) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 7))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(group.title), \(count) open tasks")
                .accessibilityAddTraits(selected ? .isSelected : [])
                .help(group.title)
                .simultaneousGesture(TapGesture(count: 2).onEnded {
                    if board.groups.canRename(group) { startEditingGroup(group) }
                })
                .draggable("group:\(group.id)")
                .dropDestination(for: String.self) { values, _ in
                    guard let value = values.first else { return false }
                    if let id = value.removingPrefix("todo:") {
                        return moveTask(id: id, to: .group(group.id))
                    }
                    guard let id = value.removingPrefix("group:") else { return false }
                    return moveGroup(id: id, to: group.id)
                }
                .contextMenu { groupActions(group, groups: board.groups) }
            }
        }
    }

    @ViewBuilder
    private func groupActions(_ group: WorkspaceTodoGroupModel, groups: TodoBoardGroups) -> some View {
        Button(group.isPinned ? "Unpin Group" : "Pin Group") {
            group.isPinned.toggle()
            group.updatedAt = .now
            save(status: group.isPinned ? "Pinned group" : "Unpinned group")
        }
        Button("Rename Group") { startEditingGroup(group) }
            .disabled(!groups.canRename(group))
        Button("Delete Group", role: .destructive) { deleteGroup(group) }
            .disabled(groups.fallback?.id == group.id)
    }

    @ViewBuilder
    private func groupMenu(_ board: TodoBoardProjection, selected: WorkspaceTodoGroupModel) -> some View {
        if editingGroupId == selected.id {
            groupNameField(selected)
        } else {
            Menu {
                ForEach(board.groups.ordered) { group in
                    Button { selectGroup(group.id) } label: {
                        let count = board.openCounts[group.id, default: 0]
                        Label("\(group.title) · \(count)", systemImage: group.id == selected.id ? "checkmark" : "folder")
                    }
                }
                Divider()
                groupActions(selected, groups: board.groups)
            } label: {
                Label(selected.title, systemImage: "folder")
                    .lineLimit(1)
            }
            .menuStyle(.borderlessButton)
            .accessibilityLabel("Task group: \(selected.title)")
            .help("Choose or edit a group")
        }
    }

    private func taskList(_ board: TodoBoardProjection, completed: Bool, useMenu: Bool = false,
                          narrow: Bool = false) -> some View {
        let items = completed ? board.done : board.open
        let title = completed ? "Done" : board.groups.selected?.title ?? "Open"
        let destination: TodoBoardChange.Destination = completed ? .done : .open(board.groups.selected?.id)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                if useMenu, let selected = board.groups.selected {
                    groupMenu(board, selected: selected)
                } else {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .help(title)
                }
                Spacer(minLength: 2)
                Text("\(items.count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }

            if items.isEmpty {
                Text(completed ? "No completed tasks" : "No open tasks")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .dropDestination(for: String.self) { values, _ in
                        guard let id = values.first?.removingPrefix("todo:") else { return false }
                        return moveTask(id: id, to: destination)
                    }
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 6) {
                            ForEach(items) { todo in
                                todoRow(todo, board: board, narrow: narrow).id(todo.id)
                            }
                        }
                        .padding(.trailing, 4)
                    }
                    .onChange(of: highlightedTaskID, initial: true) { _, id in
                        guard let id, items.contains(where: { $0.id == id }) else { return }
                        proxy.scrollTo(id, anchor: .center)
                    }
                }
                .id(completed ? nil : board.groups.selected?.id)
            }
        }
    }

    private func todoRow(_ todo: WorkspaceTodoModel, board: TodoBoardProjection, narrow: Bool) -> some View {
        HStack(alignment: narrow ? .top : .center, spacing: narrow ? 4 : 8) {
            Button {
                toggle(todo)
            } label: {
                Image(systemName: todo.isCompleted ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(todo.isCompleted ? .green : .secondary)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(todo.isCompleted ? "Move \(todo.title) back to open" : "Mark \(todo.title) done")
            .help(todo.isCompleted ? "Move back to open" : "Mark done")

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    if todo.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.caption2)
                            .foregroundStyle(Color.accentColor)
                    }
                    Text(todo.title)
                        .font(narrow ? .callout : .body)
                        .lineLimit(narrow ? 3 : 2)
                        .strikethrough(todo.isCompleted)
                        .layoutPriority(1)
                }
                .help(todo.title)
                if let detail = TodoBoardTaskSummary.inlineDetail(todo.details) {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .help(todo.details)
                }

                if narrow || (todo.isCompleted && board.groups.ordered.count > 1) {
                    HStack(spacing: 2) {
                        if board.groups.ordered.count > 1, let group = board.groups.group(for: todo) {
                            Label(group.title, systemImage: "folder")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .help("Group: \(group.title)")
                        }
                        if narrow {
                            Spacer(minLength: 0)
                            editTaskButton(todo)
                        }
                    }
                }
                if todo.dueAt != nil || todo.linkedResourceId != nil {
                    HStack(spacing: 8) {
                        if let dueAt = todo.dueAt {
                            let overdue = !todo.isCompleted && taskDays.bucket(for: dueAt) == .overdue
                            let date = dueAt.formatted(date: .abbreviated, time: .omitted)
                            Label(date, systemImage: overdue ? "exclamationmark.circle" : "calendar")
                                .foregroundStyle(overdue ? Color.red : Color.secondary)
                                .accessibilityLabel(overdue ? "Overdue: \(date)" : "Due: \(date)")
                                .layoutPriority(1)
                        }
                        if let id = todo.linkedResourceId, let resource = board.linkedResources[id] {
                            Label(resource.displayName, systemImage: resource.targetType == .folder ? "folder" : "doc")
                                .help(resource.displayName)
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if !narrow { editTaskButton(todo) }
        }
        .padding(.horizontal, narrow ? 4 : 8)
        .padding(.vertical, 6)
        .background(.background.opacity(0.55))
        .background(highlightedTaskID == todo.id ? Color.accentColor.opacity(0.24) : Color.clear)
        .overlay {
            if highlightedTaskID == todo.id {
                RoundedRectangle(cornerRadius: 7)
                    .strokeBorder(Color.accentColor, lineWidth: 1.5)
                    .allowsHitTesting(false)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 7))
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            editingTodo = TodoEditorSelection(todo: todo, isNew: false)
        }
        .draggable("todo:\(todo.id)")
        .dropDestination(for: String.self) { values, _ in
            guard let id = values.first?.removingPrefix("todo:") else { return false }
            if todo.isCompleted { return moveTask(id: id, to: .done) }
            return moveTask(id: id, to: .open(board.groups.selected?.id), near: todo)
        }
        .contextMenu {
            Button("Edit Details") {
                editingTodo = TodoEditorSelection(todo: todo, isNew: false)
            }
            Button(todo.isPinned ? "Unpin Task" : "Pin Task") {
                todo.isPinned.toggle()
                todo.updatedAt = .now
                save(status: todo.isPinned ? "Pinned task" : "Unpinned task")
            }
            Button(todo.isCompleted ? "Move Back To Open" : "Mark Done") {
                toggle(todo)
            }
            if board.groups.ordered.count > 1 {
                Menu("Move to Group") {
                    ForEach(board.groups.ordered) { group in
                        Button(group.title) { moveTask(id: todo.id, to: .group(group.id)) }
                            .disabled(board.groups.effectiveID(todo.groupId) == group.id)
                    }
                }
            }
            Divider()
            Button(role: .destructive) {
                delete(todo)
            } label: {
                Text("Delete Task")
            }
        }
    }

    private func editTaskButton(_ todo: WorkspaceTodoModel) -> some View {
        Button { editingTodo = TodoEditorSelection(todo: todo, isNew: false) } label: {
            Image(systemName: "info.circle")
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .help("Edit details")
        .accessibilityLabel("Edit details for \(todo.title)")
    }

    private func ensureDefaultGroup(trigger: TodoBoardDefaultGroupCreationTrigger) -> WorkspaceTodoGroupModel? {
        if let existing = taskGroups.fallback { return existing }
        guard TodoBoardDefaultGroupCreationPolicy.shouldCreateDefaultGroup(
            trigger: trigger,
            hasUsableGroup: false
        ) else {
            return nil
        }
        let group = WorkspaceTodoGroupModel(workspaceId: workspaceId, title: TodoBoardGroups.defaultTitle,
                                            sortIndex: nextGroupSortIndex())
        // Save with the task so a failed first save does not leave an empty group.
        modelContext.insert(group)
        return group
    }

    private func addGroup(_ title: String) throws {
        let group = WorkspaceTodoGroupModel(workspaceId: workspaceId, title: title, sortIndex: nextGroupSortIndex())
        modelContext.insert(group)
        do {
            try modelContext.save()
            selectGroup(group.id)
            onStatus("Added group")
        } catch {
            modelContext.rollback()
            throw error
        }
    }

    private func addTodo() {
        let todo = WorkspaceTodoModel(workspaceId: workspaceId, groupId: taskGroups.selected?.id, title: "")
        editingTodo = TodoEditorSelection(todo: todo, isNew: true)
    }

    private func toggle(_ todo: WorkspaceTodoModel) {
        moveTask(id: todo.id, to: todo.isCompleted ? .open(todo.groupId) : .done)
    }

    private func delete(_ todo: WorkspaceTodoModel) {
        let snapshot = TodoDeletionSnapshot(todo)
        modelContext.delete(todo)
        if save(status: "Deleted task. Undo with ⌘Z.") {
            registerTodoDeletionUndo(snapshot)
        }
    }

    private func deleteGroup(_ group: WorkspaceTodoGroupModel) {
        guard let fallback = ensureDefaultGroup(trigger: .deleteGroupFallback) else { return }
        let orderedIds = taskGroups.ordered.map(\.id)
        let plan = TodoGroupDeletionPolicy.plan(
            deletingGroupId: group.id,
            defaultGroupId: fallback.id,
            orderedGroupIds: orderedIds
        )
        guard plan.deletesGroup else {
            onStatus("Default group cannot be deleted")
            return
        }
        let groupSnapshot = TodoGroupDeletionSnapshot(group)
        let members = todos.filter { $0.workspaceId == workspaceId && $0.groupId == groupSnapshot.id }
        let snapshots = members.map(TodoGroupMembershipSnapshot.init)
        let movedAt = Date.now
        for todo in members {
            todo.groupId = plan.todoTargetGroupId
            todo.updatedAt = movedAt
        }
        modelContext.delete(group)
        let impact = members.isEmpty ? "" : " · \(members.count) moved to \(fallback.title)"
        if save(status: "Deleted \(groupSnapshot.title)\(impact). Undo with ⌘Z.") {
            if selectedGroupId == groupSnapshot.id {
                selectedGroupId = plan.nextSelectedGroupId
                highlightedTaskID = nil
            }
            let target = TodoUndoTarget(context: modelContext, status: onStatus, selectedGroup: $selectedGroupId)
            let fallbackID = fallback.id
            undoManager?.registerUndo(withTarget: modelContext) { _ in
                MainActor.assumeIsolated {
                    do {
                        let status = try TodoDeletionUndo.restore(group: groupSnapshot, memberships: snapshots,
                            fallbackID: fallbackID, movedAt: movedAt, in: target.context)
                        target.selectedGroup.wrappedValue = groupSnapshot.id
                        target.status(status)
                    } catch {
                        target.status("Could not undo group deletion. \(error.localizedDescription)")
                    }
                }
            }
            undoManager?.setActionName(TodoGroupDeletionUndoPolicy.actionName)
        }
    }

    private func registerTodoDeletionUndo(_ snapshot: TodoDeletionSnapshot) {
        let target = TodoUndoTarget(context: modelContext, status: onStatus, selectedGroup: $selectedGroupId)
        undoManager?.registerUndo(withTarget: modelContext) { _ in
            MainActor.assumeIsolated {
                do {
                    target.status(try TodoDeletionUndo.restore(task: snapshot, in: target.context))
                } catch {
                    target.status("Could not undo task deletion. \(error.localizedDescription)")
                }
            }
        }
        undoManager?.setActionName(TodoDeletionUndoPolicy.actionName)
    }

    private func moveGroup(id movingID: String, to targetID: String) -> Bool {
        guard movingID != targetID,
              let moving = groups.first(where: { $0.id == movingID }),
              let target = groups.first(where: { $0.id == targetID }),
              moving.isPinned == target.isPinned else { return false }
        let currentIDs = taskGroups.ordered.map(\.id)
        let moved = TodoBoardOrdering.movedIDs(currentIDs, moving: movingID, to: targetID)
        guard moved != currentIDs, renumberGroups(ids: moved) else { return false }
        return save(status: "Reordered groups")
    }

    @discardableResult
    private func moveTask(id: String, to destination: TodoBoardChange.Destination,
                          near target: WorkspaceTodoModel? = nil) -> Bool {
        guard let task = todos.first(where: { $0.id == id && $0.workspaceId == workspaceId }),
              target?.id != id else { return false }
        let resolved = taskGroups
        let status: String
        switch destination {
        case .group(let groupID):
            guard let group = resolved.ordered.first(where: { $0.id == groupID }),
                  resolved.effectiveID(task.groupId) != groupID else { return false }
            status = "Moved task to \(group.title)"
        case .open:
            status = task.isCompleted ? "Moved task back" : "Reordered tasks"
        case .done:
            status = "Marked task done"
        }
        let changed = TodoBoardChange.move(task, to: destination)
        let groupID = resolved.effectiveID(task.groupId)
        if let target, !target.isCompleted, target.isPinned == task.isPinned {
            let ordered = TodoBoardProjection.ordered(todos.filter {
                !$0.isCompleted && resolved.effectiveID($0.groupId) == groupID
            })
            let moved = TodoBoardOrdering.movedIDs(ordered.map(\.id), moving: id, to: target.id)
            guard renumberTodos(ids: moved) || changed else { return false }
        } else {
            guard changed else { return false }
            task.sortIndex = nextTodoSortIndex(groupId: groupID, isCompleted: task.isCompleted, excluding: id)
        }
        guard save(status: status) else { return false }
        highlightedTaskID = nil
        if !task.isCompleted { selectedGroupId = groupID }
        return true
    }

    @discardableResult
    private func renumberGroups(ids: [String]) -> Bool {
        var didChange = false
        let now = Date.now
        let groupsById = Dictionary(uniqueKeysWithValues: groups.map { ($0.id, $0) })
        for (index, id) in ids.enumerated() {
            guard let group = groupsById[id] else { continue }
            guard group.sortIndex != index else { continue }
            group.sortIndex = index
            group.updatedAt = now
            didChange = true
        }
        return didChange
    }

    @discardableResult
    private func renumberTodos(ids: [String]) -> Bool {
        var didChange = false
        let now = Date.now
        let todosById = Dictionary(uniqueKeysWithValues: todos.map { ($0.id, $0) })
        for (index, id) in ids.enumerated() {
            guard let todo = todosById[id] else { continue }
            guard todo.sortIndex != index else { continue }
            todo.sortIndex = index
            todo.updatedAt = now
            didChange = true
        }
        return didChange
    }

    private func startEditingGroup(_ group: WorkspaceTodoGroupModel) {
        if let editingGroupId, editingGroupId != group.id {
            commitEditingGroupIfNeeded(id: editingGroupId)
        }
        editingGroupId = group.id
        editingGroupTitle = group.title
        focusedGroupRenameId = group.id
    }

    private func commitGroupRename(_ group: WorkspaceTodoGroupModel) {
        guard editingGroupId == group.id else { return }
        let title = editingGroupTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        editingGroupId = nil
        editingGroupTitle = ""
        focusedGroupRenameId = nil
        guard !title.isEmpty else {
            onStatus("Group name cannot be empty")
            return
        }
        guard taskGroups.canRename(group) || group.title == title else {
            onStatus("Default group cannot be renamed")
            return
        }
        guard group.title != title else { return }
        group.title = title
        group.updatedAt = .now
        save(status: "Renamed group")
    }

    private func commitEditingGroupIfNeeded(id: String? = nil) {
        guard let editingGroupId, id == nil || id == editingGroupId else { return }
        guard let group = groups.first(where: { $0.id == editingGroupId }) else {
            self.editingGroupId = nil
            editingGroupTitle = ""
            focusedGroupRenameId = nil
            return
        }
        commitGroupRename(group)
    }

    private func nextGroupSortIndex() -> Int {
        let last = groups.lazy.map(\.sortIndex).max() ?? -1
        return last == Int.max ? Int.max : last + 1
    }

    private func nextTodoSortIndex(groupId: String?, isCompleted: Bool, excluding id: String? = nil) -> Int {
        let resolved = taskGroups
        let last = todos.lazy.filter {
            // A first group may be inserted in the same transaction as the task.
            $0.isCompleted == isCompleted && $0.id != id && (resolved.effectiveID($0.groupId) ?? groupId) == groupId
        }.map(\.sortIndex).max() ?? -1
        return last == Int.max ? Int.max : last + 1
    }

    @discardableResult
    private func save(status: String) -> Bool {
        do {
            try modelContext.save()
            onStatus(status)
            return true
        } catch {
            modelContext.rollback()
            onStatus(error.localizedDescription)
            return false
        }
    }
}

struct NewTaskGroupSheet: View {
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool
    @State private var title = ""
    @State private var errorMessage: String?
    let create: (String) throws -> Void

    var body: some View {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        VStack(alignment: .leading, spacing: 16) {
            Label("New Group", systemImage: "folder.badge.plus")
                .font(.title3.weight(.semibold))
            TextField("Group name", text: $title)
                .focused($focused)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel("Group name")
            if let errorMessage {
                Text(errorMessage).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Create Group") {
                    do {
                        try create(name)
                        dismiss()
                    } catch {
                        errorMessage = error.localizedDescription
                        focused = true
                    }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(name.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 360)
        .onAppear { focused = true }
    }
}

struct WorkspaceTodoDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let todo: WorkspaceTodoModel
    let resources: [ResourcePinModel]
    let isNew: Bool
    let onSave: () throws -> Void

    @State private var title: String
    @State private var details: String
    @State private var createdAt: Date
    @State private var hasDueDate: Bool
    @State private var dueAt: Date
    @State private var linkedResourceId: String
    @State private var errorMessage: String?
    @FocusState private var titleFocused: Bool
    @FocusState private var detailsFocused: Bool

    init(todo: WorkspaceTodoModel, resources: [ResourcePinModel], isNew: Bool, onSave: @escaping () throws -> Void) {
        self.todo = todo
        self.resources = resources
        self.isNew = isNew
        self.onSave = onSave
        _title = State(initialValue: todo.title)
        _details = State(initialValue: todo.details)
        _createdAt = State(initialValue: todo.createdAt)
        _hasDueDate = State(initialValue: todo.dueAt != nil)
        _dueAt = State(initialValue: todo.dueAt ?? .now)
        _linkedResourceId = State(initialValue: todo.linkedResourceId ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(isNew ? "New Task" : "Task Details", systemImage: "checklist")
                .font(.title2.bold())

            LabeledContent("Title") {
                TextField("What needs to be done?", text: $title)
                    .textFieldStyle(.roundedBorder)
                    .focused($titleFocused)
                    .accessibilityLabel("Task title")
            }

            Text("Details")
                .font(.subheadline.weight(.semibold))
            TextEditor(text: $details)
                .font(.body)
                .focused($detailsFocused)
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(.background, in: RoundedRectangle(cornerRadius: 8))
                .frame(minHeight: 120)
                .accessibilityLabel("Task details")
                .overlay {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(detailsFocused ? Color.accentColor.opacity(0.7) : Color.secondary.opacity(0.3),
                                      lineWidth: detailsFocused ? 2 : 1)
                        .allowsHitTesting(false)
                }

            HStack {
                Toggle("Due Date", isOn: $hasDueDate)
                if hasDueDate {
                    DatePicker("Due Date", selection: $dueAt, displayedComponents: [.date])
                        .labelsHidden()
                        .accessibilityLabel("Due date")
                }
                Spacer()
                DatePicker("Created", selection: $createdAt, displayedComponents: [.date])
            }

            TaskResourcePicker(resources: resources, selection: $linkedResourceId)

            if let errorMessage {
                Text(errorMessage)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Button("Cancel") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                Spacer()
                Button("Save") {
                    save()
                }
                .disabled(isNew && title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                    details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && linkedResourceId.isEmpty)
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(minWidth: 480, idealWidth: 520, minHeight: 350, idealHeight: 390)
        .onAppear { if isNew { titleFocused = true } }
    }

    private func save() {
        guard linkedResourceId.isEmpty || resources.contains(where: { $0.id == linkedResourceId }) else {
            errorMessage = "Choose an available resource or select None."
            return
        }
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        todo.title = name.isEmpty ? "Untitled Task" : name
        todo.details = details
        todo.createdAt = createdAt
        todo.dueAt = hasDueDate ? dueAt : nil
        todo.linkedResourceId = linkedResourceId.isEmpty ? nil : linkedResourceId
        todo.updatedAt = .now
        do {
            try onSave()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct TaskResourcePicker: View {
    let resources: [ResourcePinModel]
    @Binding var selection: String

    var body: some View {
        Picker("Linked Resource", selection: $selection) {
            Text("None").tag("")
            if !selection.isEmpty, !resources.contains(where: { $0.id == selection }) {
                Text("Unavailable").tag(selection)
            }
            ForEach(resources) { resource in
                Text(resource.displayName).tag(resource.id)
            }
        }
        .disabled(resources.isEmpty && selection.isEmpty)
    }
}

private extension String {
    func removingPrefix(_ prefix: String) -> String? {
        guard hasPrefix(prefix) else { return nil }
        return String(dropFirst(prefix.count))
    }
}

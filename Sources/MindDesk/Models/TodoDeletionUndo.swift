import Foundation
import SwiftData
import MindDeskCore

struct TodoDeletionSnapshot {
    let id: String
    let workspaceId: String
    let groupId: String?
    let title: String
    let details: String
    let isCompleted: Bool
    let isPinned: Bool
    let sortIndex: Int
    let createdAt: Date
    let updatedAt: Date
    let completedAt: Date?
    let dueAt: Date?
    let linkedResourceId: String?

    init(_ todo: WorkspaceTodoModel) {
        id = todo.id
        workspaceId = todo.workspaceId
        groupId = todo.groupId
        title = todo.title
        details = todo.details
        isCompleted = todo.isCompleted
        isPinned = todo.isPinned
        sortIndex = todo.sortIndex
        createdAt = todo.createdAt
        updatedAt = todo.updatedAt
        completedAt = todo.completedAt
        dueAt = todo.dueAt
        linkedResourceId = todo.linkedResourceId
    }

    func makeModel() -> WorkspaceTodoModel {
        WorkspaceTodoModel(
            id: id,
            workspaceId: workspaceId,
            groupId: groupId,
            title: title,
            details: details,
            isCompleted: isCompleted,
            isPinned: isPinned,
            sortIndex: sortIndex,
            createdAt: createdAt,
            updatedAt: updatedAt,
            completedAt: completedAt,
            dueAt: dueAt,
            linkedResourceId: linkedResourceId
        )
    }
}

struct TodoGroupDeletionSnapshot {
    let id: String
    let workspaceId: String
    let title: String
    let isPinned: Bool
    let sortIndex: Int
    let createdAt: Date
    let updatedAt: Date

    init(_ group: WorkspaceTodoGroupModel) {
        id = group.id
        workspaceId = group.workspaceId
        title = group.title
        isPinned = group.isPinned
        sortIndex = group.sortIndex
        createdAt = group.createdAt
        updatedAt = group.updatedAt
    }

    func makeModel() -> WorkspaceTodoGroupModel {
        WorkspaceTodoGroupModel(
            id: id,
            workspaceId: workspaceId,
            title: title,
            isPinned: isPinned,
            sortIndex: sortIndex,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }
}

struct TodoGroupMembershipSnapshot {
    let todoId: String
    let groupId: String?
    let updatedAt: Date

    init(_ todo: WorkspaceTodoModel) {
        todoId = todo.id
        groupId = todo.groupId
        updatedAt = todo.updatedAt
    }

    func undoRecord() -> TodoGroupMembershipUndoRecord {
        TodoGroupMembershipUndoRecord(todoId: todoId, groupId: groupId)
    }
}

@MainActor
enum TodoDeletionUndo {
    enum Failure: LocalizedError {
        case unsaved, changed

        var errorDescription: String? {
            switch self {
            case .unsaved: "Finish saving the current changes first."
            case .changed: "The workspace or its records have changed. Existing data has been kept."
            }
        }
    }

    private static func checkWorkspace(_ owner: String, in context: ModelContext) throws {
        guard !context.hasChanges else { throw Failure.unsaved }
        guard try context.fetchCount(FetchDescriptor<WorkspaceModel>(predicate: #Predicate { $0.id == owner })) == 1 else {
            throw Failure.changed
        }
    }

    static func restore(task: TodoDeletionSnapshot, in context: ModelContext) throws -> String {
        try checkWorkspace(task.workspaceId, in: context)
        let id = task.id, owner = task.workspaceId
        guard try context.fetchCount(FetchDescriptor<WorkspaceTodoModel>(predicate: #Predicate { $0.id == id })) == 0 else {
            throw Failure.changed
        }
        if let groupID = task.groupId {
            guard try context.fetchCount(FetchDescriptor<WorkspaceTodoGroupModel>(predicate: #Predicate {
                $0.id == groupID && $0.workspaceId == owner
            })) == 1 else { throw Failure.changed }
        }
        if let pinID = task.linkedResourceId {
            let matches = try context.fetch(FetchDescriptor<ResourcePinModel>(predicate: #Predicate { $0.id == pinID }))
            guard matches.count == 1, matches[0].isVisible(inWorkspace: owner) else { throw Failure.changed }
        }
        context.insert(task.makeModel())
        try save(context)
        return TodoDeletionUndoPolicy.restorePlan(deletedTodoId: id).successStatus
    }

    static func restore(
        group: TodoGroupDeletionSnapshot, memberships: [TodoGroupMembershipSnapshot],
        fallbackID: String, movedAt: Date, in context: ModelContext
    ) throws -> String {
        try checkWorkspace(group.workspaceId, in: context)
        let id = group.id, owner = group.workspaceId
        guard try context.fetchCount(FetchDescriptor<WorkspaceTodoGroupModel>(predicate: #Predicate { $0.id == id })) == 0 else {
            throw Failure.changed
        }
        let plan = TodoGroupDeletionUndoPolicy.restorePlan(
            deletedGroupId: id, memberships: memberships.map { $0.undoRecord() }
        )
        let originalByID = Dictionary(uniqueKeysWithValues: memberships.map { ($0.todoId, $0) })
        // Fetch a group's tasks once. Never pull later edits or moves back to the old group.
        let candidates = memberships.isEmpty ? [] : try context.fetch(FetchDescriptor<WorkspaceTodoModel>(
            predicate: #Predicate { $0.workspaceId == owner && $0.groupId == fallbackID }
        ))
        var restored = 0
        context.insert(group.makeModel())
        for todo in candidates {
            guard let old = originalByID[todo.id], old.groupId == id, todo.updatedAt == movedAt else { continue }
            todo.groupId = id
            todo.updatedAt = old.updatedAt
            restored += 1
        }
        try save(context)
        return restored == memberships.count ? plan.successStatus : "\(plan.successStatus). Kept later task changes."
    }

    private static func save(_ context: ModelContext) throws {
        do { try context.save() }
        catch {
            context.rollback()
            throw error
        }
    }
}

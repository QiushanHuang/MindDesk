import SwiftData
import XCTest
@testable import MindDesk

@MainActor
final class TodoDeletionUndoTests: XCTestCase {
    private func context() throws -> ModelContext {
        let container = try ModelContainer(
            for: WorkspaceModel.self, WorkspaceTodoGroupModel.self, WorkspaceTodoModel.self, ResourcePinModel.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = ModelContext(container)
        context.autosaveEnabled = false
        context.insert(WorkspaceModel(id: "w", title: "Workspace"))
        context.insert(WorkspaceTodoGroupModel(id: "normal", workspaceId: "w", title: "Default"))
        try context.save()
        return context
    }

    func testRestoresGroupInOneBatchAndKeepsLaterEditsAndMoves() throws {
        let context = try context()
        let stamp = Date(timeIntervalSinceReferenceDate: 10)
        let moved = stamp.addingTimeInterval(10)
        let snapshot = TodoGroupDeletionSnapshot(
            .init(id: "old", workspaceId: "w", title: "Planning")
        )
        let tasks = (0..<256).map { i in
            WorkspaceTodoModel(id: "t\(i)", workspaceId: "w", groupId: "old", title: "Task \(i)", updatedAt: stamp)
        }
        let memberships = tasks.map(TodoGroupMembershipSnapshot.init)
        for task in tasks {
            task.groupId = "normal"
            task.updatedAt = moved
            context.insert(task)
        }
        context.insert(WorkspaceTodoGroupModel(id: "other", workspaceId: "w", title: "Elsewhere"))
        tasks[0].groupId = "other"
        tasks[1].title = "Edited later"
        tasks[1].updatedAt = moved.addingTimeInterval(3)
        try context.save()
        let status = try TodoDeletionUndo.restore(group: snapshot, memberships: memberships, fallbackID: "normal", movedAt: moved, in: context)
        XCTAssertTrue(status.contains("Kept later"))
        XCTAssertEqual(tasks[0].groupId, "other")
        XCTAssertEqual(tasks[1].groupId, "normal")
        XCTAssertEqual(tasks[1].title, "Edited later")
        XCTAssertTrue(tasks.dropFirst(2).allSatisfy { $0.groupId == "old" && $0.updatedAt == stamp })
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<WorkspaceTodoGroupModel>()), 3)
        XCTAssertThrowsError(try TodoDeletionUndo.restore(group: snapshot, memberships: memberships, fallbackID: "normal", movedAt: moved, in: context))
    }

    func testRestoringATaskCannotOverwriteNewRecordsOrCrossOwnership() throws {
        let context = try context()
        let draft = WorkspaceTodoModel(id: "todo", workspaceId: "w", groupId: "normal", title: "Original", linkedResourceId: "file")
        let snapshot = TodoDeletionSnapshot(draft)
        let file = ResourcePinModel(id: "file", workspaceId: "other", title: "Example", targetType: .file,
                                    displayPath: "/Demo/File", lastResolvedPath: "/Demo/File", scope: .workspace)
        context.insert(file)
        try context.save()
        XCTAssertThrowsError(try TodoDeletionUndo.restore(task: snapshot, in: context))
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<WorkspaceTodoModel>()), 0)
        file.workspaceId = "w"
        XCTAssertThrowsError(try TodoDeletionUndo.restore(task: snapshot, in: context))
        XCTAssertTrue(context.hasChanges)
        try context.save()
        XCTAssertEqual(try TodoDeletionUndo.restore(task: snapshot, in: context), "Restored task")
        let restored = try XCTUnwrap(context.fetch(FetchDescriptor<WorkspaceTodoModel>()).first)
        restored.title = "Replacement"
        try context.save()
        XCTAssertThrowsError(try TodoDeletionUndo.restore(task: snapshot, in: context))
        XCTAssertEqual(restored.title, "Replacement")
        let missingOwner = TodoDeletionSnapshot(.init(workspaceId: "missing", title: "Stale"))
        XCTAssertThrowsError(try TodoDeletionUndo.restore(task: missingOwner, in: context))
    }
}

import XCTest
import SwiftData
@testable import MindDesk

@MainActor
final class OrganizationApplyTests: XCTestCase {
    private func context() throws -> ModelContext {
        let container = try ModelContainer(
            for: WorkspaceModel.self, CanvasModel.self, CanvasNodeModel.self, CanvasEdgeModel.self, WorkspaceTodoModel.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        return ModelContext(container)
    }

    func testChangedReferenceOrLinkRejectsPreviewBeforeAnyMutation() throws {
        let context = try context()
        let canvas = CanvasModel(id: "canvas", workspaceId: "w")
        let a = CanvasNodeModel(id: "a", canvasId: canvas.id, title: "Target", nodeType: .note, x: 0, y: 0)
        let b = CanvasNodeModel(id: "b", canvasId: canvas.id, title: "Reference", nodeType: .note, x: 300, y: 0)
        let edge = CanvasEdgeModel(id: "ab", canvasId: canvas.id, sourceNodeId: a.id, targetNodeId: b.id, label: "supports")
        context.insert(canvas); context.insert(a); context.insert(b); context.insert(edge)
        try context.save()
        let selection = OrganizationSelection(canvas: canvas, nodes: [a], contextNodes: [a, b], edges: [edge])
        let request = selection.request(intent: .summarize, scope: .neighbors, instructions: "Use short sentences.")
        edge.label = "contradicts"
        try context.save()
        XCTAssertThrowsError(try OrganizationApplyService.apply(.init(summary: "Old interpretation", groups: [], tasks: []),
            request: request, selection: selection, canvas: canvas, context: context, undoManager: nil))
        XCTAssertEqual(try context.fetch(FetchDescriptor<CanvasNodeModel>()).count, 2)
        edge.label = "supports"
        b.body = "Changed evidence"
        try context.save()
        XCTAssertThrowsError(try OrganizationApplyService.apply(.init(summary: "Old interpretation", groups: [], tasks: []),
            request: request, selection: selection, canvas: canvas, context: context, undoManager: nil))
        XCTAssertEqual(try context.fetch(FetchDescriptor<CanvasNodeModel>()).count, 2)
    }

    func testCustomGuidanceAndFeedbackDoNotBreakValidApply() throws {
        let context = try context()
        let canvas = CanvasModel(workspaceId: "w")
        let node = CanvasNodeModel(canvasId: canvas.id, title: "Source", nodeType: .note, x: 0, y: 0)
        context.insert(canvas); context.insert(node); try context.save()
        let selection = OrganizationSelection(canvas: canvas, nodes: [node])
        let request = selection.request(intent: .summarize, instructions: "In Chinese", feedback: "Shorter",
                                        previous: .init(summary: "Previous text", groups: [], tasks: []))
        try OrganizationApplyService.apply(.init(summary: "简洁摘要", groups: [], tasks: []), request: request,
            selection: selection, canvas: canvas, context: context, undoManager: nil)
        XCTAssertEqual(try context.fetch(FetchDescriptor<CanvasNodeModel>()).count, 2)
    }

    func testSummaryAddsNoteWithoutChangingSourceAndUndoRemovesIt() throws {
        let context = try context()
        let canvas = CanvasModel(workspaceId: "w", title: "Canvas")
        let node = CanvasNodeModel(canvasId: canvas.id, title: "Source", body: "Original", nodeType: .note, x: 20, y: 30)
        context.insert(canvas)
        context.insert(node)
        try context.save()
        let selection = OrganizationSelection(canvas: canvas, nodes: [node])
        let request = selection.request(intent: .summarize)
        let proposal = OrganizationProposal(summary: "A concise summary", groups: [], tasks: [])
        let undo = UndoManager()
        undo.groupsByEvent = false
        undo.beginUndoGrouping()
        let destination = try OrganizationApplyService.apply(proposal, request: request, selection: selection, canvas: canvas, context: context, undoManager: undo)
        XCTAssertNil(destination)
        undo.endUndoGrouping()
        XCTAssertEqual(try context.fetch(FetchDescriptor<CanvasNodeModel>()).count, 2)
        XCTAssertEqual(node.body, "Original")
        undo.undo()
        XCTAssertEqual(try context.fetch(FetchDescriptor<CanvasNodeModel>()).count, 1)
        XCTAssertEqual(node.body, "Original")
    }

    func testStaleOrLockedSelectionCannotApply() throws {
        let context = try context()
        let canvas = CanvasModel(workspaceId: "w", title: "Canvas")
        let node = CanvasNodeModel(canvasId: canvas.id, title: "Before", nodeType: .note, x: 0, y: 0)
        context.insert(canvas)
        context.insert(node)
        try context.save()
        let selection = OrganizationSelection(canvas: canvas, nodes: [node])
        node.title = "After"
        try context.save()
        let request = selection.request(intent: .summarize)
        XCTAssertThrowsError(try OrganizationApplyService.apply(
            OrganizationProposal(summary: "Old", groups: [], tasks: []), request: request,
            selection: selection, canvas: canvas, context: context, undoManager: nil
        ))
        XCTAssertEqual(try context.fetch(FetchDescriptor<CanvasNodeModel>()).count, 1)
    }

    func testGroupingAndUndoRestorePositionsAndParentWithoutTouchingOtherCards() throws {
        let context = try context()
        let canvas = CanvasModel(workspaceId: "w")
        let first = CanvasNodeModel(id: "first", canvasId: canvas.id, title: "One", nodeType: .note, x: 10, y: 20)
        let other = CanvasNodeModel(id: "other", canvasId: canvas.id, title: "Other", nodeType: .note, x: 500, y: 600, locked: true)
        context.insert(canvas); context.insert(first); context.insert(other)
        try context.save()
        let selection = OrganizationSelection(canvas: canvas, nodes: [first, other])
        XCTAssertEqual(selection.cards.count, 1)
        let proposal = OrganizationProposal(summary: "", groups: [.init(name: "Ideas", cardIDs: ["first"])], tasks: [])
        let undo = UndoManager(); undo.groupsByEvent = false
        undo.beginUndoGrouping()
        try OrganizationApplyService.apply(proposal, request: selection.request(intent: .classify), selection: selection,
                                           canvas: canvas, context: context, undoManager: undo)
        undo.endUndoGrouping()
        XCTAssertNotNil(first.parentNodeId)
        XCTAssertEqual(other.x, 500)
        undo.undo()
        XCTAssertNil(first.parentNodeId)
        XCTAssertEqual(first.x, 10)
        XCTAssertEqual(first.y, 20)
        XCTAssertEqual(try context.fetch(FetchDescriptor<CanvasNodeModel>()).count, 2)
    }

    func testTaskCreationRetainsSourcesAndUndoRemovesOnlyCreatedTasks() throws {
        let context = try context()
        let canvas = CanvasModel(workspaceId: "w")
        let source = CanvasNodeModel(id: "source", canvasId: canvas.id, title: "Meeting", nodeType: .note, x: 0, y: 0)
        let existing = WorkspaceTodoModel(workspaceId: "w", title: "Keep me")
        context.insert(canvas); context.insert(source); context.insert(existing)
        try context.save()
        let selection = OrganizationSelection(canvas: canvas, nodes: [source])
        let undo = UndoManager(); undo.groupsByEvent = false
        undo.beginUndoGrouping()
        try OrganizationApplyService.apply(
            .init(summary: "", groups: [], tasks: [.init(title: "Follow up", details: "Call tomorrow", sourceCardIDs: [source.id])]),
            request: selection.request(intent: .extractTasks), selection: selection,
            canvas: canvas, context: context, undoManager: undo
        )
        undo.endUndoGrouping()
        let tasks = try context.fetch(FetchDescriptor<WorkspaceTodoModel>())
        XCTAssertEqual(tasks.count, 2)
        XCTAssertTrue(tasks.first { $0.title == "Follow up" }?.details.contains("Meeting") == true)
        undo.undo()
        XCTAssertEqual(try context.fetch(FetchDescriptor<WorkspaceTodoModel>()).map(\.title), ["Keep me"])
    }

    func testTaskOrderAppendsWithinWorkspaceAndUndoPreservesSubsequentEdits() throws {
        let context = try context()
        let canvas = CanvasModel(workspaceId: "w")
        let source = CanvasNodeModel(id: "source", canvasId: canvas.id, title: "", nodeType: .note, x: 0, y: 0)
        context.insert(canvas)
        context.insert(source)
        context.insert(WorkspaceTodoModel(workspaceId: "w", title: "Existing", sortIndex: 8))
        context.insert(WorkspaceTodoModel(workspaceId: "other", title: "Other workspace", sortIndex: 900))
        try context.save()
        let selection = OrganizationSelection(canvas: canvas, nodes: [source])
        let undo = UndoManager()
        undo.groupsByEvent = false
        undo.beginUndoGrouping()
        var warning: String?
        let tasks = ["Task B", "Task A"].map { OrganizationTask(title: $0, details: "", sourceCardIDs: ["source"]) }
        let destination = try OrganizationApplyService.apply(
            .init(summary: "", groups: [], tasks: tasks), request: selection.request(intent: .extractTasks),
            selection: selection, canvas: canvas, context: context, undoManager: undo, onUndoError: { warning = $0 }
        )
        undo.endUndoGrouping()
        let created = try context.fetch(FetchDescriptor<WorkspaceTodoModel>(sortBy: [SortDescriptor(\.sortIndex)]))
            .filter { $0.title.hasPrefix("Task") }
        XCTAssertEqual(created.map(\.sortIndex), [9, 10])
        XCTAssertEqual(created.map(\.title), ["Task B", "Task A"])
        let first = try XCTUnwrap(created.first)
        XCTAssertEqual(destination, first.id)
        XCTAssertEqual(first.details, "Source cards: Untitled card")
        let custom = WorkspaceTodoGroupModel(workspaceId: "w", title: "Reading")
        let inbox = WorkspaceTodoGroupModel(workspaceId: "w", title: "Default")
        let board = TodoBoardProjection(groups: [custom, inbox], todos: created, resources: [],
                                        selectedID: custom.id, defaultID: inbox.id, showsDone: false,
                                        targetTaskID: destination)
        XCTAssertEqual(board.groups.selected?.id, inbox.id)
        XCTAssertEqual(board.open.map(\.id), created.map(\.id))
        XCTAssertEqual(board.target?.id, first.id)
        XCTAssertNil(first.groupId)
        first.title = "Updated later"
        try context.save()
        undo.undo()
        XCTAssertNotNil(warning)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<WorkspaceTodoModel>()), 4)
        XCTAssertFalse(context.hasChanges)
    }

    func testUndoDoesNotDeleteASummaryNowLinkedToAnotherCard() throws {
        let context = try context()
        let canvas = CanvasModel(workspaceId: "w")
        let source = CanvasNodeModel(canvasId: canvas.id, title: "A", nodeType: .note, x: 0, y: 0)
        context.insert(canvas)
        context.insert(source)
        try context.save()
        let selection = OrganizationSelection(canvas: canvas, nodes: [source])
        let undo = UndoManager()
        undo.groupsByEvent = false
        undo.beginUndoGrouping()
        var warning: String?
        try OrganizationApplyService.apply(
            .init(summary: "Summary", groups: [], tasks: []), request: selection.request(intent: .summarize),
            selection: selection, canvas: canvas, context: context, undoManager: undo, onUndoError: { warning = $0 }
        )
        undo.endUndoGrouping()
        let summary = try XCTUnwrap(context.fetch(FetchDescriptor<CanvasNodeModel>()).first { $0.id != source.id })
        context.insert(CanvasEdgeModel(canvasId: canvas.id, sourceNodeId: source.id, targetNodeId: summary.id))
        try context.save()
        undo.undo()
        XCTAssertNotNil(warning)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<CanvasNodeModel>()), 2)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<CanvasEdgeModel>()), 1)
        XCTAssertFalse(context.hasChanges)
    }

    func testUndoAfterMovingAndRestoringASummaryIgnoresTimestampOnly() throws {
        let context = try context()
        let canvas = CanvasModel(workspaceId: "w")
        let source = CanvasNodeModel(canvasId: canvas.id, title: "A", nodeType: .note, x: 0, y: 0)
        context.insert(canvas)
        context.insert(source)
        try context.save()
        let selection = OrganizationSelection(canvas: canvas, nodes: [source])
        let undo = UndoManager()
        undo.groupsByEvent = false
        undo.beginUndoGrouping()
        var warning: String?
        try OrganizationApplyService.apply(
            .init(summary: "Summary", groups: [], tasks: []), request: selection.request(intent: .summarize),
            selection: selection, canvas: canvas, context: context, undoManager: undo, onUndoError: { warning = $0 }
        )
        undo.endUndoGrouping()
        let summary = try XCTUnwrap(context.fetch(FetchDescriptor<CanvasNodeModel>()).first { $0.id != source.id })
        let original = CanvasNodeDragStart(x: summary.x, y: summary.y, parentNodeId: summary.parentNodeId)
        let changes = CanvasLayoutChanges(nodes: [summary.id: original], bends: [])
        let originalDate = summary.updatedAt
        summary.x += 100
        summary.updatedAt = .now
        try context.save()
        let canvasID = canvas.id
        // Keep the SwiftData context on its original actor. Some SDKs import
        // the UndoManager callback's target parameter as task-isolated.
        let restoreMove: @MainActor () -> Void = {
            do {
                _ = try changes.restore(in: context, canvasID: canvasID)
                try context.save()
            } catch { XCTFail(error.localizedDescription) }
        }
        undo.beginUndoGrouping()
        undo.registerUndo(withTarget: context) { _ in
            MainActor.assumeIsolated { restoreMove() }
        }
        undo.endUndoGrouping()
        undo.undo()
        XCTAssertEqual(summary.x, original.x)
        XCTAssertNotEqual(summary.updatedAt, originalDate)
        undo.undo()
        XCTAssertNil(warning)
        XCTAssertEqual(try context.fetch(FetchDescriptor<CanvasNodeModel>()).map(\.id), [source.id])
    }
}

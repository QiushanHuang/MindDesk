import SwiftData
import XCTest
@testable import MindDesk

@MainActor
final class OrganizationLinkedContentTests: XCTestCase {
    private func makeContext() throws -> ModelContext {
        let container = try ModelContainer(
            for: WorkspaceModel.self, CanvasModel.self, CanvasNodeModel.self, CanvasEdgeModel.self,
            ResourcePinModel.self, SnippetModel.self, WorkspaceTodoModel.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        return ModelContext(container)
    }

    private func resource(_ id: String, workspace: String? = nil, note: String = "Current note") -> ResourcePinModel {
        ResourcePinModel(id: id, workspaceId: workspace, title: "Current source", targetType: .file,
                         displayPath: "/Private/Display/secret.pdf", lastResolvedPath: "/Private/Actual/secret.pdf",
                         note: note, scope: workspace == nil ? .global : .workspace,
                         originalName: "Current.pdf", customName: "Renamed")
    }

    private func card(_ id: String, kind: CanvasNodeKind = .resource, objectType: String? = "resourcePin",
                      objectID: String? = "r") -> CanvasNodeModel {
        CanvasNodeModel(id: id, canvasId: "c", title: "Old card title", body: "Deleted old note",
                        nodeType: kind, objectType: objectType, objectId: objectID, x: 0, y: 0)
    }

    func testResourceRequestAndTaskCitationsUseCurrentNameAndRespectClearedNotes() throws {
        let context = try makeContext()
        let canvas = CanvasModel(id: "c", workspaceId: "w")
        let pin = resource("r", workspace: "w", note: "")
        let target = card("a")
        context.insert(canvas)
        context.insert(pin)
        context.insert(target)
        try context.save()
        let selection = OrganizationSelection(canvas: canvas, nodes: [target])
        let request = selection.request(intent: .extractTasks)
        let inspected = OrganizationPreviewSession().inspection(for: request).request
        XCTAssertEqual(inspected.cards.first?.title, pin.displayName)
        XCTAssertEqual(inspected.cards.first?.body, "")
        let json = String(decoding: try JSONEncoder().encode(inspected), as: UTF8.self)
        XCTAssertFalse(json.contains("Deleted old note"))
        XCTAssertFalse(json.contains("Private"))
        XCTAssertFalse(json.contains("secret.pdf"))
        let task = OrganizationTask(title: "Plan", details: "", sourceCardIDs: [target.id])
        try OrganizationApplyService.apply(.init(summary: "", groups: [], tasks: [task]), request: request,
                                           selection: selection, canvas: canvas, context: context, undoManager: nil)
        XCTAssertEqual(try context.fetch(FetchDescriptor<WorkspaceTodoModel>()).first?.details, "Source cards: \(pin.displayName)")
        XCTAssertEqual(target.body, "Deleted old note", "Reading the reference must not rewrite the node")
    }

    func testUnresolvedOrPrivateReferencesNeverUseOldTextAndOnlyBlockTheirOwnScope() throws {
        let context = try makeContext()
        let canvas = CanvasModel(id: "c", workspaceId: "w")
        let target = card("a", kind: .note, objectType: nil, objectID: nil)
        target.body = "Selected text"
        let inaccessible = resource("r", workspace: "other", note: "Private resource")
        let neighbor = card("b")
        let edge = CanvasEdgeModel(canvasId: "c", sourceNodeId: "a", targetNodeId: "b")
        context.insert(canvas)
        context.insert(target)
        context.insert(inaccessible)
        context.insert(neighbor)
        context.insert(edge)
        try context.save()
        for objectID in ["r", "missing", nil] {
            neighbor.objectId = objectID
            try context.save()
            let selection = OrganizationSelection(canvas: canvas, nodes: [target], contextNodes: [target, neighbor], edges: [edge])
            let basic = selection.request(intent: .summarize)
            let neighbors = selection.request(intent: .summarize, scope: .neighbors)
            XCTAssertNoThrow(try basic.validate())
            XCTAssertThrowsError(try neighbors.validate())
            let encoded = String(decoding: try JSONEncoder().encode(neighbors), as: UTF8.self)
            XCTAssertFalse(encoded.contains("Deleted old note"))
            XCTAssertFalse(encoded.contains("Private resource"))
            let direct = OrganizationSelection(canvas: canvas, nodes: [neighbor]).request(intent: .summarize)
            XCTAssertThrowsError(try direct.validate())
            XCTAssertNotEqual(direct.cards.first?.body, neighbor.body)
        }
    }

    func testSnippetAndWorkspaceCardsUseOnlyTheDetailsShownOnTheCanvas() throws {
        let context = try makeContext()
        let canvas = CanvasModel(id: "c", workspaceId: "w")
        let snippet = SnippetModel(id: "cmd", workspaceId: "w", title: "Library command", kind: .command,
                                   body: "PRIVATE COMMAND BODY", details: "Library details", scope: .workspace)
        let linked = WorkspaceModel(id: "other", title: "Current workspace", details: "Private project description")
        let command = card("a", kind: .snippet, objectType: "snippet", objectID: "cmd")
        let workspace = card("b", kind: .snippet, objectType: "workspace", objectID: "other")
        command.body = "Canvas command description"
        workspace.body = "Canvas workspace description"
        context.insert(canvas)
        context.insert(snippet)
        context.insert(linked)
        context.insert(command)
        context.insert(workspace)
        try context.save()
        let selection = OrganizationSelection(canvas: canvas, nodes: [command, workspace])
        let request = selection.request(intent: .summarize)
        XCTAssertNoThrow(try request.validate())
        XCTAssertEqual(request.cards.map(\.title), [command.title, workspace.title])
        XCTAssertEqual(request.cards.map(\.body), [command.body, workspace.body])
        let json = String(decoding: try JSONEncoder().encode(request), as: UTF8.self)
        XCTAssertFalse(json.contains(snippet.body))
        XCTAssertFalse(json.contains(snippet.details))
        XCTAssertFalse(json.contains(linked.details))
        snippet.workspaceId = "other"
        try context.save()
        let unavailable = OrganizationSelection(canvas: canvas, nodes: [command]).request(intent: .summarize)
        XCTAssertThrowsError(try unavailable.validate())
        XCTAssertNotEqual(unavailable.cards.first?.body, command.body)
    }

    func testClearingResourceNoteInAnotherContextBlocksSendRevisionAndApply() throws {
        let context = try makeContext()
        let canvas = CanvasModel(id: "c", workspaceId: "w")
        let pin = resource("r")
        let target = card("a")
        context.insert(canvas)
        context.insert(pin)
        context.insert(target)
        try context.save()
        let selection = OrganizationSelection(canvas: canvas, nodes: [target])
        let request = selection.request(intent: .summarize)
        let proposal = OrganizationProposal(summary: "Draft", groups: [], tasks: [])
        let revision = selection.request(intent: .summarize, feedback: "Shorten", previous: proposal)
        try selection.validateCurrent(request, in: context)
        try selection.validateCurrent(revision, in: context)
        let other = ModelContext(context.container)
        let changed = try XCTUnwrap(other.fetch(FetchDescriptor<ResourcePinModel>()).first)
        changed.note = ""
        try other.save()
        let reopened = OrganizationSelection(canvas: canvas, nodes: [target]).request(intent: .summarize)
        XCTAssertEqual(reopened.cards.first?.body, "")
        XCTAssertThrowsError(try selection.validateCurrent(request, in: context))
        XCTAssertThrowsError(try selection.validateCurrent(revision, in: context))
        XCTAssertThrowsError(try OrganizationApplyService.apply(proposal, request: request, selection: selection,
                                                                canvas: canvas, context: context, undoManager: nil))
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<CanvasNodeModel>()), 1)
    }

    func testChangingLinkedNeighborInvalidatesOnlyTheScopeThatIncludesIt() throws {
        let context = try makeContext()
        let canvas = CanvasModel(id: "c", workspaceId: "w")
        let target = card("a", kind: .note, objectType: nil, objectID: nil)
        let neighbor = card("b")
        let pin = resource("r")
        let edge = CanvasEdgeModel(canvasId: "c", sourceNodeId: "a", targetNodeId: "b")
        context.insert(canvas)
        context.insert(target)
        context.insert(neighbor)
        context.insert(pin)
        context.insert(edge)
        try context.save()
        let selection = OrganizationSelection(canvas: canvas, nodes: [target], contextNodes: [target, neighbor], edges: [edge])
        let selected = selection.request(intent: .summarize)
        let expanded = selection.request(intent: .summarize, scope: .neighbors)
        XCTAssertEqual(expanded.referenceCards.first?.body, "Current note")
        XCTAssertEqual(expanded.referenceCards.first?.title, pin.displayName)
        try selection.validateCurrent(expanded, in: context)
        pin.customName = "New reference name"
        try selection.validateCurrent(selected, in: context)
        XCTAssertThrowsError(try selection.validateCurrent(expanded, in: context))
        try context.save()
        let proposal = OrganizationProposal(summary: "Draft", groups: [], tasks: [])
        XCTAssertThrowsError(try selection.validateCurrent(expanded, in: context))
        XCTAssertThrowsError(try OrganizationApplyService.apply(proposal, request: expanded, selection: selection,
                                                                canvas: canvas, context: context, undoManager: nil))
        try selection.validateCurrent(selected, in: context)
        try OrganizationApplyService.apply(proposal, request: selected, selection: selection,
                                           canvas: canvas, context: context, undoManager: nil)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<CanvasNodeModel>()), 3)
    }
}

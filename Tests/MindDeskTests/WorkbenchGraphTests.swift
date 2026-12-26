import MindDeskCore
import SwiftData
import XCTest
@testable import MindDesk

@MainActor
final class WorkbenchGraphTests: XCTestCase {
    private func fixture() throws -> ModelContext {
        let container = try ModelContainer(
            for: WorkspaceModel.self, ResourcePinModel.self, SnippetModel.self, WorkspaceTodoModel.self,
            WorkspaceTodoGroupModel.self, CanvasModel.self, CanvasNodeModel.self, CanvasEdgeModel.self, FinderAliasRecordModel.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = ModelContext(container)
        context.autosaveEnabled = false
        for workspaceID in ["a", "b"] {
            context.insert(WorkspaceModel(id: workspaceID, title: workspaceID))
        }
        for id in ["a", "b", "paired"] {
            let canvas = CanvasModel(id: id, workspaceId: id == "paired" ? "a" : id)
            if id == "paired" { canvas.workweftBridgeState = Data([42]) }
            context.insert(canvas)
            context.insert(CanvasNodeModel(id: "\(id)-note", canvasId: id, title: "Text", nodeType: .note, x: 5, y: 8))
            context.insert(CanvasNodeModel(id: "\(id)-pin", canvasId: id, title: "Pin", nodeType: .resource,
                                           objectType: "resourcePin", objectId: "shared", x: 20, y: 80))
            context.insert(CanvasNodeModel(id: "\(id)-web", canvasId: id, title: "Site", nodeType: .snippet,
                                           objectType: "webURL", objectId: "https://example.org/", x: 200, y: 80))
            context.insert(CanvasEdgeModel(id: "\(id)-edge", canvasId: id, sourceNodeId: "\(id)-pin", targetNodeId: "\(id)-note"))
        }
        try context.save()
        return context
    }

    func testViewportQueriesAreNarrowWhileDestructiveReadsIncludeAllReferences() throws {
        let context = try fixture()
        let canvases = try context.fetch(FetchDescriptor<CanvasModel>())
        XCTAssertEqual(CanvasRecordScope.nativeIDs(in: canvases, workspaceIDs: ["a"]), ["a"])
        for ids in [[], ["a"], ["a", "b"]] as [[String]] {
            let nodes = try context.fetch(CanvasRecordScope.nodes(in: ids))
            let edges = try context.fetch(CanvasRecordScope.edges(in: ids))
            let pins = try context.fetch(CanvasRecordScope.resourceNodes(in: ids))
            XCTAssertEqual(Set(nodes.map(\.canvasId)), Set(ids))
            XCTAssertEqual(nodes.count, ids.count * 3)
            XCTAssertEqual(edges.count, ids.count)
            XCTAssertEqual(pins.count, ids.count)
            XCTAssertTrue(pins.allSatisfy { $0.objectType == "resourcePin" })
        }
        XCTAssertEqual(try context.fetch(CanvasRecordScope.resourceNodes(in: nil)).count, 3)
        let searchable = try context.fetch(CanvasRecordScope.searchableNodes)
        XCTAssertEqual(searchable.count, 6)
        let workspaces = try context.fetch(FetchDescriptor<WorkspaceModel>())
        let web = QuickOpenWebCardRecordPolicy.records(workspaces: workspaces, canvases: canvases, nodes: searchable)
        XCTAssertEqual(Set(web.map(\.id)), ["webCard:a-web", "webCard:b-web"])
        let graph = try WorkbenchGraph(context: context)
        let cleanup = CleanupPlan.deletingResource(
            resourceId: "shared", index: graph.resourceIndex(canvases: canvases, todos: [], snippets: [])
        )
        XCTAssertEqual(cleanup.canvasNodeIdsToDelete, ["a-pin", "b-pin", "paired-pin"])
        XCTAssertEqual(cleanup.canvasEdgeIdsToDelete, ["a-edge", "b-edge", "paired-edge"])
    }

    func testOverviewOnlyUsesNativeContentAndStopsAtUnsafeCoordinates() throws {
        let context = try fixture()
        let workspace = try XCTUnwrap(try context.fetch(FetchDescriptor<WorkspaceModel>()).first { $0.id == "a" })
        let canvases = try context.fetch(FetchDescriptor<CanvasModel>())
        let graph = try WorkbenchGraph(context: context)
        let brief = WorkspaceReentryBriefMapper.brief(
            for: workspace, resources: [], snippets: [], todos: [], canvases: canvases,
            nodes: graph.nodes, edges: graph.edges, now: .now
        )
        XCTAssertEqual(brief.canvasSummary.cardCount, 3)
        XCTAssertEqual(brief.canvasSummary.validLinkCount, 1)
        let image = try XCTUnwrap(WorkspaceMapThumbnail(brief: brief, canvases: canvases, nodes: graph.nodes, edges: graph.edges))
        XCTAssertEqual(image.cards.count, 3)
        XCTAssertEqual(image.links.count, 1)
        XCTAssertNil(WorkspaceMapThumbnail(brief: brief, canvases: canvases + [CanvasModel(workspaceId: "a")],
                                            nodes: graph.nodes, edges: graph.edges))
        let node = try XCTUnwrap(graph.nodes.first { $0.canvasId == "a" })
        node.x = .infinity
        XCTAssertNil(WorkspaceMapThumbnail(brief: brief, canvases: canvases, nodes: graph.nodes, edges: graph.edges))
    }

    func testDeletionScopeMustBeReconfirmedAfterEqualCountRetargetOrNewReferences() throws {
        let context = try fixture()
        let graph = try WorkbenchGraph(context: context)
        let workspace = try XCTUnwrap(try context.fetch(FetchDescriptor<WorkspaceModel>()).first { $0.id == "a" })
        let canvases = try context.fetch(FetchDescriptor<CanvasModel>())
        let shared = ResourcePinModel(id: "shared", title: "File", targetType: .file, displayPath: "/Demo/File",
                                      lastResolvedPath: "/Demo/File", scope: .global)
        let index = graph.resourceIndex(canvases: canvases, todos: [], snippets: [])
        let removal = ResourceRemovalRequest(resource: shared, cleanup: .deletingResource(resourceId: shared.id, index: index))
        XCTAssertTrue(removal.isCurrent(resource: shared, index: index))
        let task = WorkspaceTodoModel(workspaceId: "a", title: "New link", linkedResourceId: shared.id)
        XCTAssertFalse(removal.isCurrent(resource: shared, index: graph.resourceIndex(canvases: canvases, todos: [task], snippets: [])))
        shared.displayPath = "/Demo/Replacement"
        XCTAssertFalse(removal.isCurrent(resource: shared, index: index))
        let first = WorkspaceRemovalRequest(workspace: workspace, graph: graph, canvases: canvases, resources: [shared],
                                            snippets: [], todos: [task], groups: [])
        let next = WorkspaceRemovalRequest(workspace: workspace, graph: graph, canvases: canvases, resources: [shared],
                                           snippets: [], todos: [.init(workspaceId: "a", title: "Later")], groups: [])
        XCTAssertNotEqual(first, next)
        XCTAssertEqual(first.message, next.message)
        XCTAssertTrue(first.canvasIDs.contains("paired"))
        XCTAssertFalse(first.canvasIDs.contains("b"))
        XCTAssertTrue(first.resourceIDs.isEmpty)
    }

    func testOverviewDetailsKeepPriorityAndRejectStaleOrCrossWorkspaceData() throws {
        let a = WorkspaceModel(id: "a", title: "A")
        let first = WorkspaceTodoModel(id: "first", workspaceId: a.id, title: "First", isPinned: true)
        let second = WorkspaceTodoModel(id: "second", workspaceId: a.id, title: "Second")
        let snippet = SnippetModel(id: "text", workspaceId: a.id, title: "Text", kind: .prompt, body: "Body", scope: .workspace)
        let brief = WorkspaceReentryBriefMapper.brief(for: a, resources: [], snippets: [snippet],
            todos: [second, first], canvases: [], nodes: [], edges: [], now: .now)
        let items = WorkspaceOverviewItems(brief: brief, todos: [second, first], resources: [], snippets: [snippet])
        XCTAssertEqual(items.tasks.map(\.id), brief.nextTaskIds)
        XCTAssertEqual(items.snippets.map(\.id), [snippet.id])
        snippet.workspaceId = "b"
        first.isCompleted = true
        second.workspaceId = "b"
        let stale = WorkspaceOverviewItems(brief: brief, todos: [second, first], resources: [], snippets: [snippet])
        XCTAssertTrue(stale.tasks.isEmpty)
        XCTAssertTrue(stale.snippets.isEmpty)
    }

    func testGridUsesAvailableWidthAndDoesNotLeaveAnOrphanFourthCard() {
        XCTAssertEqual(HomeGridLayout.columns(count: 4, width: 800, minimum: 232), 2)
        XCTAssertEqual(HomeGridLayout.columns(count: 6, width: 800, minimum: 232), 3)
        XCTAssertEqual(HomeGridLayout.columns(count: 2, width: 380, minimum: 232), 1)
        XCTAssertEqual(HomeGridLayout.columns(count: 1, width: 1000, minimum: 232), 1)
        XCTAssertEqual(HomeGridLayout.columns(count: 5, width: .infinity, minimum: 232), 1)
    }
}

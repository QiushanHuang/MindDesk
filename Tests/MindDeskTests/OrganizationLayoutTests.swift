import MindDeskCore
import SwiftData
import XCTest
@testable import MindDesk

@MainActor
final class OrganizationLayoutTests: XCTestCase {
    private func board(count: Int) throws -> (ModelContext, CanvasModel, [CanvasNodeModel]) {
        let container = try ModelContainer(
            for: CanvasModel.self, CanvasNodeModel.self, CanvasEdgeModel.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = ModelContext(container)
        let canvas = CanvasModel(id: "c", workspaceId: "w")
        context.insert(canvas)
        let nodes = (0..<count).map { index in
            let node = CanvasNodeModel(id: "n-\(index)", canvasId: canvas.id, title: "Card \(index)",
                                       nodeType: .note, x: 0, y: 0, width: 84, height: 96)
            context.insert(node)
            return node
        }
        try context.save()
        return (context, canvas, nodes)
    }

    func testHundredLegacyNotesFitOneFrameWithoutOverlapAtRenderedSizes() throws {
        let (context, canvas, nodes) = try board(count: 100)
        let selection = OrganizationSelection(canvas: canvas, nodes: nodes)
        let group = OrganizationGroup(name: "All", cardIDs: nodes.map(\.id))
        try OrganizationApplyService.apply(.init(summary: "", groups: [group], tasks: []),
                                           request: selection.request(intent: .arrange), selection: selection,
                                           canvas: canvas, context: context, undoManager: nil)
        let frame = try XCTUnwrap(context.fetch(FetchDescriptor<CanvasNodeModel>()).first { $0.nodeType == .groupFrame })
        let bounds = renderedRect(frame)
        XCTAssertEqual(frame.width, bounds.width)
        XCTAssertEqual(frame.height, bounds.height)
        XCTAssertLessThanOrEqual(frame.height, CanvasNodeSizePolicy.maximumDimension)
        XCTAssertGreaterThanOrEqual(frame.x, CanvasNodeMetrics.noteMinWidth + 80)
        var rects: [CGRect] = []
        for node in nodes {
            let rect = renderedRect(node)
            XCTAssertTrue(bounds.contains(rect))
            XCTAssertFalse(rects.contains(where: { $0.intersects(rect) }), "Visible note cards must never overlap")
            rects.append(rect)
        }
    }

    func testImpossibleSecondGroupIsRejectedBeforeCreatingOrMovingAnything() throws {
        let (context, canvas, nodes) = try board(count: 2)
        nodes[1].width = CanvasNodeSizePolicy.maximumDimension
        try context.save()
        let selection = OrganizationSelection(canvas: canvas, nodes: nodes)
        let groups = nodes.map { OrganizationGroup(name: $0.title, cardIDs: [$0.id]) }
        XCTAssertThrowsError(try OrganizationApplyService.apply(.init(summary: "", groups: groups, tasks: []),
            request: selection.request(intent: .classify), selection: selection, canvas: canvas,
            context: context, undoManager: nil)) { error in
                XCTAssertTrue(error.localizedDescription.contains("smaller"))
        }
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<CanvasNodeModel>()), 2)
        XCTAssertTrue(nodes.allSatisfy { $0.parentNodeId == nil && $0.x == 0 && $0.y == 0 })
        XCTAssertFalse(context.hasChanges)
    }

    func testActualEditsBlockUndoEvenWithoutTimestampChanges() throws {
        let mutations: [(CanvasNodeModel) -> Void] = [
            { $0.styleRaw = "changed" }, { $0.accentColorRaw = "red" }, { $0.collapsed.toggle() },
            { $0.locked.toggle() }, { $0.parentNodeId = "other" }, { $0.body = "Edited" },
            { $0.x += 2 }, { $0.height += 2 }, { $0.zIndex += 1 }
        ]
        for change in mutations {
            let (context, canvas, nodes) = try board(count: 1)
            let selection = OrganizationSelection(canvas: canvas, nodes: nodes)
            let undo = UndoManager()
            undo.groupsByEvent = false
            undo.beginUndoGrouping()
            var warning: String?
            try OrganizationApplyService.apply(.init(summary: "Summary", groups: [], tasks: []),
                request: selection.request(intent: .summarize), selection: selection,
                canvas: canvas, context: context, undoManager: undo, onUndoError: { warning = $0 })
            undo.endUndoGrouping()
            let summary = try XCTUnwrap(context.fetch(FetchDescriptor<CanvasNodeModel>()).first { $0.id != nodes[0].id })
            change(summary)
            try context.save()
            undo.undo()
            XCTAssertNotNil(warning)
            XCTAssertEqual(try context.fetchCount(FetchDescriptor<CanvasNodeModel>()), 2)
        }
    }

    private func renderedRect(_ node: CanvasNodeModel) -> CGRect {
        let size = CanvasNodeMetrics.committedSize(for: node)
        return .init(x: node.x, y: node.y, width: size.width, height: size.height)
    }
}

import XCTest
@testable import MindDeskCore

final class CanvasGroupedLayoutTests: XCTestCase {
    func testArrangePreservesNestedFrameOffsets() {
        let nodes = [
            CanvasLayoutNode(id: "outer", x: 500, y: 300, width: 600, height: 500),
            CanvasLayoutNode(id: "inner", x: 540, y: 350, width: 300, height: 250),
            CanvasLayoutNode(id: "card", x: 560, y: 400, width: 100, height: 80)
        ]
        let result = CanvasLayoutEngine.arrangeGroups(nodes, frameIDs: ["outer", "inner"], parents: [:], lockedIDs: [], edges: [])
        XCTAssertEqual(result[1].x - result[0].x, 40)
        XCTAssertEqual(result[2].y - result[0].y, 100)
        XCTAssertEqual(result[0].x, 0)
    }

    func testLockedChildKeepsEntireLinkedGroupFixed() {
        let nodes = [
            CanvasLayoutNode(id: "frame", x: 500, y: 300, width: 300, height: 250),
            CanvasLayoutNode(id: "card", x: 900, y: 400, width: 100, height: 80)
        ]
        XCTAssertEqual(CanvasLayoutEngine.arrangeGroups(nodes, frameIDs: ["frame"], parents: ["card": "frame"], lockedIDs: ["card"], edges: []), nodes)
    }

    func testWideLayerPreservesEdgeReadinessOrderAndMergesDifferentDepths() {
        let nodes = (0...1_025).map {
            CanvasLayoutNode(id: String($0), x: 0, y: 0, width: 110, height: 88)
        }
        let branches = (1...1_024).reversed().map {
            CanvasLayoutEdge(sourceNodeId: "0", targetNodeId: String($0))
        }
        let result = CanvasLayoutEngine.autoArrange(nodes, edges: branches + [
            .init(sourceNodeId: "0", targetNodeId: "1025"),
            .init(sourceNodeId: "1", targetNodeId: "1025"),
            .init(sourceNodeId: "1", targetNodeId: "1025")
        ])
        XCTAssertEqual(result.map(\.id), nodes.map(\.id))
        XCTAssertEqual(result[1_024].y, 0)
        XCTAssertEqual(result[1].y, 1_023 * (88 + 56))
        XCTAssertEqual(result[1_025].x, 2 * (110 + 96))
    }

    func testCyclesKeepDocumentOrderFallbackAndCyclicParentsDoNotMove() {
        let nodes = (0...3).map {
            CanvasLayoutNode(id: String($0), x: 500, y: 200, width: 100, height: 80)
        }
        let edges = [
            CanvasLayoutEdge(sourceNodeId: "0", targetNodeId: "1"),
            CanvasLayoutEdge(sourceNodeId: "1", targetNodeId: "2"),
            CanvasLayoutEdge(sourceNodeId: "2", targetNodeId: "1"),
            CanvasLayoutEdge(sourceNodeId: "2", targetNodeId: "3")
        ]
        let result = CanvasLayoutEngine.autoArrange(nodes, edges: edges)
        XCTAssertEqual(result.map(\.x), [0, 196, 392, 588])
        let cyclic = CanvasLayoutEngine.arrangeGroups(nodes, frameIDs: ["1", "2"],
            parents: ["0": "1", "1": "2", "2": "1"], lockedIDs: [], edges: edges)
        XCTAssertEqual(cyclic, nodes)
    }

    func testGridLimitsUnusedColumnsAndHonorsEachRowsTallestCard() {
        let nodes = [
            CanvasLayoutNode(id: "a", x: 0, y: 0, width: 80, height: 135),
            CanvasLayoutNode(id: "b", x: 0, y: 0, width: 30, height: 20),
            CanvasLayoutNode(id: "c", x: 0, y: 0, width: 120, height: 55)
        ]
        let row = CanvasLayoutEngine.autoArrange(nodes, columns: Int.max, spacing: 10)
        XCTAssertEqual(row.map(\.x), [0, 90, 130])
        let grid = CanvasLayoutEngine.autoArrange(nodes, columns: 2, spacing: 10)
        XCTAssertEqual(grid.map(\.x), [0, 130, 0])
        XCTAssertEqual(grid.map(\.y), [0, 0, 145])
        XCTAssertEqual(CanvasLayoutEngine.autoArrange([], columns: Int.max), [])
    }
}

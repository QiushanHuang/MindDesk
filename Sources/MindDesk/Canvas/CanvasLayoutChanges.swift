import Foundation
import MindDeskCore
import SwiftData

struct CanvasNodeDragStart: Sendable {
    let x: Double
    let y: Double
    let parentNodeId: String?
}

struct CanvasEdgeControlPointSnapshot: Sendable {
    let id: String
    let x: Double
    let y: Double
}

/// Store only values that changed, so a single Undo entry never holds a board,
/// the view's gesture state, or a collection of live SwiftData models.
struct CanvasLayoutChanges: Sendable {
    let nodes: [String: CanvasNodeDragStart]
    let bends: [CanvasEdgeControlPointSnapshot]

    var isEmpty: Bool { nodes.isEmpty && bends.isEmpty }

    @MainActor
    static func apply(
        _ layout: [CanvasLayoutNode],
        to snapshot: CanvasRenderSnapshot,
        moveSharedBends: Bool,
        now: Date = .now
    ) -> Self {
        var starts: [String: CanvasNodeDragStart] = [:]
        for item in layout {
            guard let node = snapshot.nodeById[item.id],
                  !node.locked, starts[item.id] == nil, item.x.isFinite, item.y.isFinite,
                  node.x != item.x || node.y != item.y else { continue }
            starts[item.id] = CanvasNodeDragStart(x: node.x, y: node.y, parentNodeId: node.parentNodeId)
            node.x = item.x
            node.y = item.y
            node.updatedAt = now
        }
        var bends: [CanvasEdgeControlPointSnapshot] = []
        if moveSharedBends && !starts.isEmpty {
            for edge in snapshot.visibleEdges {
                guard let x = edge.controlPointX, let y = edge.controlPointY,
                      let a = starts[edge.sourceNodeId], let b = starts[edge.targetNodeId],
                      let newA = snapshot.nodeById[edge.sourceNodeId],
                      let newB = snapshot.nodeById[edge.targetNodeId] else { continue }
                let dx = newA.x - a.x
                let dy = newA.y - a.y
                guard abs(dx - (newB.x - b.x)) < 0.0001, abs(dy - (newB.y - b.y)) < 0.0001,
                      (x + dx).isFinite, (y + dy).isFinite else { continue }
                bends.append(CanvasEdgeControlPointSnapshot(id: edge.id, x: x, y: y))
                edge.controlPointX = x + dx
                edge.controlPointY = y + dy
                edge.updatedAt = now
            }
        }
        return Self(nodes: starts, bends: bends)
    }

    /// Fetch by canvas as well as ID. A deleted or reparented record in a
    /// different canvas must not be moved by an old Undo action.
    @MainActor
    func restore(in context: ModelContext, canvasID: String) throws -> (missingNodes: Int, missingBends: Int) {
        let nodeIDs = Array(nodes.keys)
        let bendByID = Dictionary(bends.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let edgeIDs = Array(bendByID.keys)
        var missingNodes = nodeIDs.count
        var missingBends = edgeIDs.count
        let now = Date.now
        // Keep the number of SQL parameters bounded on large multi-selections.
        let batch = 256
        for start in stride(from: 0, to: nodeIDs.count, by: batch) {
            let ids = Array(nodeIDs[start...].prefix(batch))
            let descriptor = FetchDescriptor<CanvasNodeModel>(predicate: #Predicate {
                $0.canvasId == canvasID && ids.contains($0.id)
            })
            for node in try context.fetch(descriptor) {
                guard !node.locked, let original = nodes[node.id] else { continue }
                node.x = original.x
                node.y = original.y
                node.parentNodeId = original.parentNodeId
                node.updatedAt = now
                missingNodes -= 1
            }
        }
        for start in stride(from: 0, to: edgeIDs.count, by: batch) {
            let ids = Array(edgeIDs[start...].prefix(batch))
            let descriptor = FetchDescriptor<CanvasEdgeModel>(predicate: #Predicate {
                $0.canvasId == canvasID && ids.contains($0.id)
            })
            for edge in try context.fetch(descriptor) {
                guard let original = bendByID[edge.id] else { continue }
                edge.controlPointX = original.x
                edge.controlPointY = original.y
                edge.updatedAt = now
                missingBends -= 1
            }
        }
        return (missingNodes, missingBends)
    }
}

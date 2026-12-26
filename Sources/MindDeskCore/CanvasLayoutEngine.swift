import Foundation

public struct CanvasLayoutNode: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(id: String, x: Double, y: Double, width: Double, height: Double) {
        self.id = id
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

public struct CanvasLayoutEdge: Codable, Equatable, Sendable {
    public var sourceNodeId: String
    public var targetNodeId: String

    public init(sourceNodeId: String, targetNodeId: String) {
        self.sourceNodeId = sourceNodeId
        self.targetNodeId = targetNodeId
    }
}

public enum CanvasLayoutEngine {
    public static func arrangeGroups(_ nodes: [CanvasLayoutNode], frameIDs: Set<String>, parents: [String: String], lockedIDs: Set<String>, edges: [CanvasLayoutEdge]) -> [CanvasLayoutNode] {
        let ids = Set(nodes.map(\.id))
        guard ids.count == nodes.count else { return nodes }
        let frames = nodes.filter { frameIDs.contains($0.id) }
        var owner: [String: String] = [:]
        for node in nodes {
            if let parent = parents[node.id], parent != node.id, frameIDs.contains(parent), ids.contains(parent) {
                owner[node.id] = parent
            } else {
                owner[node.id] = frames.lazy.filter { frame in
                    frame.id != node.id && frame.width * frame.height > node.width * node.height &&
                    node.x >= frame.x && node.y >= frame.y &&
                    node.x + node.width <= frame.x + frame.width && node.y + node.height <= frame.y + frame.height
                }.min {
                    let a = $0.width * $0.height, b = $1.width * $1.height
                    return a == b ? $0.id < $1.id : a < b
                }?.id
            }
        }
        var roots: [String: String] = [:]
        for node in nodes where roots[node.id] == nil {
            var id = node.id
            var visited: Set<String> = []
            while roots[id] == nil, let parent = owner[id] {
                // Corrupt cyclic membership must not split or move a group.
                guard visited.insert(id).inserted else { return nodes }
                id = parent
            }
            let root = roots[id] ?? id
            roots[id] = root
            for child in visited { roots[child] = root }
        }
        let groups = Dictionary(grouping: nodes) { roots[$0.id]! }
        let bounds = nodes.filter { roots[$0.id] == $0.id }.map { root in
            let members = groups[root.id]!
            let x = members.lazy.map(\.x).min()!, y = members.lazy.map(\.y).min()!
            return CanvasLayoutNode(id: root.id, x: x, y: y,
                width: members.lazy.map { $0.x + $0.width }.max()! - x,
                height: members.lazy.map { $0.y + $0.height }.max()! - y)
        }
        let fixed = Set(lockedIDs.compactMap { roots[$0] })
        let mappedEdges = edges.compactMap { edge -> CanvasLayoutEdge? in
            guard let source = roots[edge.sourceNodeId], let target = roots[edge.targetNodeId], source != target else { return nil }
            return CanvasLayoutEdge(sourceNodeId: source, targetNodeId: target)
        }
        let arranged = autoArrange(bounds.filter { !fixed.contains($0.id) }, fixedNodes: bounds.filter { fixed.contains($0.id) }, edges: mappedEdges)
        let original = Dictionary(uniqueKeysWithValues: bounds.map { ($0.id, $0) })
        let result = Dictionary(uniqueKeysWithValues: arranged.map { ($0.id, $0) })
        return nodes.map { node in
            guard let root = roots[node.id], let before = original[root], let after = result[root] else { return node }
            var moved = node
            moved.x += after.x - before.x
            moved.y += after.y - before.y
            return moved
        }
    }

    public static func autoArrange(
        _ nodes: [CanvasLayoutNode],
        columns: Int = 3,
        spacing: Double = 48
    ) -> [CanvasLayoutNode] {
        let nodes = sanitized(nodes)
        let spacing = safeSpacing(spacing)
        return gridArrange(
            nodes,
            columns: columns,
            startX: 0,
            startY: 0,
            horizontalSpacing: spacing,
            verticalSpacing: spacing
        )
    }

    public static func autoArrange(
        _ nodes: [CanvasLayoutNode],
        edges: [CanvasLayoutEdge],
        horizontalSpacing: Double = 96,
        verticalSpacing: Double = 56,
        disconnectedColumns: Int = 3
    ) -> [CanvasLayoutNode] {
        let nodes = sanitized(nodes)
        let horizontalSpacing = safeSpacing(horizontalSpacing)
        let verticalSpacing = safeSpacing(verticalSpacing)
        guard !nodes.isEmpty else { return nodes }
        let ids = Set(nodes.map(\.id))
        guard ids.count == nodes.count else {
            return gridArrange(
                nodes,
                columns: disconnectedColumns,
                startX: 0,
                startY: 0,
                horizontalSpacing: horizontalSpacing,
                verticalSpacing: verticalSpacing
            )
        }

        let validEdges = edges.filter { edge in
            edge.sourceNodeId != edge.targetNodeId &&
            ids.contains(edge.sourceNodeId) &&
            ids.contains(edge.targetNodeId)
        }

        guard !validEdges.isEmpty else {
            return gridArrange(
                nodes,
                columns: disconnectedColumns,
                startX: 0,
                startY: 0,
                horizontalSpacing: horizontalSpacing,
                verticalSpacing: verticalSpacing
            )
        }

        var connectedIDs: Set<String> = []
        for edge in validEdges {
            connectedIDs.insert(edge.sourceNodeId)
            connectedIDs.insert(edge.targetNodeId)
        }
        let connectedNodes = nodes.filter { connectedIDs.contains($0.id) }
        let disconnectedNodes = nodes.filter { !connectedIDs.contains($0.id) }
        let layers = workflowLayers(nodes: connectedNodes, edges: validEdges)
        var arranged = arrangeLayers(
            nodes: connectedNodes,
            layers: layers,
            startX: 0,
            startY: 0,
            horizontalSpacing: horizontalSpacing,
            verticalSpacing: verticalSpacing
        )

        if !disconnectedNodes.isEmpty {
            let workflowBottom = arranged.map { $0.y + $0.height }.max() ?? 0
            arranged += gridArrange(
                disconnectedNodes,
                columns: disconnectedColumns,
                startX: 0,
                startY: workflowBottom + verticalSpacing * 2,
                horizontalSpacing: horizontalSpacing,
                verticalSpacing: verticalSpacing
            )
        }

        let arrangedById = Dictionary(uniqueKeysWithValues: arranged.map { ($0.id, $0) })
        return nodes.map { arrangedById[$0.id] ?? $0 }
    }

    public static func autoArrange(
        _ nodes: [CanvasLayoutNode],
        fixedNodes: [CanvasLayoutNode],
        edges: [CanvasLayoutEdge],
        horizontalSpacing: Double = 96,
        verticalSpacing: Double = 56,
        disconnectedColumns: Int = 3
    ) -> [CanvasLayoutNode] {
        let arranged = autoArrange(
            nodes,
            edges: edges,
            horizontalSpacing: horizontalSpacing,
            verticalSpacing: verticalSpacing,
            disconnectedColumns: disconnectedColumns
        )
        return avoidFixedObstacles(
            arranged,
            fixedNodes: fixedNodes,
            spacing: safeSpacing(verticalSpacing)
        )
    }

    public static func alignLeft(_ nodes: [CanvasLayoutNode]) -> [CanvasLayoutNode] {
        guard let minX = nodes.map(\.x).filter(\.isFinite).min() else { return nodes }
        return nodes.map { node in
            var aligned = node
            guard aligned.x.isFinite else { return aligned }
            aligned.x = minX
            return aligned
        }
    }

    public static func alignTop(_ nodes: [CanvasLayoutNode]) -> [CanvasLayoutNode] {
        guard let minY = nodes.map(\.y).filter(\.isFinite).min() else { return nodes }
        return nodes.map { node in
            var aligned = node
            guard aligned.y.isFinite else { return aligned }
            aligned.y = minY
            return aligned
        }
    }

    private static func workflowLayers(
        nodes: [CanvasLayoutNode],
        edges: [CanvasLayoutEdge]
    ) -> [[String]] {
        var adjacency: [String: [String]] = [:]
        var incomingCount: [String: Int] = [:]
        for edge in edges {
            adjacency[edge.sourceNodeId, default: []].append(edge.targetNodeId)
            incomingCount[edge.targetNodeId, default: 0] += 1
        }

        // The final incoming edge makes a target ready one layer after its
        // latest predecessor. A FIFO therefore visits layers in order and
        // preserves the order in which peers became ready, even on wide fans.
        var ordered = nodes.compactMap { incomingCount[$0.id] == nil ? $0.id : nil }
        var layerByID: [String: Int] = [:]
        var cursor = 0
        while cursor < ordered.count {
            let id = ordered[cursor]
            cursor += 1
            for target in adjacency[id, default: []] {
                layerByID[target] = max(layerByID[target, default: 0], layerByID[id, default: 0] + 1)
                incomingCount[target, default: 0] -= 1
                if incomingCount[target] == 0 { ordered.append(target) }
            }
        }

        if ordered.count < nodes.count {
            // Keep the existing deterministic cycle fallback: process remaining
            // nodes in document order, using incoming layers known at that step.
            var incoming: [String: [String]] = [:]
            for edge in edges where incomingCount[edge.targetNodeId, default: 0] > 0 {
                incoming[edge.targetNodeId, default: []].append(edge.sourceNodeId)
            }
            for node in nodes where incomingCount[node.id, default: 0] > 0 {
                let sourceLayer = incoming[node.id, default: []].lazy.map { layerByID[$0, default: 0] }.max() ?? 0
                layerByID[node.id] = max(layerByID[node.id, default: 0], sourceLayer + 1)
                ordered.append(node.id)
            }
        }

        let layers = Dictionary(grouping: ordered) { layerByID[$0, default: 0] }
        return layers.keys.sorted().map { layers[$0, default: []] }
    }

    private static func arrangeLayers(
        nodes: [CanvasLayoutNode],
        layers: [[String]],
        startX: Double,
        startY: Double,
        horizontalSpacing: Double,
        verticalSpacing: Double
    ) -> [CanvasLayoutNode] {
        let nodeById = Dictionary(nodes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let layerWidths = layers.map { layer in
            layer.compactMap { nodeById[$0]?.width }.max() ?? 0
        }
        var x = startX
        var arrangedById: [String: CanvasLayoutNode] = [:]

        for (layerIndex, layer) in layers.enumerated() {
            var y = startY
            for id in layer {
                guard var node = nodeById[id] else { continue }
                node.x = x
                node.y = y
                arrangedById[id] = node
                y += node.height + verticalSpacing
            }
            x += layerWidths[layerIndex] + horizontalSpacing
        }

        return nodes.compactMap { arrangedById[$0.id] }
    }

    private static func sanitized(_ nodes: [CanvasLayoutNode]) -> [CanvasLayoutNode] {
        nodes.map { node in
            CanvasLayoutNode(
                id: node.id,
                x: finite(node.x, fallback: 0),
                y: finite(node.y, fallback: 0),
                width: nonNegativeFinite(node.width),
                height: nonNegativeFinite(node.height)
            )
        }
    }

    private static func safeSpacing(_ value: Double) -> Double {
        nonNegativeFinite(value)
    }

    private static func avoidFixedObstacles(
        _ nodes: [CanvasLayoutNode],
        fixedNodes: [CanvasLayoutNode],
        spacing: Double
    ) -> [CanvasLayoutNode] {
        var adjusted = sanitized(nodes)
        let fixedNodes = sanitized(fixedNodes)
        guard !adjusted.isEmpty, !fixedNodes.isEmpty else { return adjusted }

        let maximumPasses = max(1, adjusted.count + fixedNodes.count)
        for _ in 0..<maximumPasses {
            let offset = downwardOffsetToAvoidFixedObstacles(
                adjusted,
                fixedNodes: fixedNodes,
                spacing: spacing
            )
            guard offset > 0 else { break }
            for index in adjusted.indices {
                adjusted[index].y += offset
            }
        }
        return adjusted
    }

    private static func downwardOffsetToAvoidFixedObstacles(
        _ nodes: [CanvasLayoutNode],
        fixedNodes: [CanvasLayoutNode],
        spacing: Double
    ) -> Double {
        var offset: Double = 0
        for node in nodes {
            for fixed in fixedNodes where rectanglesOverlap(node, fixed) {
                offset = max(offset, fixed.y + fixed.height + spacing - node.y)
            }
        }
        return max(0, offset)
    }

    private static func rectanglesOverlap(
        _ lhs: CanvasLayoutNode,
        _ rhs: CanvasLayoutNode
    ) -> Bool {
        !(lhs.x + lhs.width <= rhs.x ||
            rhs.x + rhs.width <= lhs.x ||
            lhs.y + lhs.height <= rhs.y ||
            rhs.y + rhs.height <= lhs.y)
    }

    private static func nonNegativeFinite(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return max(0, value)
    }

    private static func finite(_ value: Double, fallback: Double) -> Double {
        value.isFinite ? value : fallback
    }

    private static func gridArrange(
        _ nodes: [CanvasLayoutNode],
        columns: Int,
        startX: Double,
        startY: Double,
        horizontalSpacing: Double,
        verticalSpacing: Double
    ) -> [CanvasLayoutNode] {
        guard !nodes.isEmpty else { return [] }
        let safeColumns = min(max(columns, 1), nodes.count)
        var columnWidths = Array(repeating: 0.0, count: safeColumns)
        for (index, node) in nodes.enumerated() {
            let column = index % safeColumns
            columnWidths[column] = max(columnWidths[column], node.width)
        }

        var xOffsets: [Double] = []
        var nextX = startX
        for width in columnWidths {
            xOffsets.append(nextX)
            nextX += width + horizontalSpacing
        }

        var arranged = nodes
        var nextY = startY
        var rowHeight = 0.0
        for index in arranged.indices {
            let column = index % safeColumns
            if index > 0, column == 0 {
                nextY += rowHeight + verticalSpacing
                rowHeight = 0
            }
            rowHeight = max(rowHeight, arranged[index].height)
            arranged[index].x = xOffsets[column]
            arranged[index].y = nextY
        }
        return arranged
    }
}

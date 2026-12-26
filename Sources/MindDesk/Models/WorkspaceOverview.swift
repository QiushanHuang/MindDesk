import Foundation
import MindDeskCore

/// Select only the bounded detail rows that can be displayed. Preserve the policy's order
/// even when the live SwiftData query is sorted by a different key.
struct WorkspaceOverviewItems {
    let tasks: [WorkspaceTodoModel]
    let resources: [ResourcePinModel]
    let snippets: [SnippetModel]

    init(brief: WorkspaceReentryBrief, todos: [WorkspaceTodoModel],
         resources: [ResourcePinModel], snippets: [SnippetModel]) {
        guard !brief.isLargeDataDegraded else {
            tasks = []
            self.resources = []
            self.snippets = []
            return
        }
        tasks = Self.selected(brief.nextTaskIds, in: todos, id: \.id) {
            $0.workspaceId == brief.workspaceId && !$0.isCompleted
        }
        self.resources = Self.selected(brief.resourceIssueIds, in: resources, id: \.id) {
            $0.isVisible(inWorkspace: brief.workspaceId) && $0.needsReconnect
        }
        self.snippets = Self.selected(brief.recentSnippetIds, in: snippets, id: \.id) {
            $0.isVisible(inWorkspace: brief.workspaceId)
        }
    }

    private static func selected<Item>(
        _ ids: [String], in items: [Item], id: KeyPath<Item, String>, eligible: (Item) -> Bool
    ) -> [Item] {
        guard !ids.isEmpty else { return [] }
        var wanted = Set(ids)
        var selected = [String: Item]()
        for item in items {
            let key = item[keyPath: id]
            guard wanted.contains(key), eligible(item) else { continue }
            selected[key] = item
            wanted.remove(key)
            if wanted.isEmpty { break }
        }
        return ids.compactMap { selected[$0] }
    }
}

/// A noninteractive, text-free preview of the actual primary canvas. Never open
/// resources or build the editor's layout, gesture, animation or routing machinery.
struct WorkspaceMapThumbnail: Equatable {
    struct Card: Equatable {
        let frame: CGRect
        let isGroup: Bool
        let accent: String
        var label: String? = nil
    }
    struct Link: Equatable {
        let start: CGPoint
        let end: CGPoint
    }
    let bounds: CGRect
    let cards: [Card]
    let links: [Link]

    /// The bridge validates the proposed graph before review. It may contain hidden
    /// linked records that must stay in the package but must not appear on the map.
    init?(document: WorkweftCanvasDocument, titles: [String: String]) {
        let hidden = document.effectiveHiddenIDs
        var full: CGRect = .null
        var items = [Card]()
        var centers: [String: CGPoint] = [:]
        for node in document.nodes where !hidden.contains(node.id) {
            let rect = CGRect(x: node.x, y: node.y, width: node.width, height: node.height)
            guard rect.origin.x.isFinite, rect.origin.y.isFinite, rect.maxX.isFinite,
                  rect.maxY.isFinite, rect.size.width > 0, rect.size.height > 0 else { return nil }
            full = full.union(rect)
            centers[node.id] = CGPoint(x: rect.midX, y: rect.midY)
            items.append(Card(frame: rect, isGroup: node.kind == "group", accent: node.isReference ? "mint" : "sky",
                              label: titles[node.id]))
        }
        guard !full.isNull, full.width.isFinite, full.height.isFinite else { return nil }
        bounds = full
        cards = items
        links = document.edges.compactMap {
            guard let start = centers[$0.source], let end = centers[$0.target] else { return nil }
            return Link(start: start, end: end)
        }
    }

    init?(brief: WorkspaceReentryBrief, canvases: [CanvasModel], nodes: [CanvasNodeModel], edges: [CanvasEdgeModel]) {
        let stats = brief.budgetDecision.stats
        guard !brief.isLargeDataDegraded, brief.canvasSummary.canvasCount == 1,
              (1...180).contains(brief.canvasSummary.cardCount), stats.edgeCount <= 300 else { return nil }
        let candidates = canvases.filter { $0.workspaceId == brief.workspaceId && $0.workweftBridgeState == nil }
        guard candidates.count == 1 else { return nil }
        let canvasID = candidates[0].id
        var cards: [Card] = []
        var centers: [String: CGPoint] = [:]
        var bounds: CGRect = .null
        for node in nodes where node.canvasId == canvasID {
            guard cards.count < 180 else { return nil }
            let frame = CGRect(x: node.x, y: node.y, width: node.width, height: node.height)
            guard frame.origin.x.isFinite, frame.origin.y.isFinite,
                  frame.size.width > 0, frame.size.height > 0,
                  frame.maxX.isFinite, frame.maxY.isFinite else { return nil }
            bounds = bounds.union(frame)
            centers[node.id] = CGPoint(x: frame.midX, y: frame.midY)
            cards.append(Card(frame: frame, isGroup: node.nodeType == .groupFrame, accent: node.accentColorRaw))
        }
        guard !bounds.isNull, bounds.width.isFinite, bounds.height.isFinite,
              bounds.width >= 1, bounds.height >= 1, cards.count == brief.canvasSummary.cardCount else { return nil }
        var links = [Link]()
        for edge in edges where edge.canvasId == canvasID {
            guard links.count < 300 else { return nil }
            guard let start = centers[edge.sourceNodeId], let end = centers[edge.targetNodeId] else { continue }
            links.append(Link(start: start, end: end))
        }
        self.bounds = bounds
        self.cards = cards
        self.links = links
    }
}

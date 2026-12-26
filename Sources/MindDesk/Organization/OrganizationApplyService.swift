import Foundation
import MindDeskCore
import SwiftData

struct OrganizationSelection: Identifiable {
    let id = UUID()
    let workspaceID: String
    let canvasID: String
    let cards: [OrganizationSourceSnapshot]
    let selectedIDs: Set<String>
    private let targets: [OrganizationCard]
    private let selectionContext: Context
    private let neighborContext: Context
    private let referenceSources: [String: ReferenceSource]

    private struct ReferenceSource: Equatable {
        let type: String?
        let id: String?
    }

    private struct Context {
        let references: [OrganizationCard]
        let links: [OrganizationLink]
    }

    @MainActor
    init(canvas: CanvasModel, nodes: [CanvasNodeModel], contextNodes: [CanvasNodeModel] = [], edges: [CanvasEdgeModel] = []) {
        let canvasID = canvas.id
        workspaceID = canvas.workspaceId
        self.canvasID = canvasID
        let selected = nodes.filter { $0.canvasId == canvasID }
        let selectedIDs = Set(selected.map(\.id))
        self.selectedIDs = selectedIDs
        let editable = selected.filter { !$0.locked && $0.nodeType != .groupFrame }
        let targetIDs = Set(editable.map(\.id))

        // Freeze both scopes once. Typing instructions, validating and inspecting
        // a request must never re-walk the graph or fault unrelated note bodies.
        let sources = (contextNodes.isEmpty ? nodes : contextNodes).filter { $0.canvasId == canvasID }
        let sourceByID = Dictionary(sources.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        func includingAncestors(_ seeds: Set<String>) -> Set<String> {
            var found = seeds
            var queue = Array(seeds)
            while let id = queue.popLast() {
                if let parent = sourceByID[id]?.parentNodeId, found.insert(parent).inserted {
                    queue.append(parent)
                }
            }
            return found
        }

        let localIDs = includingAncestors(selectedIDs)
        let canvasEdges = edges.filter { $0.canvasId == canvasID }
        var directIDs = selectedIDs
        for edge in canvasEdges where selectedIDs.contains(edge.sourceNodeId) || selectedIDs.contains(edge.targetNodeId) {
            directIDs.insert(edge.sourceNodeId)
            directIDs.insert(edge.targetNodeId)
        }
        let expandedIDs = includingAncestors(directIDs)
        let referenceIDs = expandedIDs.subtracting(targetIDs)
        let referenceNodes = sources.filter { referenceIDs.contains($0.id) }
        let linkedCards = OrganizationLinkedCards(canvas: canvas, nodes: editable + referenceNodes)
        cards = editable.map { OrganizationSourceSnapshot($0, resolved: linkedCards.card(for: $0)) }
            .sorted { $0.card.id < $1.card.id }
        targets = cards.map(\.card)
        let references = referenceNodes.map { linkedCards.card(for: $0) }.sorted { $0.id < $1.id }
        referenceSources = Dictionary(referenceNodes.map { ($0.id, ReferenceSource(type: $0.objectType, id: $0.objectId)) },
                                      uniquingKeysWith: { first, _ in first })
        let knownIDs = targetIDs.union(references.map(\.id))
        let links = canvasEdges.compactMap { edge -> OrganizationLink? in
            guard knownIDs.contains(edge.sourceNodeId), knownIDs.contains(edge.targetNodeId) else { return nil }
            return .init(id: edge.id, sourceID: edge.sourceNodeId, targetID: edge.targetNodeId, label: edge.label,
                         sourceArrow: edge.sourceArrowRaw, targetArrow: edge.targetArrowRaw)
        }.sorted { $0.id < $1.id }
        neighborContext = .init(references: references, links: links)
        selectionContext = .init(
            references: references.filter { localIDs.contains($0.id) },
            links: links.filter { localIDs.contains($0.sourceID) && localIDs.contains($0.targetID) }
        )
    }

    func request(intent: OrganizationIntent, scope: OrganizationContextScope = .selection, instructions: String = "", feedback: String = "", previous: OrganizationProposal? = nil) -> OrganizationRequest {
        let context = scope == .selection ? selectionContext : neighborContext
        return OrganizationRequest(workspaceID: workspaceID, canvasID: canvasID, intent: intent,
            cards: targets, sourceID: id.uuidString, contextScope: scope, referenceCards: context.references,
            links: context.links, instructions: instructions, revisionFeedback: feedback, previousProposal: previous)
    }

    /// Never silently refresh a reviewed request. The backing resources or the
    /// graph may have changed in a different window since the sheet opened.
    @MainActor
    func validateCurrent(_ request: OrganizationRequest, in context: ModelContext) throws {
        try request.validate()
        // Respect pending edits as well as saves in other windows. An unrelated
        // edit outside the reviewed scope cannot change the request.
        if context.hasChanges { try compareSources(request, in: context) }
        try compareSources(request, in: ModelContext(context.container))
    }

    @MainActor
    private func compareSources(_ request: OrganizationRequest, in reader: ModelContext) throws {
        let id = canvasID
        let owner = workspaceID
        let canvases = try reader.fetch(FetchDescriptor<CanvasModel>(
            predicate: #Predicate { $0.id == id && $0.workspaceId == owner }
        ))
        guard canvases.count == 1, let canvas = canvases.first, canvas.workweftBridgeState == nil else {
            throw OrganizationApplyError.staleSelection
        }
        let nodes = try reader.fetch(FetchDescriptor<CanvasNodeModel>(predicate: #Predicate { $0.canvasId == id }))
        let edges = try reader.fetch(FetchDescriptor<CanvasEdgeModel>(predicate: #Predicate { $0.canvasId == id }))
        let latest = OrganizationSelection(canvas: canvas, nodes: nodes.filter { selectedIDs.contains($0.id) },
                                           contextNodes: nodes, edges: edges)
        let live = latest.request(intent: request.intent, scope: request.contextScope)
        var reviewed = request
        reviewed.instructions = ""
        reviewed.revisionFeedback = ""
        reviewed.previousProposal = nil
        guard reviewed == self.request(intent: request.intent, scope: request.contextScope),
              latest.cards == cards, latest.selectedIDs == selectedIDs,
              live.referenceCards == request.referenceCards, live.links == request.links,
              request.referenceCards.allSatisfy({ latest.referenceSources[$0.id] == referenceSources[$0.id] })
        else { throw OrganizationApplyError.staleSelection }
    }
}

private extension OrganizationCard {
    @MainActor
    init(_ node: CanvasNodeModel) {
        self.init(id: node.id, title: node.title, body: node.body, kind: node.nodeTypeRaw,
                  parentID: node.parentNodeId, locked: node.locked)
    }
}

struct OrganizationSourceSnapshot: Equatable {
    let card: OrganizationCard
    let canvasID: String
    let x: Double
    let y: Double
    let width: Double
    let height: Double
    let parentID: String?
    private(set) var updatedAt: Date
    let locked: Bool
    let createdAt: Date
    let collapsed: Bool
    let style: String
    let color: String
    let zIndex: Double
    let objectType: String?
    let objectID: String?

    @MainActor
    init(_ node: CanvasNodeModel, resolved: OrganizationCard? = nil) {
        card = resolved ?? OrganizationCard(node)
        canvasID = node.canvasId
        x = node.x; y = node.y; width = node.width; height = node.height
        parentID = node.parentNodeId; updatedAt = node.updatedAt; locked = node.locked
        createdAt = node.createdAt
        collapsed = node.collapsed
        style = node.styleRaw
        color = node.accentColorRaw
        zIndex = node.zIndex
        objectType = node.objectType
        objectID = node.objectId
    }

    @MainActor
    func matchesForUndo(_ node: CanvasNodeModel) -> Bool {
        var current = OrganizationSourceSnapshot(node)
        // The canvas writes a fresh timestamp even when Undo restores all
        // values. Keep creation identity and every user-visible field intact.
        current.updatedAt = updatedAt
        return current == self
    }
}

enum OrganizationApplyError: LocalizedError {
    case staleSelection, unsavedChanges, invalidGeometry, oversizedGroup, staleUndo

    var errorDescription: String? {
        switch self {
        case .staleSelection: "These cards changed while the preview was open. Close it and generate a fresh preview."
        case .staleUndo: "The organized items or their links have changed. Undo was skipped to preserve those changes."
        case .unsavedChanges: "Finish saving your current edits before organizing these cards."
        case .invalidGeometry: "Some card dimensions cannot be arranged. No changes were made."
        case .oversizedGroup: "A group would exceed the canvas frame limit. Request smaller groups or resize the cards before applying."
        }
    }
}

/// Plan the whole edit before inserting frames. Older cards may store a size
/// smaller than the rectangle the canvas actually draws.
@MainActor
private struct OrganizationFramePlan {
    let frame: CanvasNodeModel
    let members: [CanvasNodeModel]
    let columns: Int
    let columnWidth: Double
    let rowHeight: Double

    init(group: OrganizationGroup, byID: [String: CanvasNodeModel], canvasID: String, x: Double, y: Double) throws {
        members = group.cardIDs.compactMap { byID[$0] }
        guard !members.isEmpty, members.count == group.cardIDs.count else { throw OrganizationApplyError.staleSelection }
        let sizes = members.map { CanvasNodeMetrics.committedSize(for: $0) }
        columnWidth = (sizes.map(\.width).max() ?? 0) + 32
        rowHeight = (sizes.map(\.height).max() ?? 0) + 32
        let limit = CanvasNodeSizePolicy.maximumDimension
        let maxColumns = min(members.count, Int((limit - 32) / columnWidth))
        let maxRows = Int((limit - 64) / rowHeight)
        guard maxRows > 0, maxColumns * maxRows >= members.count else {
            throw OrganizationApplyError.oversizedGroup
        }
        // Prefer the usual three columns, widening only when height requires it.
        let minimumColumns = (members.count + maxRows - 1) / maxRows
        columns = min(maxColumns, max(3, minimumColumns))
        let rows = (members.count + columns - 1) / columns
        let width = Double(columns) * columnWidth + 32
        let height = Double(rows) * rowHeight + 64
        guard width <= limit, height <= limit else { throw OrganizationApplyError.oversizedGroup }
        let lastX = x + 32 + Double(columns - 1) * columnWidth
        let lastY = y + 56 + Double(rows - 1) * rowHeight
        guard max(abs(x), abs(y), abs(lastX), abs(lastY)) <= ManifestImportLimits.maximumCanvasCoordinate else {
            throw OrganizationApplyError.invalidGeometry
        }
        frame = CanvasNodeModel(canvasId: canvasID, title: group.name, nodeType: .groupFrame,
                                x: x, y: y, width: width, height: height, zIndex: -1)
    }
}

/// A later edit in another window can leave this undo action at the top of
/// the stack. Validate every affected record before changing any of them.
@MainActor
private struct OrganizationUndoState {
    struct CreatedTask {
        let title: String
        let details: String
        let sortIndex: Int
        let updatedAt: Date

        func matches(_ task: WorkspaceTodoModel) -> Bool {
            task.title == title && task.details == details && task.sortIndex == sortIndex &&
            task.updatedAt == updatedAt && !task.isCompleted && !task.isPinned &&
            task.groupId == nil && task.linkedResourceId == nil && task.dueAt == nil
        }
    }

    let context: ModelContext
    let onError: (String) -> Void
    let canvasID: String
    let workspaceID: String
    var created: [String: OrganizationSourceSnapshot] = [:]
    var tasks: [String: CreatedTask] = [:]
    var moved: [String: (before: OrganizationSourceSnapshot, after: OrganizationSourceSnapshot)] = [:]

    func undo() {
        guard !context.hasChanges else {
            onError(OrganizationApplyError.unsavedChanges.localizedDescription)
            return
        }
        do {
            if !tasks.isEmpty {
                let workspace = workspaceID
                let ids = Array(tasks.keys)
                let current = try context.fetch(FetchDescriptor<WorkspaceTodoModel>(
                    predicate: #Predicate { $0.workspaceId == workspace && ids.contains($0.id) }
                ))
                guard current.count == tasks.count, current.allSatisfy({ tasks[$0.id]?.matches($0) == true }) else {
                    throw OrganizationApplyError.staleUndo
                }
                for task in current { context.delete(task) }
            } else {
                try undoCanvasChanges()
            }
            try context.save()
        } catch {
            if context.hasChanges { context.rollback() }
            onError("Could not undo organization. \(error.localizedDescription)")
        }
    }

    private func undoCanvasChanges() throws {
        let canvas = canvasID
        let nodes = try context.fetch(FetchDescriptor<CanvasNodeModel>(predicate: #Predicate { $0.canvasId == canvas }))
        let byID = Dictionary(nodes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for (id, snapshot) in created {
            guard let node = byID[id], snapshot.matchesForUndo(node) else {
                throw OrganizationApplyError.staleUndo
            }
        }
        for (id, change) in moved {
            guard let node = byID[id], change.after.matchesForUndo(node),
                  change.before.parentID.map({ byID[$0] != nil }) ?? true else {
                throw OrganizationApplyError.staleUndo
            }
        }
        let edges = try context.fetch(FetchDescriptor<CanvasEdgeModel>(predicate: #Predicate { $0.canvasId == canvas }))
        guard !edges.contains(where: { created[$0.sourceNodeId] != nil || created[$0.targetNodeId] != nil }),
              !nodes.contains(where: { node in
                  guard let parent = node.parentNodeId else { return false }
                  return created[parent] != nil && moved[node.id] == nil
              }) else { throw OrganizationApplyError.staleUndo }

        for node in nodes {
            if created[node.id] != nil { context.delete(node) }
            else if let change = moved[node.id] {
                node.x = change.before.x
                node.y = change.before.y
                node.parentNodeId = change.before.parentID
                if node.updatedAt == change.after.updatedAt { node.updatedAt = change.before.updatedAt }
            }
        }
    }
}

@MainActor
enum OrganizationApplyService {
    /// A successful task extraction returns the first new task for the board
    /// to reveal. Other actions leave the user's active task group alone.
    @discardableResult
    static func apply(
        _ proposal: OrganizationProposal,
        request: OrganizationRequest,
        selection: OrganizationSelection,
        canvas: CanvasModel,
        context: ModelContext,
        undoManager: UndoManager?,
        onUndoError: @escaping (String) -> Void = { _ in }
    ) throws -> String? {
        try proposal.validate(for: request)
        guard !context.hasChanges else { throw OrganizationApplyError.unsavedChanges }
        try selection.validateCurrent(request, in: context)
        let canvasID = selection.canvasID
        let workspaceID = selection.workspaceID
        guard canvas.modelContext === context, canvas.workweftBridgeState == nil,
              canvas.id == canvasID, canvas.workspaceId == workspaceID else {
            throw OrganizationApplyError.staleSelection
        }
        let ids = request.cards.map(\.id)
        let nodes = try context.fetch(FetchDescriptor<CanvasNodeModel>(
            predicate: #Predicate { $0.canvasId == canvasID && ids.contains($0.id) }
        ))
        let local = OrganizationLinkedCards(canvas: canvas, nodes: nodes)
        let byID = Dictionary(nodes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for snapshot in selection.cards {
            guard let node = byID[snapshot.card.id], OrganizationSourceSnapshot(node, resolved: local.card(for: node)) == snapshot,
                  !node.locked else { throw OrganizationApplyError.staleSelection }
            guard [node.x, node.y, node.width, node.height].allSatisfy(\.isFinite),
                  node.width > 0, node.height > 0,
                  abs(node.x) < 10_000_000, abs(node.y) < 10_000_000,
                  node.width < 100_000, node.height < 100_000 else {
                throw OrganizationApplyError.invalidGeometry
            }
        }

        var undo = OrganizationUndoState(context: context, onError: onUndoError, canvasID: canvasID, workspaceID: workspaceID)
        var firstTaskID: String?
        let anchorX = nodes.map { $0.x + CanvasNodeMetrics.committedSize(for: $0).width }.max() ?? 0
        let anchorY = selection.cards.map(\.y).min() ?? 0
        switch request.intent {
        case .summarize:
            let note = CanvasNodeModel(canvasId: canvas.id, title: "Summary", body: proposal.summary,
                                       nodeType: .note, x: anchorX + 80, y: anchorY, width: 320, height: 240)
            context.insert(note)
            undo.created[note.id] = OrganizationSourceSnapshot(note)
        case .extractTasks:
            guard !proposal.tasks.isEmpty else { throw OrganizationError.invalidInput("There are no tasks to add.") }
            var lastOpen = FetchDescriptor<WorkspaceTodoModel>(
                predicate: #Predicate { $0.workspaceId == workspaceID && !$0.isCompleted },
                sortBy: [SortDescriptor(\.sortIndex, order: .reverse)]
            )
            lastOpen.fetchLimit = 1
            var index = try context.fetch(lastOpen).first?.sortIndex ?? -1
            let titles = Dictionary(uniqueKeysWithValues: request.cards.map { ($0.id, $0.title) })
            for suggestion in proposal.tasks {
                let sources = suggestion.sourceCardIDs.map { id in
                    guard let title = titles[id], !title.isEmpty else { return "Untitled card" }
                    return title
                }.joined(separator: ", ")
                let details = [suggestion.details, "Source cards: " + sources].filter { !$0.isEmpty }.joined(separator: "\n\n")
                if index < Int.max { index += 1 }
                let task = WorkspaceTodoModel(workspaceId: workspaceID, title: suggestion.title,
                                              details: details, sortIndex: index)
                context.insert(task)
                if firstTaskID == nil { firstTaskID = task.id }
                undo.tasks[task.id] = .init(title: task.title, details: task.details, sortIndex: index, updatedAt: task.updatedAt)
            }
        case .classify, .arrange:
            var groupY = anchorY
            let plans = try proposal.groups.map { group in
                let plan = try OrganizationFramePlan(group: group, byID: byID, canvasID: canvasID,
                                                     x: anchorX + 80, y: groupY)
                groupY += plan.frame.height + 64
                return plan
            }
            for plan in plans {
                let frame = plan.frame
                context.insert(frame)
                undo.created[frame.id] = OrganizationSourceSnapshot(frame)
                for (index, node) in plan.members.enumerated() {
                    let before = OrganizationSourceSnapshot(node)
                    node.x = frame.x + 32 + Double(index % plan.columns) * plan.columnWidth
                    node.y = frame.y + 56 + Double(index / plan.columns) * plan.rowHeight
                    node.parentNodeId = frame.id
                    node.updatedAt = .now
                    undo.moved[node.id] = (before, OrganizationSourceSnapshot(node))
                }
            }
        }
        do { try context.save() }
        catch { context.rollback(); throw error }

        undoManager?.registerUndo(withTarget: context) { [undo] _ in
            MainActor.assumeIsolated { undo.undo() }
        }
        undoManager?.setActionName("Organize Cards")
        return firstTaskID
    }
}

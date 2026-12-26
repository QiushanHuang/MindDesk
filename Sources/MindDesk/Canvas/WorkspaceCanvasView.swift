import MindDeskCore
import AppKit
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

@MainActor
private struct MainActorUndoContext {
    let context: ModelContext
    let onStatus: (String) -> Void
    let pairedCanvasID: String?

    func canApply() -> Bool {
        guard pairedCanvasID == nil || !context.hasChanges else {
            onStatus("Finish saving other changes before undoing a paired canvas edit.")
            return false
        }
        return true
    }

    func save() throws {
        if let id = pairedCanvasID {
            guard let canvas = try context.fetch(FetchDescriptor<CanvasModel>(
                predicate: #Predicate { $0.id == id }
            )).first, canvas.workweftBridgeState != nil else {
                throw WorkweftBridgeError("The paired canvas is no longer available.")
            }
            try WorkweftBridgeService.validatePendingEdits(canvas, context: context)
        }
        try context.save()
    }
}

private enum CanvasInteractionMode: String, CaseIterable, Identifiable {
    case select
    case connect
    case boxSelect

    var id: String { rawValue }

    var title: String {
        switch self {
        case .select: "Select"
        case .connect: "Connect"
        case .boxSelect: "Box Select"
        }
    }

    var systemImage: String {
        switch self {
        case .select: "cursorarrow"
        case .connect: "point.3.connected.trianglepath.dotted"
        case .boxSelect: "selection.pin.in.out"
        }
    }

    var shortcut: KeyEquivalent {
        switch self {
        case .select: "1"
        case .connect: "2"
        case .boxSelect: "3"
        }
    }

    var help: String {
        switch self {
        case .select: "Click a card to select it. Shift-click to add or remove cards."
        case .connect: "Click the source card, then the target card."
        case .boxSelect: "Drag across the canvas to select several cards."
        }
    }
}

enum WorkspaceCanvasFinalEdgeRenderFilters {
    static func shouldIncludeCandidateEdge(
        edgeID: String,
        selectedEdgeIDs: Set<String>,
        forceRetainedEdgeIDs: Set<String>,
        isPotentiallyVisible: Bool
    ) -> Bool {
        CanvasFinalEdgeRenderPolicy.shouldIncludeCandidateEdge(
            edgeID: edgeID,
            selectedEdgeIDs: selectedEdgeIDs,
            forceRetainedEdgeIDs: forceRetainedEdgeIDs,
            isPotentiallyVisible: isPotentiallyVisible
        )
    }

    static func shouldKeepSegment(
        edgeID: String,
        selectedEdgeIDs: Set<String>,
        forceRetainedEdgeIDs: Set<String>,
        isSegmentVisible: Bool
    ) -> Bool {
        CanvasFinalEdgeRenderPolicy.shouldKeepSegment(
            edgeID: edgeID,
            selectedEdgeIDs: selectedEdgeIDs,
            forceRetainedEdgeIDs: forceRetainedEdgeIDs,
            isSegmentVisible: isSegmentVisible
        )
    }
}

enum WorkspaceCanvasForceRetention {
    static func retainedEdges(
        in edgeIndex: CanvasEdgeViewportIndex,
        selectedEdgeIDs: Set<String>,
        transientControlEdgeIDs: Set<String>,
        movedControlEdgeIDs: Set<String>,
        movingNodeIDs: Set<String>
    ) -> CanvasEdgeForceRetentionResult {
        edgeIndex.forceRetainedEdgeIDs(
            selectedEdgeIDs: selectedEdgeIDs,
            transientControlEdgeIDs: transientControlEdgeIDs,
            movedControlEdgeIDs: movedControlEdgeIDs,
            movingNodeIDs: movingNodeIDs
        )
    }

    static func retainedEdges(
        in edges: [CanvasEdgeViewportRecord],
        selectedEdgeIDs: Set<String>,
        transientControlEdgeIDs: Set<String>,
        movedControlEdgeIDs: Set<String>,
        movingNodeIDs: Set<String>
    ) -> CanvasEdgeForceRetentionResult {
        CanvasEdgeForceRetentionPolicy.forceRetainedEdgeIDs(
            in: edges,
            selectedEdgeIDs: selectedEdgeIDs,
            transientControlEdgeIDs: transientControlEdgeIDs,
            movedControlEdgeIDs: movedControlEdgeIDs,
            movingNodeIDs: movingNodeIDs
        )
    }
}

private struct CanvasNodeDeletionSnapshot {
    let id: String
    let canvasId: String
    let title: String
    let body: String
    let nodeTypeRaw: String
    let objectType: String?
    let objectId: String?
    let x: Double
    let y: Double
    let width: Double
    let height: Double
    let collapsed: Bool
    let parentNodeId: String?
    let zIndex: Double
    let locked: Bool
    let styleRaw: String
    let accentColorRaw: String
    let createdAt: Date
    let updatedAt: Date

    init(_ node: CanvasNodeModel) {
        id = node.id
        canvasId = node.canvasId
        title = node.title
        body = node.body
        nodeTypeRaw = node.nodeTypeRaw
        objectType = node.objectType
        objectId = node.objectId
        x = node.x
        y = node.y
        width = node.width
        height = node.height
        collapsed = node.collapsed
        parentNodeId = node.parentNodeId
        zIndex = node.zIndex
        locked = node.locked
        styleRaw = node.styleRaw
        accentColorRaw = node.accentColorRaw
        createdAt = node.createdAt
        updatedAt = node.updatedAt
    }

    func makeModel() -> CanvasNodeModel {
        CanvasNodeModel(
            id: id,
            canvasId: canvasId,
            title: title,
            body: body,
            nodeType: CanvasNodeKind(rawValue: nodeTypeRaw) ?? .note,
            objectType: objectType,
            objectId: objectId,
            x: x,
            y: y,
            width: width,
            height: height,
            collapsed: collapsed,
            parentNodeId: parentNodeId,
            zIndex: zIndex,
            locked: locked,
            styleRaw: styleRaw,
            accentColorRaw: accentColorRaw,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }
}

private struct CanvasEdgeDeletionSnapshot {
    let id: String
    let canvasId: String
    let sourceNodeId: String
    let targetNodeId: String
    let label: String
    let style: String
    let sourceArrowRaw: String
    let targetArrowRaw: String
    let animated: Bool
    let animationThemeRaw: String
    let controlPointX: Double?
    let controlPointY: Double?
    let createdAt: Date
    let updatedAt: Date

    init(_ edge: CanvasEdgeModel) {
        id = edge.id
        canvasId = edge.canvasId
        sourceNodeId = edge.sourceNodeId
        targetNodeId = edge.targetNodeId
        label = edge.label
        style = edge.style
        sourceArrowRaw = edge.sourceArrowRaw
        targetArrowRaw = edge.targetArrowRaw
        animated = edge.animated
        animationThemeRaw = edge.animationThemeRaw
        controlPointX = edge.controlPointX
        controlPointY = edge.controlPointY
        createdAt = edge.createdAt
        updatedAt = edge.updatedAt
    }

    func makeModel() -> CanvasEdgeModel {
        CanvasEdgeModel(
            id: id,
            canvasId: canvasId,
            sourceNodeId: sourceNodeId,
            targetNodeId: targetNodeId,
            label: label,
            style: style,
            sourceArrowRaw: sourceArrowRaw,
            targetArrowRaw: targetArrowRaw,
            animated: animated,
            animationThemeRaw: animationThemeRaw,
            controlPointX: controlPointX,
            controlPointY: controlPointY,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }

    func restoreRecord() -> CanvasEdgeDeletionUndoRecord {
        CanvasEdgeDeletionUndoRecord(
            id: id,
            controlPointX: controlPointX,
            controlPointY: controlPointY
        )
    }
}

struct CanvasNodeTapSelectionResult: Equatable {
    var selectedNodeIDs: Set<String>
    var selectedEdgeIDs: Set<String>
    var connectionSourceNodeID: String?
}

enum CanvasNodeTapSelectionPolicy {
    static func result(
        tappingNodeID nodeID: String,
        selectedNodeIDs: Set<String>,
        selectedEdgeIDs _: Set<String>,
        connectionSourceNodeID _: String?,
        extendingSelection: Bool = false
    ) -> CanvasNodeTapSelectionResult {
        let nextSelectedNodeIDs: Set<String>
        if extendingSelection {
            nextSelectedNodeIDs = selectedNodeIDs.symmetricDifference([nodeID])
        } else if selectedNodeIDs.contains(nodeID), selectedNodeIDs.count > 1 {
            nextSelectedNodeIDs = selectedNodeIDs.subtracting([nodeID])
        } else {
            nextSelectedNodeIDs = [nodeID]
        }
        return CanvasNodeTapSelectionResult(
            selectedNodeIDs: nextSelectedNodeIDs,
            selectedEdgeIDs: [],
            connectionSourceNodeID: nil
        )
    }
}

enum CanvasEdgeTapSelectionPolicy {
    static func result(tappingEdgeID edgeID: String) -> CanvasNodeTapSelectionResult {
        CanvasNodeTapSelectionResult(
            selectedNodeIDs: [],
            selectedEdgeIDs: [edgeID],
            connectionSourceNodeID: nil
        )
    }
}

enum CanvasNodeSelectionFrameTone: Equatable {
    case accent
    case inactive
}

struct CanvasNodeSelectionFrameStyle: Equatable {
    var tone: CanvasNodeSelectionFrameTone
    var lineWidth: CGFloat
}

enum CanvasNodeSelectionFramePolicy {
    static func style(
        isSelected: Bool,
        isConnectionSource: Bool,
        inactiveLineWidth: CGFloat
    ) -> CanvasNodeSelectionFrameStyle {
        if isSelected || isConnectionSource {
            return CanvasNodeSelectionFrameStyle(tone: .accent, lineWidth: 2)
        }
        return CanvasNodeSelectionFrameStyle(tone: .inactive, lineWidth: inactiveLineWidth)
    }
}

enum CanvasNodeDragCommitPolicy {
    static func committedPositions(
        dragStarts: [CanvasFramePosition],
        deltaX: Double,
        deltaY: Double
    ) -> [CanvasFramePosition] {
        dragStarts.map { start in
            CanvasFramePosition(
                id: start.id,
                x: start.x + deltaX,
                y: start.y + deltaY
            )
        }
    }
}

enum CanvasNodeDragPersistencePhase {
    case changed
    case ended
}

enum CanvasNodeDragPersistenceAction: Equatable {
    case ignore
    case updateTransientOffset
    case commitModelAndSave
}

enum CanvasNodeDragPersistencePolicy {
    static func action(
        for phase: CanvasNodeDragPersistencePhase,
        hasActiveDrag: Bool
    ) -> CanvasNodeDragPersistenceAction {
        guard hasActiveDrag else { return .ignore }
        switch phase {
        case .changed:
            return .updateTransientOffset
        case .ended:
            return .commitModelAndSave
        }
    }
}

struct CanvasBackgroundPanCommit: Equatable {
    var viewportX: Double
    var viewportY: Double
}

struct CanvasViewportPersistenceCommit: Equatable {
    var zoom: Double
    var viewportX: Double
    var viewportY: Double
}

enum CanvasViewportPersistencePolicy {
    static func centeredZoom(
        to target: Double, from current: Double, viewportX: Double, viewportY: Double, surface: CGSize,
        zoomRange: ClosedRange<Double> = CanvasNodeMetrics.zoomMinimum...CanvasNodeMetrics.zoomMaximum
    ) -> CanvasViewportPersistenceCommit? {
        guard target.isFinite, current.isFinite, current > 0, viewportX.isFinite, viewportY.isFinite,
              surface.width.isFinite, surface.height.isFinite,
              surface.width > 0, surface.height > 0 else { return nil }
        let zoom = CanvasZoomScale.clamped(target,
            minimum: zoomRange.lowerBound, maximum: zoomRange.upperBound)
        let center = CGPoint(x: surface.width / 2, y: surface.height / 2)
        let anchor = CanvasViewportProjection.canvasPoint(
            screenX: center.x, screenY: center.y, zoom: current,
            viewportX: viewportX, viewportY: viewportY
        )
        let viewport = CanvasZoomScale.viewport(
            keepingScreenX: center.x, screenY: center.y,
            canvasX: anchor.x, canvasY: anchor.y, zoom: zoom
        )
        return commit(zoom: zoom, viewportX: viewport.x, viewportY: viewport.y,
            minimumZoom: zoomRange.lowerBound, maximumZoom: zoomRange.upperBound)
    }

    static func commit(
        zoom: Double,
        viewportX: Double,
        viewportY: Double,
        minimumZoom: Double,
        maximumZoom: Double
    ) -> CanvasViewportPersistenceCommit? {
        guard zoom.isFinite, viewportX.isFinite, viewportY.isFinite else { return nil }
        let clampedZoom = CanvasZoomScale.clamped(
            zoom,
            minimum: minimumZoom,
            maximum: maximumZoom
        )
        guard clampedZoom.isFinite else { return nil }
        return CanvasViewportPersistenceCommit(
            zoom: clampedZoom,
            viewportX: viewportX,
            viewportY: viewportY
        )
    }
}

enum CanvasBackgroundPanCommitPolicy {
    static func commit(
        viewportX: Double,
        viewportY: Double,
        transientOffset: CGSize,
        startsOnNode: Bool
    ) -> CanvasBackgroundPanCommit? {
        guard !startsOnNode, transientOffset != .zero else { return nil }
        return CanvasBackgroundPanCommit(
            viewportX: viewportX + Double(transientOffset.width),
            viewportY: viewportY + Double(transientOffset.height)
        )
    }
}

enum CanvasBoxSelectionPolicy {
    static func selectedNodeIDs(
        selectionRect: CGRect,
        nodeRects: [CanvasFrameRect],
        hitSlop: CGFloat
    ) -> Set<String> {
        let safeHitSlop = max(0, hitSlop)
        return Set(nodeRects.compactMap { nodeRect in
            let expandedRect = CGRect(
                x: CGFloat(nodeRect.x) - safeHitSlop,
                y: CGFloat(nodeRect.y) - safeHitSlop,
                width: CGFloat(nodeRect.width) + safeHitSlop * 2,
                height: CGFloat(nodeRect.height) + safeHitSlop * 2
            )
            return selectionRect.intersects(expandedRect) ? nodeRect.id : nil
        })
    }
}

enum CanvasNodeDragDeltaPolicy {
    static func canvasDelta(screenTranslation: CGSize, zoom: CGFloat) -> CGSize {
        let safeZoom = CGFloat(CanvasZoomScale.safeZoom(Double(zoom), minimum: 0.01))
        return CGSize(
            width: screenTranslation.width / safeZoom,
            height: screenTranslation.height / safeZoom
        )
    }
}

enum CanvasNodeInteractionHitPolicy {
    static func backgroundDragTarget(
        at point: CanvasEdgePoint,
        nodeRects: [CanvasFrameRect],
        hitSlop: Double
    ) -> CanvasHitTarget {
        CanvasHitTesting.target(
            at: point,
            nodes: nodeRects,
            hitSlop: max(0, hitSlop)
        )
    }

    static func contentShapePadding(hitSlop _: Double) -> CGFloat {
        0
    }
}

enum CanvasNodeDragHitRectPolicy {
    static func hitRect(forVisualRect visualRect: CanvasFrameRect) -> CanvasFrameRect {
        visualRect
    }
}

enum CanvasOrganizationFrameDragPolicy {
    static func draggedNodeIDs(
        baseNodeIDs: Set<String>,
        frameRectsByID: [String: CanvasFrameRect],
        cardRects: [CanvasFrameRect],
        parentNodeIDsByCardID: [String: String?]
    ) -> Set<String> {
        var draggedIDs = baseNodeIDs
        var pending = Array(baseNodeIDs)
        var visited: Set<String> = []
        while let frameID = pending.popLast() {
            guard visited.insert(frameID).inserted else { continue }
            guard let frameRect = frameRectsByID[frameID] else { continue }
            let containedIDs = Set(CanvasFrameGeometry.childNodeIDs(inside: frameRect, candidates: cardRects))
            for cardRect in cardRects where containedIDs.contains(cardRect.id) || parentNodeIDsByCardID[cardRect.id] == frameID {
                if draggedIDs.insert(cardRect.id).inserted, frameRectsByID[cardRect.id] != nil {
                    pending.append(cardRect.id)
                }
            }
        }
        return draggedIDs
    }
}

enum CanvasNodeResizeCommitPolicy {
    static func resizedFrame(
        startFrame: CanvasFrameRect,
        screenDeltaWidth: Double,
        screenDeltaHeight: Double,
        zoom: Double,
        minimumWidth: Double,
        minimumHeight: Double
    ) -> CanvasFrameRect {
        let safeZoom = zoom.isFinite ? max(zoom, 0.01) : 1
        return CanvasFrameGeometry.resizedFrame(
            startFrame,
            deltaWidth: screenDeltaWidth / safeZoom,
            deltaHeight: screenDeltaHeight / safeZoom,
            minimumWidth: minimumWidth,
            minimumHeight: minimumHeight
        )
    }

    static func shouldCommitSizeChange(
        oldWidth: Double,
        oldHeight: Double,
        newWidth: Double,
        newHeight: Double,
        threshold: Double = 0.5
    ) -> Bool {
        let safeThreshold = max(0, threshold)
        return abs(newWidth - oldWidth) >= safeThreshold ||
            abs(newHeight - oldHeight) >= safeThreshold
    }
}

enum CanvasLockedNodeMutationPolicy {
    static func allowsSelection(isLocked _: Bool) -> Bool {
        true
    }

    static func allowsInspection(isLocked _: Bool) -> Bool {
        true
    }

    static func canMutateNode(isLocked: Bool) -> Bool {
        !isLocked
    }

    static func applyColor(_ raw: String, to node: CanvasNodeModel) -> Bool {
        guard !node.locked else { return false }
        let normalized = CanvasNodeColorStyle(rawValue: raw)?.normalizedRawValue ?? ""
        guard node.accentColorRaw != normalized else { return false }
        node.accentColorRaw = normalized
        node.updatedAt = .now
        return true
    }

    static func canMutateSelection(
        selectedNodeIDs: Set<String>,
        lockedNodeIDs: Set<String>
    ) -> Bool {
        !selectedNodeIDs.isEmpty && selectedNodeIDs.isDisjoint(with: lockedNodeIDs)
    }

    static func mutableNodeIDs(
        from nodeIDs: Set<String>,
        lockedNodeIDs: Set<String>
    ) -> Set<String> {
        nodeIDs.subtracting(lockedNodeIDs)
    }

    static func shouldExposeResizeHandle(isSelected: Bool, isLocked: Bool) -> Bool {
        isSelected && canMutateNode(isLocked: isLocked)
    }
}

enum CanvasCardChromeButtonKind: CaseIterable {
    case copy
    case details
    case delete
}

enum CanvasCardChromeButtonInteractionPolicy {
    static var parentDragShouldIncludeSubviewControls: Bool {
        false
    }

    static var parentDragGestureMask: GestureMask {
        parentDragShouldIncludeSubviewControls ? .all : .gesture
    }

    static func feedbackMessage(for kind: CanvasCardChromeButtonKind) -> String {
        switch kind {
        case .copy:
            "Copied"
        case .details:
            "Details"
        case .delete:
            "Deleted"
        }
    }

    static func visualScale(isPressed: Bool) -> Double {
        isPressed ? 0.92 : 1
    }

    static func backgroundOpacity(isActive: Bool, isPressed: Bool) -> Double {
        if isActive {
            return isPressed ? 0.34 : 0.22
        }
        return isPressed ? 0.22 : 0.1
    }

    static func shadowOpacity(isPressed: Bool) -> Double {
        isPressed ? 0.22 : 0.08
    }
}

enum CanvasInspectorOpenSource: CaseIterable {
    case cardInfoButton
    case cardTap
    case contextMenu
}

enum CanvasInspectorOpenPolicy {
    static func shouldOpenInspector(source: CanvasInspectorOpenSource) -> Bool {
        source == .cardInfoButton
    }
}

enum CanvasInspectorVisibilityPolicy {
    static let defaultVisibility = false

    static func toggled(from isVisible: Bool) -> Bool {
        !isVisible
    }
}

private enum CanvasRightRailPanel: String, CaseIterable, Identifiable {
    case inspector

    var id: String { rawValue }
}

enum CanvasStartLinkContextMenuTarget: CaseIterable {
    case card
    case frame
}

enum CanvasStartLinkContextMenuPolicy {
    static func shouldExposeStartLink(for target: CanvasStartLinkContextMenuTarget) -> Bool {
        switch target {
        case .card, .frame:
            true
        }
    }

    static func title(for target: CanvasStartLinkContextMenuTarget) -> String {
        switch target {
        case .card:
            "Start Link From This Card"
        case .frame:
            "Start Link From This Frame"
        }
    }
}

enum CanvasStartLinkKeyboardCommandPolicy {
    static let title = "Start Link From Selected Card"
    static let shortcutKey = "l"
    static let shortcutModifiers = "command"

    static func canStartLink(selectedNodeCount: Int) -> Bool {
        selectedNodeCount == 1
    }
}

enum CanvasConnectSelectedKeyboardCommandPolicy {
    static let title = "Connect Selected Cards"
    static let shortcutKey = "l"
    static let shortcutModifiers = "shift+command"

    static func canConnectSelected(selectedNodeCount: Int) -> Bool {
        selectedNodeCount == 2
    }
}

enum CanvasResourceCardDoubleClickPolicy {
    static func shouldOpenFinder(nodeObjectType: String?, hasResolvedResource: Bool) -> Bool {
        nodeObjectType == "resourcePin" && hasResolvedResource
    }
}

enum CanvasResourceDropStatusPolicy {
    static func statusText(
        baseStatusText: String,
        skippedIssues: [ResourceImportItemIssue]
    ) -> String {
        let prefix = "Canvas drop: \(baseStatusText)"
        let reasons = uniqueNonEmptyReasons(from: skippedIssues)
        guard !reasons.isEmpty else { return prefix }
        return "\(prefix) Skipped: \(reasons.joined(separator: "; "))."
    }

    private static func uniqueNonEmptyReasons(from issues: [ResourceImportItemIssue]) -> [String] {
        var seen: Set<String> = []
        var reasons: [String] = []
        for issue in issues {
            let reason = issue.reason.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !reason.isEmpty, seen.insert(reason).inserted else { continue }
            reasons.append(reason)
        }
        return reasons
    }
}

enum CanvasNoteCardEditingPolicy {
    static func isLinkedReference(objectType: String?) -> Bool {
        objectType?.hasPrefix("workweft.") == true
    }

    static func canRenameTitle(nodeType: CanvasNodeKind, objectType: String? = nil, isLocked: Bool = false) -> Bool {
        !isLocked && nodeType == .note && !isLinkedReference(objectType: objectType)
    }

    static func shouldStartTitleEditing(nodeType: CanvasNodeKind, clickCount: Int, objectType: String? = nil) -> Bool {
        canRenameTitle(nodeType: nodeType, objectType: objectType) && clickCount == 2
    }

    static func canEditBody(nodeType: CanvasNodeKind, rendersDetails: Bool, objectType: String? = nil, isLocked: Bool = false) -> Bool {
        !isLocked && nodeType == .note && rendersDetails && !isLinkedReference(objectType: objectType)
    }
}

enum CanvasResourceCardNotePolicy {
    static func noteText(nodeType: CanvasNodeKind, nodeBody: String, resourceNote: String?) -> String {
        if nodeType == .resource, let resourceNote {
            return resourceNote
        }
        return nodeBody
    }

    static func previewText(for note: String) -> String {
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "No description yet." : trimmed
    }

    static func usesEditableScrollableEditor(
        nodeType: CanvasNodeKind,
        isCollapsed: Bool,
        rendersDetails: Bool
    ) -> Bool {
        nodeType == .resource && !isCollapsed && rendersDetails
    }

    @discardableResult
    static func applyNoteChange(
        _ note: String,
        node: CanvasNodeModel,
        resource: ResourcePinModel?,
        now: Date = .now
    ) -> Bool {
        guard !node.locked, !CanvasNoteCardEditingPolicy.isLinkedReference(objectType: node.objectType) else { return false }
        var didChange = false
        if node.body != note {
            node.body = note
            didChange = true
        }
        if node.nodeType == .resource, let resource, resource.note != note {
            resource.note = note
            resource.updatedAt = now
            resource.refreshSearchText()
            didChange = true
        }
        if didChange {
            node.updatedAt = now
        }
        return didChange
    }
}

enum CanvasConnectionModeTransition: Equatable {
    case keepCurrentMode
    case select
}

struct CanvasConnectionCompletionApplicationState: Equatable {
    var nextSourceNodeId: String?
    var modeTransition: CanvasConnectionModeTransition
}

enum CanvasConnectionCompletionApplicationPolicy {
    static func state(targetNodeId: String, singleShot: Bool) -> CanvasConnectionCompletionApplicationState {
        let completion = CanvasConnectionPolicy.completion(targetNodeId: targetNodeId, singleShot: singleShot)
        return CanvasConnectionCompletionApplicationState(
            nextSourceNodeId: completion.nextSourceNodeId,
            modeTransition: completion.returnsToSelectMode ? .select : .keepCurrentMode
        )
    }
}

private struct CanvasChildParentSnapshot {
    let id: String
    let parentNodeId: String?

    init(_ node: CanvasNodeModel) {
        id = node.id
        parentNodeId = node.parentNodeId
    }
}

private func fetchCanvasNodeForUndo(id: String, in context: ModelContext) -> CanvasNodeModel? {
    let nodeId = id
    let descriptor = FetchDescriptor<CanvasNodeModel>(
        predicate: #Predicate { node in
            node.id == nodeId
        }
    )
    return try? context.fetch(descriptor).first
}

private func fetchCanvasEdgeForUndo(id: String, in context: ModelContext) -> CanvasEdgeModel? {
    let edgeId = id
    let descriptor = FetchDescriptor<CanvasEdgeModel>(
        predicate: #Predicate { edge in
            edge.id == edgeId
        }
    )
    return try? context.fetch(descriptor).first
}

enum CanvasGlowTheme: String, CaseIterable, Identifiable {
    case blue
    case minimal
    case off

    var id: String { rawValue }

    var title: String {
        switch self {
        case .blue: "Blue"
        case .minimal: "Minimal"
        case .off: "Off"
        }
    }
}

enum CanvasNodeMetrics {
    static let cardWidth = 214.0
    static let cardHeight = 132.0
    static let cardMinWidth = 180.0
    static let cardMinHeight = 112.0
    static let noteWidth = 240.0
    static let noteHeight = 180.0
    static let noteMinWidth = 180.0
    static let noteMinHeight = 140.0
    static let frameWidth = 360.0
    static let frameHeight = 250.0
    static let frameMinWidth = 240.0
    static let frameMinHeight = 160.0
    static let edgeTargetClearance = CanvasEdgeRouteDefaults.targetClearance
    static let edgeRoutingClearance = CanvasEdgeRouteDefaults.routingClearance
    static let zoomBaseline = CanvasZoomBaseline.standardBaseline
    static let zoomMinimum = CanvasZoomBaseline.minimumZoom
    static let zoomMaximum = CanvasZoomBaseline.maximumZoom
    static let zoomDisplayStep = 0.1
    static let interactionHitSlop = CanvasInteractionMetrics.nodeHitSlop
    static let viewportOverscan = 160.0
    static let viewportFitPadding = 72.0
    static let denseEdgeHandleLimit = 48
    static let scrollZoomCommitZoomEpsilon = 0.001
    static let scrollZoomCommitViewportEpsilon = 0.5
    static let textEditCommitDelayNanos: UInt64 = 350_000_000
}

private struct CanvasNodeDragSnapshot {
    let id: String
    let nodeType: CanvasNodeKind
    let rect: CanvasFrameRect
}

struct WorkspaceCanvasView: View {
    let workspaceWindowScopeController: WorkspaceWindowScopeController
    let canvasScope: WorkspaceCanvasScopeIdentity
    let nodeOwnershipReader: WorkspaceCanvasNodeOwnershipReader
    let canvas: CanvasModel
    let resources: [ResourcePinModel]
    let allResources: [ResourcePinModel]
    let workspaces: [WorkspaceModel]
    let snippets: [SnippetModel]
    let todos: [WorkspaceTodoModel]
    let todoGroups: [WorkspaceTodoGroupModel]
    let nodes: [CanvasNodeModel]
    let edges: [CanvasEdgeModel]
    let openTodoPanelRequest: WorkspaceTodoPanelOpenRequest?
    let onOpenTodoPanelRequestHandled: (WorkspaceTodoPanelOpenRequest) -> Void
    let onStatus: (String) -> Void
    let onInspect: (InspectorSelection) -> Void
    let onOpenWorkspace: (String) -> Void
    private(set) var clipboardService: ClipboardService = ClipboardService()
    @State private var worldDerivedCache = CanvasWorldDerivedCache()

    var body: some View {
        // Only observe committed model changes here. A camera or drag update
        // must not reread every SwiftData field to validate an unchanged cache.
        let workspaceID = canvas.workspaceId
        let paired = canvas.workweftBridgeState != nil
        let visibleSnippets = snippets.filter { $0.isVisible(inWorkspace: workspaceID) }
        let worldState = worldDerivedCache.state(
            nodes: nodes,
            resources: allResources.filter { $0.isVisible(inWorkspace: workspaceID) },
            snippets: visibleSnippets,
            edges: edges, isPaired: paired
        )
        WorkspaceCanvasEditor(
            workspaceWindowScopeController: workspaceWindowScopeController,
            canvasScope: canvasScope, nodeOwnershipReader: nodeOwnershipReader,
            canvas: canvas, isWorkweftBridge: paired,
            resources: resources.filter { $0.isVisible(inWorkspace: workspaceID) },
            workspaces: workspaces.filter { $0.id != workspaceID },
            workspacesById: Dictionary(workspaces.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }),
            snippets: visibleSnippets, todos: todos, todoGroups: todoGroups, nodes: nodes,
            worldState: worldState, openTodoPanelRequest: openTodoPanelRequest,
            onOpenTodoPanelRequestHandled: onOpenTodoPanelRequestHandled, onStatus: onStatus,
            onInspect: onInspect, onOpenWorkspace: onOpenWorkspace, clipboardService: clipboardService
        )
    }
}

private struct WorkspaceCanvasEditor: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var windowAllowsFlow = false
    @AppStorage(CanvasScrollZoomDirectionSettingsDescriptor.preferenceKey) private var scrollZoomDirectionRaw = AppPreferenceDefaults.canvasScrollZoomDirection
    @AppStorage(AppPreferenceKeys.canvasDefaultZoomPercent) private var canvasDefaultZoomPercent = AppPreferenceDefaults.canvasDefaultZoomPercent
    @AppStorage(AppPreferenceKeys.workspaceCanvasTodoPanelDefaultOpen) private var todoPanelDefaultOpen = AppPreferenceDefaults.workspaceCanvasTodoPanelDefaultOpen
    @AppStorage(AppPreferenceKeys.workspaceCanvasTodoDoneColumnDefaultOpen) private var todoDoneColumnDefaultOpen = AppPreferenceDefaults.workspaceCanvasTodoDoneColumnDefaultOpen
    @AppStorage(AppPreferenceKeys.canvasConnectSingleShot) private var connectSingleShot = AppPreferenceDefaults.canvasConnectSingleShot
    @AppStorage(AppPreferenceKeys.canvasAnimationFrameRate) private var canvasAnimationFrameRateRaw = AppPreferenceDefaults.canvasAnimationFrameRate
    @AppStorage(AppPreferenceKeys.canvasZoomCommitCadence) private var canvasZoomCommitCadenceRaw = AppPreferenceDefaults.canvasZoomCommitCadence
    @ObservedObject var workspaceWindowScopeController: WorkspaceWindowScopeController
    @StateObject private var interactionFrameDriver = CanvasInteractionFrameDriver()
    let canvasScope: WorkspaceCanvasScopeIdentity
    let nodeOwnershipReader: WorkspaceCanvasNodeOwnershipReader
    let canvas: CanvasModel
    let isWorkweftBridge: Bool
    let resources: [ResourcePinModel]
    let workspaces: [WorkspaceModel]
    let workspacesById: [String: WorkspaceModel]
    let snippets: [SnippetModel]
    let todos: [WorkspaceTodoModel]
    let todoGroups: [WorkspaceTodoGroupModel]
    let nodes: [CanvasNodeModel]
    let worldState: CanvasWorldDerivedState
    let openTodoPanelRequest: WorkspaceTodoPanelOpenRequest?
    let onOpenTodoPanelRequestHandled: (WorkspaceTodoPanelOpenRequest) -> Void
    let onStatus: (String) -> Void
    let onInspect: (InspectorSelection) -> Void
    let onOpenWorkspace: (String) -> Void
    let clipboardService: ClipboardService

    @State private var selectedNodeIDs: Set<String> = []
    @State private var organizationSelection: OrganizationSelection?
    @State private var organizedTaskID: String?
    @State private var pairedDraft: PairedCardDraft?
    @State private var isQuickNotePresented = false
    @State private var selectedEdgeIDs: Set<String> = []
    @State private var editingNodeIDs: Set<String> = []
    @State private var mode: CanvasInteractionMode = .select
    @State private var connectionSourceNodeId: String?
    @State private var selectionRect: CGRect?
    @State private var nodeDragStart: [String: CanvasNodeDragStart] = [:]
    @State private var nodeDragSnapshots: [String: CanvasNodeDragSnapshot] = [:]
    @State private var backgroundDragStartedOnNode: Bool?
    @State private var primaryDraggedNodeId: String?
    @State private var transientNodeOffsets: [String: CGSize] = [:]
    @State private var transientViewportOffset: CGSize = .zero
    @State private var transientZoomViewportOffset: CGSize = .zero
    @State private var edgeGeometryCache = CanvasEdgeGeometryCache()
    @State private var zoomStart: Double?
    @State private var magnifyAnchor: CanvasEdgePoint?
    @State private var transientZoom: Double?
    // This local fit belongs to the window, not the paired document. It is
    // intentionally separate from gesture state that flushes on disappearance.
    @State private var navigationViewport: CanvasViewportFitResult?
    @State private var isDropTarget = false
    @State private var suppressedTapNodeId: String?
    @State private var resizeStartSizes: [String: CGSize] = [:]
    @State private var transientNodeSizes: [String: CGSize] = [:]
    @State private var resizingNodeId: String?
    @State private var canvasRightRailPanel: CanvasRightRailPanel? = CanvasInspectorVisibilityPolicy.defaultVisibility ? .inspector : nil
    @State private var isTodoPanelOpen = AppPreferenceDefaults.workspaceCanvasTodoPanelDefaultOpen
    @State private var isTodoDoneColumnOpen = false
    @State private var isTodoPanelInitialized = false
    @State private var handledOpenTodoPanelRequestID = 0
    @State private var edgeControlDragStart: [String: CGPoint] = [:]
    @State private var transientEdgeControlPoints: [String: CGPoint] = [:]
    @State private var frameDragControlPointEdgeIDs: Set<String> = []
    @State private var frameDragControlPointSnapshotsByID: [String: CanvasEdgeControlPointSnapshot] = [:]
    @State private var canvasSurfaceSize: CGSize = .zero
    @State private var webCardDraft = ""
    @State private var pendingNodeTextCommitTasks: [String: Task<Void, Never>] = [:]
    @Environment(\.undoManager) private var undoManager

    private var zoom: CGFloat {
        CGFloat(effectiveZoom)
    }

    private var baseZoom: Double { navigationViewport?.zoom ?? canvas.zoom }
    private var baseViewportX: Double { navigationViewport?.viewportX ?? canvas.viewportX }
    private var baseViewportY: Double { navigationViewport?.viewportY ?? canvas.viewportY }

    private var effectiveZoom: Double {
        CanvasZoomScale.clamped(transientZoom ?? baseZoom, minimum: editBounds.zoom.lowerBound, maximum: editBounds.zoom.upperBound)
    }

    private var zoomBaseline: Double {
        CanvasZoomBaseline.actualZoom(
            percent: canvasDefaultZoomPercent,
            standardBaseline: CanvasNodeMetrics.zoomBaseline,
            minimum: editBounds.zoom.lowerBound,
            maximum: editBounds.zoom.upperBound
        )
    }

    private var effectiveViewportX: Double {
        editBounds.position(baseViewportX + Double(transientViewportOffset.width) + Double(transientZoomViewportOffset.width))
    }

    private var effectiveViewportY: Double {
        editBounds.position(baseViewportY + Double(transientViewportOffset.height) + Double(transientZoomViewportOffset.height))
    }

    // Geometry stays in model coordinates. Saving a camera gesture must not
    // relayout cards or regenerate curves at a different coordinate scale.
    private var worldRenderZoom: Double { 1 }
    private var worldRenderViewportX: Double { 0 }
    private var worldRenderViewportY: Double { 0 }

    private var liveWorldTransform: CanvasViewportVisualTransform {
        CanvasLiveViewportTransformPolicy.transform(
            baseZoom: worldRenderZoom,
            baseViewportX: worldRenderViewportX,
            baseViewportY: worldRenderViewportY,
            liveZoom: effectiveZoom,
            liveViewportX: effectiveViewportX,
            liveViewportY: effectiveViewportY
        )
    }

    private var workflowNodes: [CanvasNodeModel] {
        nodes
    }

    private var editBounds: CanvasEditingBounds { CanvasEditingBounds(paired: isWorkweftBridge) }

    private var canvasUndoContext: MainActorUndoContext {
        MainActorUndoContext(context: modelContext, onStatus: onStatus, pairedCanvasID: isWorkweftBridge ? canvas.id : nil)
    }

    private var nodeObservationFingerprint: String {
        // Only a pending or issued deep link needs a byte-exact ownership proof.
        guard workspaceWindowScopeController.activeCanvasNodeTarget != nil else { return "" }
        return WorkspaceCanvasNodeObservationFingerprint.make(
            records: nodes.map {
                WorkspaceCanvasNodeObservationRecord(
                    nodeID: $0.id,
                    canvasID: $0.canvasId
                )
            }
        )
    }

    private var canvasNodeOwnershipObservation: WorkspaceCanvasNodeOwnershipObservation {
        WorkspaceCanvasNodeOwnershipObservation(
            scope: canvasScope,
            flow: workspaceWindowScopeController.canvasNodeOpenFlow,
            fingerprint: nodeObservationFingerprint
        )
    }

    private var workflowNodeById: [String: CanvasNodeModel] {
        worldState.snapshot.nodeById
    }

    private var resourcesById: [String: ResourcePinModel] {
        worldState.snapshot.resourcesById
    }

    private var snippetsById: [String: SnippetModel] {
        worldState.snapshot.snippetsById
    }

    private var visibleEdges: [CanvasEdgeModel] {
        worldState.snapshot.visibleEdges
    }

    private var glowTheme: CanvasGlowTheme {
        guard canvas.animationsEnabled else { return .off }
        return CanvasGlowTheme(rawValue: canvas.linkAnimationThemeRaw) ?? .blue
    }

    private var flowEnabled: Bool {
        isEnabled && windowAllowsFlow && scenePhase == .active && canvas.animationsEnabled &&
            !isQuickNotePresented && organizationSelection == nil && pairedDraft == nil
    }

    private var isCanvasInteracting: Bool {
        !nodeDragStart.isEmpty ||
            transientViewportOffset != .zero ||
            transientZoomViewportOffset != .zero ||
            transientZoom != nil ||
            resizingNodeId != nil ||
            !edgeControlDragStart.isEmpty
    }

    private var isEdgeGlowSuspendingInteraction: Bool {
        CanvasEdgeAnimationInteractionPolicy.shouldDeferGlowAnimation(
            isNodeDragging: !nodeDragStart.isEmpty,
            isViewportMoving: transientViewportOffset != .zero,
            isZooming: transientZoomViewportOffset != .zero || transientZoom != nil,
            isResizing: resizingNodeId != nil || !transientNodeSizes.isEmpty,
            isEdgeControlDragging: !edgeControlDragStart.isEmpty
        )
    }

    private func shouldReducePeerCardDetails(visibleCardCount: Int) -> Bool {
        CanvasCardDetailInteractionPolicy.shouldReducePeerDetails(
            isNodeDragging: !nodeDragStart.isEmpty,
            isViewportMoving: transientViewportOffset != .zero,
            isZooming: transientZoomViewportOffset != .zero || transientZoom != nil,
            isResizing: resizingNodeId != nil || !transientNodeSizes.isEmpty,
            isEdgeControlDragging: !edgeControlDragStart.isEmpty,
            visibleCardCount: visibleCardCount
        )
    }

    private var nodeInteractionHitPadding: CGFloat {
        CGFloat(worldScreenMetric(
            Double(CanvasNodeInteractionHitPolicy.contentShapePadding(hitSlop: CanvasNodeMetrics.interactionHitSlop))
        ))
    }

    private var globalResources: [ResourcePinModel] {
        orderedResourceMenuItems(resourcesById.values.filter { $0.scope == .global })
    }

    private var currentWorkspaceResources: [ResourcePinModel] {
        orderedResourceMenuItems(resourcesById.values.filter { $0.scope == .workspace })
    }

    private func orderedResourceMenuItems(_ resources: [ResourcePinModel]) -> [ResourcePinModel] {
        resources.map { (resource: $0, name: $0.displayName) }.sorted {
            let nameComparison = $0.name.localizedStandardCompare($1.name)
            if nameComparison != .orderedSame {
                return nameComparison == .orderedAscending
            }
            return $0.resource.id < $1.resource.id
        }.map(\.resource)
    }

    @discardableResult
    private func saveModelChanges(
        failurePrefix: String, successStatus: String? = nil,
        validateGraph: Bool = false, allowingRepair: Bool = false
    ) -> Bool {
        do {
            let warning: String?
            if isWorkweftBridge, validateGraph {
                warning = try CanvasBridgeEditing.save(canvas, context: modelContext, allowingRepair: allowingRepair)
            } else {
                try modelContext.save()
                warning = nil
            }
            if let status = warning ?? successStatus { onStatus(status) }
            return true
        } catch {
            modelContext.rollback()
            onStatus("\(failurePrefix): \(error.localizedDescription)")
            return false
        }
    }

    private func canBeginCanvasChange() -> Bool {
        guard isEnabled else { return false }
        guard isWorkweftBridge else { return true }
        do {
            try CanvasBridgeEditing.requireCleanContext(canvas, context: modelContext)
            return true
        } catch {
            onStatus(error.localizedDescription)
            return false
        }
    }

    @discardableResult
    private func persistCanvasViewport(
        zoom: Double,
        viewportX: Double,
        viewportY: Double,
        failurePrefix: String,
        successStatus: String? = nil
    ) -> Bool {
        guard let commit = CanvasViewportPersistencePolicy.commit(
            zoom: zoom,
            viewportX: viewportX,
            viewportY: viewportY,
            minimumZoom: editBounds.zoom.lowerBound,
            maximumZoom: editBounds.zoom.upperBound
        ) else {
            onStatus("\(failurePrefix): ignored invalid canvas viewport")
            return false
        }
        return persistCanvasViewport(commit, failurePrefix: failurePrefix, successStatus: successStatus)
    }

    @discardableResult
    private func persistCanvasViewport(
        _ commit: CanvasViewportPersistenceCommit,
        failurePrefix: String,
        successStatus: String? = nil
    ) -> Bool {
        guard canBeginCanvasChange() else { return false }
        var commit = commit
        commit.viewportX = editBounds.position(commit.viewportX)
        commit.viewportY = editBounds.position(commit.viewportY)
        if canvas.zoom == commit.zoom, canvas.viewportX == commit.viewportX, canvas.viewportY == commit.viewportY {
            navigationViewport = nil
            if let successStatus { onStatus(successStatus) }
            return true
        }
        canvas.zoom = commit.zoom
        canvas.viewportX = commit.viewportX
        canvas.viewportY = commit.viewportY
        canvas.updatedAt = .now
        let saved = saveModelChanges(failurePrefix: failurePrefix, successStatus: successStatus,
            validateGraph: true, allowingRepair: true)
        if saved { navigationViewport = nil }
        return saved
    }

    var body: some View {
        GeometryReader { proxy in
            let taskPanelHeight = todoPanelHeight(for: proxy.size.height)

            VStack(spacing: 10) {
                HStack(spacing: 12) {
                    canvasLeftRail(compact: proxy.size.height - (isWorkweftBridge ? 0 : taskPanelHeight + 10) < 600)
                        .frame(width: CanvasSideRailLayout.leftRailWidth)
                    canvasSurface
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    if let canvasRightRailPanel {
                        canvasRightRail(for: canvasRightRailPanel)
                            .frame(width: canvasRightRailWidth(for: canvasRightRailPanel, availableWidth: proxy.size.width))
                            .transition(.move(edge: .trailing).combined(with: .opacity))
                    }
                }

                if !isWorkweftBridge {
                    WorkspaceTodoBoardView(
                        workspaceId: canvas.workspaceId,
                        resources: resources,
                        todos: todos,
                        groups: todoGroups,
                        isOpen: $isTodoPanelOpen,
                        isDoneColumnOpen: $isTodoDoneColumnOpen,
                        onStatus: onStatus,
                        expandedHeight: taskPanelHeight,
                        initialTaskID: organizedTaskID,
                        onInitialTaskHandled: { id in
                            if organizedTaskID == id { organizedTaskID = nil }
                        }
                    )
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: canvasRightRailPanel)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: isTodoPanelOpen)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: isTodoDoneColumnOpen)
        .sheet(item: $organizationSelection) { selection in
            OrganizationSheet(selection: selection) { proposal, request in
                let taskID = try OrganizationApplyService.apply(proposal, request: request, selection: selection,
                    canvas: canvas, context: modelContext, undoManager: undoManager, onUndoError: onStatus)
                if let taskID {
                    // The board consumes the target once, after both the row
                    // and the expanded panel exist. Preserve the user's layout.
                    organizedTaskID = taskID
                    onStatus(isTodoPanelOpen ? "Tasks added. Use Undo to remove them."
                        : "Tasks added. Open Tasks to see them, or use Undo to remove them.")
                } else {
                    onStatus("Organization applied. Use Undo to restore the previous state.")
                }
            }
        }
        .sheet(isPresented: $isQuickNotePresented) {
            QuickNoteCaptureSheet { title, body in
                let point = nextNodePosition()
                let node = CanvasNodeModel(canvasId: canvas.id, title: title, body: body,
                    nodeType: .note, x: point.x, y: point.y,
                    width: CanvasNodeMetrics.noteWidth, height: CanvasNodeMetrics.noteHeight)
                try CanvasBridgeEditing.insert(node, canvas: canvas, context: modelContext)
                selectedNodeIDs = [node.id]
                selectedEdgeIDs = []
                onStatus(isWorkweftBridge ? "Note saved." : "Note saved. Select it to organize or turn it into tasks.")
            }
        }
        .sheet(item: $pairedDraft) { draft in
            PairedCardTextSheet(draft: draft) { text in
                guard let node = workflowNodeById[draft.id] else {
                    throw WorkweftBridgeError("This card is no longer available. Copy your draft before closing.")
                }
                let warning = try CanvasBridgeEditing.saveText(text, draft: draft, node: node,
                    canvas: canvas, context: modelContext)
                onStatus(warning ?? "Card text saved.")
            }
        }
        .onAppear {
            if !isTodoPanelInitialized {
                initializeTodoPanelDefaults()
            }
            handleOpenTodoPanelRequest(openTodoPanelRequest)
        }
            .onDisappear {
                flushPendingScrollZoomCommit()
                flushPendingNodeTextCommits()
                interactionFrameDriver.cancelAll()
            }
            .onChange(of: canvasDefaultZoomPercent) { _, _ in
                onStatus("Canvas display baseline updated")
            }
            .onChange(of: worldState.edgeIDs) { _, edgeIDs in
                selectedEdgeIDs.formIntersection(Set(edgeIDs))
            }
            .onChange(of: worldState.nodeIDs) { _, nodeIDs in
                reconcileNodeState(existingNodeIDs: Set(nodeIDs))
            }
            .onChange(of: canvasNodeOwnershipObservation, initial: true) { _, _ in
                reconcileCanvasNodeOwnership()
            }
            .onChange(of: canvasSurfaceSize) { _, _ in
                consumeReadyCanvasNodeOpenRequest()
            }
            .onChange(of: canvas.id) { _, _ in
                organizationSelection = nil
                organizedTaskID = nil
                pairedDraft = nil
                isQuickNotePresented = false
                initializeTodoPanelDefaults()
                resetTransientCanvasInteractionState()
            }
            .onChange(of: openTodoPanelRequest) { _, request in
                handleOpenTodoPanelRequest(request)
            }
            .background(canvasCommandShortcuts.frame(width: 0, height: 0).opacity(0))
    }

    private func reconcileCanvasNodeOwnership() {
        let previousError = workspaceWindowScopeController.canvasNodeOpenRecoverableError
        let result = workspaceWindowScopeController.reconcileCanvasNodeOwnership(
            scope: canvasScope,
            nodeObservationFingerprint: nodeObservationFingerprint,
            reader: nodeOwnershipReader
        )
        if case .ready = result {
            consumeReadyCanvasNodeOpenRequest()
        }
        if workspaceWindowScopeController.canvasNodeOpenRecoverableError != previousError,
           let message = workspaceWindowScopeController.canvasNodeOpenRecoverableError {
            onStatus(message)
        }
    }

    private func consumeReadyCanvasNodeOpenRequest() {
        guard case let .issued(target, request, _) =
                workspaceWindowScopeController.canvasNodeOpenFlow
        else {
            return
        }
        let decision = workspaceWindowScopeController.consumeCanvasNodeOpenRequestForRender(
            target: target,
            request: request,
            scope: canvasScope,
            nodeObservationFingerprint: nodeObservationFingerprint,
            renderedNodeIDs: workflowNodes.map(\.id),
            surfaceWidth: Double(canvasSurfaceSize.width),
            surfaceHeight: Double(canvasSurfaceSize.height)
        )
        switch decision {
        case .accept:
            guard let node = workflowNodes.first(where: { $0.id == request.nodeID }) else {
                return
            }
            selectedNodeIDs = [request.nodeID]
            selectedEdgeIDs = []
            fitViewport(to: [node], status: "Opened card", temporary: isWorkweftBridge)
        case .rejectAndConsume, .defer:
            break
        }
    }

    private func initializeTodoPanelDefaults() {
        let state = TodoBoardStartupPolicy.initialState(
            defaultPanelOpen: todoPanelDefaultOpen,
            defaultDoneColumnOpen: todoDoneColumnDefaultOpen
        )
        isTodoPanelOpen = state.isPanelOpen
        isTodoDoneColumnOpen = state.isDoneColumnOpen
        isTodoPanelInitialized = true
    }

    private func handleOpenTodoPanelRequest(_ request: WorkspaceTodoPanelOpenRequest?) {
        guard WorkspaceTodoPanelOpenRequestPolicy.shouldHandle(
            request,
            forWorkspaceID: canvas.workspaceId,
            handledRequestID: handledOpenTodoPanelRequestID
        ) else {
            return
        }
        guard let request else { return }
        if !isTodoPanelInitialized {
            initializeTodoPanelDefaults()
        }
        isTodoPanelOpen = true
        handledOpenTodoPanelRequestID = request.id
        onOpenTodoPanelRequestHandled(request)
    }

    private func resetTransientCanvasInteractionState() {
        interactionFrameDriver.cancelAll()
        navigationViewport = nil
        flushPendingNodeTextCommits()
        selectedNodeIDs.removeAll()
        selectedEdgeIDs.removeAll()
        editingNodeIDs.removeAll()
        mode = .select
        connectionSourceNodeId = nil
        selectionRect = nil
        nodeDragStart.removeAll()
        nodeDragSnapshots.removeAll()
        backgroundDragStartedOnNode = nil
        primaryDraggedNodeId = nil
        transientNodeOffsets.removeAll()
        transientViewportOffset = .zero
        transientZoomViewportOffset = .zero
        zoomStart = nil
        magnifyAnchor = nil
        transientZoom = nil
        isDropTarget = false
        suppressedTapNodeId = nil
        resizeStartSizes.removeAll()
        transientNodeSizes.removeAll()
        resizingNodeId = nil
        edgeControlDragStart.removeAll()
        transientEdgeControlPoints.removeAll()
        frameDragControlPointEdgeIDs.removeAll()
        frameDragControlPointSnapshotsByID.removeAll()
    }

    private var canvasCommandShortcuts: some View {
        Group {
            Button(CanvasStartLinkKeyboardCommandPolicy.title) {
                startLinkCommand()
            }
            .keyboardShortcut(KeyEquivalent(Character(CanvasStartLinkKeyboardCommandPolicy.shortcutKey)), modifiers: .command)
            .disabled(!CanvasStartLinkKeyboardCommandPolicy.canStartLink(selectedNodeCount: selectedNodeIDs.count))

            Button(CanvasConnectSelectedKeyboardCommandPolicy.title) {
                connectSelected()
            }
            .keyboardShortcut(KeyEquivalent(Character(CanvasConnectSelectedKeyboardCommandPolicy.shortcutKey)), modifiers: [.command, .shift])
            .disabled(!CanvasConnectSelectedKeyboardCommandPolicy.canConnectSelected(selectedNodeCount: selectedNodeIDs.count))

            Button("Reverse Selected Link") {
                reverseSelectedLink()
            }
            .keyboardShortcut("r", modifiers: [.command, .shift])
            .disabled(selectedEdgeIDs.count != 1)
        }
        .accessibilityHidden(true)
    }

    private func todoPanelHeight(for availableHeight: CGFloat) -> CGFloat {
        guard isTodoPanelOpen else { return 42 }
        return min(240, max(180, availableHeight * 0.22))
    }

    private func canvasLeftRail(compact: Bool) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("Canvas").font(.headline)
                Spacer(minLength: 4)
                Button {
                    toggleRightRailPanel(.inspector)
                } label: {
                    Image(systemName: "sidebar.right").frame(width: 16, height: 16)
                }
                .buttonStyle(CanvasRailButtonStyle(isActive: canvasRightRailPanel == .inspector))
                .help(canvasRightRailPanel == .inspector ? "Hide canvas inspector" : "Show canvas inspector")
                .accessibilityLabel(canvasRightRailPanel == .inspector ? "Hide canvas inspector" : "Show canvas inspector")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            ScrollView {
                VStack(alignment: .leading, spacing: compact ? 10 : 14) {
                    canvasAddControls
                    canvasModeControls(compact: compact)
                    if !isWorkweftBridge { organizeSelectionButton }
                    canvasFlowPicker
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
            }
            .defaultScrollAnchor(.top)
            .id(canvas.id)

            Divider().padding(.horizontal, 12)
            canvasZoomControls.padding(12)
        }
        .font(.system(size: 12))
        .groupBoxStyle(CanvasRailSectionStyle())
        .background(Color(nsColor: .windowBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private var canvasAddControls: some View {
        GroupBox("Add") {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Button(action: addNoteNode) {
                        Label("Note", systemImage: "note.text.badge.plus")
                            .frame(maxWidth: .infinity)
                    }
                    .keyboardShortcut("n", modifiers: [.command, .shift])
                    .help("Add a note (⇧⌘N)")

                    Button(action: addFrameNode) {
                        Label("Frame", systemImage: "rectangle.dashed")
                            .frame(maxWidth: .infinity)
                    }
                    .help("Add an organization frame")
                }

                if !isWorkweftBridge {
                    Menu {
                        let currentResources = currentWorkspaceResources
                        resourceMenuSection(title: "Global Library", resources: globalResources)
                        if !currentResources.isEmpty {
                            Divider()
                            resourceMenuSection(title: "Current Workspace", resources: currentResources)
                        }
                    } label: {
                        Label("Resource", systemImage: "folder.badge.plus")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .disabled(resourcesById.isEmpty)
                    .help(resourcesById.isEmpty ? "Drop a file or folder onto the canvas" : "Add a resource card")

                    Menu {
                        ForEach(snippets) { snippet in
                            Button(snippet.title) { addSnippetNode(snippet) }
                        }
                    } label: {
                        Label("Snippet", systemImage: "text.badge.plus")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .disabled(snippets.isEmpty)
                    .help("Add a prompt or command from Snippets")

                    Menu {
                        ForEach(workspaces) { workspace in
                            Button(workspace.title) { addWorkspaceNode(workspace) }
                        }
                    } label: {
                        Label("Workspace", systemImage: "rectangle.3.group")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .disabled(workspaces.isEmpty)

                    HStack(spacing: 6) {
                        TextField("Web address", text: $webCardDraft)
                            .textFieldStyle(.roundedBorder)
                            .accessibilityLabel("Web address for a new card")
                            .onSubmit(addWebNode)
                        Button(action: addWebNode) {
                            Image(systemName: "plus").frame(width: 16, height: 16)
                        }
                        .disabled(webCardDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .accessibilityLabel("Add web page card")
                        .help("Add web page card")
                    }
                }
            }
            .buttonStyle(CanvasRailButtonStyle())
        }
    }

    private func canvasModeControls(compact: Bool) -> some View {
        let layout = compact
            ? AnyLayout(HStackLayout(spacing: 6))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
        return GroupBox("Mode") {
            VStack(alignment: .leading, spacing: 6) {
                layout {
                    ForEach(CanvasInteractionMode.allCases) { item in
                        Button {
                            mode = item
                            selectionRect = nil
                            connectionSourceNodeId = nil
                        } label: {
                            if compact {
                                Image(systemName: item.systemImage)
                                    .frame(maxWidth: .infinity, minHeight: 16)
                            } else {
                                HStack {
                                    Label(item.title, systemImage: item.systemImage)
                                    Spacer(minLength: 4)
                                    Text("⌘\(String(item.shortcut.character))")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                        .accessibilityHidden(true)
                                }
                            }
                        }
                        .buttonStyle(CanvasRailButtonStyle(isActive: mode == item))
                        .keyboardShortcut(item.shortcut, modifiers: .command)
                        .help("\(item.title) (⌘\(String(item.shortcut.character)))\n\(item.help)")
                        .accessibilityLabel(item.title)
                        .accessibilityValue(mode == item ? "Selected" : "")
                    }
                }

                Toggle("Single Connect", isOn: $connectSingleShot)
                    .toggleStyle(.checkbox)
                    .help("After creating a link, return to Select mode.")
            }
        }
    }

    private var organizeSelectionButton: some View {
        Button {
            flushPendingScrollZoomCommit()
            flushPendingNodeTextCommits()
            let selection = OrganizationSelection(canvas: canvas,
                nodes: workflowNodes.filter { selectedNodeIDs.contains($0.id) },
                contextNodes: workflowNodes, edges: visibleEdges)
            if !selection.cards.isEmpty { organizationSelection = selection }
        } label: {
            Label("Organize selected", systemImage: "sparkles")
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(CanvasRailButtonStyle())
        .disabled(!selectedNodeIDs.contains { id in
            guard let node = workflowNodeById[id] else { return false }
            return !node.locked && node.nodeType != .groupFrame
        })
        .help("Select editable cards to summarize, group, extract tasks, or arrange. Preview before applying.")
    }

    private var canvasFlowPicker: some View {
        Picker("Link flow", selection: Binding(
            get: { glowTheme },
            set: { theme in
                canvas.linkAnimationThemeRaw = theme.rawValue
                canvas.animationsEnabled = theme != .off
                canvas.updatedAt = .now
                saveModelChanges(failurePrefix: "Could not save glow setting")
            }
        )) {
            ForEach(CanvasGlowTheme.allCases) { theme in
                Text(theme.title).tag(theme)
            }
        }
        .pickerStyle(.menu)
        .help("Link animation pauses in inactive windows, Low Power Mode and Reduce Motion.")
    }

    private var canvasZoomControls: some View {
        let percent = CanvasZoomScale.displayPercent(forZoom: effectiveZoom, baseline: zoomBaseline)
        return VStack(spacing: 6) {
            HStack(spacing: 6) {
                Button {
                    setZoom(effectiveZoom - zoomBaseline * CanvasNodeMetrics.zoomDisplayStep)
                } label: {
                    Image(systemName: "minus.magnifyingglass").frame(width: 20, height: 16)
                }
                .keyboardShortcut("-", modifiers: .command)
                .disabled(effectiveZoom <= editBounds.zoom.lowerBound)
                .help("Zoom out (⌘−)")
                .accessibilityLabel("Zoom out")

                Button { setZoom(zoomBaseline) } label: {
                    Text("\(percent)%").monospacedDigit().frame(maxWidth: .infinity)
                }
                .keyboardShortcut("0", modifiers: .command)
                .help("Reset canvas scale to 100% (⌘0)")
                .accessibilityLabel("Reset canvas scale to 100%")
                .accessibilityValue("\(percent)%")

                Button {
                    setZoom(effectiveZoom + zoomBaseline * CanvasNodeMetrics.zoomDisplayStep)
                } label: {
                    Image(systemName: "plus.magnifyingglass").frame(width: 20, height: 16)
                }
                .keyboardShortcut("+", modifiers: .command)
                .disabled(effectiveZoom >= editBounds.zoom.upperBound)
                .help("Zoom in (⌘+)")
                .accessibilityLabel("Zoom in")
            }
            HStack(spacing: 6) {
                Button(action: fitAllNodes) {
                    Text("Fit All").lineLimit(1).frame(width: 48)
                }
                .help("Fit all cards")
                .accessibilityLabel("Fit all cards")
                .disabled(workflowNodes.isEmpty)

                Button(action: fitSelectedNodes) {
                    Text("Fit Selection").lineLimit(1).fixedSize().frame(maxWidth: .infinity)
                }
                .help("Fit selected cards")
                .accessibilityLabel("Fit selected cards")
                .disabled(selectedNodeIDs.isEmpty)
            }
        }
        .buttonStyle(CanvasRailButtonStyle())
    }

    @ViewBuilder
    private func resourceMenuSection(title: String, resources: [ResourcePinModel]) -> some View {
        if resources.isEmpty {
            Text("\(title): None")
                .foregroundStyle(.secondary)
        } else {
            Menu(title) {
                ForEach(resources) { resource in
                    Button(resource.displayName) { addResourceNode(resource) }
                }
            }
        }
    }

    private func toggleRightRailPanel(_ panel: CanvasRightRailPanel) {
        canvasRightRailPanel = canvasRightRailPanel == panel ? nil : panel
    }

    private func canvasRightRailWidth(for panel: CanvasRightRailPanel, availableWidth: Double) -> Double {
        switch panel {
        case .inspector:
            CanvasSideRailLayout.rightRailWidth(availableWidth: availableWidth)
        }
    }

    @ViewBuilder
    private func canvasRightRail(for panel: CanvasRightRailPanel) -> some View {
        switch panel {
        case .inspector:
            canvasInspectorRail
        }
    }

    private var canvasInspectorRail: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                GroupBox("Selection") {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(selectionSummary)
                            .font(.callout)
                            .lineLimit(3)
                            .fixedSize(horizontal: false, vertical: true)
                            .help(selectionSummary)
                        if let selectedNode {
                            Button(action: openSelectedNode) {
                                Label("Open", systemImage: "arrow.up.forward.app")
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            Button(action: copySelectedNode) {
                                Label("Copy", systemImage: "doc.on.doc")
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            if selectedResource != nil {
                                Button(action: createAliasForSelectedNode) {
                                    Label("Create Alias", systemImage: "arrowshape.turn.up.right")
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                            if selectedNode.locked {
                                Label("Locked", systemImage: "lock").foregroundStyle(.secondary)
                            }
                        }
                        if !selectedNodeIDs.isEmpty {
                            Button(role: .destructive, action: deleteSelectedNodes) {
                                Label(selectedNodeIDs.count == 1 ? "Delete Card" : "Delete Cards", systemImage: "trash")
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .disabled(selectedNodeIDsContainLockedNode)
                        }
                    }
                }

                if !selectedEdgeIDs.isEmpty || selectedNodeIDs.count == 1 || selectedNodeIDs.count == 2 {
                    canvasConnectionControls
                }

                if let selectedNode, !selectedNode.locked {
                    GroupBox("Card Color") {
                        CanvasCardColorEditor(
                            styleRaw: selectedNode.accentColorRaw,
                            onStyleChange: { updateNodeColor(selectedNode, to: $0) }
                        )
                        .id(selectedNode.id)
                    }
                }

                GroupBox("Layout") {
                    VStack(alignment: .leading, spacing: 6) {
                        if selectedNodeIDs.count > 1 {
                            Button(action: alignLeft) {
                                Label("Align Left", systemImage: "align.horizontal.left")
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .disabled(selectedNodeIDsContainLockedNode)

                            Button(action: alignTop) {
                                Label("Align Top", systemImage: "align.vertical.top")
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .disabled(selectedNodeIDsContainLockedNode)
                        }
                        Button(action: autoArrange) {
                            Label("Auto Arrange", systemImage: "square.grid.3x3")
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .disabled(!hasMutableCanvasNodes)
                        .help("Arrange the whole canvas. Locked groups stay in place.")
                    }
                }
            }
            .buttonStyle(.bordered)
            .groupBoxStyle(CanvasRailSectionStyle())
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private var canvasConnectionControls: some View {
        GroupBox("Connections") {
            VStack(alignment: .leading, spacing: 6) {
                if let id = selectedEdgeIDs.first, let edge = worldState.snapshot.edgeById[id] {
                    if let source = workflowNodeById[edge.sourceNodeId], let target = workflowNodeById[edge.targetNodeId] {
                        Text("\(source.title) → \(target.title)")
                            .lineLimit(3)
                            .help("\(source.title) → \(target.title)")
                    }
                    if !edge.label.isEmpty {
                        Text(edge.label)
                            .font(.callout.weight(.medium))
                            .lineLimit(3)
                            .help(edge.label)
                    }
                }
                if mode == .connect || !selectedEdgeIDs.isEmpty {
                    Text(connectionSummary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if selectedNodeIDs.count == 1 {
                    Button(action: startLinkCommand) {
                        Label("Start Link", systemImage: "arrowshape.turn.up.right")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .help("Start a link from this card (⌘L)")
                }
                if selectedNodeIDs.count == 2 {
                    Button(action: connectSelected) {
                        Label("Connect Cards", systemImage: "link")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .help("Connect selected cards (⇧⌘L)")
                }
                if selectedEdgeIDs.count == 1 {
                    Button(action: reverseSelectedLink) {
                        Label("Reverse Link", systemImage: "arrow.left.arrow.right")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .help("Reverse selected link (⇧⌘R)")
                }
                if !selectedEdgeIDs.isEmpty || selectedNodeIDs.count == 2 {
                    Button(role: .destructive, action: deleteSelectedConnections) {
                        Label("Delete Link", systemImage: "link.badge.minus")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .help("Delete only the connection. Keep both cards.")
                }
            }
        }
    }

    private var canvasSurface: some View {
        GeometryReader { proxy in
            let snapshot = worldState.snapshot
            let worldTransform = liveWorldTransform
            let nodeVisibleRect = worldVisibleScreenRect(for: proxy.size)
            let edgeVisibleRect = worldEdgeVisibleScreenRect(for: proxy.size)
            // Keep overscan for candidate selection and handles, never for the
            // raster backing itself. A small guard covers the largest arrow.
            let edgeViewport = worldEdgeRenderRect(for: proxy.size)
            let edgeScreenMetrics = worldEdgeScreenMetrics
            let edgeControlMetrics = worldEdgeControlScreenMetrics
            let hitSlop = worldScreenMetric(CanvasNodeMetrics.interactionHitSlop, liveWorldScale: worldTransform.scale)
            let visible = snapshot.visibleNodes(
                in: nodeVisibleRect.insetBy(dx: -hitSlop, dy: -hitSlop),
                retaining: retainedNodeIDs
            )
            let visibleFrameNodes = visible.frames
            let visibleCardNodes = visible.cards
            let visibleNodeCount = visibleFrameNodes.count + visibleCardNodes.count
            let movingNodeIDs = Set(nodeDragStart.keys)
                .union(resizingNodeId.map { [$0] } ?? [])
            let transientControlEdgeIDs = Set(transientEdgeControlPoints.keys).union(edgeControlDragStart.keys)
            let isGeometryEdgeCulled = !movingNodeIDs.isEmpty || !edgeControlDragStart.isEmpty
            let edgeIndex = worldState.edgeIndex
            let edgeVisibilityPlan = CanvasEdgeVisibilityPlanner.plan(
                edgeIndex: edgeIndex,
                cacheDiagnostics: worldState.edgeIndexDiagnostics,
                viewport: worldCanvasViewportRectRecord(for: edgeVisibleRect),
                overscan: canvasEdgeVisibilityOverscan,
                selectedEdgeIDs: selectedEdgeIDs,
                transientControlEdgeIDs: transientControlEdgeIDs,
                movedControlEdgeIDs: frameDragControlPointEdgeIDs,
                movingNodeIDs: movingNodeIDs,
                visibleObstacleCount: visibleCardNodes.count,
                visibleCardCount: visibleCardNodes.count,
                routedPointCount: 0,
                zoom: effectiveZoom,
                baselineZoom: zoomBaseline,
                isInteracting: isCanvasInteracting,
                isAnimationSuspendingInteraction: isEdgeGlowSuspendingInteraction,
                animationsEnabled: flowEnabled,
                reduceMotion: reduceMotion,
                animationTheme: canvas.linkAnimationThemeRaw
            )
            let visibleEdgeCandidateCount = edgeVisibilityPlan.visibleCandidateCount
            let candidateEdgeIDs = edgeVisibilityPlan.renderEdgeIDs
            let visibleResizeNodes = (visibleFrameNodes + visibleCardNodes).filter { node in
                let isSelectedForHandle = CanvasLockedNodeMutationPolicy.shouldExposeResizeHandle(
                    isSelected: selectedNodeIDs.contains(node.id),
                    isLocked: node.locked
                ) &&
                    (!isCanvasInteracting || primaryDraggedNodeId == node.id || resizingNodeId == node.id)
                return CanvasResizeHandleVisibilityPolicy.shouldShow(
                    isSelected: isSelectedForHandle,
                    isDragging: primaryDraggedNodeId == node.id,
                    isResizing: resizingNodeId == node.id || transientNodeSizes[node.id] != nil,
                    isInteracting: isCanvasInteracting,
                    visibleNodeCount: visibleNodeCount
                )
            }
            let shouldVisitCanvasEdge: (CanvasEdgeModel) -> Bool = { edge in
                CanvasActiveEdgeRenderPolicy.shouldRenderEdge(
                    edgeID: edge.id,
                    sourceNodeID: edge.sourceNodeId,
                    targetNodeID: edge.targetNodeId,
                    movingNodeIDs: movingNodeIDs,
                    selectedEdgeIDs: selectedEdgeIDs,
                    transientControlEdgeIDs: transientControlEdgeIDs,
                    movedControlEdgeIDs: frameDragControlPointEdgeIDs,
                    isGeometryInteracting: isGeometryEdgeCulled,
                    visibleEdgeCount: visibleEdgeCandidateCount
                )
            }
            let shouldIncludeCanvasEdge: (CanvasEdgeModel, CanvasFrameRect, CanvasFrameRect, CGPoint?) -> Bool = { edge, sourceRect, targetRect, control in
                WorkspaceCanvasFinalEdgeRenderFilters.shouldIncludeCandidateEdge(
                    edgeID: edge.id,
                    selectedEdgeIDs: selectedEdgeIDs,
                    forceRetainedEdgeIDs: edgeVisibilityPlan.forceRetainedEdgeIDs,
                    isPotentiallyVisible: isPotentialEdgeVisible(sourceRect: sourceRect, targetRect: targetRect, control: control, in: edgeVisibleRect)
                )
            }
            let shouldKeepEdgeSegment: (CanvasEdgeSegment) -> Bool = { segment in
                WorkspaceCanvasFinalEdgeRenderFilters.shouldKeepSegment(
                    edgeID: segment.id,
                    selectedEdgeIDs: selectedEdgeIDs,
                    forceRetainedEdgeIDs: edgeVisibilityPlan.forceRetainedEdgeIDs,
                    isSegmentVisible: isEdgeSegmentVisible(segment, in: edgeVisibleRect)
                )
            }
            let usesObstacleRouting = CanvasPerformancePolicy.usesObstacleRouting(
                edgeCount: snapshot.visibleEdges.count,
                obstacleCount: snapshot.cardNodes.count,
                isInteracting: false
            )
            let edgeSegments = snapshot.edgeSegments(
                targetClearance: worldEdgeTargetClearance,
                routingClearance: worldEdgeRoutingClearance,
                usesObstacleRouting: usesObstacleRouting,
                geometryCache: edgeGeometryCache,
                rectFor: worldScreenRect(for:),
                controlPointFor: resolvedWorldControlPoint(for:),
                candidateEdgeIDs: candidateEdgeIDs,
                shouldVisitEdge: shouldVisitCanvasEdge,
                shouldIncludeEdge: shouldIncludeCanvasEdge
            )
            .filter(shouldKeepEdgeSegment)
            let paint = CanvasEdgePaintPlan(segments: edgeSegments, renderRect: edgeViewport)
            let edgeRenderRect = paint.backingRect(
                in: edgeViewport, scale: worldTransform.scale, margin: edgeScreenMetrics.paintMargin
            )
            let edgeRasterPlan = worldEdgeRasterPlan(for: edgeRenderRect)
            let edgeAnimationTimelinePlan = CanvasEdgeAnimationPolicy.effectiveTimelinePlan(
                preferredFrameRate: CanvasAnimationFrameRate.resolved(canvasAnimationFrameRateRaw),
                theme: canvas.linkAnimationThemeRaw,
                animationsEnabled: flowEnabled,
                reduceMotion: reduceMotion,
                visibleEdgeCount: paint.paths.count,
                visibleCardCount: visibleCardNodes.count,
                routedPointCount: paint.routedPointCount,
                zoom: effectiveZoom,
                baselineZoom: zoomBaseline,
                isInteracting: isEdgeGlowSuspendingInteraction
            )
            let edgeAnimationMinimumInterval = edgeAnimationTimelinePlan.minimumInterval
            let animateVisibleEdges = edgeAnimationTimelinePlan.shouldAnimate
            ZStack(alignment: .topLeading) {
                canvasBackground

                ZStack(alignment: .topLeading) {

                    ForEach(visibleFrameNodes) { node in
                        frameNodeView(
                            node,
                            visibleNodeCount: visibleNodeCount
                        )
                    }

                if !paint.paths.isEmpty {
                    edgeStrokeLayer(
                        paint.paths,
                        animationMinimumInterval: edgeAnimationMinimumInterval,
                        renderRect: edgeRenderRect,
                        screenMetrics: edgeScreenMetrics,
                        rasterPlan: edgeRasterPlan
                    )
                    .zIndex(CanvasEdgeLayerZIndexPolicy.strokeLayer)
                }

                ForEach(visibleCardNodes) { node in
                    cardNodeView(
                        node,
                        snapshot: snapshot,
                        workspaceLookup: workspacesById,
                        visibleNodeCount: visibleNodeCount
                    )
                }

                if !paint.arrowSegments.isEmpty {
                    CanvasEdgeArrowHeadLayer(
                        segments: paint.arrowSegments,
                        selectedEdgeIDs: selectedEdgeIDs,
                        theme: glowTheme,
                        isAnimated: animateVisibleEdges,
                        arrowLength: edgeScreenMetrics.arrowLength,
                        arrowHalfWidth: edgeScreenMetrics.arrowHalfWidth,
                        renderRect: edgeRenderRect,
                        rasterPlan: edgeRasterPlan
                    )
                    .zIndex(CanvasEdgeLayerZIndexPolicy.arrowHeadLayer)
                }

                ForEach(visibleResizeNodes) { node in
                    resizeHandle(for: node)
                        .zIndex(3.4)
                }

                ForEach(edgeSegments) { segment in
                    if shouldShowEdgeControlHandle(for: segment, edgeCount: edgeSegments.count) {
                        EdgeControlHandle(
                            isCustom: (transientEdgeControlPoints[segment.id] ?? segment.control) != nil,
                            isLocked: segment.control != nil && segment.isControlPointLocked,
                            diameter: edgeControlMetrics.diameter,
                            strokeWidth: edgeControlMetrics.strokeWidth,
                            iconSize: edgeControlMetrics.iconSize,
                            shadowRadius: edgeControlMetrics.shadowRadius,
                            shadowY: edgeControlMetrics.shadowY
                        )
                            .position(worldEdgeControlPoint(for: segment))
                            .highPriorityGesture(edgeControlDragGesture(for: segment))
                            .contextMenu {
                                if segment.control == nil {
                                    Button("Select Link") {
                                        selectEdge(segment.id)
                                    }
                                    Button("Add Free Bend Here") {
                                        addEdgeControlPoint(for: segment)
                                    }
                                } else {
                                    Button("Select Link") {
                                        selectEdge(segment.id)
                                    }
                                    Button(segment.isControlPointLocked ? "Unlock Anchor" : "Lock Anchor") {
                                        setEdgeControlPointLocked(!segment.isControlPointLocked, for: segment)
                                    }
                                    Button("Delete Bend", role: .destructive) {
                                        deleteEdgeControlPoint(for: segment)
                                    }
                                }
                                Divider()
                                Button("Reverse Link Direction") {
                                    selectedEdgeIDs = [segment.id]
                                    selectedNodeIDs = []
                                    reverseSelectedLink()
                                }
                                Button("Delete Link", role: .destructive) {
                                    selectedEdgeIDs = [segment.id]
                                    selectedNodeIDs = []
                                    deleteSelectedConnections()
                                }
                            }
                            .zIndex(3.1)
                    }
                }
                }
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
                .scaleEffect(CGFloat(worldTransform.scale), anchor: .topLeading)
                .offset(
                    x: CGFloat(worldTransform.translationX),
                    y: CGFloat(worldTransform.translationY)
                )

                if let selectionRect {
                    Rectangle()
                        .fill(Color.accentColor.opacity(0.12))
                        .overlay {
                            Rectangle()
                                .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 1, dash: [4]))
                        }
                        .frame(width: selectionRect.width, height: selectionRect.height)
                        .position(x: selectionRect.midX, y: selectionRect.midY)
                        .zIndex(3)
                }

                if workflowNodes.isEmpty {
                    CanvasEmptyStateView(allowsFileDrop: !isWorkweftBridge, onAddNote: addNoteNode)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .zIndex(3.6)
                }
            }
            .coordinateSpace(name: "workspace-canvas-surface")
            .overlay {
                if isEnabled {
                    CanvasScrollWheelMonitor(onFlowAvailability: { windowAllowsFlow = $0 }) { deltaY, location in
                        interactionFrameDriver.submitScroll(
                            CanvasScrollFrameSample(
                                deltaY: deltaY,
                                location: CanvasEdgePoint(x: Double(location.x), y: Double(location.y))
                            )
                        ) { sample in
                            zoomFromScroll(
                                deltaY: sample.deltaY,
                                location: CGPoint(x: sample.location.x, y: sample.location.y)
                            )
                        }
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay {
                RoundedRectangle(cornerRadius: 10)
                    .stroke(isDropTarget ? Color.accentColor : .clear, lineWidth: 2)
            }
            .gesture(backgroundDrag(in: proxy.size, edgeSegments: edgeSegments))
            .simultaneousGesture(SpatialTapGesture().onEnded { value in
                guard !backgroundDragStartsOnNode(value.location) else { return }
                if !selectEdge(at: value.location, in: edgeSegments), mode == .select {
                    selectedEdgeIDs = []
                    selectedNodeIDs = []
                    connectionSourceNodeId = nil
                }
            })
            .onDeleteCommand(perform: handleDeleteCommand)
            .simultaneousGesture(MagnifyGesture().onChanged { value in
                let screenAnchor = CGPoint(x: proxy.size.width / 2, y: proxy.size.height / 2)
                interactionFrameDriver.submitLatest(channel: .magnify) {
                    updateMagnification(value, screenAnchor: screenAnchor)
                }
            }.onEnded { value in
                let screenAnchor = CGPoint(x: proxy.size.width / 2, y: proxy.size.height / 2)
                interactionFrameDriver.submitLatest(channel: .magnify) {
                    updateMagnification(value, screenAnchor: screenAnchor)
                }
                interactionFrameDriver.flush(.magnify)
                if let transientZoom {
                    persistCanvasViewport(
                        zoom: transientZoom,
                        viewportX: baseViewportX + Double(transientZoomViewportOffset.width),
                        viewportY: baseViewportY + Double(transientZoomViewportOffset.height),
                        failurePrefix: "Could not save canvas zoom"
                    )
                }
                zoomStart = nil
                magnifyAnchor = nil
                transientZoom = nil
                transientZoomViewportOffset = .zero
            })
            .onDrop(
                of: [UTType.fileURL],
                delegate: CanvasFileDropDelegate(isTargeted: $isDropTarget, isEnabled: !isWorkweftBridge) { providers, location in
                    _ = FileDropLoader.loadFileURLs(from: providers) { urls in
                        importDroppedResources(urls, at: location)
                    }
                }
            )
            .onAppear {
                canvasSurfaceSize = proxy.size
            }
            .onChange(of: proxy.size) { _, newSize in
                canvasSurfaceSize = newSize
            }
        }
        .background(.quaternary.opacity(0.25))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private var canvasBackground: some View {
        Rectangle()
            .fill(.background)
            .overlay {
                let step = gridScreenStep
                GridPattern(
                    step: step,
                    phaseX: gridPhase(effectiveViewportX, step: step),
                    phaseY: gridPhase(effectiveViewportY, step: step)
                )
                    .stroke(.quaternary, lineWidth: 0.5)
            }
            .zIndex(-10)
    }

    private var gridScreenStep: CGFloat {
        CGFloat(min(96, max(20, 96 * effectiveZoom)))
    }

    private func gridPhase(_ offset: Double, step: CGFloat) -> CGFloat {
        guard offset.isFinite, step > 0 else { return 0 }
        return CGFloat(offset.truncatingRemainder(dividingBy: Double(step)))
    }

    private func frameNodeView(
        _ node: CanvasNodeModel,
        visibleNodeCount: Int
    ) -> some View {
        let isSelected = selectedNodeIDs.contains(node.id)
        let isConnectionSource = connectionSourceNodeId == node.id
        let isDragging = nodeDragStart[node.id] != nil
        let isResizing = resizingNodeId == node.id || transientNodeSizes[node.id] != nil
        let isEditing = editingNodeIDs.contains(node.id)
        let isActiveNode = isSelected || isConnectionSource || isDragging || isResizing || isEditing
        let rendersDetails = CanvasCardRenderDetailPolicy.shouldRenderDetails(
            zoom: effectiveZoom,
            baselineZoom: zoomBaseline,
            visibleCardCount: visibleNodeCount,
            isInteracting: shouldReducePeerCardDetails(visibleCardCount: visibleNodeCount),
            isSelected: preservesDetailedRendering(for: node, isActiveNode: isActiveNode),
            isEditing: isEditing
        )
        let size = nodeSize(for: node)
        let scaledLayout = CanvasNodeScaledContentLayoutPolicy.layout(
            width: size.width,
            height: size.height,
            zoom: worldRenderZoom
        )

        return CanvasFrameCard(
            node: node,
            isSelected: isSelected,
            isConnectionSource: isConnectionSource,
            rendersDetails: rendersDetails,
            onEditingChange: { updateEditingState(for: node.id, isEditing: $0) },
            onInfo: { source in performCardButtonAction(node) { inspect(node, source: source) } },
            onCopy: { performCardButtonAction(node) { copyNodePayload(node) } },
            onStartLink: { performCardButtonAction(node) { startConnection(from: node) } },
            onConnect: { performCardButtonAction(node) { connectButtonTapped(node) } },
            onDelete: { performCardButtonAction(node) { delete(node) } },
            onTitleChange: { updateNodeTitle(node, to: $0) },
            onNoteChange: { updateNodeBody(node, to: $0) },
            isPaired: isWorkweftBridge
        )
        .frame(width: scaledLayout.contentWidth, height: scaledLayout.contentHeight)
        .scaleEffect(CGFloat(scaledLayout.zoom))
        .frame(width: scaledLayout.layoutWidth, height: scaledLayout.layoutHeight)
        .padding(nodeInteractionHitPadding)
        .contentShape(.interaction, Rectangle())
        .position(worldScreenPoint(for: node))
        .highPriorityGesture(
            dragGesture(for: node),
            including: CanvasCardChromeButtonInteractionPolicy.parentDragGestureMask
        )
        .simultaneousGesture(TapGesture(count: 1).onEnded {
            handleNodeTap(node)
        })
        .zIndex(visualZIndex(for: node))
    }

    private func cardNodeView(
        _ node: CanvasNodeModel,
        snapshot: CanvasRenderSnapshot,
        workspaceLookup: [String: WorkspaceModel],
        visibleNodeCount: Int
    ) -> some View {
        let isSelected = selectedNodeIDs.contains(node.id)
        let isConnectionSource = connectionSourceNodeId == node.id
        let isDragging = nodeDragStart[node.id] != nil
        let isResizing = resizingNodeId == node.id || transientNodeSizes[node.id] != nil
        let isEditing = editingNodeIDs.contains(node.id)
        let isActiveNode = isSelected || isConnectionSource || isDragging || isResizing || isEditing
        let resource = snapshot.resource(for: node)
        let rendersDetails = CanvasCardRenderDetailPolicy.shouldRenderDetails(
            zoom: effectiveZoom,
            baselineZoom: zoomBaseline,
            visibleCardCount: visibleNodeCount,
            isInteracting: shouldReducePeerCardDetails(visibleCardCount: visibleNodeCount),
            isSelected: preservesDetailedRendering(for: node, isActiveNode: isActiveNode),
            isEditing: isEditing
        )
        let size = nodeSize(for: node)
        let scaledLayout = CanvasNodeScaledContentLayoutPolicy.layout(
            width: size.width,
            height: size.height,
            zoom: worldRenderZoom
        )

        return CanvasNodeCard(
            node: node,
            resource: resource,
            snippet: snapshot.snippet(for: node),
            workspace: node.objectType == "workspace" ? node.objectId.flatMap { workspaceLookup[$0] } : nil,
            webURL: webURL(for: node),
            isSelected: isSelected,
            isConnectionSource: isConnectionSource,
            rendersDetails: rendersDetails,
            onEditingChange: { updateEditingState(for: node.id, isEditing: $0) },
            onOpen: { open(node) },
            onInfo: { source in performCardButtonAction(node) { inspect(node, source: source) } },
            onCopy: { performCardButtonAction(node) { copyNodePayload(node) } },
            onStartLink: { performCardButtonAction(node) { startConnection(from: node) } },
            onConnect: { performCardButtonAction(node) { connectButtonTapped(node) } },
            onToggleNote: { performCardButtonAction(node) { toggleNote(for: node) } },
            onDelete: { performCardButtonAction(node) { delete(node) } },
            onTitleChange: { updateNodeTitle(node, to: $0) },
            onNoteChange: { updateCardNote(node, resource: resource, to: $0) },
            isPaired: isWorkweftBridge
        )
            .frame(width: scaledLayout.contentWidth, height: scaledLayout.contentHeight)
            .scaleEffect(CGFloat(scaledLayout.zoom))
            .frame(width: scaledLayout.layoutWidth, height: scaledLayout.layoutHeight)
            .padding(nodeInteractionHitPadding)
            .contentShape(.interaction, Rectangle())
            .position(worldScreenPoint(for: node))
            .highPriorityGesture(
                dragGesture(for: node),
                including: CanvasCardChromeButtonInteractionPolicy.parentDragGestureMask
            )
            .onTapGesture(count: 2) {
                if isWorkweftBridge { presentPairedCard(node) }
                else { openResourceCardFromDoubleClick(node, hasResolvedResource: resource != nil) }
            }
            .simultaneousGesture(TapGesture(count: 1).onEnded {
                handleNodeTap(node)
            })
            .zIndex(visualZIndex(for: node))
    }

    @ViewBuilder
    private func edgeStrokeLayer(
        _ paths: [CanvasPreparedEdgePath],
        animationMinimumInterval: Double?,
        renderRect: CGRect,
        screenMetrics: CanvasEdgeWorldScreenMetrics,
        rasterPlan: CanvasWorldRasterPlan
    ) -> some View {
        ZStack(alignment: .topLeading) {
            CanvasEdgeStrokeLayer(
                paths: paths, selectedEdgeIDs: selectedEdgeIDs, theme: glowTheme,
                dashPhase: nil, screenMetrics: screenMetrics,
                renderRect: renderRect, rasterPlan: rasterPlan
            )
            if let animationMinimumInterval {
                TimelineView(.animation(minimumInterval: animationMinimumInterval)) { timeline in
                    CanvasEdgeStrokeLayer(
                        paths: paths, selectedEdgeIDs: [], theme: glowTheme,
                        dashPhase: CanvasEdgeFlowPhase.dashPhase(
                            elapsed: timeline.date.timeIntervalSinceReferenceDate,
                            duration: 1.6, cycleLength: 72
                        ),
                        screenMetrics: screenMetrics, renderRect: renderRect, rasterPlan: rasterPlan
                    )
                }
            }
        }
    }

    private var scrollZoomCommitDelayNanos: UInt64 {
        CanvasZoomCommitPolicy.commitDelayNanos(
            cadence: CanvasZoomCommitCadence.resolved(canvasZoomCommitCadenceRaw)
        )
    }

    private func visibleScreenRect(for size: CGSize) -> CGRect {
        let overscan = CGFloat(nodeOverscanPixels)
        return CGRect(origin: .zero, size: size).insetBy(
            dx: -overscan,
            dy: -overscan
        )
    }

    private func edgeVisibleScreenRect(for size: CGSize) -> CGRect {
        let overscan = CGFloat(nodeOverscanPixels + CanvasNodeMetrics.viewportOverscan)
        return CGRect(origin: .zero, size: size).insetBy(
            dx: -overscan,
            dy: -overscan
        )
    }

    private func worldVisibleScreenRect(for size: CGSize) -> CGRect {
        worldRect(fromLiveScreenRect: visibleScreenRect(for: size), id: "node-visible") ?? .zero
    }

    private func worldEdgeVisibleScreenRect(for size: CGSize) -> CGRect {
        worldRect(fromLiveScreenRect: edgeVisibleScreenRect(for: size), id: "edge-visible") ?? .zero
    }

    private func worldScreenMetric(_ targetScreenValue: Double, liveWorldScale: Double? = nil) -> Double {
        CanvasLiveWorldMetricPolicy.worldValue(
            targetScreenValue: targetScreenValue,
            liveWorldScale: liveWorldScale ?? liveWorldTransform.scale
        ) ?? 0
    }

    private var worldEdgeScreenMetrics: CanvasEdgeWorldScreenMetrics {
        let scale = liveWorldTransform.scale
        let baseStrokeWidth = CanvasEdgeVisualMetrics.strokeWidth(
            zoom: effectiveZoom,
            baseWidth: 1.7,
            minimumWidth: 0.9,
            maximumWidth: 2
        )
        let selectedStrokeWidth = CanvasEdgeVisualMetrics.strokeWidth(
            zoom: effectiveZoom,
            baseWidth: 3.2,
            minimumWidth: 1.8,
            maximumWidth: 3.2
        )
        return CanvasEdgeWorldScreenMetrics(
            baseStrokeWidth: worldScreenMetric(baseStrokeWidth, liveWorldScale: scale),
            selectedStrokeWidth: worldScreenMetric(selectedStrokeWidth, liveWorldScale: scale),
            flowStrokeWidth: worldScreenMetric(
                CanvasEdgeFlowStrokePolicy.strokeWidth(baseStrokeWidth: baseStrokeWidth),
                liveWorldScale: scale
            ),
            dashOnLength: worldScreenMetric(12, liveWorldScale: scale),
            dashOffLength: worldScreenMetric(60, liveWorldScale: scale),
            dashPhaseScale: worldScreenMetric(1, liveWorldScale: scale),
            arrowLength: worldScreenMetric(
                CanvasEdgeVisualMetrics.arrowLength(
                    zoom: effectiveZoom,
                    baseLength: 13,
                    minimumLength: 6,
                    maximumLength: 16
                ),
                liveWorldScale: scale
            ),
            arrowHalfWidth: worldScreenMetric(
                CanvasEdgeVisualMetrics.arrowLength(
                    zoom: effectiveZoom,
                    baseLength: 5.5,
                    minimumLength: 2.5,
                    maximumLength: 7
                ),
                liveWorldScale: scale
            )
        )
    }

    private var worldEdgeControlScreenMetrics: CanvasEdgeControlWorldScreenMetrics {
        let scale = liveWorldTransform.scale
        return CanvasEdgeControlWorldScreenMetrics(
            diameter: worldScreenMetric(
                CanvasEdgeControlHandleMetrics.diameter(zoom: effectiveZoom, baseDiameter: 13),
                liveWorldScale: scale
            ),
            strokeWidth: worldScreenMetric(
                CanvasEdgeVisualMetrics.strokeWidth(zoom: effectiveZoom, baseWidth: 2, minimumWidth: 0.9),
                liveWorldScale: scale
            ),
            iconSize: worldScreenMetric(max(6, 5.5 * effectiveZoom), liveWorldScale: scale),
            shadowRadius: worldScreenMetric(2 * effectiveZoom, liveWorldScale: scale),
            shadowY: worldScreenMetric(1, liveWorldScale: scale)
        )
    }

    private func worldEdgeRasterPlan(for renderRect: CGRect) -> CanvasWorldRasterPlan {
        CanvasLiveWorldMetricPolicy.rasterPlan(
            renderRect: CanvasFrameRect(
                id: "edge-raster",
                x: Double(renderRect.minX),
                y: Double(renderRect.minY),
                width: Double(renderRect.width),
                height: Double(renderRect.height)
            ),
            liveWorldScale: liveWorldTransform.scale
        ) ?? CanvasWorldRasterPlan(
            rasterScale: 1,
            backingWidth: 0,
            backingHeight: 0,
            worldPresentationScale: 1
        )
    }

    private func worldEdgeRenderRect(for size: CGSize) -> CGRect {
        guard size.width > 0, size.height > 0 else { return .zero }
        let guardSize = max(32, CanvasNodeMetrics.interactionHitSlop * 2)
        let screen = CGRect(origin: .zero, size: size).insetBy(dx: -guardSize, dy: -guardSize)
        return worldRect(fromLiveScreenRect: screen, id: "edge-raster") ?? .zero
    }

    private func worldPoint(fromLiveScreenPoint point: CGPoint) -> CGPoint? {
        guard let mapped = CanvasLiveViewportTransformPolicy.inverse(
            point: CanvasEdgePoint(x: Double(point.x), y: Double(point.y)),
            using: liveWorldTransform
        ) else {
            return nil
        }
        return CGPoint(x: mapped.x, y: mapped.y)
    }

    private func liveScreenPoint(fromWorldPoint point: CGPoint) -> CGPoint? {
        guard let mapped = CanvasLiveViewportTransformPolicy.forward(
            point: CanvasEdgePoint(x: Double(point.x), y: Double(point.y)),
            using: liveWorldTransform
        ) else {
            return nil
        }
        return CGPoint(x: mapped.x, y: mapped.y)
    }

    private func worldRect(fromLiveScreenRect rect: CGRect, id: String) -> CGRect? {
        guard let mapped = CanvasLiveViewportTransformPolicy.inverse(
            rect: CanvasFrameRect(
                id: id,
                x: Double(rect.minX),
                y: Double(rect.minY),
                width: Double(rect.width),
                height: Double(rect.height)
            ),
            using: liveWorldTransform
        ) else {
            return nil
        }
        return CGRect(x: mapped.x, y: mapped.y, width: mapped.width, height: mapped.height)
    }

    private var nodeOverscanPixels: Double {
        CanvasViewportVisibilityPolicy.nodeOverscanPixels(
            zoom: effectiveZoom,
            baselineZoom: zoomBaseline
        )
    }

    private func isEdgeSegmentVisible(_ segment: CanvasEdgeSegment, in visibleRect: CGRect) -> Bool {
        var bounds = CGRect(origin: segment.start, size: .zero)
        for point in segment.routePoints {
            bounds = bounds.union(CGRect(origin: point, size: .zero))
        }
        if let control = segment.control {
            bounds = bounds.union(CGRect(origin: control, size: .zero))
        }
        bounds = bounds.union(CGRect(origin: segment.end, size: .zero))
        let hitSlop = CGFloat(worldScreenMetric(CanvasNodeMetrics.interactionHitSlop))
        return visibleRect.intersects(bounds.insetBy(dx: -hitSlop, dy: -hitSlop))
    }

    private func isPotentialEdgeVisible(sourceRect: CanvasFrameRect, targetRect: CanvasFrameRect, control: CGPoint?, in visibleRect: CGRect) -> Bool {
        let sourceBounds = CGRect(x: sourceRect.x, y: sourceRect.y, width: sourceRect.width, height: sourceRect.height)
        let targetBounds = CGRect(x: targetRect.x, y: targetRect.y, width: targetRect.width, height: targetRect.height)
        var bounds = sourceBounds.union(targetBounds)
        if let control {
            bounds = bounds.union(CGRect(origin: control, size: .zero))
        }
        let routingOverscan = CGFloat(worldScreenMetric(max(CanvasNodeMetrics.viewportOverscan * 2, 600)))
        return visibleRect.intersects(bounds.insetBy(dx: -routingOverscan, dy: -routingOverscan))
    }

    private var edgeVisibilityOverscan: Double {
        max(CanvasNodeMetrics.viewportOverscan * 2, 600)
    }

    private var canvasEdgeVisibilityOverscan: Double {
        edgeVisibilityOverscan / CanvasZoomScale.safeZoom(effectiveZoom, minimum: 0.01)
    }

    private func worldCanvasViewportRectRecord(for rect: CGRect) -> CanvasFrameRect {
        let topLeft = CanvasViewportProjection.canvasPoint(
            screenX: Double(rect.minX),
            screenY: Double(rect.minY),
            zoom: worldRenderZoom,
            viewportX: worldRenderViewportX,
            viewportY: worldRenderViewportY
        )
        let bottomRight = CanvasViewportProjection.canvasPoint(
            screenX: Double(rect.maxX),
            screenY: Double(rect.maxY),
            zoom: worldRenderZoom,
            viewportX: worldRenderViewportX,
            viewportY: worldRenderViewportY
        )
        return CanvasFrameRect(
            id: "edge-viewport",
            x: min(topLeft.x, bottomRight.x),
            y: min(topLeft.y, bottomRight.y),
            width: abs(bottomRight.x - topLeft.x),
            height: abs(bottomRight.y - topLeft.y)
        )
    }

    private func shouldShowEdgeControlHandle(for segment: CanvasEdgeSegment, edgeCount: Int) -> Bool {
        CanvasEdgeControlHandlePolicy.shouldShow(
            isSelected: selectedEdgeIDs.contains(segment.id),
            hasTransientControlPoint: transientEdgeControlPoints[segment.id] != nil,
            hasStoredControlPoint: segment.control != nil,
            isLocked: segment.isControlPointLocked,
            isInteracting: isCanvasInteracting,
            isDragging: edgeControlDragStart[segment.id] != nil,
            edgeCount: edgeCount,
            zoom: effectiveZoom
        )
    }

    private var worldEdgeTargetClearance: Double {
        CanvasEdgeRouteDefaults.targetClearance
    }

    private var worldEdgeRoutingClearance: Double {
        CanvasEdgeRouteDefaults.routingClearance
    }

    private var retainedNodeIDs: Set<String> {
        var ids = selectedNodeIDs
        ids.formUnion(editingNodeIDs)
        ids.formUnion(nodeDragStart.keys)
        ids.formUnion(transientNodeSizes.keys)
        ids.formUnion(transientNodeOffsets.keys)
        if let resizingNodeId { ids.insert(resizingNodeId) }
        if let connectionSourceNodeId { ids.insert(connectionSourceNodeId) }
        return ids
    }

    private func preservesDetailedRendering(for node: CanvasNodeModel, isActiveNode: Bool) -> Bool {
        guard isActiveNode else { return false }
        if editingNodeIDs.contains(node.id) || connectionSourceNodeId == node.id {
            return true
        }
        if !nodeDragStart.isEmpty || resizingNodeId != nil {
            return primaryDraggedNodeId == node.id || resizingNodeId == node.id
        }
        return selectedNodeIDs.contains(node.id)
    }

    private func visualZIndex(for node: CanvasNodeModel) -> Double {
        CanvasNodeVisualZIndexPolicy.zIndex(
            storedZIndex: node.zIndex,
            isFrame: node.nodeType == .groupFrame,
            isSelected: selectedNodeIDs.contains(node.id),
            isDragging: nodeDragStart[node.id] != nil,
            isResizing: resizingNodeId == node.id || transientNodeSizes[node.id] != nil,
            isConnectionSource: connectionSourceNodeId == node.id,
            isEditing: editingNodeIDs.contains(node.id)
        )
    }

    private func worldScreenPoint(for node: CanvasNodeModel) -> CGPoint {
        let offset = transientNodeOffsets[node.id] ?? .zero
        let size = nodeSize(for: node)
        let point = CanvasViewportProjection.screenPoint(
            id: node.id,
            x: node.x,
            y: node.y,
            width: size.width,
            height: size.height,
            offsetX: Double(offset.width),
            offsetY: Double(offset.height),
            zoom: worldRenderZoom,
            viewportX: worldRenderViewportX,
            viewportY: worldRenderViewportY
        )
        return CGPoint(
            x: point.x,
            y: point.y
        )
    }

    private func worldScreenRect(for node: CanvasNodeModel) -> CanvasFrameRect {
        let offset = transientNodeOffsets[node.id] ?? .zero
        let size = nodeSize(for: node)
        return CanvasViewportProjection.screenRect(
            id: node.id,
            x: node.x,
            y: node.y,
            width: size.width,
            height: size.height,
            offsetX: Double(offset.width),
            offsetY: Double(offset.height),
            zoom: worldRenderZoom,
            viewportX: worldRenderViewportX,
            viewportY: worldRenderViewportY
        )
    }

    private func screenRect(for node: CanvasNodeModel) -> CanvasFrameRect {
        let offset = transientNodeOffsets[node.id] ?? .zero
        let size = nodeSize(for: node)
        return CanvasViewportProjection.screenRect(
            id: node.id,
            x: node.x,
            y: node.y,
            width: size.width,
            height: size.height,
            offsetX: Double(offset.width),
            offsetY: Double(offset.height),
            zoom: effectiveZoom,
            viewportX: effectiveViewportX,
            viewportY: effectiveViewportY
        )
    }

    private func screenHitRect(for node: CanvasNodeModel) -> CanvasFrameRect {
        CanvasNodeDragHitRectPolicy.hitRect(forVisualRect: screenRect(for: node))
    }

    private func backgroundDragStartsOnNode(_ point: CGPoint) -> Bool {
        if transientNodeSizes.isEmpty, transientNodeOffsets.isEmpty,
           let world = worldPoint(fromLiveScreenPoint: point) {
            let hit = CanvasNodeInteractionHitPolicy.backgroundDragTarget(
                at: CanvasEdgePoint(x: world.x, y: world.y),
                nodeRects: worldState.snapshot.committedRects,
                hitSlop: worldScreenMetric(CanvasNodeMetrics.interactionHitSlop)
            )
            if case .node = hit { return true }
            return false
        }
        let target = CanvasNodeInteractionHitPolicy.backgroundDragTarget(
            at: CanvasEdgePoint(x: Double(point.x), y: Double(point.y)),
            nodeRects: workflowNodes.map(screenHitRect(for:)),
            hitSlop: CanvasNodeMetrics.interactionHitSlop
        )
        if case .node = target {
            return true
        }
        return false
    }

    private func nodeSize(for node: CanvasNodeModel) -> (width: Double, height: Double) {
        if let size = transientNodeSizes[node.id] {
            return (Double(size.width), Double(size.height))
        }

        return committedNodeSize(for: node)
    }

    private func committedNodeSize(for node: CanvasNodeModel) -> (width: Double, height: Double) {
        let size = CanvasNodeMetrics.committedSize(for: node, isPaired: isWorkweftBridge)
        return (size.width, size.height)
    }

    private func frameRect(for node: CanvasNodeModel) -> CanvasFrameRect {
        let size = nodeSize(for: node)
        return CanvasFrameRect(id: node.id, x: node.x, y: node.y, width: size.width, height: size.height)
    }

    private var worldTransientEdgeControlPoints: [String: CGPoint] {
        transientEdgeControlPoints.compactMapValues(worldPoint(fromLiveScreenPoint:))
    }

    private func worldScreenControlPoint(for edge: CanvasEdgeModel) -> CGPoint? {
        guard let x = edge.controlPointX, let y = edge.controlPointY else { return nil }
        let point = CanvasViewportProjection.screenPoint(
            x: x,
            y: y,
            zoom: worldRenderZoom,
            viewportX: worldRenderViewportX,
            viewportY: worldRenderViewportY
        )
        return CGPoint(x: point.x, y: point.y)
    }

    private func resolvedWorldControlPoint(for edge: CanvasEdgeModel) -> CGPoint? {
        transientEdgeControlPoints[edge.id].flatMap(worldPoint(fromLiveScreenPoint:)) ?? worldScreenControlPoint(for: edge)
    }

    private func worldEdgeControlPoint(for segment: CanvasEdgeSegment) -> CGPoint {
        transientEdgeControlPoints[segment.id].flatMap(worldPoint(fromLiveScreenPoint:)) ?? EdgePathFactory.handlePoint(
            start: segment.start,
            end: segment.end,
            control: segment.control,
            routePoints: segment.routePoints
        )
    }

    private func liveEdgeControlPoint(for segment: CanvasEdgeSegment) -> CGPoint {
        transientEdgeControlPoints[segment.id] ??
            liveScreenPoint(fromWorldPoint: worldEdgeControlPoint(for: segment)) ??
            worldEdgeControlPoint(for: segment)
    }

    private func resizeHandle(for node: CanvasNodeModel) -> some View {
        let center = resizeHandleCenter(for: node)
        let hitSize = worldScreenMetric(CanvasResizeHandleGeometry.hitSize(zoom: effectiveZoom))
        return FrameResizeHandle(helpText: node.nodeType == .groupFrame ? "Resize frame" : "Resize card")
            .scaleEffect(CGFloat(worldRenderZoom))
            .frame(width: hitSize, height: hitSize)
            .contentShape(.interaction, Rectangle())
            .position(center)
            .highPriorityGesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .named("workspace-canvas-surface"))
                    .onChanged { value in
                        interactionFrameDriver.submitLatest(channel: .nodeDrag) {
                            resizeNode(node, screenTranslation: value.translation, commit: false)
                        }
                    }
                    .onEnded { value in
                        interactionFrameDriver.submitLatest(channel: .nodeDrag) {
                            resizeNode(node, screenTranslation: value.translation, commit: false)
                        }
                        interactionFrameDriver.flush(.nodeDrag)
                        resizeNode(node, screenTranslation: value.translation, commit: true)
                    }
            )
    }

    private func resizeHandleCenter(for node: CanvasNodeModel) -> CGPoint {
        let screenRect = worldScreenRect(for: node)
        let targetHitSize = CanvasResizeHandleGeometry.hitSize(zoom: effectiveZoom)
        let targetInset = min(
            CanvasResizeHandleGeometry.baseInset * CanvasZoomScale.safeZoom(effectiveZoom, minimum: 0.01),
            targetHitSize / 2
        )
        let worldInset = worldScreenMetric(targetInset)
        return CGPoint(
            x: screenRect.x + screenRect.width - worldInset,
            y: screenRect.y + screenRect.height - worldInset
        )
    }

    private func edgeControlDragGesture(for segment: CanvasEdgeSegment) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named("workspace-canvas-surface"))
            .onChanged { value in
                interactionFrameDriver.submitLatest(channel: .edgeControl) {
                    updateEdgeControlDrag(value, for: segment)
                }
            }
            .onEnded { value in
                interactionFrameDriver.submitLatest(channel: .edgeControl) {
                    updateEdgeControlDrag(value, for: segment)
                }
                interactionFrameDriver.flush(.edgeControl)
                guard !(segment.control != nil && segment.isControlPointLocked) else {
                    transientEdgeControlPoints[segment.id] = nil
                    edgeControlDragStart[segment.id] = nil
                    onStatus("Anchor is locked")
                    return
                }
                let start = edgeControlDragStart[segment.id] ?? liveEdgeControlPoint(for: segment)
                guard let canvasPoint = CanvasEdgeControlPointDragPolicy.persistentControlPoint(
                    startScreenPoint: CanvasEdgePoint(x: Double(start.x), y: Double(start.y)),
                    translation: CanvasEdgePoint(x: Double(value.translation.width), y: Double(value.translation.height)),
                    zoom: effectiveZoom,
                    viewportX: effectiveViewportX,
                    viewportY: effectiveViewportY
                ) else {
                    transientEdgeControlPoints[segment.id] = nil
                    edgeControlDragStart[segment.id] = nil
                    selectEdge(segment.id)
                    return
                }
                saveEdgeControlPoint(canvasPoint, for: segment, status: "Adjusted link bend")
                transientEdgeControlPoints[segment.id] = nil
                edgeControlDragStart[segment.id] = nil
            }
    }

    private func updateEdgeControlDrag(_ value: DragGesture.Value, for segment: CanvasEdgeSegment) {
        guard !(segment.control != nil && segment.isControlPointLocked) else { return }
        if edgeControlDragStart[segment.id] == nil {
            edgeControlDragStart[segment.id] = liveEdgeControlPoint(for: segment)
        }
        guard let start = edgeControlDragStart[segment.id] else { return }
        guard let screenPoint = CanvasEdgeControlPointDragPolicy.movedScreenPoint(
            startScreenPoint: CanvasEdgePoint(x: Double(start.x), y: Double(start.y)),
            translation: CanvasEdgePoint(x: Double(value.translation.width), y: Double(value.translation.height))
        ) else { return }
        transientEdgeControlPoints[segment.id] = CGPoint(x: screenPoint.x, y: screenPoint.y)
    }

    private func addEdgeControlPoint(for segment: CanvasEdgeSegment) {
        saveEdgeControlPoint(liveEdgeControlPoint(for: segment), for: segment, status: "Added link anchor")
    }

    private func deleteEdgeControlPoint(for segment: CanvasEdgeSegment) {
        guard let edge = visibleEdges.first(where: { $0.id == segment.id }) else { return }
        let edgeID = edge.id
        let oldX = edge.controlPointX
        let oldY = edge.controlPointY
        let oldStyle = edge.style
        edge.controlPointX = nil
        edge.controlPointY = nil
        edge.style = CanvasEdgeStyleOptions.style(edge.style, controlPointLocked: false)
        edge.updatedAt = .now
        guard saveModelChanges(failurePrefix: "Could not delete link bend") else { return }
        let undoContext = canvasUndoContext
        undoManager?.registerUndo(withTarget: modelContext) { _ in
            MainActor.assumeIsolated {
                guard undoContext.canApply() else { return }
                let context = undoContext.context
                guard let edge = fetchCanvasEdgeForUndo(id: edgeID, in: context) else {
                    undoContext.onStatus("Could not undo link bend deletion: link no longer exists")
                    return
                }
                edge.controlPointX = oldX
                edge.controlPointY = oldY
                edge.style = oldStyle
                edge.updatedAt = .now
                do {
                    try undoContext.save()
                } catch {
                    context.rollback()
                    undoContext.onStatus("Could not undo link bend deletion: \(error.localizedDescription)")
                }
            }
        }
        undoManager?.setActionName("Delete Link Bend")
        transientEdgeControlPoints[segment.id] = nil
        edgeControlDragStart[segment.id] = nil
        onStatus("Deleted link anchor")
    }

    private func setEdgeControlPointLocked(_ locked: Bool, for segment: CanvasEdgeSegment) {
        guard let edge = visibleEdges.first(where: { $0.id == segment.id }) else { return }
        if edge.controlPointX == nil || edge.controlPointY == nil {
            let point = liveEdgeControlPoint(for: segment)
            let canvasPoint = CanvasViewportProjection.canvasPoint(
                screenX: Double(point.x),
                screenY: Double(point.y),
                zoom: effectiveZoom,
                viewportX: effectiveViewportX,
                viewportY: effectiveViewportY
            )
            edge.controlPointX = canvasPoint.x
            edge.controlPointY = canvasPoint.y
        }
        edge.style = CanvasEdgeStyleOptions.style(edge.style, controlPointLocked: locked)
        edge.updatedAt = .now
        saveModelChanges(
            failurePrefix: "Could not save link anchor",
            successStatus: locked ? "Locked link anchor" : "Unlocked link anchor"
        )
    }

    private func saveEdgeControlPoint(_ screenPoint: CGPoint, for segment: CanvasEdgeSegment, status: String) {
        let canvasPoint = CanvasViewportProjection.canvasPoint(
            screenX: Double(screenPoint.x),
            screenY: Double(screenPoint.y),
            zoom: effectiveZoom,
            viewportX: effectiveViewportX,
            viewportY: effectiveViewportY
        )
        saveEdgeControlPoint(canvasPoint, for: segment, status: status)
    }

    private func saveEdgeControlPoint(_ canvasPoint: CanvasEdgePoint, for segment: CanvasEdgeSegment, status: String) {
        if let edge = visibleEdges.first(where: { $0.id == segment.id }) {
            let edgeID = edge.id
            let oldX = edge.controlPointX
            let oldY = edge.controlPointY
            edge.controlPointX = canvasPoint.x
            edge.controlPointY = canvasPoint.y
            edge.updatedAt = .now
            guard saveModelChanges(failurePrefix: "Could not save link bend") else { return }
            let undoContext = canvasUndoContext
            undoManager?.registerUndo(withTarget: modelContext) { _ in
                MainActor.assumeIsolated {
                    guard undoContext.canApply() else { return }
                    let context = undoContext.context
                    guard let edge = fetchCanvasEdgeForUndo(id: edgeID, in: context) else {
                        undoContext.onStatus("Could not undo link bend move: link no longer exists")
                        return
                    }
                    edge.controlPointX = oldX
                    edge.controlPointY = oldY
                    edge.updatedAt = .now
                    do {
                        try undoContext.save()
                    } catch {
                        context.rollback()
                        undoContext.onStatus("Could not undo link bend move: \(error.localizedDescription)")
                    }
                }
            }
            undoManager?.setActionName("Move Link Bend")
            onStatus(status)
        }
    }

    private var selectionSummary: String {
        if !selectedEdgeIDs.isEmpty {
            return selectedEdgeIDs.count == 1 ? "1 link selected" : "\(selectedEdgeIDs.count) links selected"
        }
        if selectedNodeIDs.isEmpty {
            return "Click a card or link. Shift-click to select more cards."
        }
        if selectedNodeIDs.count == 1, let node = selectedNode {
            return node.title
        }
        return "\(selectedNodeIDs.count) cards selected"
    }

    private var connectionSummary: String {
        if !selectedEdgeIDs.isEmpty {
            return "Drag the handle to bend the link."
        }
        if let source = connectionSourceNode {
            return "Choose a target for \(source.title)."
        }
        return "Choose the source card, then a target."
    }

    private var selectedNode: CanvasNodeModel? {
        guard selectedNodeIDs.count == 1, let id = selectedNodeIDs.first else { return nil }
        return workflowNodeById[id]
    }

    private var lockedNodeIDs: Set<String> {
        Set(workflowNodes.filter(\.locked).map(\.id))
    }

    private var hasMutableCanvasNodes: Bool {
        workflowNodes.contains { !$0.locked }
    }

    private var selectedNodeIDsContainLockedNode: Bool {
        selectedNodeIDs.contains { workflowNodeById[$0]?.locked == true }
    }

    private var connectionSourceNode: CanvasNodeModel? {
        guard let connectionSourceNodeId else { return nil }
        return workflowNodeById[connectionSourceNodeId]
    }

    private var selectedResource: ResourcePinModel? {
        guard let node = selectedNode, node.objectType == "resourcePin", let objectId = node.objectId else { return nil }
        return resourcesById[objectId]
    }

    private func resource(for node: CanvasNodeModel) -> ResourcePinModel? {
        guard node.objectType == "resourcePin", let objectId = node.objectId else { return nil }
        return resourcesById[objectId]
    }

    private func snippet(for node: CanvasNodeModel) -> SnippetModel? {
        guard node.objectType == "snippet", let objectId = node.objectId else { return nil }
        return snippetsById[objectId]
    }

    private func workspace(for node: CanvasNodeModel) -> WorkspaceModel? {
        guard node.objectType == "workspace", let objectId = node.objectId else { return nil }
        return workspacesById[objectId]
    }

    private func updateEditingState(for nodeID: String, isEditing: Bool) {
        if isEditing {
            editingNodeIDs.insert(nodeID)
        } else {
            editingNodeIDs.remove(nodeID)
        }
    }

    private func reconcileNodeState(existingNodeIDs: Set<String>) {
        let plan = CanvasNodeStateReconciliation.plan(
            selectedNodeIDs: selectedNodeIDs,
            editingNodeIDs: editingNodeIDs,
            connectionSourceNodeId: connectionSourceNodeId,
            primaryDraggedNodeId: primaryDraggedNodeId,
            suppressedTapNodeId: suppressedTapNodeId,
            resizingNodeId: resizingNodeId,
            nodeDragStartIDs: Set(nodeDragStart.keys),
            nodeDragSnapshotIDs: Set(nodeDragSnapshots.keys),
            transientNodeOffsetIDs: Set(transientNodeOffsets.keys),
            resizeStartSizeIDs: Set(resizeStartSizes.keys),
            transientNodeSizeIDs: Set(transientNodeSizes.keys),
            existingNodeIDs: existingNodeIDs
        )
        selectedNodeIDs = plan.selectedNodeIDs
        editingNodeIDs = plan.editingNodeIDs
        connectionSourceNodeId = plan.connectionSourceNodeId
        primaryDraggedNodeId = plan.primaryDraggedNodeId
        suppressedTapNodeId = plan.suppressedTapNodeId
        resizingNodeId = plan.resizingNodeId
        nodeDragStart = nodeDragStart.filter { plan.nodeDragStartIDs.contains($0.key) }
        nodeDragSnapshots = nodeDragSnapshots.filter { plan.nodeDragSnapshotIDs.contains($0.key) }
        transientNodeOffsets = transientNodeOffsets.filter { plan.transientNodeOffsetIDs.contains($0.key) }
        resizeStartSizes = resizeStartSizes.filter { plan.resizeStartSizeIDs.contains($0.key) }
        transientNodeSizes = transientNodeSizes.filter { plan.transientNodeSizeIDs.contains($0.key) }
    }

    private func webURL(for node: CanvasNodeModel) -> URL? {
        webCardAffordances(for: node)?.url
    }

    private func webCardAffordances(for node: CanvasNodeModel) -> CanvasWebCardAffordances? {
        CanvasWebCardAffordancePolicy.affordances(
            objectType: node.objectType,
            objectID: node.objectId,
            body: node.body,
            nodeType: node.nodeTypeRaw
        )
    }

    private func dragGesture(for node: CanvasNodeModel) -> some Gesture {
        DragGesture(coordinateSpace: .named("workspace-canvas-surface"))
            .onChanged { value in
                interactionFrameDriver.submitLatest(channel: .nodeDrag) {
                    updateNodeDrag(value, for: node)
                }
            }
            .onEnded { value in
                interactionFrameDriver.submitLatest(channel: .nodeDrag) {
                    updateNodeDrag(value, for: node)
                }
                interactionFrameDriver.flush(.nodeDrag)
                guard CanvasLockedNodeMutationPolicy.canMutateNode(isLocked: node.locked), !editingNodeIDs.contains(node.id) else {
                    resetNodeDragState()
                    return
                }
                if resizingNodeId == node.id {
                    resetNodeDragState()
                    return
                }
                guard CanvasNodeDragPersistencePolicy.action(
                    for: .ended,
                    hasActiveDrag: !nodeDragStart.isEmpty
                ) == .commitModelAndSave else {
                    resetNodeDragState()
                    return
                }
                commitNodeDrag(delta: nodeDragDelta(for: value))
            }
    }

    private func updateNodeDrag(_ value: DragGesture.Value, for node: CanvasNodeModel) {
        guard CanvasLockedNodeMutationPolicy.canMutateNode(isLocked: node.locked), !editingNodeIDs.contains(node.id) else { return }
        if resizingNodeId == node.id {
            return
        }
        if nodeDragStart.isEmpty {
            beginNodeDrag(for: node)
        }
        guard CanvasNodeDragPersistencePolicy.action(
            for: .changed,
            hasActiveDrag: !nodeDragStart.isEmpty
        ) == .updateTransientOffset else { return }
        let delta = nodeDragDelta(for: value)
        transientNodeOffsets = Dictionary(
            uniqueKeysWithValues: nodeDragStart.keys.map { ($0, delta) }
        )
        updateFrameDragControlPointOffsets(delta: delta)
    }

    private func beginNodeDrag(for node: CanvasNodeModel) {
        clearFrameDragControlPointOffsets()
        let draggedNodes = draggedNodes(for: node)
        guard draggedNodes.allSatisfy({ CanvasLockedNodeMutationPolicy.canMutateNode(isLocked: $0.locked) }) else {
            onStatus("Unlock selected cards before moving them.")
            return
        }
        primaryDraggedNodeId = node.id
        let draggedIDs = Set(draggedNodes.map(\.id))
        let frameSnapshots = workflowNodes
            .filter { $0.nodeType == .groupFrame && !draggedIDs.contains($0.id) }
            .map(nodeDragSnapshot(for:))
        let snapshots = draggedNodes.map(nodeDragSnapshot(for:)) + frameSnapshots
        let movedFrameRects = snapshots
            .filter { draggedIDs.contains($0.id) && $0.nodeType == .groupFrame }
            .map(\.rect)
        let movedControlPointSnapshotsByID = Dictionary(
            edgeControlPointSnapshots(in: movedFrameRects).map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        nodeDragSnapshots = Dictionary(snapshots.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        nodeDragStart = Dictionary(
            draggedNodes.map { draggedNode in
                (
                    draggedNode.id,
                    CanvasNodeDragStart(
                        x: draggedNode.x,
                        y: draggedNode.y,
                        parentNodeId: draggedNode.parentNodeId
                    )
                )
            },
            uniquingKeysWith: { first, _ in first }
        )
        frameDragControlPointSnapshotsByID = movedControlPointSnapshotsByID
        frameDragControlPointEdgeIDs = Set(movedControlPointSnapshotsByID.keys)
        if !selectedNodeIDs.contains(node.id) || selectedNodeIDs.count <= 1 {
            selectedNodeIDs = [node.id]
        }
        selectedEdgeIDs = []
    }

    private func nodeDragSnapshot(for node: CanvasNodeModel) -> CanvasNodeDragSnapshot {
        CanvasNodeDragSnapshot(
            id: node.id,
            nodeType: node.nodeType,
            rect: frameRect(for: node)
        )
    }

    private func nodeDragDelta(for value: DragGesture.Value) -> CGSize {
        let delta = CanvasNodeDragDeltaPolicy.canvasDelta(
            screenTranslation: value.translation,
            zoom: zoom
        )
        return editBounds.translation(delta, starts: nodeDragStart)
    }

    private func commitNodeDrag(delta: CGSize) {
        let dragStart = nodeDragStart
        let snapshots = nodeDragSnapshots
        let movedIDs = Set(dragStart.keys)
        defer {
            resetNodeDragState(movedIDs: movedIDs)
        }
        guard !dragStart.isEmpty, canBeginCanvasChange() else { return }

        let deltaX = Double(delta.width)
        let deltaY = Double(delta.height)
        let liveNodesById = workflowNodeById
        guard movedIDs.allSatisfy({ liveNodesById[$0]?.locked == false }) else {
            onStatus("A card was locked or removed. Move the cards again.")
            return
        }
        let movedRects = CanvasFrameGeometry.movedRects(
            snapshots.values.map(\.rect),
            movedIDs: movedIDs,
            deltaX: deltaX,
            deltaY: deltaY
        )
        let movedRectById = Dictionary(movedRects.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let frameRects = movedRects.filter { snapshots[$0.id]?.nodeType == .groupFrame }
        let movedControlPointStarts = Array(frameDragControlPointSnapshotsByID.values)
        let now = Date.now

        let committedPositions = CanvasNodeDragCommitPolicy.committedPositions(
            dragStarts: dragStart.map { id, start in
                CanvasFramePosition(id: id, x: start.x, y: start.y)
            },
            deltaX: deltaX,
            deltaY: deltaY
        )
        for position in committedPositions {
            guard let movedNode = liveNodesById[position.id] else { continue }
            movedNode.x = editBounds.position(position.x)
            movedNode.y = editBounds.position(position.y)
            movedNode.updatedAt = now
        }

        for id in movedIDs {
            guard let movedNode = liveNodesById[id],
                  snapshots[id]?.nodeType != .groupFrame,
                  let movedRect = movedRectById[id] else {
                continue
            }
            movedNode.parentNodeId = CanvasFrameGeometry.containingFrameId(for: movedRect, frames: frameRects)
        }
        moveContainedEdgeControlPoints(
            snapshots: movedControlPointStarts,
            deltaX: deltaX,
            deltaY: deltaY,
            now: now
        )

        do {
            let repairing = isWorkweftBridge && dragStart.values.contains {
                !WorkweftCanvasLimits.position.contains($0.x) || !WorkweftCanvasLimits.position.contains($0.y)
            }
            if let warning = try CanvasBridgeEditing.save(canvas, context: modelContext, allowingRepair: repairing) {
                onStatus(warning)
            }
            let changes = CanvasLayoutChanges(nodes: dragStart, bends: movedControlPointStarts)
            registerNodePositionUndo(changes, action: dragStart.count == 1 ? "Move Card" : "Move Cards")
        } catch {
            modelContext.rollback()
            onStatus("Could not save canvas move: \(error.localizedDescription)")
        }
    }

    private func registerNodePositionUndo(_ changes: CanvasLayoutChanges, action: String) {
        guard !changes.isEmpty else { return }
        let canvasID = canvas.id
        let undoContext = canvasUndoContext
        undoManager?.registerUndo(withTarget: modelContext) { _ in
            MainActor.assumeIsolated {
                guard undoContext.canApply() else { return }
                let context = undoContext.context
                do {
                    let missing = try changes.restore(in: context, canvasID: canvasID)
                    try undoContext.save()
                    if missing.missingNodes > 0 || missing.missingBends > 0 {
                        undoContext.onStatus("Undo restored available items. \(missing.missingNodes) cards are missing or locked and \(missing.missingBends) links are missing.")
                    }
                } catch {
                    context.rollback()
                    undoContext.onStatus("Could not undo canvas move: \(error.localizedDescription)")
                }
            }
        }
        undoManager?.setActionName(action)
    }

    private func edgeControlPointSnapshots(in frames: [CanvasFrameRect]) -> [CanvasEdgeControlPointSnapshot] {
        guard !frames.isEmpty else { return [] }
        return visibleEdges.compactMap { edge in
            guard let x = edge.controlPointX,
                  let y = edge.controlPointY else {
                return nil
            }
            let point = CanvasFramePosition(id: edge.id, x: x, y: y)
            guard frames.contains(where: { CanvasFrameGeometry.contains(point, in: $0) }) else {
                return nil
            }
            return CanvasEdgeControlPointSnapshot(id: edge.id, x: x, y: y)
        }
    }

    private func updateFrameDragControlPointOffsets(delta: CGSize) {
        guard !frameDragControlPointSnapshotsByID.isEmpty else {
            clearFrameDragControlPointOffsets()
            return
        }

        let deltaX = Double(delta.width)
        let deltaY = Double(delta.height)
        var nextControlPoints = transientEdgeControlPoints
        var updatedEdgeIDs: Set<String> = []
        for snapshot in frameDragControlPointSnapshotsByID.values {
            let screenPoint = CanvasViewportProjection.screenPoint(
                x: snapshot.x + deltaX,
                y: snapshot.y + deltaY,
                zoom: effectiveZoom,
                viewportX: effectiveViewportX,
                viewportY: effectiveViewportY
            )
            nextControlPoints[snapshot.id] = CGPoint(x: screenPoint.x, y: screenPoint.y)
            updatedEdgeIDs.insert(snapshot.id)
        }

        for id in frameDragControlPointEdgeIDs.subtracting(updatedEdgeIDs) {
            nextControlPoints[id] = nil
        }
        transientEdgeControlPoints = nextControlPoints
        frameDragControlPointEdgeIDs = updatedEdgeIDs
    }

    private func moveContainedEdgeControlPoints(
        snapshots: [CanvasEdgeControlPointSnapshot],
        deltaX: Double,
        deltaY: Double,
        now: Date
    ) {
        guard !snapshots.isEmpty, deltaX != 0 || deltaY != 0 else { return }
        let edgeByID = worldState.snapshot.edgeById
        for snapshot in snapshots {
            guard let edge = edgeByID[snapshot.id] else {
                continue
            }
            edge.controlPointX = snapshot.x + deltaX
            edge.controlPointY = snapshot.y + deltaY
            edge.updatedAt = now
        }
    }

    private func clearFrameDragControlPointOffsets() {
        for id in frameDragControlPointEdgeIDs {
            transientEdgeControlPoints[id] = nil
        }
        frameDragControlPointEdgeIDs.removeAll()
        frameDragControlPointSnapshotsByID.removeAll()
    }

    private func resetNodeDragState(movedIDs: Set<String>? = nil) {
        let ids = movedIDs ?? Set(nodeDragStart.keys)
        for id in ids {
            transientNodeOffsets[id] = nil
        }
        clearFrameDragControlPointOffsets()
        nodeDragStart.removeAll()
        nodeDragSnapshots.removeAll()
        primaryDraggedNodeId = nil
    }

    private func draggedNodes(for node: CanvasNodeModel) -> [CanvasNodeModel] {
        let baseNodes: [CanvasNodeModel]
        if selectedNodeIDs.contains(node.id), selectedNodeIDs.count > 1 {
            baseNodes = workflowNodes.filter { selectedNodeIDs.contains($0.id) }
        } else {
            baseNodes = [node]
        }
        let cards = workflowNodes
        let frameRectsByID = Dictionary(
            workflowNodes
                .filter { $0.nodeType == .groupFrame }
                .map { ($0.id, frameRect(for: $0)) },
            uniquingKeysWith: { first, _ in first }
        )
        let parentNodeIDsByCardID = Dictionary(
            cards.map { ($0.id, $0.parentNodeId) },
            uniquingKeysWith: { first, _ in first }
        )
        let draggedIDs = CanvasOrganizationFrameDragPolicy.draggedNodeIDs(
            baseNodeIDs: Set(baseNodes.map(\.id)),
            frameRectsByID: frameRectsByID,
            cardRects: cards.map(frameRect(for:)),
            parentNodeIDsByCardID: parentNodeIDsByCardID
        )
        return workflowNodes.filter { draggedIDs.contains($0.id) }
    }

    private func containingFrameId(for node: CanvasNodeModel) -> String? {
        let candidate = frameRect(for: node)
        let frames = workflowNodes
            .filter { $0.nodeType == .groupFrame }
            .map(frameRect(for:))
        return CanvasFrameGeometry.containingFrameId(for: candidate, frames: frames)
    }

    private func resizeNode(_ node: CanvasNodeModel, screenTranslation: CGSize, commit: Bool) {
        guard CanvasLockedNodeMutationPolicy.canMutateNode(isLocked: node.locked) else {
            transientNodeSizes[node.id] = nil
            resizeStartSizes[node.id] = nil
            resizingNodeId = nil
            if commit {
                onStatus("Unlock card before resizing it.")
            }
            return
        }
        resizingNodeId = node.id
        if resizeStartSizes[node.id] == nil {
            let size = nodeSize(for: node)
            resizeStartSizes[node.id] = CGSize(width: size.width, height: size.height)
        }
        guard let startSize = resizeStartSizes[node.id] else { return }

        let startFrame = CanvasFrameRect(
            id: node.id,
            x: node.x,
            y: node.y,
            width: Double(startSize.width),
            height: Double(startSize.height)
        )
        let minimumSize = minimumSize(for: node.nodeType)
        let requested = CanvasNodeResizeCommitPolicy.resizedFrame(
            startFrame: startFrame,
            screenDeltaWidth: Double(screenTranslation.width),
            screenDeltaHeight: Double(screenTranslation.height),
            zoom: effectiveZoom,
            minimumWidth: minimumSize.width,
            minimumHeight: minimumSize.height
        )

        let resized = editBounds.size(width: requested.width, height: requested.height)
        if commit {
            let nodeID = node.id
            let oldWidth = node.width
            let oldHeight = node.height
            let didChangeSize = CanvasNodeResizeCommitPolicy.shouldCommitSizeChange(
                oldWidth: oldWidth,
                oldHeight: oldHeight,
                newWidth: resized.width,
                newHeight: resized.height
            )
            guard didChangeSize, canBeginCanvasChange() else {
                transientNodeSizes[node.id] = nil
                resizeStartSizes[node.id] = nil
                resizingNodeId = nil
                return
            }
            node.width = resized.width
            node.height = resized.height
            node.updatedAt = .now
            transientNodeSizes[node.id] = nil
            resizeStartSizes[node.id] = nil
            resizingNodeId = nil
            selectedNodeIDs = [node.id]
            selectedEdgeIDs = []
            do {
                let repairing = !WorkweftCanvasLimits.width.contains(oldWidth) || !WorkweftCanvasLimits.height.contains(oldHeight)
                let warning = try CanvasBridgeEditing.save(canvas, context: modelContext, allowingRepair: repairing)
                let undoContext = canvasUndoContext
                undoManager?.registerUndo(withTarget: modelContext) { _ in
                    MainActor.assumeIsolated {
                        guard undoContext.canApply() else { return }
                        let context = undoContext.context
                        guard let node = fetchCanvasNodeForUndo(id: nodeID, in: context), !node.locked else {
                            undoContext.onStatus("Could not undo card resize: card is missing or locked.")
                            return
                        }
                        node.width = oldWidth
                        node.height = oldHeight
                        node.updatedAt = .now
                        do {
                            try undoContext.save()
                        } catch {
                            context.rollback()
                            undoContext.onStatus("Could not undo card resize: \(error.localizedDescription)")
                        }
                    }
                }
                undoManager?.setActionName("Resize Card")
                onStatus(warning ?? (node.nodeType == .groupFrame ? "Resized organization frame" : "Resized card"))
            } catch {
                modelContext.rollback()
                onStatus("Could not save card size: \(error.localizedDescription)")
            }
        } else {
            transientNodeSizes[node.id] = CGSize(width: resized.width, height: resized.height)
        }
    }

    private func minimumSize(for nodeType: CanvasNodeKind) -> (width: Double, height: Double) {
        if isWorkweftBridge { return (WorkweftCanvasLimits.width.lowerBound, WorkweftCanvasLimits.height.lowerBound) }
        switch nodeType {
        case .groupFrame:
            return (CanvasNodeMetrics.frameMinWidth, CanvasNodeMetrics.frameMinHeight)
        case .note:
            return (CanvasNodeMetrics.noteMinWidth, CanvasNodeMetrics.noteMinHeight)
        case .resource, .snippet:
            return (CanvasNodeMetrics.cardMinWidth, CanvasNodeMetrics.cardMinHeight)
        }
    }

    private func backgroundDrag(in size: CGSize, edgeSegments: [CanvasEdgeSegment]) -> some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { value in
                interactionFrameDriver.submitLatest(channel: .viewport) {
                    updateBackgroundDrag(value)
                }
            }
            .onEnded { value in
                interactionFrameDriver.submitLatest(channel: .viewport) {
                    updateBackgroundDrag(value)
                }
                interactionFrameDriver.flush(.viewport)
                let startsOnNode = backgroundDragStartedOnNode ?? backgroundDragStartsOnNode(value.startLocation)
                backgroundDragStartedOnNode = nil
                guard !startsOnNode else {
                    selectionRect = nil
                    transientViewportOffset = .zero
                    return
                }
                if let rect = selectionRect {
                    selectedNodeIDs = CanvasBoxSelectionPolicy.selectedNodeIDs(
                        selectionRect: rect,
                        nodeRects: workflowNodes.map(screenRect(for:)),
                        hitSlop: CanvasNodeMetrics.interactionHitSlop
                    )
                    selectedEdgeIDs = []
                    selectionRect = nil
                    onStatus("Selected \(selectedNodeIDs.count) cards")
                } else if let commit = CanvasBackgroundPanCommitPolicy.commit(
                    viewportX: baseViewportX,
                    viewportY: baseViewportY,
                    transientOffset: transientViewportOffset,
                    startsOnNode: false
                ) {
                    persistCanvasViewport(
                        zoom: baseZoom,
                        viewportX: commit.viewportX,
                        viewportY: commit.viewportY,
                        failurePrefix: "Could not save canvas position"
                    )
                } else if selectEdge(at: value.location, in: edgeSegments) {
                    transientViewportOffset = .zero
                }
                transientViewportOffset = .zero
            }
    }

    private func updateBackgroundDrag(_ value: DragGesture.Value) {
        let startsOnNode = backgroundDragStartedOnNode ?? backgroundDragStartsOnNode(value.startLocation)
        backgroundDragStartedOnNode = startsOnNode
        guard !startsOnNode else {
            selectionRect = nil
            transientViewportOffset = .zero
            return
        }
        if mode == .boxSelect {
            selectionRect = CGRect(
                x: min(value.startLocation.x, value.location.x),
                y: min(value.startLocation.y, value.location.y),
                width: abs(value.location.x - value.startLocation.x),
                height: abs(value.location.y - value.startLocation.y)
            )
        } else {
            transientViewportOffset = value.translation
        }
    }

    private func handleNodeTap(_ node: CanvasNodeModel) {
        if suppressedTapNodeId == node.id {
            suppressedTapNodeId = nil
            return
        }
        switch mode {
        case .connect:
            selectedEdgeIDs = []
            connectByTap(node)
        case .select, .boxSelect:
            let result = CanvasNodeTapSelectionPolicy.result(
                tappingNodeID: node.id,
                selectedNodeIDs: selectedNodeIDs,
                selectedEdgeIDs: selectedEdgeIDs,
                connectionSourceNodeID: connectionSourceNodeId,
                extendingSelection: NSEvent.modifierFlags.contains(.shift)
            )
            selectedNodeIDs = result.selectedNodeIDs
            selectedEdgeIDs = result.selectedEdgeIDs
            connectionSourceNodeId = result.connectionSourceNodeID
        }
    }

    private func connectByTap(_ node: CanvasNodeModel) {
        selectedEdgeIDs = []
        let command = CanvasConnectTapPolicy.command(
            tappedNodeId: node.id,
            currentSourceNodeId: connectionSourceNodeId
        )
        switch command.action {
        case .startSource:
            startConnection(from: node)
        case .clearSource:
            connectionSourceNodeId = nil
            selectedNodeIDs = command.selectedNodeIDs
            onStatus("Connection source cleared")
        case let .createEdge(sourceNodeId, targetNodeId):
            if createEdge(from: sourceNodeId, to: targetNodeId) {
                selectedNodeIDs = command.selectedNodeIDs
                applyConnectionCompletion(targetNodeId: targetNodeId)
            }
        }
    }

    private func startConnection(from node: CanvasNodeModel) {
        let command = CanvasConnectSourcePolicy.start(from: node.id)
        connectionSourceNodeId = command.nextSourceNodeId
        selectedNodeIDs = command.selectedNodeIDs
        selectedEdgeIDs = []
        if command.entersConnectMode {
            mode = .connect
        }
        onStatus("Choose a target card to connect from \(node.title)")
    }

    private func startLinkCommand() {
        guard let node = selectedNode else { return }
        selectedEdgeIDs = []
        if let sourceId = connectionSourceNodeId, sourceId != node.id {
            if createEdge(from: sourceId, to: node.id) {
                selectedNodeIDs = [sourceId, node.id]
                applyConnectionCompletion(targetNodeId: node.id)
            }
        } else {
            startConnection(from: node)
        }
    }

    private func fitAllNodes() {
        fitViewport(to: workflowNodes, status: "Fit all cards")
    }

    private func fitSelectedNodes() {
        let selectedNodes = workflowNodes.filter { selectedNodeIDs.contains($0.id) }
        fitViewport(to: selectedNodes, status: "Fit selected cards")
    }

    private func fitViewport(to nodes: [CanvasNodeModel], status: String, temporary: Bool = false) {
        if !temporary { flushPendingScrollZoomCommit() }
        guard let bounds = canvasBounds(for: nodes),
              let fit = CanvasViewportFitPolicy.fit(
                bounds: bounds,
                viewportWidth: Double(canvasSurfaceSize.width),
                viewportHeight: Double(canvasSurfaceSize.height),
                padding: CanvasNodeMetrics.viewportFitPadding,
                minimumZoom: editBounds.zoom.lowerBound,
                maximumZoom: temporary
                    ? editBounds.maximumCenteredZoom(for: bounds, surface: canvasSurfaceSize)
                    : editBounds.zoom.upperBound
              ) else {
            onStatus("Nothing to fit")
            return
        }
        transientZoom = nil
        transientZoomViewportOffset = .zero
        if temporary {
            interactionFrameDriver.cancelViewportUpdates()
            transientViewportOffset = .zero
            zoomStart = nil
            magnifyAnchor = nil
            navigationViewport = fit
            onStatus(status)
            return
        }
        persistCanvasViewport(
            zoom: fit.zoom,
            viewportX: fit.viewportX,
            viewportY: fit.viewportY,
            failurePrefix: "Could not fit canvas",
            successStatus: status
        )
    }

    private func canvasBounds(for nodes: [CanvasNodeModel]) -> CanvasFrameRect? {
        let rects = nodes.map(frameRect(for:))
        guard let first = rects.first else { return nil }
        let minX = rects.reduce(first.x) { min($0, $1.x) }
        let minY = rects.reduce(first.y) { min($0, $1.y) }
        let maxX = rects.reduce(first.x + first.width) { max($0, $1.x + $1.width) }
        let maxY = rects.reduce(first.y + first.height) { max($0, $1.y + $1.height) }
        return CanvasFrameRect(
            id: "fit-bounds",
            x: minX,
            y: minY,
            width: max(1, maxX - minX),
            height: max(1, maxY - minY)
        )
    }

    private func setZoom(_ value: Double) {
        flushPendingScrollZoomCommit()
        guard zoomStart == nil, transientViewportOffset == .zero,
              let commit = CanvasViewportPersistencePolicy.centeredZoom(
                to: value, from: effectiveZoom, viewportX: effectiveViewportX,
                viewportY: effectiveViewportY, surface: canvasSurfaceSize, zoomRange: editBounds.zoom
              ), navigationViewport != nil || commit.zoom != canvas.zoom else { return }
        persistCanvasViewport(commit, failurePrefix: "Could not save canvas zoom")
    }

    private func updateMagnification(_ value: MagnifyGesture.Value, screenAnchor: CGPoint) {
        if zoomStart == nil {
            flushPendingScrollZoomCommit()
        }
        let start = zoomStart ?? effectiveZoom
        if zoomStart == nil {
            zoomStart = start
            magnifyAnchor = CanvasViewportProjection.canvasPoint(
                screenX: Double(screenAnchor.x),
                screenY: Double(screenAnchor.y),
                zoom: start,
                viewportX: effectiveViewportX,
                viewportY: effectiveViewportY
            )
        }
        if let magnifyAnchor {
            let update = CanvasPinchZoomPolicy.update(
                startZoom: start,
                magnification: Double(value.magnification),
                screenX: Double(screenAnchor.x),
                screenY: Double(screenAnchor.y),
                anchorCanvasX: magnifyAnchor.x,
                anchorCanvasY: magnifyAnchor.y,
                minimumZoom: editBounds.zoom.lowerBound,
                maximumZoom: editBounds.zoom.upperBound
            )
            transientZoom = update.zoom
            transientZoomViewportOffset = CGSize(
                width: update.viewportX - baseViewportX,
                height: update.viewportY - baseViewportY
            )
        }
    }

    private func zoomFromScroll(deltaY: Double, location: CGPoint) {
        let oldZoom = effectiveZoom
        let newZoom = CanvasScrollZoomRuntimePolicy.zoom(
            forScrollDeltaY: deltaY,
            current: oldZoom,
            minimum: editBounds.zoom.lowerBound,
            maximum: editBounds.zoom.upperBound,
            directionRawValue: scrollZoomDirectionRaw
        )
        guard abs(newZoom - oldZoom) > 0.0001 else { return }

        let anchor = CanvasViewportProjection.canvasPoint(
            screenX: Double(location.x),
            screenY: Double(location.y),
            zoom: oldZoom,
            viewportX: effectiveViewportX,
            viewportY: effectiveViewportY
        )
        let viewport = CanvasZoomScale.viewport(
            keepingScreenX: Double(location.x),
            screenY: Double(location.y),
            canvasX: anchor.x,
            canvasY: anchor.y,
            zoom: newZoom
        )

        transientZoom = newZoom
        transientZoomViewportOffset = CGSize(
            width: viewport.x - baseViewportX,
            height: viewport.y - baseViewportY
        )
        scheduleScrollZoomCommit()
    }

    private func scheduleScrollZoomCommit() {
        interactionFrameDriver.scheduleDebouncedCommit(delayNanos: scrollZoomCommitDelayNanos) {
            commitScrollZoom()
        }
    }

    private func flushPendingScrollZoomCommit() {
        interactionFrameDriver.flushScroll()
        interactionFrameDriver.flushDebouncedCommit()
    }

    private func commitScrollZoom() {
        guard let transientZoom else { return }
        defer {
            self.transientZoom = nil
            transientZoomViewportOffset = .zero
        }
        let viewportX = baseViewportX + Double(transientZoomViewportOffset.width)
        let viewportY = baseViewportY + Double(transientZoomViewportOffset.height)
        guard let commit = CanvasViewportPersistencePolicy.commit(
            zoom: transientZoom,
            viewportX: viewportX,
            viewportY: viewportY,
            minimumZoom: editBounds.zoom.lowerBound,
            maximumZoom: editBounds.zoom.upperBound
        ) else {
            onStatus("Could not save canvas zoom: ignored invalid canvas viewport")
            return
        }
        let currentViewportIsFinite = baseZoom.isFinite && baseViewportX.isFinite && baseViewportY.isFinite
        let shouldPersist =
            !currentViewportIsFinite ||
            abs(commit.zoom - baseZoom) >= CanvasNodeMetrics.scrollZoomCommitZoomEpsilon ||
            abs(commit.viewportX - baseViewportX) >= CanvasNodeMetrics.scrollZoomCommitViewportEpsilon ||
            abs(commit.viewportY - baseViewportY) >= CanvasNodeMetrics.scrollZoomCommitViewportEpsilon
        guard shouldPersist else { return }
        persistCanvasViewport(commit, failurePrefix: "Could not save canvas zoom")
    }

    private func openSelectedNode() {
        guard let selectedNode else { return }
        open(selectedNode)
    }

    private func openResourceCardFromDoubleClick(_ node: CanvasNodeModel, hasResolvedResource: Bool) {
        guard CanvasResourceCardDoubleClickPolicy.shouldOpenFinder(
            nodeObjectType: node.objectType,
            hasResolvedResource: hasResolvedResource
        ) else {
            return
        }
        open(node)
    }

    private func copySelectedNode() {
        guard let selectedNode else { return }
        copyNodePayload(selectedNode)
    }

    private func open(_ node: CanvasNodeModel) {
        selectedEdgeIDs = []
        if isWorkweftBridge { presentPairedCard(node); return }
        if let workspace = workspace(for: node) {
            selectedNodeIDs = [node.id]
            onOpenWorkspace(workspace.id)
            onStatus("Opened workspace: \(workspace.title)")
            return
        }
        if let url = webURL(for: node) {
            NSWorkspace.shared.open(url)
            selectedNodeIDs = [node.id]
            onStatus("Opened web page: \(url.absoluteString)")
            return
        }
        guard let resource = resource(for: node) else {
            if let snippet = snippet(for: node) {
                clipboardService.copy(snippet.body)
                snippet.lastCopiedAt = .now
                snippet.updatedAt = .now
                saveModelChanges(failurePrefix: "Could not update snippet copy time")
                selectedNodeIDs = [node.id]
                onStatus("Copied snippet: \(snippet.title)")
                return
            }
            selectedNodeIDs = [node.id]
            onStatus("Selected note: \(node.title)")
            return
        }
        let bookmarkService = BookmarkService()
        do {
            let resolved = try bookmarkService.resolveAuthorizedBookmark(
                resource.securityScopedBookmarkData,
                fallbackPath: resource.lastResolvedPath,
                statusRaw: resource.statusRaw
            )
            try bookmarkService.access(resolved.url) {
                switch ResourceFinderRouting.doubleClickAction(forTargetType: resource.targetTypeRaw) {
                case .open:
                    try FinderService().open(resolved.url)
                case .reveal:
                    try FinderService().reveal(resolved.url)
                }
            }
            resource.lastOpenedAt = .now
            resource.status = .available
            resource.updatedAt = .now
            try modelContext.save()
            onStatus("Opened \(resource.displayName) in Finder")
            selectedNodeIDs = [node.id]
        } catch {
            let actionError = error
            resource.status = ResourceAccessStatusResolver.failureStatus(for: error, fallbackPath: resource.lastResolvedPath)
            if saveModelChanges(failurePrefix: "Could not update resource status") {
                onStatus(actionError.localizedDescription)
            }
        }
    }

    private func inspect(_ node: CanvasNodeModel, source: CanvasInspectorOpenSource) {
        guard CanvasInspectorOpenPolicy.shouldOpenInspector(source: source) else {
            selectedNodeIDs = [node.id]
            selectedEdgeIDs = []
            return
        }
        selectedNodeIDs = [node.id]
        selectedEdgeIDs = []
        if isWorkweftBridge { presentPairedCard(node); return }
        if let resource = resource(for: node) {
            onInspect(.resource(resource.id))
            onStatus("Showing info for \(resource.displayName)")
        } else if let snippet = snippet(for: node) {
            onInspect(.snippet(snippet.id))
            onStatus("Showing info for \(snippet.title)")
        } else {
            onInspect(.node(node.id))
            onStatus("Showing info for \(node.title)")
        }
    }

    private func presentPairedCard(_ node: CanvasNodeModel) {
        guard isEnabled, isWorkweftBridge, node.canvasId == canvas.id else { return }
        flushPendingScrollZoomCommit()
        selectedNodeIDs = [node.id]
        selectedEdgeIDs = []
        pairedDraft = PairedCardDraft(node)
    }

    private func copyNodePayload(_ node: CanvasNodeModel) {
        selectedEdgeIDs = []
        if let resource = resource(for: node) {
            clipboardService.copy(resource.displayPath)
            selectedNodeIDs = [node.id]
            onStatus("Copied path: \(resource.displayPath)")
        } else if let snippet = snippet(for: node) {
            clipboardService.copy(snippet.body)
            snippet.lastCopiedAt = .now
            snippet.updatedAt = .now
            saveModelChanges(failurePrefix: "Could not update snippet copy time")
            selectedNodeIDs = [node.id]
            onStatus("Copied snippet: \(snippet.title)")
        } else if let workspace = workspace(for: node) {
            clipboardService.copy(workspace.title)
            selectedNodeIDs = [node.id]
            onStatus("Copied workspace title: \(workspace.title)")
        } else if let affordances = webCardAffordances(for: node) {
            clipboardService.copy(affordances.copyValue)
            selectedNodeIDs = [node.id]
            onStatus("Copied URL: \(affordances.copyValue)")
        } else {
            clipboardService.copy(node.body.isEmpty ? node.title : node.body)
            selectedNodeIDs = [node.id]
            onStatus("Copied node text: \(node.title)")
        }
    }

    private func connectButtonTapped(_ node: CanvasNodeModel) {
        selectedEdgeIDs = []
        if connectionSourceNodeId == node.id {
            connectionSourceNodeId = nil
            selectedNodeIDs = [node.id]
            onStatus("Connection source cleared")
            return
        }

        if let sourceId = connectionSourceNodeId {
            if createEdge(from: sourceId, to: node.id) {
                selectedNodeIDs = [sourceId, node.id]
                applyConnectionCompletion(targetNodeId: node.id)
            }
        } else {
            startConnection(from: node)
        }
    }

    private func performCardButtonAction(_ node: CanvasNodeModel, action: () -> Void) {
        suppressedTapNodeId = node.id
        action()
        DispatchQueue.main.async {
            if suppressedTapNodeId == node.id {
                suppressedTapNodeId = nil
            }
        }
    }

    private func updateNodeTitle(_ node: CanvasNodeModel, to title: String) {
        guard !isWorkweftBridge, !node.locked else { return }
        guard !CanvasNoteCardEditingPolicy.isLinkedReference(objectType: node.objectType) else { return }
        guard node.nodeType == .note || node.nodeType == .groupFrame else { return }
        guard node.title != title else { return }
        node.title = title
        node.updatedAt = .now
        scheduleNodeTextCommit(for: node.id)
    }

    private func updateNodeBody(_ node: CanvasNodeModel, to body: String) {
        guard !isWorkweftBridge, !node.locked else { return }
        guard node.modelContext != nil, !node.isDeleted else { return }
        guard !CanvasNoteCardEditingPolicy.isLinkedReference(objectType: node.objectType) else { return }
        guard node.body != body else { return }
        node.body = body
        node.updatedAt = .now
        // The native editor already coalesces keystrokes and flushes on blur.
        saveModelChanges(failurePrefix: "Could not save frame note")
    }

    private func updateCardNote(_ node: CanvasNodeModel, resource: ResourcePinModel?, to body: String) {
        guard !isWorkweftBridge, !node.locked else { return }
        guard node.modelContext != nil, !node.isDeleted else { return }
        if let resource, resource.isDeleted || resource.modelContext == nil { return }
        guard !CanvasNoteCardEditingPolicy.isLinkedReference(objectType: node.objectType) else { return }
        guard CanvasResourceCardNotePolicy.applyNoteChange(body, node: node, resource: resource) else { return }
        saveModelChanges(failurePrefix: "Could not save card text")
    }

    private func scheduleNodeTextCommit(for nodeId: String) {
        pendingNodeTextCommitTasks[nodeId]?.cancel()
        pendingNodeTextCommitTasks[nodeId] = Task { @MainActor in
            try? await Task.sleep(nanoseconds: CanvasNodeMetrics.textEditCommitDelayNanos)
            guard !Task.isCancelled else { return }
            pendingNodeTextCommitTasks[nodeId] = nil
            saveModelChanges(failurePrefix: "Could not save card text")
        }
    }

    private func flushPendingNodeTextCommits() {
        guard !pendingNodeTextCommitTasks.isEmpty else { return }
        for task in pendingNodeTextCommitTasks.values {
            task.cancel()
        }
        pendingNodeTextCommitTasks.removeAll()
        saveModelChanges(failurePrefix: "Could not save card text")
    }

    private func updateNodeColor(_ node: CanvasNodeModel, to rawValue: String) {
        guard CanvasLockedNodeMutationPolicy.applyColor(rawValue, to: node) else { return }
        saveModelChanges(
            failurePrefix: "Could not save card color",
            successStatus: node.accentColorRaw.isEmpty ? "Reset card color" : "Updated card color"
        )
    }

    private func createAliasForSelectedNode() {
        guard let resource = selectedResource else { return }
        guard let requestedAliasURL = FileDialogs.saveAlias(defaultName: "\(resource.title) alias") else { return }
        let destination = requestedAliasURL.deletingLastPathComponent()
        let name = requestedAliasURL.lastPathComponent
        let bookmarkService = BookmarkService()

        do {
            let resolved = try bookmarkService.resolveAuthorizedBookmark(
                resource.securityScopedBookmarkData,
                fallbackPath: resource.lastResolvedPath,
                statusRaw: resource.statusRaw
            )
            let aliasURL = try bookmarkService.access(resolved.url) {
                try bookmarkService.access(destination) {
                    try AliasService().createAlias(source: resolved.url, destinationDirectory: destination, name: name)
                }
            }
            let aliasRecord = FinderAliasRecordModel(
                sourceObjectType: "resourcePin",
                sourceObjectId: resource.id,
                aliasDisplayPath: aliasURL.path,
                aliasFileBookmarkData: try? bookmarkService.makeBookmark(for: aliasURL),
                aliasTargetBookmarkData: resource.securityScopedBookmarkData
            )
            modelContext.insert(aliasRecord)
            try modelContext.save()
            MindDeskHiddenMaintenanceLogger.log(.finderAliasCreateResult(
                sourceObjectType: aliasRecord.sourceObjectType,
                status: aliasRecord.statusRaw,
                hasAliasBookmark: aliasRecord.aliasFileBookmarkData != nil,
                hasTargetBookmark: aliasRecord.aliasTargetBookmarkData != nil
            ))
            onStatus("Created Finder alias: \(aliasURL.path)")
        } catch {
            let aliasError = error
            let failed = FinderAliasRecordModel(sourceObjectType: "resourcePin", sourceObjectId: resource.id, aliasDisplayPath: requestedAliasURL.path, status: .failed)
            modelContext.insert(failed)
            if saveModelChanges(failurePrefix: "Could not save failed alias record") {
                MindDeskHiddenMaintenanceLogger.log(.finderAliasCreateResult(
                    sourceObjectType: failed.sourceObjectType,
                    status: failed.statusRaw,
                    hasAliasBookmark: failed.aliasFileBookmarkData != nil,
                    hasTargetBookmark: failed.aliasTargetBookmarkData != nil
                ))
                onStatus(aliasError.localizedDescription)
            }
        }
    }

    private func addResourceNode(_ resource: ResourcePinModel) {
        let point = nextNodePosition()
        let node = CanvasNodeModel(canvasId: canvas.id, title: resource.effectiveName, body: resource.note, nodeType: .resource, objectType: "resourcePin", objectId: resource.id, x: point.x, y: point.y, width: CanvasNodeMetrics.cardWidth, height: CanvasNodeMetrics.cardHeight, collapsed: true)
        modelContext.insert(node)
        if saveModelChanges(failurePrefix: "Could not add resource node", successStatus: "Added resource node") {
            selectedNodeIDs = [node.id]
            selectedEdgeIDs = []
        }
    }

    private func addSnippetNode(_ snippet: SnippetModel) {
        let point = nextNodePosition()
        let node = CanvasNodeModel(canvasId: canvas.id, title: snippet.title, body: snippet.details, nodeType: .snippet, objectType: "snippet", objectId: snippet.id, x: point.x, y: point.y, width: CanvasNodeMetrics.cardWidth, height: CanvasNodeMetrics.cardHeight, collapsed: true)
        modelContext.insert(node)
        if saveModelChanges(failurePrefix: "Could not add snippet node", successStatus: "Added snippet node") {
            selectedNodeIDs = [node.id]
            selectedEdgeIDs = []
        }
    }

    private func addWorkspaceNode(_ workspace: WorkspaceModel) {
        let point = nextNodePosition()
        let body = workspace.details.trimmingCharacters(in: .whitespacesAndNewlines)
        let node = CanvasNodeModel(
            canvasId: canvas.id,
            title: workspace.title,
            body: body.isEmpty ? "Workspace reference" : body,
            nodeType: .snippet,
            objectType: "workspace",
            objectId: workspace.id,
            x: point.x,
            y: point.y,
            width: CanvasNodeMetrics.cardWidth,
            height: CanvasNodeMetrics.cardHeight,
            collapsed: true,
            accentColorRaw: "#8C5CF6D1"
        )
        modelContext.insert(node)
        if saveModelChanges(failurePrefix: "Could not add workspace card", successStatus: "Added workspace card") {
            selectedNodeIDs = [node.id]
            selectedEdgeIDs = []
        }
    }

    private func addWebNode() {
        guard let draft = CanvasWebCardCreationPolicy.draft(from: webCardDraft) else {
            onStatus("Enter a valid http or https URL")
            return
        }
        let point = nextNodePosition()
        let node = CanvasNodeModel(
            canvasId: canvas.id,
            title: draft.title,
            body: draft.body,
            nodeType: .snippet,
            objectType: draft.objectType,
            objectId: draft.objectID,
            x: point.x,
            y: point.y,
            width: CanvasNodeMetrics.cardWidth,
            height: CanvasNodeMetrics.cardHeight,
            collapsed: true,
            accentColorRaw: draft.accentColorRaw
        )
        modelContext.insert(node)
        if saveModelChanges(failurePrefix: "Could not add web page card", successStatus: "Added web page card") {
            webCardDraft = ""
            selectedNodeIDs = [node.id]
            selectedEdgeIDs = []
        }
    }

    private func addNoteNode() {
        flushPendingNodeTextCommits()
        isQuickNotePresented = true
    }

    private func addFrameNode() {
        let point = nextNodePosition()
        let node = CanvasNodeModel(canvasId: canvas.id, title: "Organization Frame", body: "Describe this part of the workflow.", nodeType: .groupFrame, x: point.x, y: point.y, width: CanvasNodeMetrics.frameWidth, height: CanvasNodeMetrics.frameHeight, collapsed: false, zIndex: -10)
        do {
            try CanvasBridgeEditing.insert(node, canvas: canvas, context: modelContext)
            selectedNodeIDs = [node.id]
            selectedEdgeIDs = []
            onStatus("Added organization frame")
        } catch {
            onStatus("Could not add frame. \(error.localizedDescription)")
        }
    }

    private func importDroppedResources(_ urls: [URL], at dropLocation: CGPoint) {
        guard workspaceWindowScopeController.boundCanvas == canvasScope else { return }
        guard !isWorkweftBridge else {
            onStatus("Add linked cards in Workweft, then preview and apply a bridge package.")
            return
        }
        guard !urls.isEmpty else {
            onStatus("Drop did not include files or folders.")
            return
        }
        do {
            var summary = try ResourceImportService().importURLs(
                urls,
                existingResources: resources,
                into: modelContext,
                scope: .workspace,
                workspaceId: canvas.workspaceId,
                pinImported: false,
                saveChanges: false
            )
            let resourceById = Dictionary(summary.resources.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            let dropPlan = CanvasResourceDropPolicy.plan(
                resourceIds: summary.resources.map(\.id),
                canvasId: canvas.id,
                existingNodes: nodes.map {
                    CanvasObjectReference(
                        nodeId: $0.id,
                        canvasId: $0.canvasId,
                        workspaceId: canvas.workspaceId,
                        objectType: $0.objectType,
                        objectId: $0.objectId
                    )
                }
            )
            summary.skipped += dropPlan.skippedExistingResourceIds.map { resourceId in
                ResourceImportItemIssue(
                    path: resourceById[resourceId]?.displayPath ?? resourceId,
                    reason: "Already on this canvas"
                )
            }
            summary.skipped += dropPlan.skippedDuplicateInputResourceIds.map { resourceId in
                ResourceImportItemIssue(
                    path: resourceById[resourceId]?.displayPath ?? resourceId,
                    reason: "Duplicate canvas drop"
                )
            }
            var addedIDs: [String] = []
            for (index, resourceId) in dropPlan.resourceIdsToCreateNodes.enumerated() {
                guard let resource = resourceById[resourceId] else { continue }
                let point = dropNodePosition(at: dropLocation, offset: index)
                let node = CanvasNodeModel(canvasId: canvas.id, title: resource.effectiveName, body: resource.note, nodeType: .resource, objectType: "resourcePin", objectId: resource.id, x: point.x, y: point.y, width: CanvasNodeMetrics.cardWidth, height: CanvasNodeMetrics.cardHeight, collapsed: true)
                modelContext.insert(node)
                addedIDs.append(node.id)
            }
            try modelContext.save()
            selectedNodeIDs = Set(addedIDs)
            selectedEdgeIDs = []
            onStatus(CanvasResourceDropStatusPolicy.statusText(
                baseStatusText: summary.statusText,
                skippedIssues: summary.skipped
            ))
        } catch {
            modelContext.rollback()
            onStatus(error.localizedDescription)
        }
    }

    private func dropNodePosition(at location: CGPoint, offset index: Int) -> (x: Double, y: Double) {
        let stagger = Double(index * 28)
        let origin = CanvasDropPlacement.cardOrigin(
            dropX: Double(location.x),
            dropY: Double(location.y),
            viewportX: effectiveViewportX,
            viewportY: effectiveViewportY,
            zoom: effectiveZoom,
            cardWidth: CanvasNodeMetrics.cardWidth,
            cardHeight: CanvasNodeMetrics.cardHeight
        )
        return (x: origin.x + stagger, y: origin.y + stagger)
    }

    private func connectSelected() {
        selectedEdgeIDs = []
        let selected = workflowNodes
            .filter { selectedNodeIDs.contains($0.id) }
            .sorted {
                if $0.x != $1.x { return $0.x < $1.x }
                if $0.y != $1.y { return $0.y < $1.y }
                return $0.id < $1.id
            }
        guard selected.count == 2 else { return }
        let sourceId = selected[0].id
        let targetId = selected[1].id
        if createEdge(from: sourceId, to: targetId) {
            selectedNodeIDs = [sourceId, targetId]
            applyConnectionCompletion(targetNodeId: targetId)
        }
    }

    private func createEdge(from sourceId: String, to targetId: String) -> Bool {
        guard sourceId != targetId, canBeginCanvasChange() else { return false }
        let nodeIDs = Set(workflowNodes.map(\.id))
        guard nodeIDs.contains(sourceId), nodeIDs.contains(targetId) else {
            onStatus("Cannot connect missing card")
            connectionSourceNodeId = nil
            selectedNodeIDs.formIntersection(nodeIDs)
            return false
        }
        let identities = visibleEdges.map { CanvasEdgeIdentity(sourceNodeId: $0.sourceNodeId, targetNodeId: $0.targetNodeId) }
        let exists = CanvasEdgeIdentity.exists(sourceNodeId: sourceId, targetNodeId: targetId, in: identities)
        guard !exists else {
            onStatus("Cards are already connected in that direction")
            return false
        }
        // Temporary rendering limits (including Reduce Motion) must not become
        // permanent properties of a link when it is saved or exported.
        let edge = CanvasEdgeModel(canvasId: canvas.id, sourceNodeId: sourceId, targetNodeId: targetId,
            targetArrowRaw: "arrow", animated: glowTheme != .off, animationThemeRaw: canvas.linkAnimationThemeRaw)
        do {
            try CanvasBridgeEditing.insert(edge, canvas: canvas, context: modelContext)
            onStatus("Connected cards with arrow")
            return true
        } catch {
            onStatus(error.localizedDescription)
            return false
        }
    }

    private func reverseSelectedLink() {
        guard selectedEdgeIDs.count == 1,
              let id = selectedEdgeIDs.first,
              let edge = visibleEdges.first(where: { $0.id == id }) else {
            return
        }

        let record = CanvasEdgeDirectionRecord(
            id: edge.id,
            sourceNodeId: edge.sourceNodeId,
            targetNodeId: edge.targetNodeId,
            sourceArrow: edge.sourceArrowRaw,
            targetArrow: edge.targetArrowRaw
        )
        let endpoints = visibleEdges.map {
            CanvasEdgeEndpointRecord(id: $0.id, sourceNodeId: $0.sourceNodeId, targetNodeId: $0.targetNodeId)
        }
        guard CanvasEdgeDirectionPolicy.canReverse(record, existingEdges: endpoints) else {
            onStatus("A reverse link already exists. Select that link instead.")
            return
        }

        let edgeID = edge.id
        let previousSource = edge.sourceNodeId
        let previousTarget = edge.targetNodeId
        let previousSourceArrow = edge.sourceArrowRaw
        let previousTargetArrow = edge.targetArrowRaw
        let reversed = CanvasEdgeDirectionPolicy.reversed(record)
        edge.sourceNodeId = reversed.sourceNodeId
        edge.targetNodeId = reversed.targetNodeId
        edge.sourceArrowRaw = reversed.sourceArrow
        edge.targetArrowRaw = reversed.targetArrow
        edge.updatedAt = .now

        do {
            try modelContext.save()
            let undoContext = canvasUndoContext
            undoManager?.registerUndo(withTarget: modelContext) { _ in
                MainActor.assumeIsolated {
                    guard undoContext.canApply() else { return }
                    let context = undoContext.context
                    guard let edge = fetchCanvasEdgeForUndo(id: edgeID, in: context) else {
                        undoContext.onStatus("Could not undo link reversal: link no longer exists")
                        return
                    }
                    edge.sourceNodeId = previousSource
                    edge.targetNodeId = previousTarget
                    edge.sourceArrowRaw = previousSourceArrow
                    edge.targetArrowRaw = previousTargetArrow
                    edge.updatedAt = .now
                    do {
                        try undoContext.save()
                    } catch {
                        context.rollback()
                        undoContext.onStatus("Could not undo link reversal: \(error.localizedDescription)")
                    }
                }
            }
            undoManager?.setActionName("Reverse Link")
            selectedEdgeIDs = [edge.id]
            selectedNodeIDs = []
            connectionSourceNodeId = nil
            onStatus("Reversed link direction")
        } catch {
            modelContext.rollback()
            onStatus(error.localizedDescription)
        }
    }

    private func applyConnectionCompletion(targetNodeId: String) {
        let completion = CanvasConnectionCompletionApplicationPolicy.state(
            targetNodeId: targetNodeId,
            singleShot: connectSingleShot
        )
        connectionSourceNodeId = completion.nextSourceNodeId
        if completion.modeTransition == .select {
            mode = .select
        }
    }

    private func alignLeft() {
        guard !selectedNodeIDsContainLockedNode else {
            onStatus("Unlock selected cards before aligning them.")
            return
        }
        let selected = workflowNodes.filter { selectedNodeIDs.contains($0.id) }
        let layout = selected.map { node in
            let size = nodeSize(for: node)
            return CanvasLayoutNode(id: node.id, x: node.x, y: node.y, width: size.width, height: size.height)
        }
        if apply(CanvasLayoutEngine.alignLeft(layout), action: "Align Left") {
            onStatus("Aligned left")
        }
    }

    private func alignTop() {
        guard !selectedNodeIDsContainLockedNode else {
            onStatus("Unlock selected cards before aligning them.")
            return
        }
        let selected = workflowNodes.filter { selectedNodeIDs.contains($0.id) }
        let layout = selected.map { node in
            let size = nodeSize(for: node)
            return CanvasLayoutNode(id: node.id, x: node.x, y: node.y, width: size.width, height: size.height)
        }
        if apply(CanvasLayoutEngine.alignTop(layout), action: "Align Top") {
            onStatus("Aligned top")
        }
    }

    private func autoArrange() {
        flushPendingNodeTextCommits()
        let layout = workflowNodes.map { node in
            let size = nodeSize(for: node)
            return CanvasLayoutNode(id: node.id, x: node.x, y: node.y, width: size.width, height: size.height)
        }
        let layoutEdges = visibleEdges.map {
            CanvasLayoutEdge(sourceNodeId: $0.sourceNodeId, targetNodeId: $0.targetNodeId)
        }
        let arranged = CanvasLayoutEngine.arrangeGroups(
            layout,
            frameIDs: Set(workflowNodes.filter { $0.nodeType == .groupFrame }.map(\.id)),
            parents: Dictionary(workflowNodes.compactMap { node in node.parentNodeId.map { (node.id, $0) } }, uniquingKeysWith: { first, _ in first }),
            lockedIDs: lockedNodeIDs,
            edges: layoutEdges
        )
        if apply(arranged, action: "Auto Arrange", moveSharedBends: true) {
            fitViewport(to: workflowNodes, status: "Auto arranged canvas")
        }
    }

    private func apply(_ layout: [CanvasLayoutNode], action: String, moveSharedBends: Bool = false) -> Bool {
        guard canBeginCanvasChange() else { return false }
        if isWorkweftBridge, layout.contains(where: {
            !WorkweftCanvasLimits.position.contains($0.x) || !WorkweftCanvasLimits.position.contains($0.y)
        }) {
            onStatus("This layout would exceed the Workweft canvas bounds. The cards were left in place.")
            return false
        }
        let changes = CanvasLayoutChanges.apply(layout, to: worldState.snapshot, moveSharedBends: moveSharedBends)
        guard !changes.isEmpty else { return true }
        guard saveModelChanges(failurePrefix: "Could not save canvas layout", validateGraph: true) else { return false }
        registerNodePositionUndo(changes, action: action)
        return true
    }

    private func toggleNote(for node: CanvasNodeModel) {
        guard !node.locked else { return }
        node.collapsed.toggle()
        node.updatedAt = .now
        saveModelChanges(failurePrefix: "Could not save note state")
    }

    private func delete(_ node: CanvasNodeModel) {
        guard CanvasLockedNodeMutationPolicy.canMutateNode(isLocked: node.locked) else {
            onStatus("Unlock card before deleting it.")
            return
        }
        selectedNodeIDs = [node.id]
        selectedEdgeIDs = []
        deleteSelectedNodes()
    }

    private func deleteSelectedNodes() {
        flushPendingNodeTextCommits()
        guard canBeginCanvasChange() else { return }
        let ids = selectedNodeIDs
        guard !ids.isEmpty else { return }
        guard !selectedNodeIDsContainLockedNode else {
            onStatus("Unlock selected cards before deleting them.")
            return
        }
        let edgeIds = Set(CanvasNodeDeletionPolicy.incidentEdgeIDs(
            selectedNodeIDs: ids,
            edges: visibleEdges.map {
                CanvasEdgeEndpointRecord(id: $0.id, sourceNodeId: $0.sourceNodeId, targetNodeId: $0.targetNodeId)
            }
        ))
        let removedNodes = workflowNodes.filter { ids.contains($0.id) }
        let removedEdges = visibleEdges.filter { edgeIds.contains($0.id) }
        let childParentSnapshots = workflowNodes
            .filter { node in
                guard let parentNodeId = node.parentNodeId else { return false }
                return ids.contains(parentNodeId) && !ids.contains(node.id)
            }
            .map(CanvasChildParentSnapshot.init)
        let nodeSnapshots = removedNodes.map(CanvasNodeDeletionSnapshot.init)
        let edgeSnapshots = removedEdges.map(CanvasEdgeDeletionSnapshot.init)

        for item in childParentSnapshots {
            guard let child = workflowNodeById[item.id] else { continue }
            child.parentNodeId = nil
            child.updatedAt = .now
        }
        for edge in removedEdges {
            modelContext.delete(edge)
        }
        for node in removedNodes {
            modelContext.delete(node)
        }
        if saveModelChanges(
            failurePrefix: "Could not delete cards",
            successStatus: "Deleted \(ids.count) card\(ids.count == 1 ? "" : "s")",
            validateGraph: true, allowingRepair: true
        ) {
            registerCanvasNodeDeletionUndo(
                nodes: nodeSnapshots,
                edges: edgeSnapshots,
                childParents: childParentSnapshots
            )
            selectedNodeIDs = []
            selectedEdgeIDs = []
            connectionSourceNodeId = nil
        }
    }

    private func deleteSelectedConnections() {
        flushPendingNodeTextCommits()
        guard canBeginCanvasChange() else { return }
        let endpointRecords = visibleEdges.map {
            CanvasEdgeEndpointRecord(id: $0.id, sourceNodeId: $0.sourceNodeId, targetNodeId: $0.targetNodeId)
        }
        let idsToDelete = Set(CanvasEdgeDeletionPolicy.edgeIDsToDelete(
            selectedEdgeIDs: selectedEdgeIDs,
            selectedNodeIDs: selectedNodeIDs,
            edges: endpointRecords
        ))
        guard !idsToDelete.isEmpty else {
            if selectedNodeIDs.count == 1 {
                onStatus("Select a link directly to delete a single connection.")
            } else if selectedNodeIDs.count == 2 {
                onStatus("Select one line when multiple directions exist between the cards.")
            }
            return
        }
        let removedEdges = visibleEdges.filter { idsToDelete.contains($0.id) }
        let edgeSnapshots = removedEdges.map(CanvasEdgeDeletionSnapshot.init)
        for edge in removedEdges {
            modelContext.delete(edge)
        }
        if saveModelChanges(
            failurePrefix: "Could not delete links",
            successStatus: "Deleted \(removedEdges.count) link\(removedEdges.count == 1 ? "" : "s")",
            validateGraph: true, allowingRepair: true
        ) {
            registerCanvasEdgeDeletionUndo(edgeSnapshots)
            selectedEdgeIDs.subtract(idsToDelete)
        }
    }

    private func registerCanvasNodeDeletionUndo(
        nodes: [CanvasNodeDeletionSnapshot],
        edges: [CanvasEdgeDeletionSnapshot],
        childParents: [CanvasChildParentSnapshot]
    ) {
        guard !nodes.isEmpty || !edges.isEmpty || !childParents.isEmpty else { return }
        let restorePlan = CanvasNodeDeletionUndoPolicy.restorePlan(
            deletedNodeIDs: nodes.map(\.id),
            detachedChildNodeIDs: childParents.map(\.id),
            deletedEdgeIDs: edges.map(\.id)
        )
        let nodeSnapshotsByID = Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, $0) })
        let edgeSnapshotsByID = Dictionary(uniqueKeysWithValues: edges.map { ($0.id, $0) })
        let childParentSnapshotsByID = Dictionary(uniqueKeysWithValues: childParents.map { ($0.id, $0) })
        let undoContext = canvasUndoContext
        undoManager?.registerUndo(withTarget: modelContext) { _ in
            MainActor.assumeIsolated {
                guard undoContext.canApply() else { return }
                let context = undoContext.context
                for step in restorePlan.steps {
                    switch step {
                    case .restoreNode(let id):
                        if let snapshot = nodeSnapshotsByID[id] {
                            context.insert(snapshot.makeModel())
                        }
                    case .restoreDetachedChildParent(let id):
                        guard let snapshot = childParentSnapshotsByID[id],
                              let child = fetchCanvasNodeForUndo(id: snapshot.id, in: context) else { continue }
                        child.parentNodeId = snapshot.parentNodeId
                        child.updatedAt = .now
                    case .restoreEdge(let id):
                        if let snapshot = edgeSnapshotsByID[id] {
                            context.insert(snapshot.makeModel())
                        }
                    }
                }
                do {
                    try undoContext.save()
                    undoContext.onStatus(restorePlan.successStatus)
                } catch {
                    context.rollback()
                    undoContext.onStatus("Could not undo card deletion: \(error.localizedDescription)")
                }
            }
        }
        undoManager?.setActionName(CanvasNodeDeletionUndoPolicy.actionName(deletedNodeCount: nodes.count))
    }

    private func registerCanvasEdgeDeletionUndo(_ edges: [CanvasEdgeDeletionSnapshot]) {
        guard !edges.isEmpty else { return }
        let restorePlan = CanvasEdgeDeletionUndoPolicy.restorePlan(edges: edges.map { $0.restoreRecord() })
        let edgeSnapshotsByID = Dictionary(uniqueKeysWithValues: edges.map { ($0.id, $0) })
        let undoContext = canvasUndoContext
        undoManager?.registerUndo(withTarget: modelContext) { _ in
            MainActor.assumeIsolated {
                guard undoContext.canApply() else { return }
                let context = undoContext.context
                for step in restorePlan.steps {
                    switch step {
                    case .restoreEdge(let id, let controlPointX, let controlPointY):
                        guard let snapshot = edgeSnapshotsByID[id] else { continue }
                        let edge = snapshot.makeModel()
                        edge.controlPointX = controlPointX
                        edge.controlPointY = controlPointY
                        context.insert(edge)
                    }
                }
                do {
                    try undoContext.save()
                    undoContext.onStatus(restorePlan.successStatus)
                } catch {
                    context.rollback()
                    undoContext.onStatus("Could not undo link deletion: \(error.localizedDescription)")
                }
            }
        }
        undoManager?.setActionName(CanvasEdgeDeletionUndoPolicy.actionName(deletedEdgeCount: edges.count))
    }

    private func handleDeleteCommand() {
        guard editingNodeIDs.isEmpty else { return }
        if !selectedEdgeIDs.isEmpty {
            deleteSelectedConnections()
            return
        }
        if selectedNodeIDs.count == 2 {
            let matchingEdges = visibleEdges.filter {
                selectedNodeIDs.contains($0.sourceNodeId) &&
                    selectedNodeIDs.contains($0.targetNodeId)
            }
            guard matchingEdges.isEmpty else {
                deleteSelectedConnections()
                return
            }
        }
        deleteSelectedNodes()
    }

    private func selectEdge(_ id: String) {
        guard visibleEdges.contains(where: { $0.id == id }) else { return }
        let result = CanvasEdgeTapSelectionPolicy.result(tappingEdgeID: id)
        selectedNodeIDs = result.selectedNodeIDs
        selectedEdgeIDs = result.selectedEdgeIDs
        connectionSourceNodeId = result.connectionSourceNodeID
        onStatus("Selected link")
    }

    @discardableResult
    private func selectEdge(at location: CGPoint, in edgeSegments: [CanvasEdgeSegment]) -> Bool {
        guard let worldLocation = worldPoint(fromLiveScreenPoint: location) else { return false }
        let worldTransform = liveWorldTransform
        guard worldTransform.scale.isFinite, worldTransform.scale > 0 else { return false }
        let records = edgeSegments.map(edgeHitRecord(for:))
        let point = CanvasEdgePoint(x: Double(worldLocation.x), y: Double(worldLocation.y))
        guard let id = CanvasEdgeHitTesting.nearestEdgeID(
            at: point,
            edges: records,
            threshold: CanvasEdgeHitTargetPolicy.screenThreshold(zoom: effectiveZoom) / worldTransform.scale
        ) else {
            return false
        }
        selectEdge(id)
        return true
    }

    private func edgeHitRecord(for segment: CanvasEdgeSegment) -> CanvasEdgeHitRecord {
        var points = [edgePoint(segment.start)]
        if !segment.routePoints.isEmpty {
            points.append(contentsOf: segment.routePoints.map { edgePoint($0) })
        } else if let control = worldTransientEdgeControlPoints[segment.id] ?? segment.control {
            points.append(contentsOf: sampledEdgeCurvePoints(
                start: segment.start,
                control: control,
                end: segment.end,
                startDirection: segment.startDirection,
                endDirection: segment.endDirection
            ))
        } else {
            points.append(contentsOf: sampledEdgeCurvePoints(
                start: segment.start,
                end: segment.end,
                startDirection: segment.startDirection,
                endDirection: segment.endDirection
            ))
        }
        points.append(edgePoint(segment.end))
        return CanvasEdgeHitRecord(id: segment.id, points: points)
    }

    private func sampledEdgeCurvePoints(
        start: CGPoint,
        control: CGPoint? = nil,
        end: CGPoint,
        startDirection: CGPoint,
        endDirection: CGPoint
    ) -> [CanvasEdgePoint] {
        let startPoint = edgePoint(start)
        let endPoint = edgePoint(end)
        if let control {
            let controlPoint = edgePoint(control)
            let segments = CanvasEdgeCurveGeometry.controlsThroughPoint(
                start: startPoint,
                control: controlPoint,
                end: endPoint,
                startDirection: edgePoint(startDirection),
                endDirection: edgePoint(endDirection)
            )
            return sampledCubicPoints(
                start: startPoint,
                control1: segments.first.control1,
                control2: segments.first.control2,
                end: controlPoint,
                samples: 6
            ) + sampledCubicPoints(
                start: controlPoint,
                control1: segments.second.control1,
                control2: segments.second.control2,
                end: endPoint,
                samples: 6
            )
        }
        let controls = CanvasEdgeCurveGeometry.automaticControls(
            start: startPoint,
            end: endPoint,
            startDirection: edgePoint(startDirection),
            endDirection: edgePoint(endDirection)
        )
        return sampledCubicPoints(
            start: startPoint,
            control1: controls.control1,
            control2: controls.control2,
            end: endPoint,
            samples: 10
        )
    }

    private func sampledCubicPoints(
        start: CanvasEdgePoint,
        control1: CanvasEdgePoint,
        control2: CanvasEdgePoint,
        end: CanvasEdgePoint,
        samples: Int
    ) -> [CanvasEdgePoint] {
        let count = max(1, samples)
        return (1..<count).map { index in
            let t = Double(index) / Double(count)
            let inverse = 1 - t
            return CanvasEdgePoint(
                x: inverse * inverse * inverse * start.x +
                    3 * inverse * inverse * t * control1.x +
                    3 * inverse * t * t * control2.x +
                    t * t * t * end.x,
                y: inverse * inverse * inverse * start.y +
                    3 * inverse * inverse * t * control1.y +
                    3 * inverse * t * t * control2.y +
                    t * t * t * end.y
            )
        }
    }

    private func edgePoint(_ point: CGPoint) -> CanvasEdgePoint {
        CanvasEdgePoint(x: Double(point.x), y: Double(point.y))
    }

    private func nextNodePosition(offset additionalOffset: Int = 0) -> (x: Double, y: Double) {
        let index = workflowNodes.count + additionalOffset
        let offset = Double((index % 6) * 28)
        return (
            x: (96 - effectiveViewportX) / Double(zoom) + offset,
            y: (96 - effectiveViewportY) / Double(zoom) + offset
        )
    }
}

private extension CanvasNodeColorStyle {
    /// Compare light and dark ink against the estimated composite fill.
    /// Transparent cards follow the canvas appearance. A custom fill does
    /// not alter the window's appearance or the user's stored color.
    func contentScheme(over surface: ColorScheme) -> ColorScheme {
        let background = surface == .dark ? 0.12 : 1.0
        func linear(_ channel: Double) -> Double {
            let value = channel * opacity + background * (1 - opacity)
            return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        let luminance = 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
        let blackContrast = (luminance + 0.05) / 0.05
        let whiteContrast = 1.05 / (luminance + 0.05)
        return blackContrast >= whiteContrast ? .light : .dark
    }

    var cardFill: Color {
        Color(red: red, green: green, blue: blue).opacity(opacity)
    }

    var pickerColor: Color {
        Color(red: red, green: green, blue: blue)
    }

    static func fromPickerColor(_ color: Color, opacity: Double) -> CanvasNodeColorStyle? {
        guard let nsColor = NSColor(color).usingColorSpace(.deviceRGB) else { return nil }
        return CanvasNodeColorStyle(
            red: Double(nsColor.redComponent),
            green: Double(nsColor.greenComponent),
            blue: Double(nsColor.blueComponent),
            opacity: opacity
        )
    }
}

struct CanvasCardColorEditor: View {
    let styleRaw: String
    let onStyleChange: (String) -> Void
    @State private var pickerColor = Color.accentColor
    @State private var opacity = 0.82
    @State private var colorCode = ""
    @State private var hasInvalidCode = false

    private var style: CanvasNodeColorStyle? {
        CanvasNodeColorStyle(rawValue: styleRaw)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                if let style {
                    Circle()
                        .fill(style.cardFill)
                        .frame(width: 18, height: 18)
                        .overlay {
                            Circle()
                                .stroke(Color.secondary.opacity(0.25), lineWidth: 1)
                        }
                } else {
                    Image(systemName: "paintpalette")
                        .foregroundStyle(.secondary)
                        .frame(width: 18, height: 18)
                }
                Spacer()
                Button("Reset") {
                    onStyleChange("")
                    syncFromRawValue("")
                }
                .buttonStyle(.borderless)
            }

            HStack(spacing: 4) {
                ForEach(CanvasNodeColorPreset.common) { preset in
                    let selected = styleRaw == preset.style.normalizedRawValue
                    Button {
                        apply(preset.style)
                    } label: {
                        Circle()
                            .fill(preset.style.cardFill)
                            .frame(width: 20, height: 20)
                            .overlay {
                                Circle()
                                    .stroke(Color.secondary.opacity(0.25), lineWidth: 1)
                                if selected {
                                    Circle().inset(by: -2).stroke(Color.primary, lineWidth: 1.5)
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(preset.title)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .help(preset.title)
                }
            }

            ColorPicker("Custom", selection: Binding(
                get: { pickerColor },
                set: { newValue in
                    guard let style = CanvasNodeColorStyle.fromPickerColor(newValue, opacity: opacity) else { return }
                    apply(style)
                }
            ), supportsOpacity: false)

            HStack(spacing: 8) {
                TextField("#RRGGBB", text: $colorCode)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.callout, design: .monospaced))
                    .accessibilityLabel("Hex color code")
                    .onChange(of: colorCode) { _, _ in hasInvalidCode = false }
                    .onSubmit(applyColorCode)
                    .overlay {
                        if hasInvalidCode {
                            RoundedRectangle(cornerRadius: 5)
                                .stroke(Color.red.opacity(0.6), lineWidth: 1)
                        }
                    }
                Button {
                    applyColorCode()
                } label: {
                    Image(systemName: "checkmark")
                }
                .help("Apply color code")
                .accessibilityLabel("Apply color code")
            }
            if hasInvalidCode {
                Text("Use 3, 6 or 8 hex digits.")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
            VStack(spacing: 4) {
                HStack {
                    Text("Opacity")
                    Spacer(minLength: 4)
                    Text("\(Int((opacity * 100).rounded()))%")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(value: $opacity, in: 0...1) { editing in
                    if !editing {
                        applyOpacity()
                    }
                }
                .accessibilityLabel("Card opacity")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear {
            syncFromRawValue(styleRaw)
        }
        .onChange(of: styleRaw) { _, newValue in
            syncFromRawValue(newValue)
        }
    }

    private func applyColorCode() {
        guard let parsed = CanvasNodeColorStyle(rawValue: colorCode) else {
            hasInvalidCode = true
            return
        }
        apply(parsed)
    }

    private func applyOpacity() {
        let baseStyle = style ?? CanvasNodeColorStyle.fromPickerColor(pickerColor, opacity: opacity)
        guard let baseStyle else { return }
        apply(baseStyle.withOpacity(opacity))
    }

    private func apply(_ style: CanvasNodeColorStyle) {
        hasInvalidCode = false
        pickerColor = style.pickerColor
        opacity = style.opacity
        colorCode = style.normalizedRawValue
        onStyleChange(style.normalizedRawValue)
    }

    private func syncFromRawValue(_ rawValue: String) {
        guard let style = CanvasNodeColorStyle(rawValue: rawValue) else {
            pickerColor = Color.accentColor
            opacity = 0.82
            colorCode = ""
            hasInvalidCode = false
            return
        }
        pickerColor = style.pickerColor
        opacity = style.opacity
        colorCode = style.normalizedRawValue
        hasInvalidCode = false
    }
}

struct CanvasNodeCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    let node: CanvasNodeModel
    let resource: ResourcePinModel?
    let snippet: SnippetModel?
    let workspace: WorkspaceModel?
    let webURL: URL?
    let isSelected: Bool
    let isConnectionSource: Bool
    let rendersDetails: Bool
    let onEditingChange: (Bool) -> Void
    let onOpen: () -> Void
    let onInfo: (CanvasInspectorOpenSource) -> Void
    let onCopy: () -> Void
    let onStartLink: () -> Void
    let onConnect: () -> Void
    let onToggleNote: () -> Void
    let onDelete: () -> Void
    let onTitleChange: (String) -> Void
    let onNoteChange: (String) -> Void
    var isPaired = false
    @StateObject private var feedback = TransientFeedbackController()
    @State private var isEditingTitle = false
    @FocusState private var titleFocused: Bool

    private var editsPairedText: Bool {
        isPaired && !node.locked && !CanvasNoteCardEditingPolicy.isLinkedReference(objectType: node.objectType)
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .topTrailing) {
                if rendersDetails {
                    if node.nodeType == .note {
                        noteCardContent(cardSize: proxy.size)
                    } else {
                        resourceCardContent(cardSize: proxy.size)
                    }
                } else {
                    lightweightCardContent(cardSize: proxy.size)
                }

                if let message = feedback.message {
                    Text(message)
                        .font(.caption2.bold())
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(Color.accentColor.opacity(0.92))
                        .foregroundStyle(.white)
                        .clipShape(Capsule())
                        .padding(8)
                        .transition(reduceMotion ? .identity : .opacity.combined(with: .scale))
                }

            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .environment(\.colorScheme, colorStyle?.contentScheme(over: colorScheme) ?? colorScheme)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: feedback.message)
        .onDisappear { feedback.cancel() }
        .onChange(of: node.locked) { _, locked in
            if locked, isEditingTitle {
                isEditingTitle = false
                onEditingChange(false)
            }
        }
        .contextMenu {
            Button(editsPairedText ? "Edit Text…" : "Open") { onOpen() }
            Button("Copy") {
                triggerFeedback("Copied") {
                    onCopy()
                }
            }
            if CanvasStartLinkContextMenuPolicy.shouldExposeStartLink(for: .card) {
                Button(CanvasStartLinkContextMenuPolicy.title(for: .card)) { onStartLink() }
            }
            Button("Connect") { onConnect() }
            if node.nodeType != .note, !node.locked {
                Button(node.collapsed ? "Expand Details" : "Collapse Details") { onToggleNote() }
            }
            Button("Delete Card", role: .destructive, action: onDelete).disabled(node.locked)
        }
    }

    private func lightweightCardContent(cardSize _: CGSize) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 15, height: 15)
                Text(subtitle)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
            Text(titleText)
                .font(.system(size: 16, weight: .semibold))
                .lineLimit(2)
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(notePreview)
                .font(.system(size: 11.5, weight: .medium))
                .lineLimit(2)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(lightweightCardBackground)
        .overlay {
            let frameStyle = selectionFrameStyle(inactiveLineWidth: 1)
            RoundedRectangle(cornerRadius: 8)
                .stroke(
                    selectionFrameColor(
                        frameStyle,
                        inactiveColor: node.nodeType == .note ? inactiveNoteBorderColor : inactiveBorderColor
                    ),
                    lineWidth: frameStyle.lineWidth
                )
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .shadow(color: .black.opacity(isSelected ? 0.12 : 0.05), radius: isSelected ? 4 : 1, y: 1)
    }

    @ViewBuilder
    private var lightweightCardBackground: some View {
        if node.nodeType == .note {
            noteCardBackground
        } else {
            resourceCardBackground
        }
    }

    private func resourceCardContent(cardSize: CGSize) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            header
            titleView(cardSize: cardSize)
            Divider()
                .opacity(0.38)
            detailsSection(cardSize: cardSize)
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(resourceCardBackground)
        .overlay {
            let frameStyle = selectionFrameStyle(inactiveLineWidth: 1)
            RoundedRectangle(cornerRadius: 8)
                .stroke(
                    selectionFrameColor(frameStyle, inactiveColor: inactiveBorderColor),
                    lineWidth: frameStyle.lineWidth
                )
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .shadow(color: .black.opacity(isSelected ? 0.18 : 0.08), radius: isSelected ? 5 : 1, y: isSelected ? 2 : 1)
    }

    private func noteCardContent(cardSize: CGSize) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            header
            titleView(cardSize: cardSize)
            Divider()
                .opacity(0.28)
            if !isPaired && CanvasNoteCardEditingPolicy.canEditBody(nodeType: node.nodeType,
                rendersDetails: rendersDetails, objectType: node.objectType, isLocked: node.locked) {
                CanvasNativeTextEditor(
                    text: noteBinding,
                    fontSize: bodyFontSize(for: cardSize),
                    weight: .regular,
                    textColor: .labelColor,
                    accessibilityName: "Note content for \(node.title)",
                    onEditingChange: onEditingChange
                )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Text(notePreview)
                    .font(.system(size: bodyFontSize(for: cardSize), weight: .regular))
                    .foregroundStyle(Color.primary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(noteCardBackground)
        .overlay {
            let frameStyle = selectionFrameStyle(inactiveLineWidth: 1.2)
            RoundedRectangle(cornerRadius: 8)
                .stroke(
                    selectionFrameColor(frameStyle, inactiveColor: inactiveNoteBorderColor),
                    lineWidth: frameStyle.lineWidth
                )
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .shadow(color: .black.opacity(isSelected ? 0.18 : 0.08), radius: isSelected ? 5 : 1, y: isSelected ? 2 : 1)
    }

    private var header: some View {
        HStack(spacing: 6) {
            CanvasSharpSymbol(systemName: icon, pointSize: 12.5, weight: .semibold)
                .frame(width: 15, height: 15)
            CanvasSharpText(
                text: subtitle,
                fontSize: 12.5,
                weight: .semibold,
                textColor: .labelColor,
                lineLimit: 1
            )
            .frame(width: chromeTextWidth(subtitle, fontSize: 12.5, weight: .semibold), height: 16, alignment: .leading)
            Spacer(minLength: 6)
            Button {
                triggerFeedback(CanvasCardChromeButtonInteractionPolicy.feedbackMessage(for: .copy)) {
                    onCopy()
                }
            } label: {
                CanvasSharpSymbol(systemName: "doc.on.doc", pointSize: 12, weight: .semibold)
                    .frame(width: 13, height: 13)
            }
            .buttonStyle(CardIconButtonStyle())
            .help(copyHelpText)
            .accessibilityLabel("\(copyHelpText): \(node.title)")
            Button {
                triggerFeedback(CanvasCardChromeButtonInteractionPolicy.feedbackMessage(for: .details)) {
                    onInfo(.cardInfoButton)
                }
            } label: {
                CanvasSharpSymbol(systemName: editsPairedText ? "pencil" : "info.circle", pointSize: 12, weight: .semibold)
                    .frame(width: 13, height: 13)
            }
            .buttonStyle(CardIconButtonStyle())
            .help(editsPairedText ? "Edit card text" : "Show details")
            .accessibilityLabel(editsPairedText ? "Edit text for \(node.title)" : "Show details for \(node.title)")
            Button(role: .destructive, action: onDelete) {
                CanvasSharpSymbol(systemName: node.locked ? "lock" : "trash", pointSize: 12, weight: .semibold)
                    .frame(width: 13, height: 13)
            }
            .buttonStyle(CardIconButtonStyle())
            .disabled(node.locked)
            .help(node.locked ? "This card is locked" : "Delete card")
            .accessibilityLabel(node.locked ? "Locked card: \(node.title)" : "Delete card: \(node.title)")
        }
    }

    @ViewBuilder
    private func titleView(cardSize: CGSize) -> some View {
        if canRenameTitle {
            if isEditingTitle {
                TextField("Title", text: titleBinding)
                    .textFieldStyle(.plain)
                    .focused($titleFocused)
                    .onAppear { titleFocused = true }
                    .onChange(of: titleFocused) { _, focused in
                        if !focused, isEditingTitle {
                            isEditingTitle = false
                            onEditingChange(false)
                        }
                    }
                    .font(.system(size: titleFontSize(for: cardSize), weight: .semibold))
                    .multilineTextAlignment(.center)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, minHeight: titleBoxHeight(for: cardSize), maxHeight: titleBoxHeight(for: cardSize), alignment: .center)
                    .clipped()
                    .onSubmit {
                        isEditingTitle = false
                        onEditingChange(false)
                    }
                    .onExitCommand {
                        isEditingTitle = false
                        onEditingChange(false)
                    }
            } else {
                adaptiveTitleText(cardSize: cardSize)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) {
                        guard CanvasNoteCardEditingPolicy.shouldStartTitleEditing(nodeType: node.nodeType, clickCount: 2, objectType: node.objectType) else { return }
                        isEditingTitle = true
                        onEditingChange(true)
                    }
                    .help("\(titleText)\nDouble-click to rename")
            }
        } else {
            adaptiveTitleText(cardSize: cardSize)
                .help(CanvasNoteCardEditingPolicy.isLinkedReference(objectType: node.objectType)
                    ? "Linked Workweft text is read-only. Update it in Workweft and import a new package."
                    : titleText)
        }
    }

    private func adaptiveTitleText(cardSize: CGSize) -> some View {
        AdaptiveTitleText(
            text: titleText,
            baseFontSize: titleFontSize(for: cardSize),
            minimumFontSize: 10,
            weight: .semibold
        )
        .frame(maxWidth: .infinity, minHeight: titleBoxHeight(for: cardSize), maxHeight: titleBoxHeight(for: cardSize), alignment: .center)
        .clipped()
    }

    private func detailsSection(cardSize: CGSize) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Button(action: onToggleNote) {
                HStack(spacing: 4) {
                    CanvasSharpSymbol(systemName: node.collapsed ? "chevron.right" : "chevron.down", pointSize: 12, weight: .semibold)
                        .frame(width: 12, height: 12)
                    CanvasSharpText(
                        text: detailTitle,
                        fontSize: 12.5,
                        weight: .semibold,
                        textColor: .labelColor,
                        lineLimit: 1
                    )
                    .frame(width: chromeTextWidth(detailTitle, fontSize: 12.5, weight: .semibold), height: 16, alignment: .leading)
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(node.collapsed ? "Expand \(detailTitle)" : "Collapse \(detailTitle)")
            .disabled(node.locked)

            if node.locked || node.collapsed ||
                !CanvasResourceCardNotePolicy.usesEditableScrollableEditor(
                    nodeType: node.nodeType,
                    isCollapsed: node.collapsed,
                    rendersDetails: rendersDetails
                ) && node.nodeType == .resource {
                CanvasSharpText(
                    text: notePreview,
                    fontSize: 12,
                    weight: .semibold,
                    textColor: NSColor.labelColor.withAlphaComponent(0.86),
                    lineLimit: 3
                )
                    .frame(minHeight: 18, maxHeight: 46, alignment: .topLeading)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        onToggleNote()
                    }
            } else {
                CanvasNativeTextEditor(
                    text: noteBinding,
                    fontSize: bodyFontSize(for: cardSize),
                    weight: .semibold,
                    textColor: NSColor.labelColor.withAlphaComponent(0.86),
                    onEditingChange: onEditingChange
                )
                    .padding(4)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .clipped()
                    .overlay {
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(Color.secondary.opacity(0.12), lineWidth: 1)
                    }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func selectionFrameStyle(inactiveLineWidth: CGFloat) -> CanvasNodeSelectionFrameStyle {
        CanvasNodeSelectionFramePolicy.style(
            isSelected: isSelected,
            isConnectionSource: isConnectionSource,
            inactiveLineWidth: inactiveLineWidth
        )
    }

    private func selectionFrameColor(_ style: CanvasNodeSelectionFrameStyle, inactiveColor: Color) -> Color {
        switch style.tone {
        case .accent:
            return .accentColor
        case .inactive:
            return inactiveColor
        }
    }

    private var inactiveBorderColor: Color {
        Color.secondary.opacity(0.25)
    }

    private var icon: String {
        if workspace != nil {
            return "rectangle.3.group"
        }
        if webURL != nil {
            return "globe"
        }
        if let resource {
            return resource.targetType == .folder ? "folder" : "doc"
        }
        if let snippet {
            return snippet.kind == .prompt ? "text.quote" : "terminal"
        }
        switch node.nodeType {
        case .resource:
            return "folder"
        case .snippet:
            return "text.quote"
        case .note:
            return "note.text"
        case .groupFrame:
            return "rectangle.dashed"
        }
    }

    private var titleText: String {
        if let resource {
            return resource.displayName
        }
        return node.title
    }

    private var canRenameTitle: Bool {
        !isPaired && CanvasNoteCardEditingPolicy.canRenameTitle(
            nodeType: node.nodeType, objectType: node.objectType, isLocked: node.locked)
    }

    private var titleBinding: Binding<String> {
        Binding(
            get: { node.title },
            set: { onTitleChange($0) }
        )
    }

    private var noteBinding: Binding<String> {
        Binding(
            get: {
                CanvasResourceCardNotePolicy.noteText(
                    nodeType: node.nodeType,
                    nodeBody: node.body,
                    resourceNote: resource?.note
                )
            },
            set: { onNoteChange($0) }
        )
    }

    private var subtitle: String {
        if let objectType = node.objectType, CanvasNoteCardEditingPolicy.isLinkedReference(objectType: objectType) {
            return "Workweft \(objectType.dropFirst("workweft.".count).capitalized)"
        }
        if workspace != nil {
            return "Workspace"
        }
        if webURL != nil {
            return "Web Page"
        }
        if let resource {
            return resource.targetType == .folder ? "Folder" : "File"
        }
        if let snippet {
            return snippet.kind == .prompt ? "Prompt" : "Command"
        }
        return node.nodeType.rawValue.capitalized
    }

    private var detailTitle: String {
        snippet == nil && workspace == nil && webURL == nil ? "Note" : "Details"
    }

    private var copyHelpText: String {
        if resource != nil {
            return "Copy full path"
        }
        if webURL != nil {
            return "Copy URL"
        }
        if workspace != nil {
            return "Copy workspace title"
        }
        return "Copy text"
    }

    private var notePreview: String {
        CanvasResourceCardNotePolicy.previewText(for: noteBinding.wrappedValue)
    }

    private var noteBackground: Color {
        colorScheme == .dark
            ? Color(red: 0.25, green: 0.22, blue: 0.12)
            : Color(red: 1.0, green: 0.94, blue: 0.62).opacity(0.72)
    }

    @ViewBuilder
    private var resourceCardBackground: some View {
        RoundedRectangle(cornerRadius: 8)
            .fill(.regularMaterial)
        if let colorStyle {
            RoundedRectangle(cornerRadius: 8)
                .fill(colorStyle.cardFill)
        }
    }

    @ViewBuilder
    private var noteCardBackground: some View {
        if let colorStyle {
            RoundedRectangle(cornerRadius: 8)
                .fill(colorStyle.cardFill)
        } else {
            RoundedRectangle(cornerRadius: 8)
                .fill(noteBackground)
        }
    }

    private var colorStyle: CanvasNodeColorStyle? {
        CanvasNodeColorStyle(rawValue: node.accentColorRaw)
    }

    private var inactiveNoteBorderColor: Color {
        if let colorStyle {
            return colorStyle.cardFill.opacity(0.9)
        }
        return Color(red: 0.86, green: 0.64, blue: 0.14).opacity(0.48)
    }

    private var secondaryLabelFont: Font {
        .system(size: 12.5, weight: .semibold)
    }

    private var secondaryBodyFont: Font {
        .system(size: 12, weight: .semibold)
    }

    private var secondaryTextColor: Color {
        Color.primary.opacity(0.94)
    }

    private var secondaryBodyColor: Color {
        Color.primary.opacity(0.86)
    }

    private func titleFontSize(for size: CGSize) -> CGFloat {
        let widthDriven = size.width / 13.5
        let heightDriven = size.height / 10
        return min(21, max(12, min(widthDriven, heightDriven)))
    }

    private func bodyFontSize(for size: CGSize) -> CGFloat {
        min(14, max(11, size.width / 18))
    }

    private func chromeTextWidth(_ text: String, fontSize: CGFloat, weight: NSFont.Weight) -> CGFloat {
        if abs(fontSize - 12.5) < 0.01,
           weight == .semibold,
           let fixedWidth = Self.chromeLabelWidths[text] {
            return fixedWidth
        }
        let font = NSFont.systemFont(ofSize: fontSize, weight: weight)
        let width = (text as NSString).size(withAttributes: [.font: font]).width
        return min(86, max(30, ceil(width) + 3))
    }

    private static let chromeLabelWidths: [String: CGFloat] = [
        "Workspace": 78,
        "Web Page": 72,
        "Folder": 48,
        "File": 34,
        "Prompt": 54,
        "Command": 72,
        "Resource": 66,
        "Snippet": 58,
        "Note": 38,
        "Details": 56
    ]

    private func titleMaxHeight(for size: CGSize) -> CGFloat {
        CGFloat(CanvasCardTitleLayoutPolicy.maxTitleHeight(
            kind: node.nodeType.rawValue,
            cardHeight: Double(size.height)
        ))
    }

    private var titleMinHeight: CGFloat {
        CGFloat(CanvasCardTitleLayoutPolicy.minTitleHeight(kind: node.nodeType.rawValue))
    }

    private func titleBoxHeight(for size: CGSize) -> CGFloat {
        max(titleMinHeight, titleMaxHeight(for: size))
    }

    private func triggerFeedback(_ message: String, action: () -> Void) {
        action()
        feedback.show(message)
    }

}

struct CardIconButtonStyle: ButtonStyle {
    var isActive = false

    func makeBody(configuration: Configuration) -> some View {
        ZStack(alignment: .center) {
            configuration.label
                .frame(
                    width: CanvasIconButtonMetrics.symbolDiameter,
                    height: CanvasIconButtonMetrics.symbolDiameter,
                    alignment: .center
                )
        }
            .frame(
                width: CanvasIconButtonMetrics.circleDiameter,
                height: CanvasIconButtonMetrics.circleDiameter,
                alignment: .center
            )
            .background(backgroundColor(isPressed: configuration.isPressed))
            .clipShape(Circle())
            .scaleEffect(CanvasCardChromeButtonInteractionPolicy.visualScale(isPressed: configuration.isPressed))
            .shadow(
                color: .black.opacity(CanvasCardChromeButtonInteractionPolicy.shadowOpacity(isPressed: configuration.isPressed)),
                radius: configuration.isPressed ? 1 : 2,
                y: configuration.isPressed ? 0 : 1
            )
    }

    private func backgroundColor(isPressed: Bool) -> Color {
        if isActive {
            return Color.accentColor.opacity(
                CanvasCardChromeButtonInteractionPolicy.backgroundOpacity(isActive: isActive, isPressed: isPressed)
            )
        }
        return Color.secondary.opacity(
            CanvasCardChromeButtonInteractionPolicy.backgroundOpacity(isActive: isActive, isPressed: isPressed)
        )
    }
}

private struct CanvasSharpSymbol: NSViewRepresentable {
    let systemName: String
    let pointSize: CGFloat
    let weight: NSFont.Weight
    var textColor: NSColor = .labelColor

    func makeNSView(context _: Context) -> SharpSymbolImageView {
        let imageView = SharpSymbolImageView()
        imageView.imageAlignment = .alignCenter
        imageView.imageScaling = .scaleNone
        imageView.configure(systemName: systemName, pointSize: pointSize, weight: weight, textColor: textColor)
        return imageView
    }

    func updateNSView(_ nsView: SharpSymbolImageView, context _: Context) {
        nsView.configure(systemName: systemName, pointSize: pointSize, weight: weight, textColor: textColor)
    }
}

private final class SharpSymbolImageView: NSImageView {
    private var configuredSystemName = ""
    private var configuredPointSize: CGFloat = 0
    private var configuredWeight: NSFont.Weight = .regular
    private var configuredTextColor: NSColor = .clear

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    func configure(systemName: String, pointSize: CGFloat, weight: NSFont.Weight, textColor: NSColor) {
        guard configuredSystemName != systemName ||
              configuredPointSize != pointSize ||
              configuredWeight != weight ||
              !configuredTextColor.isEqual(textColor) else {
            return
        }
        configuredSystemName = systemName
        configuredPointSize = pointSize
        configuredWeight = weight
        configuredTextColor = textColor
        imageAlignment = .alignCenter
        imageScaling = .scaleNone
        image = NSImage(systemSymbolName: systemName, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: pointSize, weight: weight))
        contentTintColor = textColor
        symbolConfiguration = .init(pointSize: pointSize, weight: weight)
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel(accessibilityLabel(for: systemName))
        needsDisplay = true
    }

    private func accessibilityLabel(for systemName: String) -> String {
        switch systemName {
        case "doc.on.doc":
            return "Copy"
        case "info.circle":
            return "Details"
        case "trash":
            return "Delete"
        case "chevron.right":
            return "Collapsed"
        case "chevron.down":
            return "Expanded"
        case "rectangle.dashed":
            return "Frame"
        default:
            return systemName
                .replacingOccurrences(of: ".", with: " ")
                .replacingOccurrences(of: "_", with: " ")
        }
    }
}

private struct CanvasSharpText: NSViewRepresentable {
    let text: String
    let fontSize: CGFloat
    let weight: NSFont.Weight
    let textColor: NSColor
    let lineLimit: Int
    var alignment: NSTextAlignment = .left

    func makeNSView(context _: Context) -> SharpTextDrawingView {
        let view = SharpTextDrawingView()
        view.configure(text: text, fontSize: fontSize, weight: weight, textColor: textColor, lineLimit: lineLimit, alignment: alignment)
        return view
    }

    func updateNSView(_ nsView: SharpTextDrawingView, context _: Context) {
        nsView.configure(text: text, fontSize: fontSize, weight: weight, textColor: textColor, lineLimit: lineLimit, alignment: alignment)
    }
}

private final class SharpTextDrawingView: NSView {
    private var text = " "
    private var fontSize: CGFloat = 12
    private var weight: NSFont.Weight = .regular
    private var textColor: NSColor = .labelColor
    private var lineLimit = 1
    private var alignment: NSTextAlignment = .left

    override var isFlipped: Bool {
        true
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override var intrinsicContentSize: NSSize {
        guard lineLimit == 1 else {
            return NSSize(width: NSView.noIntrinsicMetric, height: NSView.noIntrinsicMetric)
        }
        let font = NSFont.systemFont(ofSize: fontSize, weight: weight)
        let size = (text as NSString).size(withAttributes: [.font: font])
        return NSSize(width: ceil(size.width), height: ceil(size.height))
    }

    func configure(
        text: String,
        fontSize: CGFloat,
        weight: NSFont.Weight,
        textColor: NSColor,
        lineLimit: Int,
        alignment: NSTextAlignment
    ) {
        let normalizedText = text.isEmpty ? " " : text
        let normalizedLineLimit = max(1, lineLimit)
        guard self.text != normalizedText ||
              self.fontSize != fontSize ||
              self.weight != weight ||
              !self.textColor.isEqual(textColor) ||
              self.lineLimit != normalizedLineLimit ||
              self.alignment != alignment else {
            return
        }
        self.text = normalizedText
        self.fontSize = fontSize
        self.weight = weight
        self.textColor = textColor
        self.lineLimit = normalizedLineLimit
        self.alignment = alignment
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel(self.text)
        invalidateIntrinsicContentSize()
        needsDisplay = true
    }

    override func setFrameSize(_ newSize: NSSize) {
        let changed = frame.size != newSize
        super.setFrameSize(newSize)
        if changed {
            needsDisplay = true
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard bounds.width > 1, bounds.height > 1 else { return }

        let font = NSFont.systemFont(ofSize: fontSize, weight: weight)
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = alignment
        paragraph.lineBreakMode = lineLimit == 1 ? .byTruncatingTail : .byWordWrapping
        paragraph.allowsDefaultTighteningForTruncation = false
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: textColor,
            .paragraphStyle: paragraph
        ]
        let options: NSString.DrawingOptions = lineLimit == 1
            ? [.usesLineFragmentOrigin, .truncatesLastVisibleLine]
            : [.usesLineFragmentOrigin, .usesFontLeading, .truncatesLastVisibleLine]
        let measured = (text as NSString).boundingRect(
            with: CGSize(width: bounds.width, height: .greatestFiniteMagnitude),
            options: options,
            attributes: attributes
        )
        let drawHeight = lineLimit == 1 ? min(bounds.height, ceil(measured.height)) : bounds.height
        let drawRect = NSRect(
            x: 0,
            y: lineLimit == 1 ? max(0, (bounds.height - drawHeight) / 2) : 0,
            width: bounds.width,
            height: drawHeight
        )
        (text as NSString).draw(with: drawRect, options: options, attributes: attributes)
    }
}

struct CanvasNativeTextEditor: NSViewRepresentable {
    @Binding var text: String
    let fontSize: CGFloat
    let weight: NSFont.Weight
    let textColor: NSColor
    var accessibilityName = "Card note"
    var onEditingChange: (Bool) -> Void = { _ in }

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text, onEditingChange: onEditingChange)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = CardTextScrollView()
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false

        let textView = NSTextView()
        textView.delegate = context.coordinator
        textView.string = text
        textView.isRichText = false
        textView.importsGraphics = false
        textView.drawsBackground = false
        textView.allowsUndo = true
        textView.isHorizontallyResizable = false
        textView.isVerticallyResizable = true
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.lineFragmentPadding = 0
        textView.textContainerInset = NSSize(width: 0, height: 0)
        configureTextView(textView)

        scrollView.documentView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NSTextView else { return }
        let value = text
        context.coordinator.update(text: $text, modelText: value, onEditingChange: onEditingChange)
        if !context.coordinator.isEditing, !textView.hasMarkedText(), textView.string != value {
            textView.string = value
        }
        configureTextView(textView)
    }

    static func dismantleNSView(_ nsView: NSScrollView, coordinator: Coordinator) {
        (nsView.documentView as? NSTextView)?.delegate = nil
        coordinator.commitDeferred()
        coordinator.finishEditing()
    }

    private func configureTextView(_ textView: NSTextView) {
        let font = NSFont.systemFont(ofSize: fontSize, weight: weight)
        if textView.font != font { textView.font = font }
        if textView.textColor != textColor { textView.textColor = textColor }
        if textView.insertionPointColor != textColor { textView.insertionPointColor = textColor }
        if textView.accessibilityLabel() != accessibilityName { textView.setAccessibilityLabel(accessibilityName) }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        private var text: Binding<String>
        private var onEditingChange: (Bool) -> Void
        private var latestText: String
        private var pendingCommitTask: Task<Void, Never>?
        private(set) var isEditing = false

        init(text: Binding<String>, onEditingChange: @escaping (Bool) -> Void) {
            self.text = text
            self.onEditingChange = onEditingChange
            latestText = text.wrappedValue
        }

        func update(text: Binding<String>, modelText: String, onEditingChange: @escaping (Bool) -> Void) {
            self.text = text
            self.onEditingChange = onEditingChange
            if !isEditing {
                latestText = modelText
            }
        }

        func textDidBeginEditing(_: Notification) {
            isEditing = true
            onEditingChange(true)
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView, !textView.hasMarkedText() else { return }
            latestText = textView.string
            scheduleCommit()
        }

        func textDidEndEditing(_ notification: Notification) {
            if pendingCommitTask != nil {
                commitImmediately(latestText)
            }
            finishEditing()
        }

        func commitImmediately(_ value: String) {
            cancelPendingCommit()
            latestText = value
            guard text.wrappedValue != value else { return }
            text.wrappedValue = value
        }

        func commitDeferred() {
            guard pendingCommitTask != nil else { return }
            cancelPendingCommit()
            // The coordinator may be released as soon as the editor is removed.
            // Carry just the pending write, never replay an idle viewer's text.
            let binding = text
            let value = latestText
            Task { @MainActor in
                binding.wrappedValue = value
            }
        }

        func cancelPendingCommit() {
            pendingCommitTask?.cancel()
            pendingCommitTask = nil
        }

        func finishEditing() {
            guard isEditing else { return }
            isEditing = false
            onEditingChange(false)
        }

        private func scheduleCommit() {
            pendingCommitTask?.cancel()
            let value = latestText
            pendingCommitTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: CanvasNodeMetrics.textEditCommitDelayNanos)
                guard !Task.isCancelled else { return }
                self?.pendingCommitTask = nil
                self?.commitImmediately(value)
            }
        }
    }
}

private final class CardTextScrollView: NSScrollView {
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard bounds.contains(point) else { return nil }
        return super.hitTest(point)
    }
}

private struct CanvasEmptyStateView: View {
    let allowsFileDrop: Bool
    let onAddNote: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "square.dashed")
                .font(.system(size: 30, weight: .regular))
                .foregroundStyle(.secondary)

            VStack(spacing: 4) {
                Text("Start this canvas")
                    .font(.headline)
                if allowsFileDrop {
                    Text("Drop files here")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Button(action: onAddNote) {
                Label("Add Note", systemImage: "note.text.badge.plus")
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(18)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .stroke(.quaternary, lineWidth: 1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct AdaptiveTitleText: NSViewRepresentable {
    let text: String
    let baseFontSize: CGFloat
    let minimumFontSize: CGFloat
    let weight: NSFont.Weight

    func makeNSView(context _: Context) -> FittingTitleDrawingView {
        let view = FittingTitleDrawingView()
        view.configure(text: text, baseFontSize: baseFontSize, minimumFontSize: minimumFontSize, weight: weight)
        return view
    }

    func updateNSView(_ nsView: FittingTitleDrawingView, context _: Context) {
        nsView.configure(text: text, baseFontSize: baseFontSize, minimumFontSize: minimumFontSize, weight: weight)
    }
}

private struct FittingTitleCacheKey: Equatable {
    let text: String
    let width: Int
    let height: Int
    let baseFontSize: Int
    let minimumFontSize: Int
    let weight: Int
}

private final class FittingTitleDrawingView: NSView {
    private var titleText = " "
    private var baseFontSize: CGFloat = 14
    private var minimumFontSize: CGFloat = 10
    private var fittingWeight: NSFont.Weight = .semibold
    private var cachedFittingKey: FittingTitleCacheKey?
    private var cachedFittingFontSize: CGFloat?

    override var isFlipped: Bool {
        true
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    func configure(text: String, baseFontSize: CGFloat, minimumFontSize: CGFloat, weight: NSFont.Weight) {
        let normalizedText = text.isEmpty ? " " : text
        let normalizedMinimumFontSize = max(10, minimumFontSize)
        let normalizedBaseFontSize = max(baseFontSize, normalizedMinimumFontSize)
        guard titleText != normalizedText ||
              self.baseFontSize != normalizedBaseFontSize ||
              self.minimumFontSize != normalizedMinimumFontSize ||
              fittingWeight != weight else {
            return
        }
        titleText = normalizedText
        self.baseFontSize = normalizedBaseFontSize
        self.minimumFontSize = normalizedMinimumFontSize
        fittingWeight = weight
        clearFittingCache()
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel(titleText)
        needsDisplay = true
    }

    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: NSView.noIntrinsicMetric)
    }

    override func setFrameSize(_ newSize: NSSize) {
        let changed = frame.size != newSize
        super.setFrameSize(newSize)
        if changed {
            clearFittingCache()
            needsDisplay = true
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let available = bounds.size
        guard available.width > 2, available.height > 2 else { return }

        let fontSize = fittingFontSize(in: available)
        let font = NSFont.systemFont(ofSize: fontSize, weight: fittingWeight)
        let paragraph = paragraphStyle()
        let attributes = drawingAttributes(font: font, paragraph: paragraph)
        let measured = Self.measuredSize(
            titleText,
            width: available.width,
            attributes: attributes
        )
        let drawHeight = min(available.height, ceil(measured.height))
        let drawRect = NSRect(
            x: 0,
            y: max(0, (available.height - drawHeight) / 2),
            width: available.width,
            height: drawHeight
        )

        (titleText as NSString).draw(
            with: drawRect,
            options: [.usesLineFragmentOrigin, .usesFontLeading, .truncatesLastVisibleLine],
            attributes: attributes
        )
    }

    private func fittingFontSize(in available: CGSize) -> CGFloat {
        guard available.width > 2, available.height > 2 else {
            return baseFontSize
        }
        let key = FittingTitleCacheKey(
            text: titleText,
            width: Int((available.width * 2).rounded()),
            height: Int((available.height * 2).rounded()),
            baseFontSize: Int((baseFontSize * 100).rounded()),
            minimumFontSize: Int((minimumFontSize * 100).rounded()),
            weight: Int((fittingWeight.rawValue * 1_000).rounded())
        )
        if cachedFittingKey == key, let cachedFittingFontSize {
            return cachedFittingFontSize
        }

        if titleFits(fontSize: baseFontSize, in: available) {
            cachedFittingKey = key
            cachedFittingFontSize = baseFontSize
            return baseFontSize
        }

        if !titleFits(fontSize: minimumFontSize, in: available) {
            cachedFittingKey = key
            cachedFittingFontSize = minimumFontSize
            return minimumFontSize
        }

        var low = minimumFontSize
        var high = max(baseFontSize, low)
        var best = low
        for _ in 0..<7 {
            let candidate = (low + high) / 2
            if titleFits(fontSize: candidate, in: available) {
                best = candidate
                low = candidate
            } else {
                high = candidate
            }
        }
        cachedFittingKey = key
        cachedFittingFontSize = best
        return best
    }

    private func clearFittingCache() {
        cachedFittingKey = nil
        cachedFittingFontSize = nil
    }

    private func titleFits(fontSize: CGFloat, in size: CGSize) -> Bool {
        let paragraph = paragraphStyle()
        let attributes = drawingAttributes(
            font: NSFont.systemFont(ofSize: fontSize, weight: fittingWeight),
            paragraph: paragraph
        )
        let measured = Self.measuredSize(titleText, width: size.width, attributes: attributes)
        return measured.width <= size.width + 0.5 && measured.height <= size.height + 0.5
    }

    private func paragraphStyle() -> NSMutableParagraphStyle {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byCharWrapping
        paragraph.allowsDefaultTighteningForTruncation = false
        return paragraph
    }

    private func drawingAttributes(font: NSFont, paragraph: NSParagraphStyle) -> [NSAttributedString.Key: Any] {
        [
            .font: font,
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: paragraph
        ]
    }

    private static func measuredSize(
        _ text: String,
        width: CGFloat,
        attributes: [NSAttributedString.Key: Any]
    ) -> CGSize {
        let measured = (text as NSString).boundingRect(
            with: CGSize(width: width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: attributes
        )
        return CGSize(width: ceil(measured.width), height: ceil(measured.height))
    }
}

struct ScrollWheelEventSequenceDescriptor: Equatable {
    let usesCachedPassThroughDecision: Bool
    let startsSequence: Bool
    let endsSequence: Bool
}

enum ScrollWheelEventSequencePolicy {
    static func descriptor(
        hasPreciseScrollingDeltas: Bool,
        phase: NSEvent.Phase,
        momentumPhase: NSEvent.Phase
    ) -> ScrollWheelEventSequenceDescriptor {
        let usesCachedDecision = hasPreciseScrollingDeltas && (
            !phase.isEmpty || !momentumPhase.isEmpty
        )
        guard usesCachedDecision else {
            return ScrollWheelEventSequenceDescriptor(
                usesCachedPassThroughDecision: false,
                startsSequence: false,
                endsSequence: false
            )
        }
        return ScrollWheelEventSequenceDescriptor(
            usesCachedPassThroughDecision: true,
            startsSequence: phase.contains(.began) || phase.contains(.mayBegin) ||
                momentumPhase.contains(.began) || momentumPhase.contains(.mayBegin),
            endsSequence: phase.contains(.ended) || phase.contains(.cancelled) ||
                momentumPhase.contains(.ended) || momentumPhase.contains(.cancelled)
        )
    }
}

struct ScrollWheelSequencePassThroughCache {
    private(set) var cachedDecision: Bool?

    mutating func prepare(for descriptor: ScrollWheelEventSequenceDescriptor) {
        if !descriptor.usesCachedPassThroughDecision || descriptor.startsSequence {
            cachedDecision = nil
        }
    }

    mutating func resolve(
        for descriptor: ScrollWheelEventSequenceDescriptor,
        compute: () -> Bool
    ) -> Bool {
        guard descriptor.usesCachedPassThroughDecision else {
            return compute()
        }
        if let cachedDecision {
            return cachedDecision
        }
        let decision = compute()
        cachedDecision = decision
        return decision
    }

    mutating func finish(for descriptor: ScrollWheelEventSequenceDescriptor) {
        if !descriptor.usesCachedPassThroughDecision || descriptor.endsSequence {
            cachedDecision = nil
        }
    }

    mutating func reset() {
        cachedDecision = nil
    }
}

enum CanvasWindowPlaybackPolicy {
    static func allowsFlow(
        isKeyWindow: Bool,
        isVisible: Bool,
        lowPowerMode: Bool,
        thermalState: ProcessInfo.ThermalState
    ) -> Bool {
        isKeyWindow && isVisible && !lowPowerMode && (thermalState == .nominal || thermalState == .fair)
    }
}

private struct CanvasScrollWheelMonitor: NSViewRepresentable {
    let onFlowAvailability: (Bool) -> Void
    let onScroll: (Double, CGPoint) -> Void

    func makeNSView(context _: Context) -> ScrollWheelMonitorView {
        let view = ScrollWheelMonitorView()
        view.onFlowAvailability = onFlowAvailability
        view.onScroll = onScroll
        return view
    }

    func updateNSView(_ nsView: ScrollWheelMonitorView, context _: Context) {
        nsView.onFlowAvailability = onFlowAvailability
        nsView.onScroll = onScroll
    }

    static func dismantleNSView(_ nsView: ScrollWheelMonitorView, coordinator _: ()) {
        nsView.onFlowAvailability = nil
        nsView.onScroll = nil
        nsView.removeMonitor()
    }
}

final class ScrollWheelMonitorView: NSView {
    var onFlowAvailability: ((Bool) -> Void)?
    var onScroll: ((Double, CGPoint) -> Void)?
    private var monitor: Any?
    private var scrollSequencePassThroughCache = ScrollWheelSequencePassThroughCache()
    private var lastFlowAvailability: Bool?
    private static let windowChanges: [Notification.Name] = [
        NSWindow.didChangeOcclusionStateNotification, NSWindow.didMiniaturizeNotification,
        NSWindow.didDeminiaturizeNotification, NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification
    ]
    private static let powerChanges: [Notification.Name] = [
        .NSProcessInfoPowerStateDidChange, ProcessInfo.thermalStateDidChangeNotification
    ]

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        removeMonitor()
        if let window {
            installMonitorIfNeeded()
            for name in Self.windowChanges + Self.powerChanges {
                NotificationCenter.default.addObserver(
                    self, selector: #selector(playbackConditionsChanged(_:)), name: name,
                    object: Self.windowChanges.contains(name) ? window : nil
                )
            }
        }
        playbackConditionsChanged()
    }

    // Power notifications can arrive off the main thread. Deferring also
    // avoids changing SwiftUI state during AppKit's view attachment pass.
    @objc nonisolated private func playbackConditionsChanged(_ notification: Notification? = nil) {
        Task { @MainActor [weak self] in
            guard let self, let onFlowAvailability else { return }
            let process = ProcessInfo.processInfo
            let allowed = CanvasWindowPlaybackPolicy.allowsFlow(
                isKeyWindow: window?.isKeyWindow == true,
                isVisible: window?.occlusionState.contains(.visible) == true && window?.isMiniaturized == false,
                lowPowerMode: process.isLowPowerModeEnabled,
                thermalState: process.thermalState
            )
            if lastFlowAvailability != allowed {
                lastFlowAvailability = allowed
                onFlowAvailability(allowed)
            }
        }
    }

    override var isFlipped: Bool {
        true
    }

    override func hitTest(_: NSPoint) -> NSView? {
        nil
    }

    func installMonitorIfNeeded() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self,
                  let window,
                  event.window === window else {
                return event
            }

            let sequence = ScrollWheelEventSequencePolicy.descriptor(
                hasPreciseScrollingDeltas: event.hasPreciseScrollingDeltas,
                phase: event.phase,
                momentumPhase: event.momentumPhase
            )
            scrollSequencePassThroughCache.prepare(for: sequence)
            defer {
                scrollSequencePassThroughCache.finish(for: sequence)
            }
            let location = convert(event.locationInWindow, from: nil)
            guard bounds.contains(location) else {
                return event
            }
            guard !shouldPassThroughScrollEvent(event, sequence: sequence) else {
                return event
            }

            let deltaX = event.hasPreciseScrollingDeltas ? event.scrollingDeltaX : event.deltaX * 10
            let deltaY = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY : event.deltaY * 10
            guard CanvasScrollWheelEventPolicy.shouldZoom(deltaX: deltaX, deltaY: deltaY) else {
                return event
            }

            onScroll?(deltaY, location)
            return nil
        }
    }

    private func shouldPassThroughScrollEvent(
        _ event: NSEvent,
        sequence: ScrollWheelEventSequenceDescriptor
    ) -> Bool {
        scrollSequencePassThroughCache.resolve(for: sequence) {
            computePassThroughScrollEvent(event)
        }
    }

    private func computePassThroughScrollEvent(_ event: NSEvent) -> Bool {
        guard let hitView = window?.contentView?.hitTest(event.locationInWindow) else {
            return false
        }

        var current: NSView? = hitView
        while let view = current {
            if view is NSTextView || view is NSTextField || view is NSScroller {
                return true
            }
            if let scrollView = view as? NSScrollView, scrollView.documentView is NSTextView {
                return true
            }
            current = view.superview
        }
        return false
    }

    func removeMonitor() {
        for name in Self.windowChanges + Self.powerChanges {
            NotificationCenter.default.removeObserver(self, name: name, object: nil)
        }
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
        scrollSequencePassThroughCache.reset()
    }
}

private struct CanvasFileDropDelegate: DropDelegate {
    @Binding var isTargeted: Bool
    let isEnabled: Bool
    let onDrop: ([NSItemProvider], CGPoint) -> Void

    func validateDrop(info: DropInfo) -> Bool {
        isEnabled && !info.itemProviders(for: [UTType.fileURL]).isEmpty
    }

    func dropEntered(info: DropInfo) {
        isTargeted = isEnabled
    }

    func dropExited(info: DropInfo) {
        isTargeted = false
    }

    func performDrop(info: DropInfo) -> Bool {
        let providers = info.itemProviders(for: [UTType.fileURL])
        guard isEnabled, !providers.isEmpty else {
            isTargeted = false
            return false
        }
        isTargeted = false
        onDrop(providers, info.location)
        return true
    }
}

struct CanvasFrameCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var titleFocused: Bool
    let node: CanvasNodeModel
    let isSelected: Bool
    let isConnectionSource: Bool
    let rendersDetails: Bool
    let onEditingChange: (Bool) -> Void
    let onInfo: (CanvasInspectorOpenSource) -> Void
    let onCopy: () -> Void
    let onStartLink: () -> Void
    let onConnect: () -> Void
    let onDelete: () -> Void
    let onTitleChange: (String) -> Void
    let onNoteChange: (String) -> Void
    var isPaired = false
    @StateObject private var feedback = TransientFeedbackController()

    var body: some View {
        ZStack(alignment: .topTrailing) {
            frameContent
            .environment(\.colorScheme, colorStyle?.contentScheme(over: colorScheme) ?? colorScheme)
            .padding(12)
            .background(frameBackground)
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .stroke(borderColor, style: StrokeStyle(lineWidth: isSelected || isConnectionSource ? 2 : 1.4, dash: [8, 5]))
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .shadow(color: .black.opacity(isSelected ? 0.12 : 0.04), radius: isSelected ? 6 : 2, y: 1)

            if let message = feedback.message {
                Text(message)
                    .font(.caption2.bold())
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(Color.accentColor.opacity(0.92))
                    .foregroundStyle(.white)
                    .clipShape(Capsule())
                    .padding(8)
                    .transition(reduceMotion ? .identity : .opacity.combined(with: .scale))
            }

        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: feedback.message)
        .onDisappear { feedback.cancel() }
        .contextMenu {
            if isPaired {
                Button(node.locked ? "Show Details" : "Edit Text…") { onInfo(.cardInfoButton) }
            }
            Button("Copy Note") {
                triggerFeedback("Copied") {
                    onCopy()
                }
            }
            if CanvasStartLinkContextMenuPolicy.shouldExposeStartLink(for: .frame) {
                Button(CanvasStartLinkContextMenuPolicy.title(for: .frame), action: onStartLink)
            }
            Button("Connect", action: onConnect)
            Button("Delete Frame", role: .destructive, action: onDelete).disabled(node.locked)
        }
    }

    @ViewBuilder
    private var frameContent: some View {
        if rendersDetails {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    CanvasSharpSymbol(systemName: "rectangle.dashed", pointSize: 12.5, weight: .semibold)
                        .frame(width: 15, height: 15)
                    if isPaired || node.locked {
                        Text(node.title)
                            .font(.headline)
                            .lineLimit(1)
                            .help(node.title)
                            .onTapGesture(count: 2) { onInfo(.cardInfoButton) }
                    } else {
                        TextField("Frame name", text: titleBinding)
                            .textFieldStyle(.plain)
                            .font(.headline)
                            .lineLimit(1)
                            .focused($titleFocused)
                            .onChange(of: titleFocused) { _, focused in onEditingChange(focused) }
                            .onSubmit { titleFocused = false }
                            .onExitCommand { titleFocused = false }
                    }
                    Spacer()
                    Button {
                        triggerFeedback(CanvasCardChromeButtonInteractionPolicy.feedbackMessage(for: .copy)) {
                            onCopy()
                        }
                    } label: {
                        CanvasSharpSymbol(systemName: "doc.on.doc", pointSize: 12, weight: .semibold)
                            .frame(width: 13, height: 13)
                    }
                    .buttonStyle(CardIconButtonStyle())
                    .help("Copy frame note")
                    .accessibilityLabel("Copy note for frame \(node.title)")
                    Button {
                        triggerFeedback(CanvasCardChromeButtonInteractionPolicy.feedbackMessage(for: .details)) {
                            onInfo(.cardInfoButton)
                        }
                    } label: {
                        CanvasSharpSymbol(systemName: isPaired && !node.locked ? "pencil" : "info.circle",
                            pointSize: 12, weight: .semibold)
                            .frame(width: 13, height: 13)
                    }
                    .buttonStyle(CardIconButtonStyle())
                    .help(isPaired && !node.locked ? "Edit frame text" : "Show details")
                    .accessibilityLabel(isPaired && !node.locked ? "Edit frame \(node.title)" : "Show details for frame \(node.title)")
                    Button(role: .destructive, action: onDelete) {
                        CanvasSharpSymbol(systemName: node.locked ? "lock" : "trash", pointSize: 12, weight: .semibold)
                            .frame(width: 13, height: 13)
                    }
                    .buttonStyle(CardIconButtonStyle())
                    .disabled(node.locked)
                    .help(node.locked ? "This frame is locked" : "Delete frame")
                    .accessibilityLabel(node.locked ? "Locked frame: \(node.title)" : "Delete frame: \(node.title)")
                }

                if isPaired || node.locked {
                    Text(node.body)
                        .font(.callout)
                        .lineLimit(3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .onTapGesture(count: 2) { onInfo(.cardInfoButton) }
                } else {
                    CanvasNativeTextEditor(
                        text: noteBinding,
                        fontSize: 12,
                        weight: .semibold,
                        textColor: NSColor.labelColor.withAlphaComponent(0.86),
                        accessibilityName: "Note for frame \(node.title)",
                        onEditingChange: onEditingChange
                    )
                        .frame(maxWidth: .infinity, minHeight: 46, maxHeight: 72)
                }
                Spacer()
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 7) {
                    Image(systemName: "rectangle.dashed")
                        .font(.system(size: 12, weight: .semibold))
                    Text("Frame")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                }
                Text(node.title)
                    .font(.system(size: 17, weight: .semibold))
                    .lineLimit(1)
                Text(notePreview)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                Spacer(minLength: 0)
            }
        }
    }

    private var borderColor: Color {
        if isConnectionSource {
            return .accentColor
        }
        return isSelected ? .accentColor : Color.secondary.opacity(0.45)
    }

    @ViewBuilder
    private var frameBackground: some View {
        if let colorStyle {
            RoundedRectangle(cornerRadius: 8)
                .fill(colorStyle.cardFill)
        } else {
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.accentColor.opacity(0.045))
        }
    }

    private var colorStyle: CanvasNodeColorStyle? {
        CanvasNodeColorStyle(rawValue: node.accentColorRaw)
    }

    private var titleBinding: Binding<String> {
        Binding(
            get: { node.title },
            set: { onTitleChange($0) }
        )
    }

    private var noteBinding: Binding<String> {
        Binding(
            get: { node.body },
            set: { onNoteChange($0) }
        )
    }

    private var notePreview: String {
        let trimmed = node.body.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "No frame note yet." : trimmed
    }

    private func triggerFeedback(_ message: String, action: () -> Void) {
        action()
        feedback.show(message)
    }

}

private struct CanvasEdgeWorldScreenMetrics {
    let baseStrokeWidth: Double
    let selectedStrokeWidth: Double
    let flowStrokeWidth: Double
    let dashOnLength: Double
    let dashOffLength: Double
    let dashPhaseScale: Double
    let arrowLength: Double
    let arrowHalfWidth: Double

    var paintMargin: Double {
        max(hypot(arrowLength, arrowHalfWidth), baseStrokeWidth, selectedStrokeWidth, flowStrokeWidth) + 2 * dashPhaseScale
    }
}

private struct CanvasEdgeControlWorldScreenMetrics {
    let diameter: Double
    let strokeWidth: Double
    let iconSize: Double
    let shadowRadius: Double
    let shadowY: Double
}

struct CanvasPreparedEdgePath {
    let id: String
    let path: Path
}

struct CanvasEdgePaintPlan {
    private(set) var paths: [CanvasPreparedEdgePath] = []
    private(set) var arrowSegments: [CanvasEdgeSegment] = []
    private(set) var routedPointCount = 0
    private var paintBounds = CGRect.null

    /// A small link must not require a full-window texture on every animation tick.
    /// Align the crop to the original backing grid, keeping the arrowheads and caps.
    func backingRect(in viewport: CGRect, scale: Double, margin: Double) -> CGRect {
        guard !paintBounds.isNull, !viewport.isEmpty, scale.isFinite, scale > 0,
              margin.isFinite, margin >= 0 else { return viewport }
        let crop = paintBounds.insetBy(dx: -margin, dy: -margin).intersection(viewport)
        guard !crop.isEmpty, crop.width * crop.height < 0.85 * viewport.width * viewport.height else { return viewport }
        let dx = floor((crop.minX - viewport.minX) * scale) / scale
        let dy = floor((crop.minY - viewport.minY) * scale) / scale
        let right = ceil((crop.maxX - viewport.minX) * scale) / scale
        let bottom = ceil((crop.maxY - viewport.minY) * scale) / scale
        let aligned = CGRect(x: viewport.minX + dx, y: viewport.minY + dy, width: right - dx, height: bottom - dy)
        return aligned.isEmpty || aligned.isInfinite ? viewport : aligned.intersection(viewport)
    }

    init(segments: [CanvasEdgeSegment], renderRect: CGRect) {
        guard !renderRect.isEmpty, !renderRect.isInfinite else { return }
        for segment in segments {
            let path = EdgePathFactory.curve(
                start: segment.start, end: segment.end,
                startDirection: segment.startDirection, endDirection: segment.endDirection,
                control: segment.control, routePoints: segment.routePoints
            )
            // Keep horizontal and vertical strokes even when one dimension of
            // the mathematical bounding box is zero.
            let bounds = path.boundingRect.insetBy(dx: -1, dy: -1)
            guard bounds.intersects(renderRect) else { continue }
            paintBounds = paintBounds.union(bounds)
            paths.append(CanvasPreparedEdgePath(id: segment.id, path: path))
            routedPointCount += segment.routePoints.count
            if (segment.sourceArrowRaw != "none" && renderRect.contains(segment.start)) ||
                (segment.targetArrowRaw != "none" && renderRect.contains(segment.end)) {
                arrowSegments.append(segment)
            }
        }
    }
}

private struct CanvasEdgeStrokeLayer: View {
    let paths: [CanvasPreparedEdgePath]
    let selectedEdgeIDs: Set<String>
    let theme: CanvasGlowTheme
    let dashPhase: Double?
    let screenMetrics: CanvasEdgeWorldScreenMetrics
    let renderRect: CGRect
    let rasterPlan: CanvasWorldRasterPlan

    var body: some View {
        Canvas { context, _ in
            context.concatenate(
                CGAffineTransform(
                    scaleX: rasterPlan.rasterScale,
                    y: rasterPlan.rasterScale
                )
                .translatedBy(x: -renderRect.minX, y: -renderRect.minY)
            )
            for edge in paths {
                let baseStrokeWidth = CGFloat(screenMetrics.baseStrokeWidth)
                let selectedStrokeWidth = CGFloat(screenMetrics.selectedStrokeWidth)
                let flowStrokeWidth = CGFloat(screenMetrics.flowStrokeWidth)
                let curve = edge.path

                if dashPhase == nil {
                    context.stroke(
                        curve,
                        with: .color(Color.secondary.opacity(0.36)),
                        style: StrokeStyle(lineWidth: baseStrokeWidth, lineCap: .round, lineJoin: .round)
                    )

                    if selectedEdgeIDs.contains(edge.id) {
                        context.stroke(
                            curve,
                            with: .color(Color.accentColor.opacity(0.92)),
                            style: StrokeStyle(lineWidth: selectedStrokeWidth, lineCap: .round, lineJoin: .round)
                        )
                    }
                }
                if let dashPhase {
                    context.stroke(
                        curve,
                        with: .color(flowColor.opacity(theme == .blue ? 1 : 0.9)),
                        style: StrokeStyle(
                            lineWidth: flowStrokeWidth,
                            lineCap: edgeFlowLineCap,
                            lineJoin: .round,
                            dash: [
                                CGFloat(screenMetrics.dashOnLength),
                                CGFloat(screenMetrics.dashOffLength)
                            ],
                            dashPhase: CGFloat(dashPhase * screenMetrics.dashPhaseScale)
                        )
                    )
                }
            }
        }
        .frame(
            width: rasterPlan.backingWidth,
            height: rasterPlan.backingHeight,
            alignment: .topLeading
        )
        .scaleEffect(CGFloat(rasterPlan.worldPresentationScale), anchor: .topLeading)
        .offset(x: renderRect.minX, y: renderRect.minY)
        .allowsHitTesting(false)
    }

    private var flowColor: Color {
        theme == .blue ? .blue : .accentColor
    }

    private var edgeFlowLineCap: CGLineCap {
        switch CanvasEdgeFlowStrokePolicy.lineCap {
        case .butt:
            .butt
        case .round:
            .round
        }
    }
}

private struct CanvasEdgeArrowHeadLayer: View {
    let segments: [CanvasEdgeSegment]
    let selectedEdgeIDs: Set<String>
    let theme: CanvasGlowTheme
    let isAnimated: Bool
    let arrowLength: Double
    let arrowHalfWidth: Double
    let renderRect: CGRect
    let rasterPlan: CanvasWorldRasterPlan

    var body: some View {
        Canvas { context, _ in
            context.concatenate(
                CGAffineTransform(
                    scaleX: rasterPlan.rasterScale,
                    y: rasterPlan.rasterScale
                )
                .translatedBy(x: -renderRect.minX, y: -renderRect.minY)
            )
            for segment in segments {
                let color = arrowColor(isSelected: selectedEdgeIDs.contains(segment.id))
                if drawsArrow(segment.sourceArrowRaw) {
                    let arrow = EdgePathFactory.arrowHead(
                        end: segment.start,
                        direction: sourceArrowDirection(for: segment),
                        length: arrowLength,
                        halfWidth: arrowHalfWidth
                    )
                    context.fill(arrow, with: .color(color))
                }
                if drawsArrow(segment.targetArrowRaw) {
                    let arrow = EdgePathFactory.arrowHead(
                        end: segment.end,
                        direction: targetArrowDirection(for: segment),
                        length: arrowLength,
                        halfWidth: arrowHalfWidth
                    )
                    context.fill(arrow, with: .color(color))
                }
            }
        }
        .frame(
            width: rasterPlan.backingWidth,
            height: rasterPlan.backingHeight,
            alignment: .topLeading
        )
        .scaleEffect(CGFloat(rasterPlan.worldPresentationScale), anchor: .topLeading)
        .offset(x: renderRect.minX, y: renderRect.minY)
        .allowsHitTesting(false)
    }

    private func arrowColor(isSelected: Bool) -> Color {
        if isSelected {
            return Color.accentColor.opacity(0.95)
        }
        guard isAnimated, theme != .off else {
            return Color.primary.opacity(0.72)
        }
        return (theme == .blue ? Color.blue : Color.accentColor).opacity(1)
    }

    private func drawsArrow(_ rawValue: String) -> Bool {
        rawValue != "none"
    }

    private func sourceArrowDirection(for segment: CanvasEdgeSegment) -> CGPoint {
        let direction = CanvasEdgeArrowDirectionPolicy.sourceDirection(
            start: canvasEdgePoint(segment.start),
            startDirection: canvasEdgePoint(segment.startDirection),
            routePoints: segment.routePoints.map { canvasEdgePoint($0) }
        )
        return CGPoint(x: direction.x, y: direction.y)
    }

    private func targetArrowDirection(for segment: CanvasEdgeSegment) -> CGPoint {
        let direction = CanvasEdgeArrowDirectionPolicy.targetDirection(
            end: canvasEdgePoint(segment.end),
            endDirection: canvasEdgePoint(segment.endDirection),
            routePoints: segment.routePoints.map { canvasEdgePoint($0) }
        )
        return CGPoint(x: direction.x, y: direction.y)
    }

    private func canvasEdgePoint(_ point: CGPoint) -> CanvasEdgePoint {
        CanvasEdgePoint(x: point.x, y: point.y)
    }
}

struct FlowingArrowEdge: View {
    let start: CGPoint
    let end: CGPoint
    let startDirection: CGPoint
    let endDirection: CGPoint
    let control: CGPoint?
    let routePoints: [CGPoint]
    let theme: CanvasGlowTheme
    let dashPhase: Double?
    let isSelected: Bool
    let lineScale: CGFloat
    let canvasSize: CGSize

    var body: some View {
        edgeCanvas(dashPhase: dashPhase)
        .frame(width: canvasSize.width, height: canvasSize.height, alignment: .topLeading)
        .allowsHitTesting(false)
    }

    private var flowColor: Color {
        theme == .blue ? .blue : .accentColor
    }

    private func edgeCanvas(dashPhase: Double?) -> some View {
        Canvas { context, _ in
            let baseStrokeWidth = CGFloat(CanvasEdgeVisualMetrics.strokeWidth(zoom: Double(lineScale), baseWidth: 1.7, minimumWidth: 0.9, maximumWidth: 2.0))
            let selectedStrokeWidth = CGFloat(CanvasEdgeVisualMetrics.strokeWidth(zoom: Double(lineScale), baseWidth: 3.2, minimumWidth: 1.8, maximumWidth: 3.2))
            let flowStrokeWidth = CGFloat(CanvasEdgeFlowStrokePolicy.strokeWidth(baseStrokeWidth: Double(baseStrokeWidth)))
            let curve = EdgePathFactory.curve(
                start: start,
                end: end,
                startDirection: startDirection,
                endDirection: endDirection,
                control: control,
                routePoints: routePoints
            )

            context.stroke(
                curve,
                with: .color(Color.secondary.opacity(0.36)),
                style: StrokeStyle(lineWidth: baseStrokeWidth, lineCap: .round, lineJoin: .round)
            )

            if isSelected {
                context.stroke(
                    curve,
                    with: .color(Color.accentColor.opacity(0.92)),
                    style: StrokeStyle(lineWidth: selectedStrokeWidth, lineCap: .round, lineJoin: .round)
                )
            }

            if let dashPhase {
                context.stroke(
                    curve,
                    with: .color(flowColor.opacity(theme == .blue ? 1 : 0.9)),
                    style: StrokeStyle(
                        lineWidth: flowStrokeWidth,
                        lineCap: edgeFlowLineCap,
                        lineJoin: .round,
                        dash: [max(8, 24 * lineScale), max(36, 148 * lineScale)],
                        dashPhase: dashPhase * lineScale
                    )
                )
            }
        }
        .frame(width: canvasSize.width, height: canvasSize.height, alignment: .topLeading)
    }

    private var edgeFlowLineCap: CGLineCap {
        switch CanvasEdgeFlowStrokePolicy.lineCap {
        case .butt:
            .butt
        case .round:
            .round
        }
    }
}

struct FlowingArrowHead: View {
    let start: CGPoint
    let end: CGPoint
    let endDirection: CGPoint
    let control: CGPoint?
    let theme: CanvasGlowTheme
    let isAnimated: Bool
    let isSelected: Bool
    let arrowScale: CGFloat
    let canvasSize: CGSize

    var body: some View {
        Canvas { context, _ in
            let arrow = EdgePathFactory.arrowHead(end: end, direction: endDirection, scale: arrowScale)
            context.fill(arrow, with: .color(arrowColor))
        }
        .frame(width: canvasSize.width, height: canvasSize.height, alignment: .topLeading)
        .allowsHitTesting(false)
    }

    private var arrowColor: Color {
        if isSelected {
            return Color.accentColor.opacity(0.95)
        }
        guard isAnimated, theme != .off else {
            return Color.primary.opacity(0.72)
        }
        return (theme == .blue ? Color.blue : Color.accentColor).opacity(1)
    }
}

struct EdgeControlHandle: View {
    let isCustom: Bool
    let isLocked: Bool
    let diameter: Double
    let strokeWidth: Double
    let iconSize: Double
    let shadowRadius: Double
    let shadowY: Double

    var body: some View {
        ZStack {
            Circle()
                .fill(handleFill)
            if isLocked {
                Image(systemName: "lock.fill")
                    .font(.system(size: CGFloat(iconSize), weight: .bold))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: CGFloat(diameter), height: CGFloat(diameter))
        .overlay {
                Circle()
                    .stroke(Color.blue.opacity(0.95), lineWidth: CGFloat(strokeWidth))
        }
        .shadow(
            color: .black.opacity(0.16),
            radius: CGFloat(shadowRadius),
            y: CGFloat(shadowY)
        )
        .contentShape(Circle())
        .help(isLocked ? "Anchor locked. Right-click to unlock or delete." : "Drag to bend this link. Right-click for anchor actions.")
    }

    private var handleFill: Color {
        if isLocked {
            return .orange
        }
        if isCustom {
            return .blue
        }
        return Color(nsColor: .controlBackgroundColor)
    }
}

private struct FrameResizeHandle: View {
    var helpText: String

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 4)
                .fill(.background.opacity(0.78))
            Image(systemName: "arrow.up.left.and.arrow.down.right")
                .font(.caption2.bold())
                .foregroundStyle(.secondary)
        }
        .frame(width: 22, height: 22)
        .overlay {
            RoundedRectangle(cornerRadius: 4)
                .stroke(Color.secondary.opacity(0.32), lineWidth: 1)
        }
        .help(helpText)
    }
}

private enum EdgePathFactory {
    static func curve(
        start: CGPoint,
        end: CGPoint,
        startDirection: CGPoint,
        endDirection: CGPoint,
        control: CGPoint? = nil,
        routePoints: [CGPoint] = []
    ) -> Path {
        var path = Path()
        path.move(to: start)
        if !routePoints.isEmpty {
            for point in routePoints {
                path.addLine(to: point)
            }
            path.addLine(to: end)
            return path
        }
        if let control {
            let segments = CanvasEdgeCurveGeometry.controlsThroughPoint(
                start: edgePoint(start),
                control: edgePoint(control),
                end: edgePoint(end),
                startDirection: edgePoint(startDirection),
                endDirection: edgePoint(endDirection)
            )
            path.addCurve(
                to: control,
                control1: point(segments.first.control1),
                control2: point(segments.first.control2)
            )
            path.addCurve(
                to: end,
                control1: point(segments.second.control1),
                control2: point(segments.second.control2)
            )
            return path
        }
        let controls = CanvasEdgeCurveGeometry.automaticControls(
            start: edgePoint(start),
            end: edgePoint(end),
            startDirection: edgePoint(startDirection),
            endDirection: edgePoint(endDirection)
        )
        path.addCurve(
            to: end,
            control1: point(controls.control1),
            control2: point(controls.control2)
        )
        return path
    }

    static func handlePoint(start: CGPoint, end: CGPoint, control: CGPoint?, routePoints: [CGPoint] = []) -> CGPoint {
        if let control {
            return control
        }
        if !routePoints.isEmpty {
            return routePoints[routePoints.count / 2]
        }
        return CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2)
    }

    static func arrowHead(end: CGPoint, direction: CGPoint, scale: CGFloat = 1) -> Path {
        arrowHead(
            end: end,
            direction: direction,
            length: CanvasEdgeVisualMetrics.arrowLength(
                zoom: Double(scale),
                baseLength: 13,
                minimumLength: 6,
                maximumLength: 16
            ),
            halfWidth: CanvasEdgeVisualMetrics.arrowLength(
                zoom: Double(scale),
                baseLength: 5.5,
                minimumLength: 2.5,
                maximumLength: 7
            )
        )
    }

    static func arrowHead(
        end: CGPoint,
        direction: CGPoint,
        length: Double,
        halfWidth: Double
    ) -> Path {
        let angle = CGFloat(
            CanvasEdgeCurveGeometry.terminalAngleRadians(
                endDirection: edgePoint(direction)
            )
        )
        let arrowLength = CGFloat(length.isFinite ? max(0, length) : 0)
        let resolvedHalfWidth = CGFloat(halfWidth.isFinite ? max(0, halfWidth) : 0)
        let baseCenter = CGPoint(
            x: end.x - arrowLength * cos(angle),
            y: end.y - arrowLength * sin(angle)
        )
        let normal = angle + .pi / 2
        let left = CGPoint(
            x: baseCenter.x + resolvedHalfWidth * cos(normal),
            y: baseCenter.y + resolvedHalfWidth * sin(normal)
        )
        let right = CGPoint(
            x: baseCenter.x - resolvedHalfWidth * cos(normal),
            y: baseCenter.y - resolvedHalfWidth * sin(normal)
        )

        var path = Path()
        path.move(to: end)
        path.addLine(to: left)
        path.addLine(to: right)
        path.closeSubpath()
        return path
    }

    private static func edgePoint(_ point: CGPoint) -> CanvasEdgePoint {
        CanvasEdgePoint(x: Double(point.x), y: Double(point.y))
    }

    private static func point(_ point: CanvasEdgePoint) -> CGPoint {
        CGPoint(x: point.x, y: point.y)
    }
}

struct GridPattern: Shape {
    var step: CGFloat = 32
    var phaseX: CGFloat = 0
    var phaseY: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let resolvedStep = max(8, step)
        var x = rect.minX + phaseX.truncatingRemainder(dividingBy: resolvedStep)
        while x > rect.minX {
            x -= resolvedStep
        }
        while x <= rect.maxX {
            path.move(to: CGPoint(x: x, y: rect.minY))
            path.addLine(to: CGPoint(x: x, y: rect.maxY))
            x += resolvedStep
        }
        var y = rect.minY + phaseY.truncatingRemainder(dividingBy: resolvedStep)
        while y > rect.minY {
            y -= resolvedStep
        }
        while y <= rect.maxY {
            path.move(to: CGPoint(x: rect.minX, y: y))
            path.addLine(to: CGPoint(x: rect.maxX, y: y))
            y += resolvedStep
        }
        return path
    }
}

private struct CanvasRailSectionStyle: GroupBoxStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            configuration.label.font(.caption.weight(.medium)).foregroundStyle(.secondary)
            configuration.content.frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct CanvasRailButtonStyle: ButtonStyle {
    var isActive = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .foregroundStyle(isActive ? Color.accentColor : Color.primary)
            .background((isActive ? Color.accentColor : Color.primary)
                .opacity(configuration.isPressed ? 0.16 : (isActive ? 0.11 : 0.055)), in: RoundedRectangle(cornerRadius: 6))
            .opacity(isEnabled ? 1 : 0.45)
    }
}

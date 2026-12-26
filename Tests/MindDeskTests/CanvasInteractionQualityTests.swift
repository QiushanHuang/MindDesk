import AppKit
import MindDeskCore
import SwiftData
import SwiftUI
import XCTest
@testable import MindDesk

@MainActor
final class CanvasInteractionQualityTests: XCTestCase {
    func testShiftClickTogglesMembershipAndExitsLinkSelection() {
        func selected(_ ids: Set<String>, _ id: String) -> CanvasNodeTapSelectionResult {
            CanvasNodeTapSelectionPolicy.result(
                tappingNodeID: id, selectedNodeIDs: ids, selectedEdgeIDs: ["link"],
                connectionSourceNodeID: "source", extendingSelection: true
            )
        }
        let extended = selected(["a"], "b")
        XCTAssertEqual(extended.selectedNodeIDs, ["a", "b"])
        XCTAssertNil(extended.connectionSourceNodeID)
        XCTAssertTrue(extended.selectedEdgeIDs.isEmpty)
        XCTAssertEqual(selected(["a", "b"], "a").selectedNodeIDs, ["b"])
        XCTAssertTrue(selected(["b"], "b").selectedNodeIDs.isEmpty)
    }

    func testZoomButtonsPreserveTheWorldPointAtTheCenterAfterClamp() throws {
        let center = CGPoint(x: 411, y: 299)
        let size = CGSize(width: center.x * 2, height: center.y * 2)
        let point = CanvasViewportProjection.canvasPoint(
            screenX: center.x, screenY: center.y, zoom: 0.7, viewportX: -310, viewportY: 72
        )
        for target in [0.001, 0.35, 1.4, 15.0] {
            let commit = try XCTUnwrap(CanvasViewportPersistencePolicy.centeredZoom(
                to: target, from: 0.7, viewportX: -310, viewportY: 72, surface: size
            ))
            XCTAssertEqual(commit.zoom, min(max(target, CanvasZoomBaseline.minimumZoom), CanvasZoomBaseline.maximumZoom))
            let projected = CanvasViewportProjection.screenPoint(
                x: point.x, y: point.y, zoom: commit.zoom,
                viewportX: commit.viewportX, viewportY: commit.viewportY
            )
            XCTAssertEqual(projected.x, center.x, accuracy: 0.0001)
            XCTAssertEqual(projected.y, center.y, accuracy: 0.0001)
        }
        XCTAssertNil(CanvasViewportPersistencePolicy.centeredZoom(
            to: 1, from: 0.7, viewportX: 10, viewportY: 20, surface: .zero
        ))
        XCTAssertNil(CanvasViewportPersistencePolicy.centeredZoom(
            to: 1, from: 0.7, viewportX: .infinity, viewportY: 20, surface: size
        ))
    }

    func testFlowStopsWhenWindowOrSystemDoesNotNeedAnimation() {
        for key in [true, false] {
            for visible in [true, false] {
                for lowPower in [true, false] {
                    for thermal in [ProcessInfo.ThermalState.nominal, .fair, .serious, .critical] {
                        let allowed = CanvasWindowPlaybackPolicy.allowsFlow(
                            isKeyWindow: key, isVisible: visible, lowPowerMode: lowPower, thermalState: thermal
                        )
                        let plan = CanvasEdgeAnimationPolicy.effectiveTimelinePlan(
                            preferredFrameRate: .smooth, theme: "blue", animationsEnabled: allowed,
                            reduceMotion: false, visibleEdgeCount: 1, visibleCardCount: 2, routedPointCount: 0,
                            zoom: 0.35, baselineZoom: 0.35, isInteracting: false
                        )
                        let expected = key && visible && !lowPower && ![.serious, .critical].contains(thermal)
                        XCTAssertEqual(plan.shouldAnimate, expected)
                        XCTAssertEqual(plan.estimatedFlowStrokePaintsPerSecond, expected ? 60 : 0)
                    }
                }
            }
        }
    }

    func testPaintingExcludesOverscanButKeepsCrossingStrokesAndVisibleArrows() {
        func edge(_ id: String, _ start: CGPoint, _ end: CGPoint) -> CanvasEdgeSegment {
            CanvasEdgeSegment(
                id: id, start: start, end: end, startDirection: .zero, endDirection: .zero,
                control: nil, routePoints: [CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2)],
                isControlPointLocked: false, sourceArrowRaw: "none", targetArrowRaw: "arrow"
            )
        }
        let segments = [
            edge("horizontal", CGPoint(x: -100, y: 50), CGPoint(x: 200, y: 50)),
            edge("vertical", CGPoint(x: 30, y: -50), CGPoint(x: 30, y: 80)),
            edge("overscan", CGPoint(x: 240, y: 10), CGPoint(x: 360, y: 10))
        ]
        let viewport = CGRect(x: 0, y: 0, width: 100, height: 100)
        let plan = CanvasEdgePaintPlan(segments: segments, renderRect: viewport)
        XCTAssertEqual(plan.paths.map(\.id), ["horizontal", "vertical"])
        XCTAssertEqual(plan.arrowSegments.map(\.id), ["vertical"])
        XCTAssertEqual(plan.routedPointCount, 2)
        XCTAssertTrue(CanvasEdgePaintPlan(segments: [segments[2]], renderRect: viewport).paths.isEmpty)
        XCTAssertTrue(CanvasEdgePaintPlan(segments: segments, renderRect: .zero).paths.isEmpty)
    }

    func testSparsePaintBackingStaysPixelAlignedAndKeepsStrokeCaps() {
        let segment = CanvasEdgeSegment(
            id: "short", start: CGPoint(x: 75, y: 200), end: CGPoint(x: 180, y: 200),
            startDirection: .zero, endDirection: .zero, control: nil, routePoints: [.init(x: 120, y: 200)],
            isControlPointLocked: false, sourceArrowRaw: "arrow", targetArrowRaw: "arrow"
        )
        let full = CGRect(x: -32.5, y: -28.25, width: 1100, height: 700)
        let plan = CanvasEdgePaintPlan(segments: [segment], renderRect: full)
        for scale in [0.12, 0.35, 0.72, 1.0, 2.4] {
            let crop = plan.backingRect(in: full, scale: scale, margin: 21)
            XCTAssertTrue(full.contains(crop))
            XCTAssertTrue(crop.contains(CGPoint(x: 54, y: 179)))
            XCTAssertTrue(crop.contains(CGPoint(x: 201, y: 221)))
            XCTAssertLessThan(crop.width * crop.height, full.width * full.height * 0.04)
            let x = (crop.minX - full.minX) * scale
            let y = (crop.minY - full.minY) * scale
            XCTAssertEqual(x.rounded(), x, accuracy: 1e-8)
            XCTAssertEqual(y.rounded(), y, accuracy: 1e-8)
        }
        XCTAssertEqual(plan.backingRect(in: full, scale: .nan, margin: 21), full)
        XCTAssertEqual(plan.backingRect(in: full, scale: 1, margin: 2000), full)
    }

    func testCommittedVisibilityPreservesPaintOrderAndActiveOffscreenModels() {
        let a = makeNode("a", x: 20)
        a.zIndex = 2
        let b = makeNode("b", x: 50)
        let frame = makeNode("frame", x: 0)
        frame.nodeTypeRaw = CanvasNodeKind.groupFrame.rawValue
        let far = makeNode("editing", x: 30_000)
        let cache = CanvasWorldDerivedCache()
        func snapshot() -> CanvasRenderSnapshot {
            cache.state(nodes: [a, b, frame, far], resources: [], snippets: [], edges: []).snapshot
        }
        let area = CGRect(x: 0, y: 0, width: 200, height: 100)
        let original = snapshot()
        XCTAssertEqual(original.visibleNodes(in: area, retaining: []).frames.map(\.id), ["frame"])
        XCTAssertEqual(original.visibleNodes(in: area, retaining: []).cards.map(\.id), ["b", "a"])
        XCTAssertEqual(original.visibleNodes(in: area, retaining: ["editing"]).cards.map(\.id), ["b", "editing", "a"])
        a.x = 9_000
        XCTAssertEqual(snapshot().visibleNodes(in: area, retaining: []).cards.map(\.id), ["b"])
        XCTAssertEqual(original.visibleNodes(in: area, retaining: []).cards.map(\.id), ["b", "a"])
    }

    func testLayoutUndoOnlyKeepsChangedPositionsAndSharedBends() throws {
        let container = try ModelContainer(for: CanvasNodeModel.self, CanvasEdgeModel.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = container.mainContext
        let a = makeNode("a", x: 0)
        a.parentNodeId = "frame"
        let b = makeNode("b", x: 300)
        let fixed = makeNode("locked", x: 600)
        fixed.locked = true
        let untouched = makeNode("unchanged", x: 900)
        let shared = CanvasEdgeModel(id: "ab", canvasId: "board", sourceNodeId: "a", targetNodeId: "b",
            controlPointX: 150, controlPointY: -30)
        let partial = CanvasEdgeModel(id: "bf", canvasId: "board", sourceNodeId: "b", targetNodeId: fixed.id,
            controlPointX: 420, controlPointY: 30)
        let nodes = [a, b, fixed, untouched]
        nodes.forEach { context.insert($0) }
        context.insert(shared)
        context.insert(partial)
        try context.save()
        let snapshot = CanvasRenderSnapshot(nodes: nodes, resources: [], snippets: [], edges: [shared, partial])
        let layout = nodes.map { node in
            CanvasLayoutNode(id: node.id, x: node.x + (node === untouched ? 0 : 60),
                y: node.y, width: 240, height: 180)
        }
        let unchangedDate = untouched.updatedAt
        let changes = CanvasLayoutChanges.apply(layout, to: snapshot, moveSharedBends: true)
        try context.save()
        XCTAssertEqual(Set(changes.nodes.keys), ["a", "b"])
        XCTAssertEqual(changes.bends.map(\.id), ["ab"])
        XCTAssertEqual(untouched.updatedAt, unchangedDate)
        XCTAssertEqual(fixed.x, 600)
        XCTAssertEqual(shared.controlPointX, 210)
        XCTAssertEqual(partial.controlPointX, 420)
        XCTAssertTrue(CanvasLayoutChanges.apply(layout, to: snapshot, moveSharedBends: true).isEmpty)
        let restored = try changes.restore(in: context, canvasID: "board")
        try context.save()
        XCTAssertEqual(restored.missingNodes, 0)
        XCTAssertEqual(restored.missingBends, 0)
        XCTAssertEqual(a.x, 0)
        XCTAssertEqual(a.parentNodeId, "frame")
        XCTAssertEqual(b.x, 300)
        XCTAssertEqual(shared.controlPointX, 150)
    }

    func testUndoBatchesLargeSelectionsAndIgnoresAnotherCanvas() throws {
        let container = try ModelContainer(for: CanvasNodeModel.self, CanvasEdgeModel.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = container.mainContext
        let nodes = (0..<270).map { makeNode("n\($0)", x: Double($0)) }
        nodes.forEach { context.insert($0) }
        nodes[0].canvasId = "other"
        let starts = Dictionary(uniqueKeysWithValues: nodes.map {
            ($0.id, CanvasNodeDragStart(x: $0.x + 10, y: 70, parentNodeId: nil))
        })
        try context.save()
        let changes = CanvasLayoutChanges(nodes: starts, bends: [.init(id: "missing", x: 0, y: 0)])
        let missing = try changes.restore(in: context, canvasID: "board")
        try context.save()
        XCTAssertEqual(missing.missingNodes, 1)
        XCTAssertEqual(missing.missingBends, 1)
        XCTAssertEqual(nodes[0].x, 0)
        XCTAssertTrue(nodes.dropFirst().allSatisfy { $0.y == 70 })
    }

    func testDismantlingEditorPreservesLastDraftExactlyOnceAndDoesNotReplayIdleText() async throws {
        var writes: [String] = []
        let binding = Binding<String>(get: { writes.last ?? "Before" }, set: { writes.append($0) })
        func detach(edited: Bool) {
            let coordinator = CanvasNativeTextEditor.Coordinator(text: binding, onEditingChange: { _ in })
            let textView = NSTextView()
            let scroll = NSScrollView()
            scroll.documentView = textView
            textView.string = "stale viewer"
            if edited {
                coordinator.textDidBeginEditing(Notification(name: NSText.didBeginEditingNotification, object: textView))
                for value in ["a", "abc", "最后一行"] {
                    textView.string = value
                    coordinator.textDidChange(Notification(name: NSText.didChangeNotification, object: textView))
                }
            }
            CanvasNativeTextEditor.dismantleNSView(scroll, coordinator: coordinator)
        }
        detach(edited: true)
        detach(edited: false)
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertEqual(writes, ["最后一行"])
    }

    func testInspectingOrSwitchingCardColorsNeverWritesTheModel() async throws {
        var writes: [String] = []
        func editor(_ style: String) -> some View {
            CanvasCardColorEditor(styleRaw: style, onStyleChange: { writes.append($0) })
                .frame(width: 156, height: 340)
        }
        let host = NSHostingView(rootView: editor("#20B090C0"))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 156, height: 340),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        for style in ["#20B090C0", "", "#D0A06080", "blue"] {
            host.rootView = editor(style)
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(40))
        }
        XCTAssertTrue(writes.isEmpty, "Loading or resetting a selection must not write a replacement accent color")
    }

    func testMountedCanvasTracksModelMovesAndReceivesZoomShortcuts() async throws {
        let container = try ModelContainer(
            for: WorkspaceModel.self, ResourcePinModel.self, SnippetModel.self,
            WorkspaceTodoModel.self, WorkspaceTodoGroupModel.self,
            CanvasModel.self, CanvasNodeModel.self, CanvasEdgeModel.self, FinderAliasRecordModel.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let canvas = CanvasModel(id: "board", workspaceId: "w", animationsEnabled: false)
        let node = makeNode("source", x: 40)
        node.body = "Visible content"
        let context = container.mainContext
        context.insert(canvas)
        context.insert(node)
        try context.save()
        let controller = WorkspaceWindowScopeController()
        let focus = controller.focus(workspaceID: canvas.workspaceId)
        guard case let .bound(scope) = controller.bind(.unique(canvasID: canvas.id), for: focus) else {
            return XCTFail("Expected a bound canvas")
        }
        let suite = "MindDesk.CanvasViewportTest." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let canvasView = WorkspaceCanvasView(
            workspaceWindowScopeController: controller, canvasScope: scope,
            nodeOwnershipReader: .live(container: container), canvas: canvas, resources: [],
            allResources: [], workspaces: [], snippets: [], todos: [], todoGroups: [],
            nodes: [node], edges: [], openTodoPanelRequest: nil, onOpenTodoPanelRequestHandled: { _ in },
            onStatus: { _ in }, onInspect: { _ in }, onOpenWorkspace: { _ in }
        )
        let host = NSHostingView(rootView: canvasView.defaultAppStorage(defaults)
            .modelContainer(container).frame(width: 800, height: 600))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 600),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        func includesEditor(_ view: NSView) -> Bool {
            if let textView = view as? NSTextView, textView.string == node.body { return true }
            return view.subviews.contains { includesEditor($0) }
        }
        for (x, isVisible) in [(40.0, true), (5_000.0, false), (50.0, true)] {
            node.x = x
            try context.save()
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(60))
            host.layoutSubtreeIfNeeded()
            XCTAssertEqual(includesEditor(host), isVisible)
        }
        // Send only to this isolated NSWindow. No system-wide events or focus changes.
        for (key, code, expectedZoom) in [("0", 29, 0.35), ("+", 24, 0.385), ("-", 27, 0.35)] {
            let event = try XCTUnwrap(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: .command,
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, characters: key,
                charactersIgnoringModifiers: key, isARepeat: false, keyCode: UInt16(code)
            ))
            XCTAssertTrue(window.performKeyEquivalent(with: event), "Expected canvas command \(key)")
            try await Task.sleep(for: .milliseconds(40))
            host.layoutSubtreeIfNeeded()
            XCTAssertEqual(canvas.zoom, expectedZoom, accuracy: 0.0001)
        }
    }

    func testOrganizerRevealsFirstSavedTaskOnlyAfterPanelAndRowAreReady() async throws {
        let container = try ModelContainer(
            for: WorkspaceModel.self, CanvasModel.self, CanvasNodeModel.self, CanvasEdgeModel.self,
            WorkspaceTodoModel.self, WorkspaceTodoGroupModel.self, ResourcePinModel.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = container.mainContext
        let canvas = CanvasModel(id: "board", workspaceId: "w")
        let node = makeNode("source", x: 0)
        let groups = [
            WorkspaceTodoGroupModel(id: "custom", workspaceId: "w", title: "Reading", sortIndex: 0),
            WorkspaceTodoGroupModel(id: "inbox", workspaceId: "w", title: "Default", sortIndex: 1)
        ]
        context.insert(canvas)
        context.insert(node)
        groups.forEach { context.insert($0) }
        try context.save()
        let selection = OrganizationSelection(canvas: canvas, nodes: [node])
        let proposal = OrganizationProposal(summary: "", groups: [], tasks: [
            OrganizationTask(title: "First", details: "", sourceCardIDs: [node.id]),
            OrganizationTask(title: "Second", details: "", sourceCardIDs: [node.id])
        ])
        let request = selection.request(intent: .extractTasks)
        let taskID = try XCTUnwrap(OrganizationApplyService.apply(
            proposal, request: request, selection: selection, canvas: canvas, context: context, undoManager: nil
        ))
        let rows = try context.fetch(FetchDescriptor<WorkspaceTodoModel>(sortBy: [SortDescriptor(\.sortIndex)]))
        XCTAssertEqual(rows.first?.id, taskID)
        let projection = TodoBoardProjection(groups: groups, todos: rows, resources: [],
            selectedID: "custom", defaultID: "inbox", showsDone: false, targetTaskID: taskID)
        XCTAssertEqual(projection.groups.selected?.id, "inbox")
        XCTAssertEqual(projection.open.first?.title, "First")

        var deliveries: [String] = []
        func board(open: Bool, rows: [WorkspaceTodoModel]) -> some View {
            WorkspaceTodoBoardView(
                workspaceId: "w", resources: [], todos: rows, groups: groups,
                isOpen: .constant(open), isDoneColumnOpen: .constant(false),
                onStatus: { _ in }, initialTaskID: taskID,
                onInitialTaskHandled: { deliveries.append($0) }
            )
            .frame(width: 740, height: 300)
            .modelContainer(container)
        }
        let host = NSHostingView(rootView: board(open: false, rows: rows))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 740, height: 300),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        func update(open: Bool, rows: [WorkspaceTodoModel]) async throws {
            host.rootView = board(open: open, rows: rows)
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(50))
        }
        try await update(open: false, rows: rows)
        try await update(open: true, rows: [])
        XCTAssertTrue(deliveries.isEmpty)
        try await update(open: true, rows: rows)
        XCTAssertEqual(deliveries, [taskID])
        try await update(open: false, rows: rows)
        try await update(open: true, rows: rows)
        XCTAssertEqual(deliveries, [taskID])

        node.title = "Changed after preview"
        try context.save()
        XCTAssertThrowsError(try OrganizationApplyService.apply(
            proposal, request: request, selection: selection, canvas: canvas, context: context, undoManager: nil
        ))
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<WorkspaceTodoModel>()), 2)
    }

    private func makeNode(_ id: String, x: Double) -> CanvasNodeModel {
        CanvasNodeModel(id: id, canvasId: "board", title: id, nodeType: .note, x: x, y: 10)
    }
}

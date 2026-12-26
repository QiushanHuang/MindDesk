import AppKit
import MindDeskCore
import Observation
import SwiftData
import SwiftUI
import XCTest
@testable import MindDesk

@MainActor
final class CanvasBridgeEditingTests: XCTestCase {
    private func fixture(_ document: WorkweftCanvasDocument,
                         receipt: (WorkweftBridgeUndoReceipt) -> Void = { _ in }) throws -> (ModelContext, CanvasModel, [CanvasNodeModel]) {
        let container = try ModelContainer(for: WorkspaceModel.self, CanvasModel.self,
            CanvasNodeModel.self, CanvasEdgeModel.self, ResourcePinModel.self, SnippetModel.self,
            WorkspaceTodoModel.self, WorkspaceTodoGroupModel.self, FinderAliasRecordModel.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        // A separately created context keeps its in-memory container alive
        // after this factory returns.
        let context = ModelContext(container)
        context.autosaveEnabled = false
        context.insert(WorkspaceModel(id: "w", title: "Synthetic workspace"))
        try context.save()
        let package = WorkweftBridgePackage(pairId: "pair", projectId: "project", document: document)
        let preview = try WorkweftBridgeService.preview(
            data: JSONEncoder().encode(package), workspaceID: "w", context: context)
        receipt(try WorkweftBridgeService.apply(preview: preview, context: context))
        let canvas = try XCTUnwrap(context.fetch(FetchDescriptor<CanvasModel>()).first)
        let nodes = try context.fetch(FetchDescriptor<CanvasNodeModel>(sortBy: [SortDescriptor(\.x)]))
        return (context, canvas, nodes)
    }

    private func export(_ canvas: CanvasModel, _ context: ModelContext) throws -> WorkweftCanvasDocument {
        let data = try WorkweftBridgeService.export(canvasID: canvas.id, context: context)
        let package = try JSONDecoder().decode(WorkweftBridgePackage.self, from: data)
        try package.validate()
        let preview = try WorkweftBridgeService.preview(data: data, workspaceID: "w", context: context)
        XCTAssertTrue(preview.merge.unresolved.isEmpty)
        return package.document
    }

    func testBoundsPreserveRelativePositionsSmallImportedCardsAndOrdinaryZoom() throws {
        let plain = CanvasEditingBounds(paired: false)
        let paired = CanvasEditingBounds(paired: true)
        XCTAssertEqual(plain.zoom, 0.12...2.4)
        XCTAssertEqual(paired.zoom, 0.15...3)
        XCTAssertEqual(paired.size(width: 5000, height: 5000), CanvasNodeSize(width: 2000, height: 1600))
        XCTAssertEqual(plain.size(width: 5000, height: 5000), CanvasNodeSize(width: 5000, height: 5000))
        let starts = [
            "a": CanvasNodeDragStart(x: 999_990, y: -999_940, parentNodeId: nil),
            "b": CanvasNodeDragStart(x: 999_950, y: -999_960, parentNodeId: nil)
        ]
        let delta = CGSize(width: 200, height: -500)
        XCTAssertEqual(paired.translation(delta, starts: starts), CGSize(width: 10, height: -40))
        XCTAssertEqual(plain.translation(delta, starts: starts), delta)
        XCTAssertEqual(paired.position(-1_000_500), -1_000_000)
        let node = CanvasNodeModel(canvasId: "c", title: "Small", nodeType: .note,
            x: 0, y: 0, width: 160, height: 100)
        let cache = CanvasWorldDerivedCache()
        let ordinary = cache.state(nodes: [node], resources: [], snippets: [], edges: [])
        let shared = cache.state(nodes: [node], resources: [], snippets: [], edges: [], isPaired: true)
        XCTAssertEqual(ordinary.snapshot.committedRects.first?.height, 140)
        XCTAssertEqual(shared.snapshot.committedRects.first?.height, 100)
        XCTAssertEqual(shared.snapshot.committedRects.first?.width, 160)
        XCTAssertNotEqual(ordinary.generation, shared.generation)
        for (input, expected) in [(0.01, 0.15), (3.7, 3)] {
            let result = try XCTUnwrap(CanvasViewportPersistencePolicy.centeredZoom(
                to: input, from: 1, viewportX: 0, viewportY: 0,
                surface: .init(width: 800, height: 600), zoomRange: paired.zoom))
            XCTAssertEqual(result.zoom, expected)
        }
    }

    func testExactPairedLinkKeepsTheSavedViewportUntilAnExplicitZoomCommand() async throws {
        let saved = WorkweftCanvasViewport(x: 47, y: -87, zoom: 3)
        let (context, canvas, nodes) = try fixture(.init(viewport: saved, nodes: [
            .init(id: "frame", kind: "group", width: 2_000, height: 1_600, title: "Large frame")
        ]))
        let before = try WorkweftBridgeService.export(canvasID: canvas.id, context: context)
        let timestamp = canvas.updatedAt
        let pairing = canvas.workweftBridgeState
        let controller = WorkspaceWindowScopeController()
        let focus = controller.focus(workspaceID: canvas.workspaceId)
        guard case let .bound(scope) = controller.bind(.unique(canvasID: canvas.id), for: focus) else {
            return XCTFail("Expected a bound canvas")
        }
        let request = try WorkweftNavigation(url: XCTUnwrap(URL(
            string: "minddesk://workweft?pair=pair&project=project&workspace=w&node=frame")))
        let target = try WorkweftBridgeService.navigationTarget(request, context: context)
        let id = try XCTUnwrap(target.nodeID)
        XCTAssertEqual(target.canvasID, canvas.id)
        XCTAssertEqual(id, nodes.first?.id)
        let reader = WorkspaceCanvasNodeOwnershipReader.live(container: context.container)
        XCTAssertEqual(try reader.resolve(nodeID: id, scope: scope), .readyOwned)
        var statuses: [String] = []
        controller.claimCanvasNodeTarget(.init(requestID: UUID(), workspaceID: canvas.workspaceId,
            canvasID: canvas.id, nodeID: id))
        let view = WorkspaceCanvasView(
            workspaceWindowScopeController: controller, canvasScope: scope,
            nodeOwnershipReader: reader, canvas: canvas, resources: [],
            allResources: [], workspaces: [], snippets: [], todos: [], todoGroups: [],
            nodes: nodes, edges: [], openTodoPanelRequest: nil, onOpenTodoPanelRequestHandled: { _ in },
            onStatus: { statuses.append($0) }, onInspect: { _ in }, onOpenWorkspace: { _ in }
        )
        let suite = "MindDesk.PairedFitTest." + UUID().uuidString
        let settings = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { settings.removePersistentDomain(forName: suite) }
        let host = NSHostingView(rootView: view.modelContext(context).defaultAppStorage(settings)
            .frame(width: 600, height: 440))
        let window = NSWindow(contentRect: .init(x: 0, y: 0, width: 600, height: 440),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(150))
        host.layoutSubtreeIfNeeded()
        XCTAssertNil(controller.activeCanvasNodeTarget)
        XCTAssertEqual(statuses.filter { $0 == "Opened card" }.count, 1)
        XCTAssertEqual(canvas.updatedAt, timestamp)
        XCTAssertEqual(canvas.workweftBridgeState, pairing)
        XCTAssertEqual(canvas.zoom, saved.zoom)
        XCTAssertEqual(canvas.viewportX, saved.x)
        XCTAssertEqual(canvas.viewportY, saved.y)
        XCTAssertFalse(context.hasChanges)
        XCTAssertEqual(try WorkweftBridgeService.export(canvasID: canvas.id, context: context), before)

        func command(_ key: String, code: UInt16) async throws {
            let event = try XCTUnwrap(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: .command,
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: code
            ))
            XCTAssertTrue(window.performKeyEquivalent(with: event))
            try await Task.sleep(for: .milliseconds(50))
            host.layoutSubtreeIfNeeded()
        }
        // Start Link only works with the exact target selected. It does not
        // create a link until the user chooses a second card.
        try await command("l", code: 37)
        XCTAssertTrue(statuses.contains { $0.contains("Large frame") })
        XCTAssertEqual(canvas.updatedAt, timestamp)
        // The displayed fit is 0.15, not the stored 3.0. The first user zoom
        // must start from that fit and preserve the frame's world-space center.
        try await command("+", code: 24)
        XCTAssertEqual(canvas.zoom, 0.185, accuracy: 0.0001)
        XCTAssertEqual(canvas.viewportX + 1_000 * canvas.zoom, (600 - CanvasSideRailLayout.leftRailWidth - 12) / 2, accuracy: 1)
        XCTAssertEqual(canvas.viewportY + 800 * canvas.zoom, 220, accuracy: 1)
        XCTAssertNotEqual(canvas.updatedAt, timestamp)
        // Reopening the same target must not save. A subsequent zoom to the
        // already stored value still has to dismiss the temporary fit.
        let zoomedAt = canvas.updatedAt
        controller.claimCanvasNodeTarget(workspaceID: canvas.workspaceId, canvasID: canvas.id, nodeID: id)
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(statuses.filter { $0 == "Opened card" }.count, 2)
        XCTAssertEqual(canvas.updatedAt, zoomedAt)
        try await command("+", code: 24)
        try await command("-", code: 27)
        XCTAssertEqual(canvas.zoom, WorkweftCanvasLimits.zoom.lowerBound)
        XCTAssertEqual(try export(canvas, context).viewport.zoom, 0.15)
    }

    func testCameraReplacementDoesNotReplayOldGesturesOrCancelCardUpdates() throws {
        let driver = CanvasInteractionFrameDriver(automaticallySchedulesDisplayLink: false)
        var events: [String] = []
        driver.submitLatest(channel: .viewport) { events.append("pan") }
        driver.submitLatest(channel: .magnify) { events.append("pinch") }
        driver.submitLatest(channel: .nodeDrag) { events.append("card") }
        driver.submitScroll(.init(deltaY: 3, location: .init(x: 20, y: 15))) { _ in events.append("scroll") }
        driver.scheduleDebouncedCommit(delayNanos: 500_000_000) { events.append("save") }
        let old = try XCTUnwrap(driver.pendingDebouncedCommitGenerationForTesting)
        driver.cancelViewportUpdates()
        driver.fireForTesting()
        driver.fireDebouncedCommitForTesting(generation: old)
        driver.flushDebouncedCommit()
        XCTAssertEqual(events, ["card"])
        driver.submitScroll(.init(deltaY: 2, location: .init(x: 0, y: 0))) { sample in
            XCTAssertEqual(sample.deltaY, 2)
            events.append("new")
        }
        driver.fireForTesting()
        XCTAssertEqual(events, ["card", "new"])
    }

    func testOrdinaryCanvasStillPersistsItsFitWhenOpeningACard() async throws {
        let context = ModelContext(try ModelContainer(for: CanvasModel.self, CanvasNodeModel.self,
            CanvasEdgeModel.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true)))
        context.autosaveEnabled = false
        let canvas = CanvasModel(workspaceId: "ordinary", zoom: 1, animationsEnabled: false)
        let node = CanvasNodeModel(canvasId: canvas.id, title: "Large card", nodeType: .note,
            x: 2_000, y: 1_500, width: 3_500, height: 1_600)
        context.insert(canvas)
        context.insert(node)
        try context.save()
        let controller = WorkspaceWindowScopeController()
        let focus = controller.focus(workspaceID: canvas.workspaceId)
        guard case let .bound(scope) = controller.bind(.unique(canvasID: canvas.id), for: focus) else {
            return XCTFail("Expected a bound canvas")
        }
        controller.claimCanvasNodeTarget(workspaceID: canvas.workspaceId, canvasID: canvas.id, nodeID: node.id)
        let view = WorkspaceCanvasView(
            workspaceWindowScopeController: controller, canvasScope: scope,
            nodeOwnershipReader: .live(container: context.container), canvas: canvas, resources: [],
            allResources: [], workspaces: [], snippets: [], todos: [], todoGroups: [],
            nodes: [node], edges: [], openTodoPanelRequest: nil, onOpenTodoPanelRequestHandled: { _ in },
            onStatus: { _ in }, onInspect: { _ in }, onOpenWorkspace: { _ in }
        )
        let suite = "MindDesk.OrdinaryFitTest." + UUID().uuidString
        let settings = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { settings.removePersistentDomain(forName: suite) }
        let host = NSHostingView(rootView: view.modelContext(context).defaultAppStorage(settings)
            .frame(width: 600, height: 440))
        let window = NSWindow(contentRect: .init(x: 0, y: 0, width: 600, height: 440),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(150))
        host.layoutSubtreeIfNeeded()
        XCTAssertNil(controller.activeCanvasNodeTarget)
        try withExtendedLifetime(ModelContext(context.container)) { verification in
            let persisted = try XCTUnwrap(verification.fetch(FetchDescriptor<CanvasModel>()).first)
            XCTAssertEqual(persisted.zoom, CanvasZoomBaseline.minimumZoom)
            XCTAssertEqual(persisted.viewportX + 3_750 * persisted.zoom,
                (600 - CanvasSideRailLayout.leftRailWidth - 12) / 2, accuracy: 1)
        }
    }

    func testClosingAnExactPairedLinkPreservesImportUndoAndShowsTheDistantCard() async throws {
        var receipt: WorkweftBridgeUndoReceipt?
        let (context, canvas, _) = try fixture(.init(viewport: .init(x: 31, y: 24, zoom: 1), nodes: [
            .init(id: "target", kind: "note", x: 900_000, y: -840_000, title: "Distant linked note")
        ]), receipt: { receipt = $0 })
        let workspace = try XCTUnwrap(context.fetch(FetchDescriptor<WorkspaceModel>()).first)
        let request = try WorkweftNavigation(url: XCTUnwrap(URL(
            string: "minddesk://workweft?pair=pair&project=project&workspace=w&node=target")))
        let target = try WorkweftBridgeService.navigationTarget(request, context: context)
        let timestamp = canvas.updatedAt
        let suite = "MindDesk.ExactPairedLink." + UUID().uuidString
        let settings = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { settings.removePersistentDomain(forName: suite) }
        let view = WorkweftBridgeSheet(workspace: workspace, navigationTarget: target)
            .modelContext(context).defaultAppStorage(settings)
            .frame(width: 1_000, height: 680)
        let host = NSHostingView(rootView: view)
        let window = NSWindow(contentRect: .init(x: 0, y: 0, width: 1_000, height: 680),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(300))
        host.layoutSubtreeIfNeeded()
        func showsTitle(_ item: NSView) -> Bool {
            if item.accessibilityLabel() == "Distant linked note" {
                return host.bounds.contains(item.convert(item.bounds, to: host).origin)
            }
            return item.subviews.contains { showsTitle($0) }
        }
        XCTAssertTrue(showsTitle(host), "The selected far-off card must actually be in the window.")
        window.contentView = nil
        window.close()
        try await Task.sleep(for: .milliseconds(80))
        XCTAssertFalse(context.hasChanges)
        XCTAssertEqual(canvas.updatedAt, timestamp)
        try WorkweftBridgeService.undo(receipt: XCTUnwrap(receipt), context: context)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<CanvasModel>()), 0)
    }

    func testPairedTextRetainsOversizedUnicodeDraftAndSavesCorrectionWithoutTruncating() throws {
        let (context, canvas, nodes) = try fixture(.init(nodes: [
            .init(id: "note", kind: "note", title: "Before", body: "Original")
        ]))
        let node = try XCTUnwrap(nodes.first)
        let draft = PairedCardDraft(node)
        var text = PairedCardText(title: String(repeating: "e\u{301}", count: 81), body: "New")
        XCTAssertEqual(text.title.count, 81)
        XCTAssertEqual(text.title.unicodeScalars.count, 162)
        XCTAssertThrowsError(try CanvasBridgeEditing.saveText(text, draft: draft, node: node, canvas: canvas, context: context))
        XCTAssertEqual(node.title, "Before")
        XCTAssertEqual(text.title.unicodeScalars.count, 162)
        text.title = ""
        XCTAssertNotNil(text.validationMessage)
        text.title = String(repeating: "e\u{301}", count: 80)
        text.body = String(repeating: "字", count: 10_001)
        XCTAssertThrowsError(try CanvasBridgeEditing.saveText(text, draft: draft, node: node, canvas: canvas, context: context))
        XCTAssertEqual(node.body, "Original")
        XCTAssertFalse(context.hasChanges)
        text.body.removeLast()
        XCTAssertNil(try CanvasBridgeEditing.saveText(text, draft: draft, node: node, canvas: canvas, context: context))
        let record = try XCTUnwrap(export(canvas, context).nodes.first)
        XCTAssertEqual(record.title.unicodeScalars.count, 160)
        XCTAssertEqual(record.body, text.body)
        XCTAssertThrowsError(try CanvasBridgeEditing.saveText(draft.original, draft: draft,
            node: node, canvas: canvas, context: context), "An old sheet cannot overwrite a newer edit.")
    }

    func testLockedOrLinkedCardsCannotWriteEvenWhenLockChangesAfterOpening() throws {
        let (context, canvas, nodes) = try fixture(.init(nodes: [
            .init(id: "note", kind: "note", title: "Note"),
            .init(id: "frame", kind: "group", x: 10, title: "Group"),
            .init(id: "task:t", kind: "task", refID: "t", x: 20)
        ]))
        for node in nodes {
            let draft = PairedCardDraft(node)
            if node.objectType == nil { node.locked = true }
            try context.save()
            XCTAssertNotNil(PairedCardDraft(node).readOnlyReason)
            XCTAssertThrowsError(try CanvasBridgeEditing.saveText(.init(title: "Overwrite", body: "No"),
                draft: draft, node: node, canvas: canvas, context: context))
            XCTAssertFalse(CanvasResourceCardNotePolicy.applyNoteChange("No", node: node, resource: nil))
            if node.locked {
                let color = node.accentColorRaw
                XCTAssertFalse(CanvasLockedNodeMutationPolicy.applyColor("#ABAABB", to: node))
                XCTAssertEqual(node.accentColorRaw, color)
            }
            XCTAssertEqual(node.title, draft.original.title)
            XCTAssertEqual(node.body, draft.original.body)
        }
        XCTAssertFalse(CanvasNoteCardEditingPolicy.canRenameTitle(nodeType: .note, isLocked: true))
        XCTAssertFalse(CanvasNoteCardEditingPolicy.canEditBody(nodeType: .note, rendersDetails: true, isLocked: true))
        XCTAssertTrue(CanvasLockedNodeMutationPolicy.allowsSelection(isLocked: true))
        XCTAssertTrue(CanvasLockedNodeMutationPolicy.allowsInspection(isLocked: true))
        XCTAssertNoThrow(try export(canvas, context))
    }

    func testLinkLabelIsCheckedBeforeInsertionAndTheMaximumRoundTrips() throws {
        let (context, canvas, nodes) = try fixture(.init(nodes: [
            .init(id: "a", kind: "note", title: "A"),
            .init(id: "b", kind: "note", x: 300, title: "B")
        ]))
        let link = CanvasEdgeModel(canvasId: canvas.id, sourceNodeId: nodes[0].id,
            targetNodeId: nodes[1].id, label: String(repeating: "e\u{301}", count: 81))
        XCTAssertThrowsError(try CanvasBridgeEditing.insert(link, canvas: canvas, context: context))
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<CanvasEdgeModel>()), 0)
        XCTAssertFalse(context.hasChanges)
        link.label.removeLast()
        try CanvasBridgeEditing.insert(link, canvas: canvas, context: context)
        XCTAssertEqual(try export(canvas, context).edges.first?.label.unicodeScalars.count, 160)
    }

    func testPendingGraphIncludesHiddenCardsAndEnforcesTotalEncodedSize() throws {
        let rows = (0..<28).map { index in
            WorkweftCanvasNode(id: "n\(index)", kind: "note", x: Double(index),
                hidden: index != 0, title: "A", body: String(repeating: "中", count: 8_800))
        }
        let (context, canvas, nodes) = try fixture(.init(nodes: rows))
        XCTAssertEqual(nodes.count, 1)
        let visible = try XCTUnwrap(nodes.first)
        let originalDate = visible.updatedAt
        let draft = PairedCardDraft(visible)
        @MainActor final class ObservedEdit { var changed = false }
        let edit = ObservedEdit()
        withObservationTracking {
            _ = (visible.title, visible.body, visible.updatedAt)
        } onChange: {
            MainActor.assumeIsolated { edit.changed = true }
        }
        let large = PairedCardText(title: "Okay", body: String(repeating: "🎯", count: 10_000))
        XCTAssertNil(large.validationMessage)
        XCTAssertThrowsError(try CanvasBridgeEditing.saveText(large, draft: draft,
            node: visible, canvas: canvas, context: context))
        XCTAssertEqual(visible.title, "A")
        XCTAssertEqual(visible.body, rows[0].body)
        XCTAssertEqual(visible.updatedAt, originalDate)
        XCTAssertFalse(edit.changed, "A rejected draft must never reach observers of the live card.")
        XCTAssertFalse(context.hasChanges)
        let extra = CanvasNodeModel(canvasId: canvas.id, title: large.title, body: large.body, nodeType: .note,
            x: 100, y: 150, width: 240, height: 180)
        XCTAssertThrowsError(try CanvasBridgeEditing.insert(extra, canvas: canvas, context: context))
        XCTAssertFalse(context.hasChanges)
        XCTAssertEqual(try export(canvas, context).nodes.count, 28)

        let corrected = PairedCardText(title: "Corrected", body: "Shorter note")
        XCTAssertNil(try CanvasBridgeEditing.saveText(corrected, draft: draft,
            node: visible, canvas: canvas, context: context))
        XCTAssertTrue(edit.changed)
        XCTAssertEqual(visible.title, corrected.title)
        XCTAssertEqual(visible.body, corrected.body)
        XCTAssertFalse(context.hasChanges)
        let record = try XCTUnwrap(export(canvas, context).nodes.first { $0.id == "n0" })
        XCTAssertEqual(record.title, corrected.title)
        XCTAssertEqual(record.body, corrected.body)
    }

    func testLegacyFieldsCanBeRepairedOneAtATimeAndDirtyContextIsPreserved() throws {
        let (context, canvas, nodes) = try fixture(.init(nodes: [
            .init(id: "note", kind: "note", title: "Before"),
            .init(id: "group", kind: "group", x: 50, title: "Before")
        ]))
        canvas.zoom = 0.12
        nodes[0].title = ""
        nodes[1].body = String(repeating: "A", count: 10_001)
        try context.save()
        XCTAssertThrowsError(try WorkweftBridgeService.export(canvasID: canvas.id, context: context))
        for node in nodes {
            let result = try CanvasBridgeEditing.saveText(.init(title: "Fixed", body: "Valid"),
                draft: PairedCardDraft(node), node: node, canvas: canvas, context: context)
            XCTAssertNotNil(result)
        }
        canvas.zoom = 0.15
        XCTAssertNil(try CanvasBridgeEditing.save(canvas, context: context, allowingRepair: true))
        XCTAssertEqual(try export(canvas, context).nodes.map(\.title), ["Fixed", "Fixed"])
        let workspace = try XCTUnwrap(context.fetch(FetchDescriptor<WorkspaceModel>()).first)
        workspace.title = "Unsaved change"
        let newCard = CanvasNodeModel(canvasId: canvas.id, title: "New", nodeType: .note, x: 5, y: 5)
        XCTAssertThrowsError(try CanvasBridgeEditing.insert(newCard, canvas: canvas, context: context))
        XCTAssertEqual(workspace.title, "Unsaved change")
        XCTAssertTrue(context.hasChanges)
    }

    func testOrdinaryCanvasKeepsItsLongTextAndExistingSizingRules() throws {
        let context = ModelContext(try ModelContainer(for: CanvasModel.self, CanvasNodeModel.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)))
        let canvas = CanvasModel(workspaceId: "w", zoom: 0.12)
        context.insert(canvas)
        let local = CanvasNodeModel(canvasId: canvas.id, title: String(repeating: "X", count: 170),
            body: String(repeating: "字", count: 10_100), nodeType: .note,
            x: 1_000_005, y: 10, width: 3_000, height: 2_000)
        try CanvasBridgeEditing.insert(local, canvas: canvas, context: context)
        XCTAssertEqual(local.body.count, 10_100)
        XCTAssertEqual(local.width, 3_000)
        XCTAssertEqual(canvas.zoom, 0.12)
    }
}

import AppKit
import Darwin
import MindDeskCore
import SwiftData
import SwiftUI
import XCTest
@testable import MindDesk

/// Opt-in, in-memory comparison using the real canvas. Reports CPU work, not FPS or power.
/// MINDDESK_CANVAS_PROFILE=1 swift test -c release --filter CanvasPerformanceProbeTests
@MainActor
final class CanvasPerformanceProbeTests: XCTestCase {
    func testOffscreenCameraSweepAndGeometryCacheChurn() async throws {
        guard ProcessInfo.processInfo.environment["MINDDESK_CANVAS_PROFILE"] == "1" else {
            throw XCTSkip("Opt-in canvas CPU measurements")
        }
        let container = try ModelContainer(
            for: WorkspaceModel.self, ResourcePinModel.self, SnippetModel.self,
            WorkspaceTodoModel.self, WorkspaceTodoGroupModel.self,
            CanvasModel.self, CanvasNodeModel.self, CanvasEdgeModel.self, FinderAliasRecordModel.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let workspace = WorkspaceModel(id: "demo", title: "Camera probe")
        let canvas = CanvasModel(id: "c", workspaceId: workspace.id, animationsEnabled: false)
        let nodes = (0..<1_000).map { index in
            CanvasNodeModel(
                id: "node-\(index)", canvasId: canvas.id, title: "Note \(index)", body: "Anchor \(index)",
                nodeType: .note, x: 64 + Double(index % 40) * 500,
                y: 50 + Double(index / 40) * 400, width: 240, height: 180
            )
        }
        let edges = (1..<nodes.count).compactMap { index -> CanvasEdgeModel? in
            guard !index.isMultiple(of: 40) else { return nil }
            return CanvasEdgeModel(id: "edge-\(index)", canvasId: canvas.id,
                sourceNodeId: nodes[index - 1].id, targetNodeId: nodes[index].id)
        }
        let context = container.mainContext
        context.autosaveEnabled = false
        context.insert(workspace)
        context.insert(canvas)
        nodes.forEach { context.insert($0) }
        edges.forEach { context.insert($0) }
        try context.save()
        let suiteName = "MindDesk.CameraProbe." + UUID().uuidString
        let settings = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { settings.removePersistentDomain(forName: suiteName) }
        let controller = WorkspaceWindowScopeController()
        let focus = controller.focus(workspaceID: workspace.id)
        guard case let .bound(scope) = controller.bind(.unique(canvasID: canvas.id), for: focus) else {
            return XCTFail("Expected an isolated canvas")
        }
        let view = WorkspaceCanvasView(
            workspaceWindowScopeController: controller, canvasScope: scope,
            nodeOwnershipReader: .live(container: container), canvas: canvas, resources: [],
            allResources: [], workspaces: [workspace], snippets: [], todos: [], todoGroups: [],
            nodes: nodes, edges: edges, openTodoPanelRequest: nil, onOpenTodoPanelRequestHandled: { _ in },
            onStatus: { _ in }, onInspect: { _ in }, onOpenWorkspace: { _ in }
        )
        let size = CGSize(width: 1100, height: 740)
        let host = NSHostingView(rootView: view.modelContainer(container)
            .defaultAppStorage(settings).frame(width: size.width, height: size.height))
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: size),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView = host
        host.setFrameSize(size)
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(250))
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        func draw(_ offset: Double, capture: Bool = true) {
            canvas.viewportX = offset
            host.layoutSubtreeIfNeeded()
            if capture { host.cacheDisplay(in: host.bounds, to: bitmap) }
        }
        func findAnchor(_ view: NSView) -> NSTextView? {
            if let text = view as? NSTextView, text.string == "Anchor 0" { return text }
            for child in view.subviews {
                if let result = findAnchor(child) { return result }
            }
            return nil
        }
        draw(0)
        let initialPosition = try XCTUnwrap(findAnchor(host)).convert(.zero as CGPoint, to: host)
        // Time layout separately from forced bitmap capture. The latter includes
        // AppKit's software rasterization and cannot be interpreted as screen FPS.
        for capture in [false, true] {
            let frameCount = 24
            for run in 1...3 {
                let started = clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID)
                for frame in 1...frameCount {
                    autoreleasepool { draw(Double(frame * 4), capture: capture) }
                }
                let cpu = Double(clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID) - started) / 1_000_000
                let endPosition = try XCTUnwrap(findAnchor(host)).convert(.zero as CGPoint, to: host)
                XCTAssertEqual(endPosition.x - initialPosition.x, Double(frameCount * 4), accuracy: 1)
                var usage = rusage()
                getrusage(RUSAGE_SELF, &usage)
                print("CANVAS_CAMERA capture=\(capture) run=\(run) frames=\(frameCount) cards=\(nodes.count) edges=\(edges.count) processCPUms=\(cpu) peakRSSbytes=\(usage.ru_maxrss)")
                draw(0)
            }
        }

        let key = CanvasEdgeGeometryCache.Key(
            source: CanvasFrameRect(id: "a", x: 0, y: 0, width: 100, height: 100),
            target: CanvasFrameRect(id: "b", x: 300, y: 0, width: 100, height: 100),
            control: nil, obstacles: [], targetClearance: 4, routingClearance: 2,
            usesObstacleRouting: false, style: "default", sourceArrow: "none", targetArrow: "arrow"
        )
        let identifiers = (0..<4_096).map { "e-\($0)" }
        for run in 1...3 {
            let cache = CanvasEdgeGeometryCache()
            let started = clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID)
            for id in identifiers {
                _ = cache.segment(id: id, key: key) {
                    CanvasEdgeSegment(id: id, start: .zero, end: CGPoint(x: 100, y: 0),
                        startDirection: .zero, endDirection: .zero, control: nil, routePoints: [],
                        isControlPointLocked: false, sourceArrowRaw: "none", targetArrowRaw: "arrow")
                }
            }
            let cpu = Double(clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID) - started) / 1_000_000
            XCTAssertEqual(cache.buildCount, identifiers.count)
            print("CANVAS_CACHE run=\(run) admissions=\(cache.buildCount) processCPUms=\(cpu)")
        }
    }
}

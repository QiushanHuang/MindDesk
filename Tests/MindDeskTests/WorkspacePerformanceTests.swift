import Darwin
import Foundation
import MindDeskCore
import XCTest
@testable import MindDesk

/// Opt in with MINDDESK_BENCHMARKS=1 and run in Release. No files or user records are opened.
@MainActor
final class WorkspacePerformanceTests: XCTestCase {
    func testNavigationWorkloads() async throws {
        guard ProcessInfo.processInfo.environment["MINDDESK_BENCHMARKS"] == "1" else {
            throw XCTSkip("Opt-in navigation benchmarks")
        }
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let resources = (0..<4096).map { i in
            let path = "/Demo/Library/Project \(i)/Reference \(i).pdf"
            return ResourcePinModel(
                id: "r\(i)", title: "Reference \(i)", targetType: i.isMultiple(of: 3) ? .folder : .file,
                displayPath: path, lastResolvedPath: path, scope: .global,
                sortIndex: i * 997 % 311, isPinned: i.isMultiple(of: 16), updatedAt: date
            )
        }
        benchmark("pins", expected: 512) {
            let projection = PinnedResourceProjection(resources)
            return projection.folders.count + projection.files.count + projection.all.count
        }
        let records = (0..<8192).map { i in
            QuickOpenRecord(
                id: "r\(i)", kind: i.isMultiple(of: 4) ? .snippet : .resource,
                title: i.isMultiple(of: 20) ? "Memory map \(i)" : "Research \(i)",
                subtitle: "/Demo/Project \(i)/Shared Reference \(i).pdf",
                relatedSearchTerms: i.isMultiple(of: 3) ? ["canvas card", "linked task"] : []
            )
        }
        let queries = ["m", "me", "mem", "memo", "memor", "memory", "memory m", "memory map"]
        benchmark("typing", expected: queries.count * 20) {
            var search = QuickOpenIndex.Session(records: records)
            return queries.reduce(into: 0) { count, query in
                count += search.results(for: query, limit: 20).count
            }
        }
        let workspace = WorkspaceModel(id: "demo", title: "Demo")
        let canvas = CanvasModel(id: "canvas", workspaceId: workspace.id)
        let nodes = (0..<12_000).map { i in
            CanvasNodeModel(id: "n\(i)", canvasId: canvas.id, title: "Note", nodeType: .note,
                            x: Double(i), y: 20, updatedAt: date)
        }
        let edges = (1..<nodes.count).map { i in
            CanvasEdgeModel(id: "e\(i)", canvasId: canvas.id, sourceNodeId: "n\(i-1)",
                            targetNodeId: "n\(i)", updatedAt: date)
        }
        benchmark("overview", expected: nodes.count) {
            let brief = WorkspaceReentryBriefMapper.brief(
                for: workspace, resources: resources, snippets: [], todos: [],
                canvases: [canvas], nodes: nodes, edges: edges, now: date
            )
            return brief.canvasSummary.cardCount
        }
    }

    private func benchmark(_ label: String, expected: Int, operation: () -> Int) {
        XCTAssertEqual(operation(), expected)
        var elapsed = [Double]()
        var processor = [Double]()
        for _ in 0..<7 {
            let start = ProcessInfo.processInfo.systemUptime
            let ticks = clock()
            let count = autoreleasepool(invoking: operation)
            processor.append(Double(clock() - ticks) * 1000 / Double(CLOCKS_PER_SEC))
            elapsed.append((ProcessInfo.processInfo.systemUptime - start) * 1000)
            XCTAssertEqual(count, expected)
        }
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        print("MINDDESK_BENCH \(label) median_ms=\(elapsed.sorted()[3]) cpu_ms=\(processor.sorted()[3]) process_peak_bytes=\(usage.ru_maxrss) samples=\(elapsed)")
    }
}

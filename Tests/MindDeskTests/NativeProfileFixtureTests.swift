import Foundation
import MindDeskCore
import SwiftData
import XCTest
@testable import MindDesk

/// Produces a fresh, disposable Application Support root for native profiling. This
/// test never opens an existing store. Point a development build at a copy of the
/// printed directory with MINDDESK_APPLICATION_SUPPORT_DIR.
@MainActor
final class NativeProfileFixtureTests: XCTestCase {
    func testWriteSyntheticApplicationSupport() throws {
        guard ProcessInfo.processInfo.environment["MINDDESK_PREPARE_PROFILING_STORE"] == "1" else {
            throw XCTSkip("Opt-in fixture for native process measurements")
        }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("minddesk-synthetic-\(UUID().uuidString)")
        let layout = MindDeskStoreLayout(applicationSupportDirectory: root)
        try FileManager.default.createDirectory(at: layout.storeDirectory, withIntermediateDirectories: true)
        let schema = Schema([
            WorkspaceModel.self, ResourcePinModel.self, SnippetModel.self, WorkspaceTodoModel.self,
            WorkspaceTodoGroupModel.self, CanvasModel.self, CanvasNodeModel.self, CanvasEdgeModel.self, FinderAliasRecordModel.self
        ])
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, url: layout.storeURL))
        let context = ModelContext(container)
        context.autosaveEnabled = false
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let classes: [String] = ["Experiment map", "Reading notes", "Planning", "Archive", "Methods", "Drafts",
                                 "Large collection A", "Large collection B", "Large collection C", "Large collection D"]
        for (i, title) in classes.enumerated() {
            let workspace = WorkspaceModel(id: "w\(i)", title: title, updatedAt: date.addingTimeInterval(-Double(i)), sortIndex: i)
            let canvas = CanvasModel(id: "c\(i)", workspaceId: workspace.id, title: title, viewportX: 24, viewportY: 24,
                                     zoom: 0.65, animationsEnabled: true)
            context.insert(workspace)
            context.insert(canvas)
            let columns = i < 6 ? 3 : 40
            for j in 0..<(i < 6 ? 9 : 2000) {
                let x = Double(j % columns) * 292
                let y = Double(j / columns) * 225
                let node = CanvasNodeModel(id: "n\(i)-\(j)", canvasId: canvas.id, title: "Note \(j + 1)",
                    body: "Synthetic observation \(j)", nodeType: .note, x: x, y: y, width: 220, height: 160)
                context.insert(node)
                if j % columns != 0 {
                    let edge = CanvasEdgeModel(id: "e\(i)-\(j)", canvasId: canvas.id, sourceNodeId: "n\(i)-\(j-1)",
                                               targetNodeId: node.id, animated: true)
                    context.insert(edge)
                }
            }
            try context.save()
        }
        for i in 0..<1024 {
            let path = "/Demo/References/Source \(i).pdf"
            context.insert(ResourcePinModel(id: "r\(i)", title: "Source \(i)", targetType: .file,
                displayPath: path, lastResolvedPath: path, scope: .global, sortIndex: (i * 997) % 73,
                isPinned: i < 16, status: .unavailable, updatedAt: date))
        }
        try context.save()
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<CanvasNodeModel>()), 8054)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<CanvasEdgeModel>()), 7836)
        print("MINDDESK_SYNTHETIC_STORE \(root.path)")
    }
}

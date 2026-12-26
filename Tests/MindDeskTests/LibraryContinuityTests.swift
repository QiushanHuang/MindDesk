import Foundation
import MindDeskCore
import SwiftData
import XCTest
@testable import MindDesk

@MainActor
final class LibraryContinuityTests: XCTestCase {
    func testUsedByIncludesLinkedTasksAndCommandDirectoriesWithoutCanvasCards() throws {
        let workspaces = [WorkspaceLibraryRecord(id: "a", title: "Alpha"), .init(id: "b", title: "Beta")]
        let records = [ResourceLibraryRecord(id: "shared", targetType: "folder", title: "Shared",
            originalName: "Shared", customName: "", displayPath: "/Demo/Shared", isPinned: true)]
        let tasks = [
            WorkspaceTodoModel(workspaceId: "a", title: "Task", linkedResourceId: "shared"),
            WorkspaceTodoModel(workspaceId: "deleted", title: "Stale", linkedResourceId: "shared")
        ]
        let snippet = SnippetModel(workspaceId: "b", title: "Task notes", kind: .command, body: "pwd",
                                   scope: .workspace, workingDirectoryRef: "shared")
        let links = WorkspaceResourceLinks.records(canvases: [], nodes: [], todos: tasks, snippets: [snippet])
        let filtered = GlobalResourceLibrary.displayRecords(
            resources: records, workspaces: workspaces, canvasUsages: links, workspaceFilterId: "b"
        )
        XCTAssertEqual(filtered.count, 1)
        XCTAssertEqual(filtered.first?.workspaceTitles, ["Alpha", "Beta"])
        XCTAssertFalse(filtered[0].workspaceIDs.contains("deleted"))
    }

    func testUsedByWithTwiceRegisteredPathKeepsTheSelectedWorkspacesMetadata() {
        let workspaces = [WorkspaceLibraryRecord(id: "a", title: "A"), .init(id: "b", title: "B")]
        let records = workspaces.map { item in
            ResourceLibraryRecord(id: item.id, targetType: "file", title: item.title,
                                  originalName: "Common", customName: item.title, displayPath: "/Demo/Common",
                                  isPinned: true, scope: "workspace", workspaceId: item.id)
        }
        for item in workspaces {
            let filtered = GlobalResourceLibrary.displayRecords(
                resources: records, workspaces: workspaces, workspaceFilterId: item.id
            )
            XCTAssertEqual(filtered.first?.resource.workspaceId, item.id)
            XCTAssertEqual(filtered.first?.resource.customName, item.title)
        }
    }

    func testMissingBookmarkAppearsInOverviewWithoutTryingToOpenTheFile() {
        let workspace = WorkspaceModel(id: "w", title: "Demo")
        let pin = ResourcePinModel(workspaceId: "w", title: "Source", targetType: .file, displayPath: "/Demo/File",
                                   lastResolvedPath: "/Demo/File", scope: .workspace)
        func brief() -> WorkspaceReentryBrief {
            WorkspaceReentryBriefMapper.brief(for: workspace, resources: [pin], snippets: [], todos: [],
                                              canvases: [], nodes: [], edges: [], now: .now)
        }
        XCTAssertEqual(brief().resourceIssueIds, [pin.id])
        XCTAssertEqual(WorkspaceOverviewItems(brief: brief(), todos: [], resources: [pin], snippets: []).resources.count, 1)
        pin.securityScopedBookmarkData = Data([1])
        XCTAssertTrue(brief().resourceIssueIds.isEmpty)
        pin.status = .staleAuthorization
        XCTAssertEqual(brief().resourceIssueIds, [pin.id])
    }

    func testAsyncManifestEncodingRoundTripsAndLeavesNoPartialResultOnFailure() async throws {
        let service = ImportExportService()
        let workspace = WorkspaceModel(id: "local", title: "资料库")
        let pin = ResourcePinModel(title: "Example", targetType: .file, displayPath: "/Demo/Example",
                                   lastResolvedPath: "/Demo/Example", securityScopedBookmarkData: Data([45, 99, 12]), scope: .global)
        let original = try service.makeManifest(workspaces: [workspace], resources: [pin], snippets: [], canvases: [],
            nodes: [], edges: [], aliases: [], todoGroups: [], todos: [])
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("demo.json")
        try await ContentView.writeManifest(original, to: url)
        let decoded = try service.decodeManifest(from: url)
        XCTAssertEqual(decoded.workspaces.first?.title, workspace.title)
        XCTAssertEqual(decoded.resources.first?.id, pin.id)
        let bytes = try Data(contentsOf: url)
        XCTAssertFalse(String(decoding: bytes, as: UTF8.self).contains("securityScopedBookmarkData"))
        do {
            try await ContentView.writeManifest(original, to: root.appendingPathComponent("missing/demo.json"))
            XCTFail("Missing directory must throw")
        } catch {
            XCTAssertEqual(try Data(contentsOf: url), bytes)
        }
    }
}

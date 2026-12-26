import Foundation
import XCTest
@testable import MindDesk

final class CommandDirectoryTests: XCTestCase {
    private func resource(_ id: String, owner: String? = nil, type: ResourceTargetType = .folder) -> ResourcePinModel {
        ResourcePinModel(id: id, workspaceId: owner, title: id, targetType: type, displayPath: "/Demo/\(id)",
                         lastResolvedPath: "/Demo/\(id)", scope: owner == nil ? .global : .workspace)
    }

    func testFolderPickerAndRunValidationAgreeWithManifestOwnership() throws {
        let shared = resource("shared")
        let local = resource("local", owner: "w1")
        let foreign = resource("other", owner: "w2")
        let unknown = resource("unknown", owner: "w1")
        unknown.scopeRaw = "future"
        let file = resource("file", type: .file)
        let resources = [shared, foreign, file, local, unknown]
        let global = CommandDirectoryPolicy(scope: .global, workspaceID: nil)
        XCTAssertEqual(global.folders(in: resources).map(\.id), ["shared"])
        XCTAssertThrowsError(try global.folder(for: local.id, in: resources))
        let scoped = CommandDirectoryPolicy(scope: .workspace, workspaceID: "w1")
        XCTAssertEqual(Set(scoped.folders(in: resources).map(\.id)), ["shared", "local"])
        XCTAssertTrue(try scoped.folder(for: local.id, in: resources) === local)
        XCTAssertTrue(try scoped.folder(for: shared.id, in: resources) === shared)
        for id in [foreign.id, unknown.id, file.id, "missing"] {
            XCTAssertThrowsError(try scoped.folder(for: id, in: resources))
        }
        XCTAssertNil(try scoped.folder(for: nil, in: resources))
        XCTAssertNil(try scoped.folder(for: " ", in: resources))
    }

    func testUnchangedCommandCanRunOnlyWithReviewedBodyScopeAndResolvedDirectory() {
        let snippet = SnippetModel(id: "s", workspaceId: "w", title: "List", kind: .command, body: "ls",
                                   scope: .workspace, workingDirectoryRef: "r")
        let request = CommandRunRequest(snippet: snippet, workingDirectory: "/Demo", action: .run)
        XCTAssertTrue(request.matches(snippet, directory: "/Demo"))
        XCTAssertFalse(request.matches(snippet, directory: "/Elsewhere"))
        snippet.body = "ls -la"
        XCTAssertEqual(request.body, "ls")
        XCTAssertFalse(request.matches(snippet, directory: "/Demo"))
        snippet.body = "ls"
        snippet.workingDirectoryRef = "new"
        XCTAssertFalse(request.matches(snippet, directory: "/Demo"))
        snippet.workingDirectoryRef = "r"
        snippet.workspaceId = "other"
        XCTAssertFalse(request.matches(snippet, directory: "/Demo"))
        snippet.workspaceId = "w"
        snippet.kindRaw = "prompt"
        XCTAssertFalse(request.matches(snippet, directory: "/Demo"))
    }

    func testRunAndPrefillBothReviewTheGuardedSingleLineShellInput() {
        let snippet = SnippetModel(title: "List", kind: .command, body: "pwd\nls", scope: .global)
        let prefill = CommandRunRequest(snippet: snippet, workingDirectory: "/Demo", action: .prefill)
        let run = CommandRunRequest(snippet: snippet, workingDirectory: "/Demo", action: .run)
        XCTAssertEqual(prefill.preview, "cd -- '/Demo' && builtin eval -- $'pwd\\nls'")
        XCTAssertEqual(run.preview, prefill.preview)
        XCTAssertFalse(prefill.preview.contains("\n"))
    }
}

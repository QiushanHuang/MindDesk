import AppKit
import MindDeskCore
import SwiftData
import XCTest
@testable import MindDesk

@MainActor
final class WorkbenchProjectionTests: XCTestCase {
    private func resource(_ id: String, type: ResourceTargetType = .file) -> ResourcePinModel {
        ResourcePinModel(id: id, title: id, targetType: type, displayPath: "/Demo/\(id)", lastResolvedPath: "/Demo/\(id)", scope: .global)
    }

    func testDraftIsNotPersistedUntilSaveAndKeepsUserText() throws {
        let store = try ModelContainer(for: WorkspaceModel.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = store.mainContext
        let existing = WorkspaceModel(title: "new workspace ", sortIndex: 7)
        context.insert(existing)
        try context.save()
        let draft = WorkspaceDraft(title: "  \n ", details: "  keep  \n")
        let next = draft.normalized(fallback: WorkspaceDraft.suggestedTitle(in: [existing]))
        XCTAssertEqual(next.title, "New Workspace 2")
        XCTAssertEqual(next.details, draft.details)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<WorkspaceModel>()), 1)
        XCTAssertFalse(context.hasChanges)
        let saved = try next.create(in: context, alongside: [existing])
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<WorkspaceModel>()), 2)
        XCTAssertEqual(saved.sortIndex, 8)
        XCTAssertEqual(WorkspaceDraft(title: "  项目 A \n").normalized(fallback: "fallback").title, "项目 A")
    }

    func testSidebarMovesOnlyWriteChangedPositionsAndDoNotReorderRecents() {
        let date = Date(timeIntervalSinceReferenceDate: 100)
        let a = WorkspaceModel(id: "a", title: "A", updatedAt: date, isPinned: true)
        let b = WorkspaceModel(id: "b", title: "B", updatedAt: date.addingTimeInterval(20))
        let c = WorkspaceModel(id: "c", title: "C", updatedAt: date.addingTimeInterval(10), sortIndex: 1)
        let items = [b, a, c]
        let order = HomeRecentWorkspacePresentationPolicy.orderedWorkspaces(items).map(\.id)
        let updated = items.map(\.updatedAt)
        XCTAssertEqual(WorkspaceSidebarProjection.ordered(items).map(\.id), ["a", "b", "c"])
        WorkspaceSidebarProjection.applyOrder(["a", "c", "b"], to: items)
        XCTAssertEqual(WorkspaceSidebarProjection.ordered(items).map(\.id), ["a", "c", "b"])
        XCTAssertEqual(items.map(\.updatedAt), updated)
        XCTAssertEqual(HomeRecentWorkspacePresentationPolicy.orderedWorkspaces(items).map(\.id), order)
    }

    func testPinnedResourcesUseOneCanonicalOrderForHomeAndBothSidebarSections() {
        let items = (0..<83).map { index in
            let pin = resource("r\(index)", type: index % 2 == 0 ? .file : .folder)
            pin.sortIndex = index % 7
            pin.updatedAt = Date(timeIntervalSinceReferenceDate: Double(index % 3))
            pin.isPinned = index % 3 != 0
            return pin
        }
        let sorted = ResourceListOrderingPolicy.ordered(items)
        let projected = PinnedResourceProjection(items)
        XCTAssertEqual(projected.all.map(\.id), sorted.filter(\.isPinned).map(\.id))
        XCTAssertEqual(projected.folders.map(\.id), sorted.filter { $0.isPinned && $0.targetType == .folder }.map(\.id))
        XCTAssertEqual(projected.files.map(\.id), sorted.filter { $0.isPinned && $0.targetType == .file }.map(\.id))
        XCTAssertTrue(PinnedResourceProjection([]).all.isEmpty)
    }

    func testWorkspaceVisibilityRejectsUnknownScopeEvenIfIDsMatch() {
        let pin = resource("r1")
        let snippet = SnippetModel(title: "Demo", kind: .prompt, body: "", scope: .global)
        for (scope, owner, expected) in [("global", nil, true), ("workspace", "a", true),
                                         ("workspace", "b", false), ("workspace", nil, false), ("bad", "a", false)] as [(String, String?, Bool)] {
            pin.scopeRaw = scope
            pin.workspaceId = owner
            snippet.scopeRaw = scope
            snippet.workspaceId = owner
            XCTAssertEqual(pin.isVisible(inWorkspace: "a"), expected)
            XCTAssertEqual(snippet.isVisible(inWorkspace: "a"), expected)
        }
    }

    func testQuickOpenLeavesComposedTextAndModifierShortcutsToTheEditor() {
        XCTAssertTrue(QuickOpenKeyCommandPolicy.shouldHandle(modifiers: [.function, .numericPad], hasMarkedText: false))
        XCTAssertFalse(QuickOpenKeyCommandPolicy.shouldHandle(modifiers: [], hasMarkedText: true))
        for flag: NSEvent.ModifierFlags in [.command, .shift, .control, .option] {
            XCTAssertFalse(QuickOpenKeyCommandPolicy.shouldHandle(modifiers: flag, hasMarkedText: false))
        }
    }

    func testPendingArrowsAreAppliedBeforeReturnAndCannotOpenAnUnrelatedResult() {
        var keys = QuickOpenPendingKeys()
        let first = QuickOpenSearchRequest(query: "a", kind: nil)
        let filtered = QuickOpenSearchRequest(query: "a", kind: .resource)
        keys.move(1, for: first)
        keys.submit(first)
        keys.move(1, for: first)
        let ready = keys.consume(for: first, count: 3)
        XCTAssertEqual(ready.index, 1)
        XCTAssertTrue(ready.open)
        XCTAssertFalse(keys.consume(for: first, count: 3).open)
        keys.move(-1, for: first)
        keys.submit(first)
        keys.prepare(for: filtered)
        XCTAssertFalse(keys.consume(for: filtered, count: 3).open)
        keys.move(-1, for: filtered)
        XCTAssertEqual(keys.consume(for: filtered, count: 3).index, 2)
        keys.submit(first)
        XCTAssertFalse(keys.consume(for: first, count: 0).open)
    }

    func testSearchRelationshipsOnlyIndexUniqueKindsAndNeverUseRawObjectIDsAsTerms() {
        let nodes = (0..<128).map { i in
            CanvasNodeModel(id: "n\(i)", canvasId: "a", title: "Demo", nodeType: .resource,
                            objectType: "resourcePin", objectId: "r1", x: 2, y: 1)
        }
        let todo = WorkspaceTodoModel(workspaceId: "a", title: "Demo", linkedResourceId: "r1")
        let snippet = SnippetModel(title: "Command", kind: .command, body: "", scope: .global, workingDirectoryRef: "r1")
        let alias = FinderAliasRecordModel(sourceObjectType: "resourcePin", sourceObjectId: "r1", aliasDisplayPath: "/Demo")
        let terms = QuickOpenRelationships.terms(nodes: nodes, todos: [todo], snippets: [snippet], aliases: [alias])
        let expected = ResourceRelationshipSearchTermPolicy.terms(for: [
            .init(kind: .canvasNode, id: "n1"), .init(kind: .todo, id: todo.id),
            .init(kind: .snippetWorkingDirectory, id: snippet.id), .init(kind: .alias, id: alias.id)
        ])
        XCTAssertEqual(terms, ["r1": expected])
    }

    func testCancelledFolderLoadStopsBeforeTryingToResolveABookmark() async {
        let operation = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try FolderPreviewService().contents(bookmarkData: nil, fallbackPath: "/Demo", statusRaw: "unavailable")
        }
        do {
            _ = try await operation.value
            XCTFail("Cancelled task returned a preview")
        } catch {
            XCTAssertTrue(error is CancellationError)
        }
    }
}

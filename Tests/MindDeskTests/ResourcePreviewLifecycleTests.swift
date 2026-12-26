import Foundation
import SwiftData
import XCTest
@testable import MindDesk

@MainActor
final class ResourcePreviewLifecycleTests: XCTestCase {
    private func folder() -> ResourcePinModel {
        ResourcePinModel(id: "folder", title: "Folder", targetType: .folder, displayPath: "/Demo",
                         lastResolvedPath: "/Demo", securityScopedBookmarkData: Data([1]), scope: .global)
    }

    func testSuccessfulOpenRefreshesResolvedPathAndSearchWithoutLosingAccessOnSaveFailure() throws {
        let container = try ModelContainer(for: ResourcePinModel.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = container.mainContext
        let resource = folder()
        context.insert(resource)
        try context.save()
        var messages: [String] = []
        ResourceFinderAccess.recordAccess(resource, path: "/Demo/NewFolder", actionName: "Opened",
                                           onStatus: { messages.append($0) }, save: { try context.save() },
                                           rollback: { XCTFail("Unexpected rollback") })
        XCTAssertEqual(resource.displayPath, "/Demo/NewFolder")
        XCTAssertEqual(resource.lastResolvedPath, "/Demo/NewFolder")
        XCTAssertTrue(resource.searchText.contains("/demo/newfolder"))
        XCTAssertEqual(messages.count, 1)

        ResourceFinderAccess.recordAccess(resource, path: "/Demo/ChangedAgain", actionName: "Opened",
                                           onStatus: { messages.append($0) },
                                           save: { throw CocoaError(.fileWriteNoPermission) },
                                           rollback: { context.rollback() })
        XCTAssertEqual(resource.displayPath, "/Demo/NewFolder")
        XCTAssertEqual(resource.lastResolvedPath, "/Demo/NewFolder")
        XCTAssertFalse(resource.searchText.contains("changedagain"))
        XCTAssertEqual(resource.status, .available)
        XCTAssertEqual(messages.count, 2)
        XCTAssertTrue(messages[1].contains("Opened"))
        XCTAssertTrue(messages[1].contains("could not update metadata"))
    }

    func testMissingAuthorizationNeverRunsFinderAction() throws {
        let container = try ModelContainer(for: ResourcePinModel.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let resource = folder()
        resource.securityScopedBookmarkData = nil
        container.mainContext.insert(resource)
        try container.mainContext.save()
        var messages: [String] = []
        ResourceFinderAccess.perform(resource, actionName: "Opened", in: container.mainContext,
                                     onStatus: { messages.append($0) }) { _ in XCTFail("Cannot open unauthorized resource") }
        XCTAssertEqual(resource.status, .staleAuthorization)
        XCTAssertEqual(messages.count, 1)
    }

    func testPreviewIdentityTracksAuthorizationAndRefreshButIgnoresMetadata() {
        let resource = folder()
        let original = ResourcePreviewRequest(resource)
        resource.note = "More information"
        resource.isPinned.toggle()
        resource.updatedAt = .now
        XCTAssertEqual(ResourcePreviewRequest(resource), original)
        XCTAssertNotEqual(ResourcePreviewRequest(resource, revision: 1), original)
        resource.lastResolvedPath = "/Demo/New"
        XCTAssertNotEqual(ResourcePreviewRequest(resource), original)
        resource.lastResolvedPath = "/Demo"
        resource.securityScopedBookmarkData = Data([2])
        XCTAssertNotEqual(ResourcePreviewRequest(resource), original)
        resource.securityScopedBookmarkData = Data([1])
        resource.status = .staleAuthorization
        XCTAssertNotEqual(ResourcePreviewRequest(resource), original)
        resource.status = .available
        resource.id = "other"
        XCTAssertNotEqual(ResourcePreviewRequest(resource), original)
    }

    func testPreviewOnlyReadsAuthorizedFolders() async throws {
        let resource = folder()
        let request = ResourcePreviewRequest(resource)
        let items = try await request.contents { _ in [] }
        XCTAssertTrue(items.isEmpty)
        for status in [ResourceStatus.staleAuthorization, .missingVolume, .unavailable, .available] {
            resource.status = status
            if status == .available { resource.securityScopedBookmarkData = nil }
            do {
                _ = try await ResourcePreviewRequest(resource).contents { _ in
                    XCTFail("Unavailable folders must not be scanned")
                    return []
                }
                XCTFail("Expected a reconnect request")
            } catch WorkbenchError.reauthorizationRequired { }
        }
    }

    func testCancelledPreviewCannotStartWork() async {
        let request = ResourcePreviewRequest(folder())
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            do {
                _ = try await request.contents { _ in
                    XCTFail("A cancelled request must not begin a read")
                    return []
                }
                XCTFail("Expected cancellation")
            } catch is CancellationError { }
            catch { XCTFail("Unexpected error: \(error)") }
        }
        await task.value
    }
}

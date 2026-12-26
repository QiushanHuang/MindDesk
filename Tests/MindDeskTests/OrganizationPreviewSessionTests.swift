import XCTest
@testable import MindDesk

final class OrganizationPreviewSessionTests: XCTestCase {
    private let original = OrganizationProposal(summary: "Original", groups: [], tasks: [])

    func testCancellationAndFailureRetainTheEditedDraftAndExactRequestForRetry() throws {
        let current = sampleRequest(.summarize)
        var session = OrganizationPreviewSession()
        let initial = try XCTUnwrap(session.begin(current))
        XCTAssertEqual(initial, current)
        XCTAssertNil(try session.begin(current), "Double clicks must never start a second process")
        session.accept(original)
        let preview = try XCTUnwrap(session.preview)
        var edited = original
        edited.summary = "Hand edited"
        session.edit(edited, id: preview.id)
        session.feedback = "Keep the hand edit"
        let inspected = session.inspection(for: current).request
        for _ in 0..<2 {
            let revision = try XCTUnwrap(session.begin(current))
            XCTAssertEqual(revision, inspected)
            XCTAssertEqual(revision.previousProposal, edited)
            XCTAssertEqual(session.inspection(for: current).request, revision)
            session.edit(original, id: preview.id)
            session.stop()
            XCTAssertFalse(session.busy)
            XCTAssertEqual(session.preview?.draft, edited)
            XCTAssertEqual(session.preview?.request, initial)
            XCTAssertEqual(session.feedback, "Keep the hand edit")
            XCTAssertTrue(session.hasEdits)
        }
    }

    func testFeedbackIsConsumedOnceAndRestoringAnEarlierPreviewRecoversManualEdits() throws {
        let current = sampleRequest(.summarize)
        var session = OrganizationPreviewSession()
        _ = try session.begin(current)
        session.accept(original)
        let preview = try XCTUnwrap(session.preview)
        var edited = original
        edited.summary = "First edit"
        session.edit(edited, id: preview.id)
        session.feedback = "Condense"
        let revision = try XCTUnwrap(session.begin(current))
        let revised = OrganizationProposal(summary: "Shorter", groups: [], tasks: [])
        session.accept(revised)
        XCTAssertTrue(session.feedback.isEmpty)
        XCTAssertEqual(session.inspection(for: current).request, revision)
        session.edit(original, id: preview.id)
        XCTAssertEqual(session.preview?.draft, revised, "An old editor must not overwrite the next result")
        XCTAssertEqual(session.inspection(for: current).outgoingRequest, current)
        let next = try XCTUnwrap(session.begin(current))
        XCTAssertEqual(next, current, "Generate again must not resend the previous revision")
        XCTAssertNil(next.previousProposal)
        XCTAssertTrue(next.revisionFeedback.isEmpty)
        XCTAssertEqual(session.inspection(for: current).request, next)
        session.stop()
        XCTAssertEqual(session.restorePrevious(), current)
        XCTAssertEqual(session.preview?.draft, edited)
        XCTAssertEqual(session.preview?.request, current)
        XCTAssertFalse(session.canRestore)
    }

    func testScopeOrInstructionChangeHidesStaleDraftAndNeverSendsItInFreshRequest() throws {
        var current = sampleRequest(.summarize)
        current.contextScope = .neighbors
        current.referenceCards = [.init(id: "b", title: "Sensitive", body: "Reference", kind: "note")]
        var session = OrganizationPreviewSession()
        _ = try session.begin(current)
        session.accept(original)
        session.feedback = "Feedback about a neighbor"
        var changed = sampleRequest(.summarize)
        changed.instructions = "Only use editable cards"
        XCTAssertNil(session.matchingPreview(for: changed))
        XCTAssertEqual(session.inspection(for: changed).request, changed)
        XCTAssertEqual(try session.begin(changed), changed)
        session.stop()
        XCTAssertNotNil(session.matchingPreview(for: current))
        XCTAssertEqual(session.feedback, "Feedback about a neighbor")
    }

    func testClearedSummaryIsStillEditableAndOverLimitFeedbackNeverStartsGeneration() throws {
        let current = sampleRequest(.summarize)
        var session = OrganizationPreviewSession()
        _ = try session.begin(current)
        session.accept(original)
        let id = try XCTUnwrap(session.preview?.id)
        var empty = original
        empty.summary = ""
        session.edit(empty, id: id)
        let preview = try XCTUnwrap(session.matchingPreview(for: current))
        XCTAssertEqual(preview.request.intent, .summarize)
        XCTAssertNotNil(preview.editIssue)
        session.edit(original, id: id)
        XCTAssertNil(session.preview?.editIssue)
        session.feedback = String(repeating: "中", count: 1_334)
        XCTAssertThrowsError(try session.begin(current))
        XCTAssertFalse(session.busy)
        XCTAssertEqual(session.preview?.draft, original)
    }

    func testTaskAndGroupDraftLimitsMatchValidation() throws {
        for (intent, proposal) in [
            (OrganizationIntent.classify, OrganizationProposal(summary: "", groups: [.init(name: " ", cardIDs: ["a"])], tasks: [])),
            (.extractTasks, OrganizationProposal(summary: "", groups: [], tasks: [.init(title: "Title", details: String(repeating: "中", count: 1_334), sourceCardIDs: ["a"])]))
        ] {
            let request = sampleRequest(intent)
            let preview = OrganizationPreviewSession.Preview(request: request, proposal: proposal)
            XCTAssertThrowsError(try proposal.validate(for: request))
            XCTAssertNotNil(preview.editIssue)
        }
    }
}

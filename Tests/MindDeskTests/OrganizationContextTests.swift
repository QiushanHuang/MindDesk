import SwiftData
import XCTest
@testable import MindDesk

@MainActor
final class OrganizationContextTests: XCTestCase {
    func testBothScopesKeepAncestorsAndOnlyDirectNeighborsInStableOrder() throws {
        let canvas = CanvasModel(id: "c", workspaceId: "w")
        let a = node("a", canvas), b = node("b", canvas), c = node("c", canvas)
        let locked = node("locked", canvas)
        locked.locked = true
        let root = node("root", canvas), frame = node("frame", canvas), otherFrame = node("other", canvas)
        a.parentNodeId = frame.id
        frame.parentNodeId = root.id
        root.parentNodeId = frame.id // malformed cycle must terminate
        b.parentNodeId = otherFrame.id
        let all = [a, root, locked, b, c, otherFrame, frame]
        let links = [("ca", "c", "b"), ("ob", "other", "b"), ("ab", "a", "b"), ("rf", "root", "frame")].map {
            CanvasEdgeModel(id: $0.0, canvasId: canvas.id, sourceNodeId: $0.1, targetNodeId: $0.2)
        }
        let selection = OrganizationSelection(canvas: canvas, nodes: [a, locked], contextNodes: all, edges: links)
        b.body = "Changed after the sheet opened"
        let basic = selection.request(intent: .extractTasks)
        let extended = selection.request(intent: .summarize, scope: .neighbors)
        XCTAssertEqual(basic.cards.map(\.id), ["a"])
        XCTAssertEqual(basic.referenceCards.map(\.id), ["frame", "locked", "root"])
        XCTAssertEqual(basic.links.map(\.id), ["rf"])
        XCTAssertEqual(extended.referenceCards.map(\.id), ["b", "frame", "locked", "other", "root"])
        XCTAssertEqual(extended.referenceCards.first?.body, "Fictional note")
        XCTAssertEqual(extended.links.map(\.id), ["ab", "ob", "rf"])
        XCTAssertEqual(basic, selection.request(intent: .extractTasks))
        XCTAssertNoThrow(try extended.validate())
    }

    func testLargeCanvasRequestProjection() throws {
        guard ProcessInfo.processInfo.environment["MINDDESK_ORGANIZER_BENCHMARK"] == "1" else {
            throw XCTSkip("Opt-in synthetic selection benchmark")
        }
        let canvas = CanvasModel(id: "c", workspaceId: "w")
        let all = (0..<2_000).map { node("card-\($0)", canvas) }
        let links = (0..<1_999).map {
            CanvasEdgeModel(id: "link-\($0)", canvasId: canvas.id, sourceNodeId: all[$0].id, targetNodeId: all[$0 + 1].id)
        }
        let selected = Array(all.prefix(64))
        let start = ContinuousClock.now
        let selection = OrganizationSelection(canvas: canvas, nodes: selected, contextNodes: all, edges: links)
        let constructed = ContinuousClock.now
        var checksum = 0
        for i in 0..<500 {
            let request = selection.request(intent: .summarize, scope: i.isMultiple(of: 2) ? .neighbors : .selection, instructions: "Draft \(i)")
            checksum += request.cards.count + request.referenceCards.count + request.links.count
        }
        let finish = ContinuousClock.now
        XCTAssertEqual(checksum, 64_000)
        print("Organizer benchmark selection=\(constructed - start) requests500=\(finish - constructed) checksum=\(checksum)")
        // Include validation and JSON size checks separately: faster projection
        // alone is not the elapsed cost of changing settings in the sheet.
        let validating = ContinuousClock.now
        for i in 0..<50 {
            let request = selection.request(intent: .summarize, scope: i.isMultiple(of: 2) ? .neighbors : .selection,
                                            instructions: "Draft \(i)")
            try request.validate()
        }
        print("Organizer benchmark validatedRequests50=\(ContinuousClock.now - validating)")
    }

    func testSourceRequestIncludesOnlySelectedTargetsWithExplicitReadOnlyNeighbors() {
        let canvas = CanvasModel(id: "c", workspaceId: "w")
        let selected = node("a", canvas)
        selected.parentNodeId = "group"
        let neighbor = node("b", canvas)
        neighbor.locked = true
        let frame = CanvasNodeModel(id: "group", canvasId: canvas.id, title: "Plan", nodeType: .groupFrame, x: 0, y: 0)
        let unrelated = node("private", canvas)
        let edge = CanvasEdgeModel(id: "ab", canvasId: canvas.id, sourceNodeId: "a", targetNodeId: "b", label: "depends on")
        let selection = OrganizationSelection(canvas: canvas, nodes: [selected], contextNodes: [selected, neighbor, frame, unrelated], edges: [edge])
        let request = selection.request(intent: .classify, scope: .neighbors, instructions: "Keep the group names concise.")
        XCTAssertEqual(request.cards.map(\.id), ["a"])
        XCTAssertEqual(Set(request.referenceCards.map(\.id)), ["b", "group"])
        XCTAssertEqual(request.links.map(\.id), ["ab"])
        XCTAssertEqual(request.instructions, "Keep the group names concise.")
        XCTAssertFalse(request.sourceID.isEmpty)
        XCTAssertTrue(request.referenceCards.first { $0.id == "b" }?.locked == true)
        XCTAssertFalse(request.referenceCards.contains { $0.id == "private" })
        XCTAssertThrowsError(try OrganizationProposal(summary: "", groups: [.init(name: "Move context", cardIDs: ["b"])], tasks: []).validate(for: request))
    }

    func testDefaultScopeDoesNotSendNeighborsAndFeedbackIsBoundToRequest() {
        let canvas = CanvasModel(id: "c", workspaceId: "w")
        let a = node("a", canvas), b = node("b", canvas)
        let edge = CanvasEdgeModel(id: "ab", canvasId: canvas.id, sourceNodeId: "a", targetNodeId: "b", label: "next")
        let selection = OrganizationSelection(canvas: canvas, nodes: [a], contextNodes: [a, b], edges: [edge])
        let previous = OrganizationProposal(summary: "Previous summary", groups: [], tasks: [])
        let request = selection.request(intent: .summarize, feedback: "Use Chinese", previous: previous)
        XCTAssertTrue(request.referenceCards.isEmpty)
        XCTAssertTrue(request.links.isEmpty)
        XCTAssertEqual(request.revisionFeedback, "Use Chinese")
        XCTAssertEqual(request.previousProposal, previous)
        XCTAssertEqual(request.sourceID, selection.request(intent: .summarize).sourceID)
    }

    func testWorkflowRoundTripAndInvalidStorageAreExplicit() throws {
        let workflows = [OrganizationWorkflow(id: "daily", title: "每日计划", intent: .extractTasks,
                                              scope: .neighbors, instructions: "保留未知事项，不要猜测截止日期。")]
        XCTAssertEqual(try OrganizationWorkflowLibrary.decode(OrganizationWorkflowLibrary.encode(workflows)), workflows)
        XCTAssertThrowsError(try OrganizationWorkflowLibrary.decode("{broken"))
        var oversized = workflows
        oversized[0].instructions = String(repeating: "中文", count: 1_000)
        XCTAssertThrowsError(try OrganizationWorkflowLibrary.encode(oversized))
        XCTAssertThrowsError(try OrganizationWorkflowLibrary.encode(workflows + workflows))
        var draft = workflows
        draft[0].instructions = "Edited draft"
        XCTAssertEqual(workflows[0].instructions, "保留未知事项，不要猜测截止日期。")
    }

    func testDuplicatingLongUnicodeNamesRespectsTheByteLimitAndStaleSavesAreRejected() throws {
        let workflow = OrganizationWorkflow(id: "a", title: String(repeating: "👩🏽‍💻", count: 13),
                                            intent: .arrange, scope: .neighbors, instructions: "保留原文")
        let original = try OrganizationWorkflowLibrary.encode([workflow])
        let editor = OrganizationWorkflowDraft(workflows: [workflow], seed: nil, source: original)
        let copy = workflow.duplicate()
        XCTAssertLessThanOrEqual(copy.title.utf8.count, 200)
        XCTAssertNotEqual(copy.id, workflow.id)
        XCTAssertEqual(copy.instructions, workflow.instructions)
        let update = try editor.encodedReplacement([workflow, copy], current: original)
        XCTAssertEqual(try OrganizationWorkflowLibrary.decode(update), [workflow, copy])
        XCTAssertThrowsError(try editor.encodedReplacement([copy], current: update))
    }

    func testRequestRejectsLargeGuidanceAndOverlappingReferenceTargets() {
        var request = sampleRequest(.summarize)
        request.instructions = String(repeating: "中", count: 1_400)
        XCTAssertThrowsError(try request.validate())
        request.instructions = ""
        request.referenceCards = request.cards
        XCTAssertThrowsError(try request.validate())
    }

    func testDisplayedRelationshipRespectsBothEndpointArrows() {
        func link(_ source: String, _ target: String) -> OrganizationLink {
            .init(id: "e", sourceID: "a", targetID: "b", label: "", sourceArrow: source, targetArrow: target)
        }
        XCTAssertEqual(link("arrow", "none").directionSymbol, "←")
        XCTAssertEqual(link("none", "arrow").directionSymbol, "→")
        XCTAssertEqual(link("arrow", "arrow").directionSymbol, "↔")
        XCTAssertEqual(link("none", "none").directionSymbol, "—")
    }

    func testInspectedRevisionMatchesFeedbackAndEditedDraftBeforeAndDuringGeneration() {
        let current = sampleRequest(.summarize)
        var revision = current
        revision.revisionFeedback = "Keep my correction"
        revision.previousProposal = .init(summary: "User-edited summary", groups: [], tasks: [])
        let before = OrganizationRequestInspection.resolve(current: current, generated: current, inFlight: nil, revision: revision)
        XCTAssertEqual(before.request, revision)
        let during = OrganizationRequestInspection.resolve(current: current, generated: nil, inFlight: revision, revision: nil)
        XCTAssertEqual(during.request, revision)
        let after = OrganizationRequestInspection.resolve(current: current, generated: revision, inFlight: nil, revision: nil)
        XCTAssertEqual(after.request, revision)
    }

    private func node(_ id: String, _ canvas: CanvasModel) -> CanvasNodeModel {
        .init(id: id, canvasId: canvas.id, title: id, body: "Fictional note", nodeType: .note, x: 10, y: 20)
    }
}

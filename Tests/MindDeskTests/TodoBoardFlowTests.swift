import Foundation
import XCTest
@testable import MindDesk

final class TodoBoardFlowTests: XCTestCase {
    private func group(_ id: String, _ title: String, index: Int = 0) -> WorkspaceTodoGroupModel {
        WorkspaceTodoGroupModel(id: id, workspaceId: "w", title: title, sortIndex: index)
    }

    private func task(_ id: String, group: String? = nil, done: Bool = false) -> WorkspaceTodoModel {
        WorkspaceTodoModel(id: id, workspaceId: "w", groupId: group, title: id, isCompleted: done)
    }

    func testOrganizerTasksAppearBeforeFirstGroupWithoutInsertingOrReassigning() {
        let extracted = task("extracted")
        let finished = task("done", done: true)
        let projection = TodoBoardProjection(groups: [], todos: [finished, extracted], resources: [],
                                             selectedID: nil, defaultID: nil, showsDone: true)
        XCTAssertNil(projection.groups.selected)
        XCTAssertTrue(projection.groups.ordered.isEmpty)
        XCTAssertEqual(projection.open.map(\.id), ["extracted"])
        XCTAssertEqual(projection.done.map(\.id), ["done"])
        XCTAssertNil(extracted.groupId)
        XCTAssertNil(finished.groupId)
    }

    func testNamedDefaultHandlesUnassignedAndMissingGroupsWhileOverviewTargetsAnExactGroup() {
        let first = group("first", "Reading")
        let inbox = group("default", "Default", index: 1)
        let ungrouped = task("ungrouped")
        let missing = task("orphan", group: "gone")
        let groupTask = task("reading", group: first.id)
        let projection = TodoBoardProjection(
            groups: [first, inbox], todos: [ungrouped, missing, groupTask], resources: [],
            selectedID: nil, defaultID: nil, showsDone: true, targetTaskID: ungrouped.id)
        XCTAssertEqual(projection.groups.selected?.id, inbox.id)
        XCTAssertEqual(Set(projection.open.map(\.id)), ["ungrouped", "orphan"])
        XCTAssertEqual(projection.openCounts, ["default": 2, "first": 1])
        XCTAssertNil(ungrouped.groupId)
        XCTAssertEqual(missing.groupId, "gone")

        let directed = TodoBoardProjection(
            groups: [first, inbox], todos: [ungrouped, groupTask], resources: [],
            selectedID: inbox.id, defaultID: nil, showsDone: false, targetTaskID: groupTask.id)
        XCTAssertEqual(directed.groups.selected?.id, "first")
        XCTAssertEqual(directed.open.map(\.id), ["reading"])
    }

    func testFirstCustomGroupCanBeRenamedAndRealDefaultIsProtected() {
        let custom = group("first", "New Group")
        let projection = TodoBoardGroups([custom], selectedID: nil, defaultID: nil)
        XCTAssertTrue(projection.canRename(custom))
        let inbox = group("inbox", "Default", index: 1)
        let next = TodoBoardGroups([custom, inbox], selectedID: "removed", defaultID: "removed")
        XCTAssertFalse(next.canRename(inbox))
        XCTAssertEqual(next.fallback?.id, "inbox")
        XCTAssertEqual(next.selected?.id, "first")
    }

    func testHiddenDoneCountsWithoutProjectingRowsOrResolvingUnusedResources() {
        let done = task("done", done: true)
        let open = task("open")
        let resource = ResourcePinModel(id: "r", title: "Resource", targetType: .file, displayPath: "/Demo/r",
                                        lastResolvedPath: "/Demo/r", scope: .global)
        done.linkedResourceId = resource.id
        let hidden = TodoBoardProjection(groups: [], todos: [done, open], resources: [resource],
                                         selectedID: nil, defaultID: nil, showsDone: false)
        XCTAssertEqual(hidden.completedCount, 1)
        XCTAssertTrue(hidden.done.isEmpty)
        XCTAssertTrue(hidden.linkedResources.isEmpty)
        let shown = TodoBoardProjection(groups: [], todos: [done, open], resources: [resource],
                                        selectedID: nil, defaultID: nil, showsDone: true)
        XCTAssertTrue(shown.linkedResources["r"] === resource)
        XCTAssertEqual(shown.completedCount, 1)
    }

    func testDoneOrderUsesCompletionThenUpdatedDateAndStableTitleTies() {
        let a = task("a", done: true), b = task("b", done: true), c = task("c", done: true)
        a.title = "Same"
        b.title = "Same"
        a.completedAt = Date(timeIntervalSince1970: 10)
        b.updatedAt = Date(timeIntervalSince1970: 10)
        c.completedAt = Date(timeIntervalSince1970: 11)
        let projection = TodoBoardProjection(groups: [], todos: [b, c, a], resources: [],
                                             selectedID: nil, defaultID: nil, showsDone: true)
        XCTAssertEqual(projection.done.map(\.id), ["c", "a", "b"])
        XCTAssertTrue(TodoBoardChange.move(b, to: .group("other"), at: Date(timeIntervalSince1970: 99)))
        XCTAssertEqual(b.completedAt, Date(timeIntervalSince1970: 10))
    }

    func testDragBetweenColumnsAndMoveToGroupPreserveCompletionAndMembershipSemantics() {
        let item = task("action", group: "first")
        let completeTime = Date(timeIntervalSince1970: 120)
        XCTAssertTrue(TodoBoardChange.move(item, to: .done, at: completeTime))
        XCTAssertEqual(item.groupId, "first", "Done is a workspace-wide list")
        XCTAssertTrue(item.isCompleted)
        XCTAssertEqual(item.completedAt, completeTime)
        XCTAssertFalse(TodoBoardChange.move(item, to: .done, at: completeTime.addingTimeInterval(2)))
        XCTAssertEqual(item.updatedAt, completeTime)
        XCTAssertTrue(TodoBoardChange.move(item, to: .group("other"), at: completeTime.addingTimeInterval(3)))
        XCTAssertTrue(item.isCompleted)
        XCTAssertEqual(item.groupId, "other")
        XCTAssertEqual(item.completedAt, completeTime)
        XCTAssertTrue(TodoBoardChange.move(item, to: .open("first"), at: completeTime.addingTimeInterval(4)))
        XCTAssertFalse(item.isCompleted)
        XCTAssertNil(item.completedAt)
        XCTAssertEqual(item.groupId, "first")
        XCTAssertFalse(TodoBoardChange.move(item, to: .group("first"), at: completeTime.addingTimeInterval(5)))
    }
}

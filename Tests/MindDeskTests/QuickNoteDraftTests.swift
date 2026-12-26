import XCTest
@testable import MindDesk

final class QuickNoteDraftTests: XCTestCase {
    func testARealTitleIsProtectedEvenBeforeTheBodyIsTyped() {
        XCTAssertFalse(QuickNoteDraft(title: "\n", text: "  \t").needsDiscardConfirmation)
        let titled = QuickNoteDraft(title: "My thought", text: "   ")
        XCTAssertTrue(titled.needsDiscardConfirmation)
        XCTAssertFalse(titled.canSave)
        XCTAssertNil(titled.note)
    }

    func testUseTheFirstLineOnlyAndBoundGeneratedTitlesByCharacter() throws {
        let text = "  🎛️ A little note  \r\nDetails\n  "
        let draft = QuickNoteDraft(title: "\t ", text: text)
        XCTAssertTrue(draft.needsDiscardConfirmation)
        XCTAssertTrue(draft.canSave)
        let note = try XCTUnwrap(draft.note)
        XCTAssertEqual(note.title, "🎛️ A little note")
        XCTAssertEqual(note.body, "🎛️ A little note  \r\nDetails")
        let longLine = String(repeating: "👩🏽‍💻", count: 100)
        XCTAssertEqual(QuickNoteDraft(text: longLine).note?.title, String(longLine.prefix(80)))
    }

    func testExplicitTitleWinsAndSaveFailurePreservesInput() throws {
        var draft = QuickNoteDraft(title: "  Name  ", text: "\nFirst line\nSecond line")
        let expected = draft
        XCTAssertThrowsError(try draft.save { _, _ in throw CocoaError(.fileWriteOutOfSpace) })
        XCTAssertEqual(expected, draft)
        let didSave = draft.save { title, body in
            XCTAssertEqual(title, "Name")
            XCTAssertEqual(body, "First line\nSecond line")
        }
        XCTAssertTrue(didSave)
        draft.text = "  "
        XCTAssertFalse(draft.save { _, _ in XCTFail("A blank note must never be inserted") })
    }
}

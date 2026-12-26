import MindDeskCore
import XCTest

final class TaskDueDaysTests: XCTestCase {
    func testDateOnlyDeadlinesIgnoreTheEditorsOldTimeAndRollAtLocalMidnight() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Hong_Kong"))
        let now = try XCTUnwrap(calendar.date(from: .init(year: 2026, month: 12, day: 26, hour: 22)))
        let dates = TaskDueDays(now: now, calendar: calendar)
        XCTAssertEqual(dates.bucket(for: dates.today.addingTimeInterval(-1)), .overdue)
        XCTAssertEqual(dates.bucket(for: dates.today), .soon)
        XCTAssertEqual(dates.bucket(for: dates.today.addingTimeInterval(9 * 3600)), .soon)
        XCTAssertEqual(dates.bucket(for: dates.dayAfterTomorrow.addingTimeInterval(-1)), .soon)
        XCTAssertEqual(dates.bucket(for: dates.dayAfterTomorrow), .later)
        XCTAssertEqual(dates.bucket(for: nil), .later)
        let next = TaskDueDays(now: now.addingTimeInterval(3 * 3600), calendar: calendar)
        XCTAssertEqual(next.bucket(for: now), .overdue)
    }

    func testWindowUsesCalendarDaysAcrossShortAndLongDays() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        for (month, day, hours) in [(3, 8, 47), (11, 1, 49)] {
            let now = try XCTUnwrap(calendar.date(from: .init(year: 2026, month: month, day: day, hour: 14)))
            let range = TaskDueDays(now: now, calendar: calendar)
            XCTAssertEqual(range.dayAfterTomorrow.timeIntervalSince(range.today), Double(hours * 3600))
        }
    }
}

import Foundation

/// The task editor collects a calendar date. A hidden time-of-day must not mark a
/// task overdue during its due day. The next two local dates are today and tomorrow.
public struct TaskDueDays: Equatable, Sendable {
    public enum Bucket: Int, Sendable {
        case overdue, soon, later
    }

    public let today: Date
    public let dayAfterTomorrow: Date

    public init(now: Date, calendar: Calendar = .current) {
        let start = calendar.startOfDay(for: now)
        today = start
        dayAfterTomorrow = calendar.date(byAdding: .day, value: 2, to: start) ?? start.addingTimeInterval(172_800)
    }

    public func bucket(for date: Date?) -> Bucket {
        guard let date else { return .later }
        if date < today { return .overdue }
        if date < dayAfterTomorrow { return .soon }
        return .later
    }
}

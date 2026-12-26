import MindDeskCore
import SwiftUI

private struct TaskDueDaysKey: EnvironmentKey {
    static var defaultValue: TaskDueDays { TaskDueDays(now: .now) }
}

extension EnvironmentValues {
    var taskDueDays: TaskDueDays {
        get { self[TaskDueDaysKey.self] }
        set { self[TaskDueDaysKey.self] = newValue }
    }
}

/// Re-evaluate the calendar only at date boundaries or when returning to the app.
struct TaskDateEnvironment: ViewModifier {
    @State private var days = TaskDueDays(now: .now)

    func body(content: Content) -> some View {
        content
            .environment(\.taskDueDays, days)
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in update() }
            .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in update() }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in update() }
    }

    private func update() {
        let current = TaskDueDays(now: .now)
        if current != days { days = current }
    }
}

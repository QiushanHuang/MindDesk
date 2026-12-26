import AppKit
import XCTest
@testable import MindDesk

/// Drive the real NSWindow notification observer without stealing focus, changing
/// system power preferences or requiring the CI runner to have a visible desktop.
@MainActor
final class WindowPlaybackTests: XCTestCase {
    private final class TestWindow: NSWindow {
        var key = false
        var covered = false
        var minimized = false
        override var isKeyWindow: Bool { key }
        override var isMiniaturized: Bool { minimized }
        override var occlusionState: NSWindow.OcclusionState { covered ? [] : [.visible] }
    }

    func testEditorSheetBlocksOnlyItsOwnWindowAndDetachesWithoutLeavingObservers() async {
        let first = NSWindow(contentRect: .init(x: 0, y: 0, width: 320, height: 240),
                             styleMask: .borderless, backing: .buffered, defer: false)
        let second = NSWindow(contentRect: .init(x: 0, y: 0, width: 320, height: 240),
                              styleMask: .borderless, backing: .buffered, defer: false)
        first.isReleasedWhenClosed = false
        second.isReleasedWhenClosed = false
        let monitor = WorkbenchSheetObserverView()
        defer { monitor.detach(); first.close(); second.close() }
        var events = [Bool]()
        monitor.update = { events.append($0) }
        first.contentView = monitor
        await Task.yield()
        await Task.yield()
        XCTAssertEqual(events, [false])
        let notifications = NotificationCenter.default
        notifications.post(name: NSWindow.willBeginSheetNotification, object: second)
        XCTAssertEqual(events, [false])
        notifications.post(name: NSWindow.willBeginSheetNotification, object: first)
        notifications.post(name: NSWindow.didEndSheetNotification, object: first)
        XCTAssertEqual(events, [false, true, false])
        monitor.detach()
        notifications.post(name: NSWindow.willBeginSheetNotification, object: first)
        XCTAssertEqual(events, [false, true, false])
    }

    func testKeyOcclusionAndMiniaturizationNotificationsPauseAndResumeFlow() async throws {
        let window = TestWindow(contentRect: NSRect(x: 0, y: 0, width: 420, height: 300),
                                styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let monitor = ScrollWheelMonitorView()
        defer { monitor.removeMonitor(); window.close() }
        var observed = [Bool]()
        monitor.onFlowAvailability = { observed.append($0) }
        window.contentView = monitor
        func signal(_ name: Notification.Name) async {
            NotificationCenter.default.post(name: name, object: window)
            await Task.yield()
            await Task.yield()
        }
        await signal(NSWindow.didResignKeyNotification)
        XCTAssertEqual(observed, [false])
        let power = ProcessInfo.processInfo
        try XCTSkipUnless(!power.isLowPowerModeEnabled && (power.thermalState == .nominal || power.thermalState == .fair),
                          "The system currently prohibits foreground link flow")
        window.key = true
        await signal(NSWindow.didBecomeKeyNotification)
        XCTAssertEqual(observed.last, true)
        window.covered = true
        await signal(NSWindow.didChangeOcclusionStateNotification)
        XCTAssertEqual(observed.last, false)
        window.covered = false
        await signal(NSWindow.didChangeOcclusionStateNotification)
        XCTAssertEqual(observed.last, true)
        window.minimized = true
        await signal(NSWindow.didMiniaturizeNotification)
        window.minimized = false
        await signal(NSWindow.didDeminiaturizeNotification)
        window.key = false
        await signal(NSWindow.didResignKeyNotification)
        await signal(NSWindow.didResignKeyNotification)
        XCTAssertEqual(observed, [false, true, false, true, false, true, false])
        monitor.removeMonitor()
        window.key = true
        await signal(NSWindow.didBecomeKeyNotification)
        XCTAssertEqual(observed.last, false)
    }
}

import AppKit
import SwiftUI

/// A scene-scoped command stays available when focus rests on the window itself.
/// AppKit also presents child editors as sheets, so observe only this window's
/// notifications instead of duplicating every editor's SwiftUI presentation flag.
struct WorkbenchSheetObserver: NSViewRepresentable {
    @Binding var isOpen: Bool

    func makeNSView(context: Context) -> WorkbenchSheetObserverView {
        let view = WorkbenchSheetObserverView()
        view.update = { isOpen = $0 }
        return view
    }

    func updateNSView(_ view: WorkbenchSheetObserverView, context: Context) {
        view.update = { isOpen = $0 }
    }

    static func dismantleNSView(_ view: WorkbenchSheetObserverView, coordinator: ()) {
        view.update = nil
        view.detach()
    }
}

final class WorkbenchSheetObserverView: NSView {
    var update: ((Bool) -> Void)?

    override func hitTest(_: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        detach()
        guard let window else { return }
        for name in [NSWindow.willBeginSheetNotification, NSWindow.didEndSheetNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(changed(_:)), name: name, object: window)
        }
        Task { @MainActor [weak self] in
            guard let self, let window = self.window else { return }
            self.update?(window.attachedSheet != nil)
        }
    }

    @objc private func changed(_ note: Notification) {
        guard let parent = note.object as? NSWindow, parent === window else { return }
        update?(note.name == NSWindow.willBeginSheetNotification)
    }

    func detach() {
        NotificationCenter.default.removeObserver(self, name: NSWindow.willBeginSheetNotification, object: nil)
        NotificationCenter.default.removeObserver(self, name: NSWindow.didEndSheetNotification, object: nil)
    }
}

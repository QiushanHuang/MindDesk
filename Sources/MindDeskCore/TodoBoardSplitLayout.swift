import Foundation

/// Shared screen-space bounds for drawing and dragging the task-board divider.
public struct TodoBoardSplitLayout: Equatable, Sendable {
    public static func stacksColumns(width: Double, height: Double) -> Bool {
        width < 760 && height >= 240
    }

    /// Leave room for complete/edit controls and at least one readable line of text.
    public static func usesGroupMenu(openContentWidth: Double) -> Bool {
        openContentWidth < 392
    }

    public let availableWidth: Double
    public let minimumOpenWidth: Double
    public let maximumOpenWidth: Double

    public init(availableWidth: Double) {
        self.availableWidth = availableWidth.isFinite ? max(1, availableWidth) : 1
        let reservedDoneWidth = min(180, self.availableWidth * 0.35)
        maximumOpenWidth = min(self.availableWidth * TodoBoardColumnSplit.maximumRatio,
                               self.availableWidth - reservedDoneWidth)
        minimumOpenWidth = min(maximumOpenWidth,
                               max(self.availableWidth * TodoBoardColumnSplit.minimumRatio,
                                   min(380, self.availableWidth * 0.65)))
    }

    public func openWidth(ratio: Double) -> Double {
        let resolved = ratio.isFinite ? ratio : TodoBoardColumnSplit.defaultRatio
        return clamp(availableWidth * TodoBoardColumnSplit.clampedRatio(resolved))
    }

    public func clamp(_ width: Double) -> Double {
        min(max(width, minimumOpenWidth), maximumOpenWidth)
    }
}

/// Tracks one divider gesture without storing presentation state in preferences.
public struct TodoBoardSplitDragState: Sendable {
    private var currentOpenWidth: Double?
    private var previousTranslation: Double = 0
    private var previousAvailableWidth: Double?

    public init() {}

    public mutating func update(translation: Double, displayedOpenWidth: Double, layout: TodoBoardSplitLayout) -> Double {
        let safeWidth = displayedOpenWidth.isFinite ? displayedOpenWidth : layout.openWidth(ratio: TodoBoardColumnSplit.defaultRatio)
        guard translation.isFinite else {
            return layout.clamp(currentOpenWidth ?? safeWidth) / layout.availableWidth
        }
        // A window resize changes the coordinate space, so rebase without applying
        // translation already consumed by the preceding layout.
        if let previousAvailableWidth, previousAvailableWidth != layout.availableWidth {
            currentOpenWidth = layout.clamp(safeWidth)
            previousTranslation = translation
        }
        let width = layout.clamp((currentOpenWidth ?? safeWidth) + translation - previousTranslation)
        currentOpenWidth = width
        previousTranslation = translation
        previousAvailableWidth = layout.availableWidth
        return width / layout.availableWidth
    }
}

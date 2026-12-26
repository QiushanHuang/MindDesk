import MindDeskCore
import SwiftUI

/// Divider changes belong to layout. They must not invalidate the task projection.
struct TodoBoardColumns<Open: View, Done: View>: View {
    @AppStorage(AppPreferenceKeys.workspaceCanvasTodoColumnRatio)
    private var columnRatio = AppPreferenceDefaults.workspaceCanvasTodoColumnRatio
    @State private var drag = TodoBoardSplitDragState()
    @State private var transientRatio: Double?

    let showsDone: Bool
    @ViewBuilder let open: () -> Open
    @ViewBuilder let done: (_ narrow: Bool) -> Done

    var body: some View {
        GeometryReader { proxy in
            if !showsDone {
                open()
            } else if TodoBoardSplitLayout.stacksColumns(width: proxy.size.width, height: proxy.size.height) {
                VStack(spacing: 8) {
                    open().frame(height: max(1, (proxy.size.height - 17) * 0.6))
                    Divider()
                    done(proxy.size.width < 224)
                }
            } else {
                let dividerWidth = min(10, max(0, proxy.size.width - 1))
                let layout = TodoBoardSplitLayout(availableWidth: proxy.size.width - dividerWidth)
                let width = layout.openWidth(ratio: transientRatio ?? columnRatio)
                HStack(spacing: 0) {
                    open().frame(width: width)
                    divider(layout: layout, width: width).frame(width: dividerWidth)
                    done(layout.availableWidth - width < 224).frame(width: layout.availableWidth - width)
                }
            }
        }
    }

    private func divider(layout: TodoBoardSplitLayout, width: Double) -> some View {
        Rectangle()
            .fill(.clear)
            .overlay {
                RoundedRectangle(cornerRadius: 2)
                    .fill(.secondary.opacity(0.28))
                    .frame(width: 3)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .global)
                    .onChanged { value in
                        transientRatio = drag.update(translation: value.translation.width, displayedOpenWidth: width, layout: layout)
                    }
                    .onEnded { _ in
                        if let transientRatio { columnRatio = transientRatio }
                        reset()
                    }
            )
            .onDisappear { reset() }
            .accessibilityLabel("Open task column width")
            .accessibilityValue((width / layout.availableWidth).formatted(.percent.precision(.fractionLength(0))))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: columnRatio = layout.clamp(width + 24) / layout.availableWidth
                case .decrement: columnRatio = layout.clamp(width - 24) / layout.availableWidth
                @unknown default: break
                }
            }
            .help("Drag to resize open and done columns")
    }

    private func reset() {
        transientRatio = nil
        drag = TodoBoardSplitDragState()
    }
}

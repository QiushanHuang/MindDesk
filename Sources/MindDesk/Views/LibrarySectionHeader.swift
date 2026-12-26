import AppKit
import SwiftUI

/// The global library has several independent searches in one window.
/// Keep each field in its own heading instead of competing for a toolbar search slot.
struct LibrarySectionHeader<Actions: View>: View {
    let title: String
    let count: Int
    let prompt: String
    @Binding var query: String
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                heading.fixedSize()
                Spacer(minLength: 4)
                LibrarySearchField(prompt: prompt, text: $query).frame(width: 218)
                HStack(spacing: 6) { actions() }.fixedSize()
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    heading
                    Spacer(minLength: 0)
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 6) { actions() }.fixedSize()
                        HStack(spacing: 6) { actions() }.labelStyle(.iconOnly)
                    }
                }
                LibrarySearchField(prompt: prompt, text: $query)
            }
        }
    }

    private var heading: some View {
        HStack(spacing: 6) {
            Text(title).font(.headline).lineLimit(1)
            Text("\(count)").font(.callout.monospacedDigit()).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

struct LibrarySearchField: NSViewRepresentable {
    let prompt: String
    @Binding var text: String

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    func makeNSView(context: Context) -> NSSearchField {
        let field = NSSearchField()
        field.delegate = context.coordinator
        field.sendsSearchStringImmediately = true
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return field
    }

    func updateNSView(_ field: NSSearchField, context: Context) {
        context.coordinator.text = $text
        field.placeholderString = prompt
        field.setAccessibilityLabel(prompt)
        if field.stringValue != text { field.stringValue = text }
    }

    @MainActor
    final class Coordinator: NSObject, NSSearchFieldDelegate {
        var text: Binding<String>
        init(text: Binding<String>) { self.text = text }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSSearchField else { return }
            text.wrappedValue = field.stringValue
        }
    }
}

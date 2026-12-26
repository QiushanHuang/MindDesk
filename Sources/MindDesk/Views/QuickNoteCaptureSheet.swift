import SwiftUI

struct QuickNoteDraft: Equatable {
    var title = ""
    var text = ""

    var canSave: Bool { Self.hasText(text) }
    var needsDiscardConfirmation: Bool { canSave || Self.hasText(title) }

    private static func hasText(_ value: String) -> Bool {
        value.rangeOfCharacter(from: .whitespacesAndNewlines.inverted) != nil
    }

    var note: (title: String, body: String)? {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return nil }
        let explicit = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard explicit.isEmpty else { return (explicit, body) }
        // Pasted notes can be long. Generating a title only needs the beginning.
        let firstLine = body.prefix(80).prefix(while: { !$0.isNewline })
        return (firstLine.trimmingCharacters(in: .whitespacesAndNewlines), body)
    }

    func save(_ action: (String, String) throws -> Void) rethrows -> Bool {
        guard let note else { return false }
        try action(note.title, note.body)
        return true
    }
}

struct QuickNoteCaptureSheet: View {
    let save: (String, String) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool
    @State private var draft = QuickNoteDraft()
    @State private var errorMessage: String?
    @State private var confirmDiscard = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Quick note", systemImage: "square.and.pencil")
                .font(.title2.bold())
            LabeledContent("Title") {
                TextField("Use the first line", text: $draft.title)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityLabel("Title (optional)")
                    .accessibilityHint("Leave blank to use the first line of your note.")
            }
            Text("Note")
                .font(.callout.weight(.medium))
            TextEditor(text: $draft.text)
                .font(.body)
                .focused($focused)
                .scrollContentBackground(.hidden)
                .padding(6)
                .frame(minHeight: 200)
                .background(.background)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(focused ? Color.accentColor.opacity(0.7) : Color.secondary.opacity(0.3),
                                      lineWidth: focused ? 2 : 1)
                        .allowsHitTesting(false)
                }
                .overlay(alignment: .topLeading) {
                    if draft.text.isEmpty {
                        Text("Write or paste your note…")
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .accessibilityLabel("Note content")
            if let errorMessage {
                Text(errorMessage)
                    .font(.callout)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            HStack {
                Button("Cancel") {
                    if draft.needsDiscardConfirmation { confirmDiscard = true }
                    else { dismiss() }
                }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Save to canvas") {
                    do {
                        if try draft.save(save) { dismiss() }
                    } catch {
                        errorMessage = "Couldn’t save the note. \(error.localizedDescription)"
                        focused = true
                    }
                }
                .keyboardShortcut(.return, modifiers: .command)
                .help("Save to canvas (⌘ Return)")
                .buttonStyle(.borderedProminent)
                .disabled(!draft.canSave)
            }
        }
        .padding(24)
        .frame(width: 560)
        .frame(minHeight: 420, idealHeight: 460)
        .onAppear { focused = true }
        .onChange(of: draft) { _, _ in errorMessage = nil }
        .interactiveDismissDisabled(draft.needsDiscardConfirmation)
        .alert("Discard this note?", isPresented: $confirmDiscard) {
            Button("Keep Editing", role: .cancel) { focused = true }
            Button("Discard Note", role: .destructive) { dismiss() }
        } message: {
            Text("Your draft hasn’t been added to the canvas.")
        }
    }
}

import SwiftUI

struct OrganizationRequestInspector: View {
    let inspection: OrganizationRequestInspection
    let close: () -> Void
    @State private var showPrevious = false
    private var json: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let request = showPrevious ? inspection.request : inspection.outgoingRequest
        return (try? encoder.encode(request)).map { String(decoding: $0, as: UTF8.self) } ?? "Request could not be encoded."
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                if inspection.freshRequest != nil {
                    Picker("Request", selection: $showPrevious) {
                        Text("Next request").tag(false)
                        Text("Used for this preview").tag(true)
                    }.pickerStyle(.segmented).labelsHidden().fixedSize()
                } else {
                    Text(inspection.title).font(.title2.weight(.semibold))
                }
                Spacer()
                Button("Done", action: close).keyboardShortcut(.cancelAction)
            }
            Text("Only selected cards can change. Reference cards and links provide context.")
                .font(.callout).foregroundStyle(.secondary)
            ScrollView {
                Text(json).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(12)
            }.background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
        }.padding(24).frame(minWidth: 660, idealWidth: 760, minHeight: 560)
    }
}

struct OrganizationWorkflowEditor: View {
    @State private var draft: [OrganizationWorkflow]
    @State private var errorMessage: String?
    @State private var confirmDiscard = false
    @FocusState private var focusedTitle: String?
    private let initialDraft: [OrganizationWorkflow]
    private let seedID: String?
    private let onClose: (() -> Void)?
    let save: ([OrganizationWorkflow]) throws -> Void
    @Environment(\.dismiss) private var dismiss

    init(workflows: [OrganizationWorkflow], seed: OrganizationWorkflow?, onClose: (() -> Void)? = nil,
         save: @escaping ([OrganizationWorkflow]) throws -> Void) {
        initialDraft = workflows + (seed.map { [$0] } ?? [])
        _draft = State(initialValue: initialDraft)
        seedID = seed?.id
        self.onClose = onClose
        self.save = save
    }
    private func close() {
        if let onClose { onClose() }
        else { dismiss() }
    }
    private var validationMessage: String? {
        do { try OrganizationWorkflowLibrary.validate(draft); return nil } catch { return error.localizedDescription }
    }
    var body: some View {
        let issue = validationMessage
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Saved workflows").font(.title2.weight(.semibold))
                Spacer()
                Button("Cancel") {
                    if initialDraft == draft { close() }
                    else { confirmDiscard = true }
                }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    do { try save(draft); close() } catch { errorMessage = error.localizedDescription }
                }.keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent).disabled(issue != nil)
            }
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 16) {
                        if draft.isEmpty { ContentUnavailableView("No saved workflows", systemImage: "slider.horizontal.3") }
                        ForEach($draft) { $workflow in
                            GroupBox {
                                VStack(alignment: .leading, spacing: 10) {
                                    HStack {
                                        TextField("Workflow name", text: $workflow.title, axis: .vertical)
                                            .lineLimit(1...3)
                                            .font(.headline)
                                            .focused($focusedTitle, equals: workflow.id)
                                            .accessibilityLabel("Workflow name")
                                        Button {
                                            draft.append(workflow.duplicate())
                                        } label: { Image(systemName: "plus.square.on.square") }
                                            .help("Duplicate workflow").disabled(draft.count >= OrganizationWorkflowLibrary.maximumCount)
                                            .accessibilityLabel("Duplicate \(workflow.title)")
                                        Button(role: .destructive) {
                                            let removed = workflow.id
                                            draft.removeAll { $0.id == removed }
                                        } label: { Image(systemName: "trash") }
                                            .help("Remove from this draft")
                                            .accessibilityLabel("Remove \(workflow.title) from this draft")
                                    }
                                    Picker("Action", selection: $workflow.intent) {
                                        ForEach(OrganizationIntent.allCases, id: \.self) { Text($0.title).tag($0) }
                                    }
                                    Picker("Context", selection: $workflow.scope) {
                                        ForEach(OrganizationContextScope.allCases) { Text($0.title).tag($0) }
                                    }
                                    Text("Instructions").font(.callout.weight(.medium))
                                    TextEditor(text: $workflow.instructions).font(.body).frame(minHeight: 90)
                                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(.quaternary).allowsHitTesting(false))
                                        .accessibilityLabel("Instructions for \(workflow.title)")
                                    if workflow.instructions.utf8.count >= 3_200 {
                                        Text("\(workflow.instructions.utf8.count) / 4,000 bytes").font(.caption).foregroundStyle(.secondary)
                                    }
                                }.padding(6)
                            }.id(workflow.id)
                        }
                    }
                }
                .onAppear {
                    if let seedID {
                        proxy.scrollTo(seedID, anchor: .top)
                        focusedTitle = seedID
                    }
                }
                .onChange(of: draft.count) { old, new in
                    if new > old, let added = draft.last?.id {
                        proxy.scrollTo(added, anchor: .top)
                        focusedTitle = added
                    }
                }
            }
            if let message = errorMessage ?? issue { Text(message).font(.caption).foregroundStyle(.red) }
            HStack {
                Button("Add workflow", systemImage: "plus") {
                    draft.append(.init(id: UUID().uuidString, title: "New workflow", intent: .summarize, scope: .selection, instructions: ""))
                }.disabled(draft.count >= OrganizationWorkflowLibrary.maximumCount)
                Spacer()
                Text("\(draft.count) / \(OrganizationWorkflowLibrary.maximumCount)")
                    .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                    .accessibilityLabel("\(draft.count) of \(OrganizationWorkflowLibrary.maximumCount) workflows")
            }
        }.padding(24).frame(minWidth: 640, idealWidth: 720, minHeight: 540, idealHeight: 700)
            .background(Color(nsColor: .windowBackgroundColor))
            .onChange(of: draft) { _, _ in errorMessage = nil }
            .interactiveDismissDisabled(draft != initialDraft)
            .alert("Discard workflow edits?", isPresented: $confirmDiscard) {
                Button("Keep Editing", role: .cancel) {}
                Button("Discard Edits", role: .destructive) { close() }
            } message: {
                Text("Saved workflows will stay unchanged.")
            }
    }
}

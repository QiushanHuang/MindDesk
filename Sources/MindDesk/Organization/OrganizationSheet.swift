import SwiftData
import SwiftUI

extension OrganizationIntent {
    var title: String {
        switch self {
        case .summarize: "Summarize"
        case .classify: "Suggest groups"
        case .extractTasks: "Extract tasks"
        case .arrange: "Arrange canvas"
        }
    }

    var explanation: String {
        switch self {
        case .summarize: "Create a summary note. Your original cards stay unchanged."
        case .classify: "Suggest meaningful groups, then place the chosen cards in named frames."
        case .extractTasks: "Turn actionable items into workspace tasks with their source cards."
        case .arrange: "Organize selected cards into readable groups with room between them."
        }
    }
}

struct OrganizationSheet: View {
    let selection: OrganizationSelection
    let apply: (OrganizationProposal, OrganizationRequest) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @AppStorage(OrganizationWorkflowLibrary.storageKey) private var savedWorkflowsRaw = ""
    @State private var workflows: [OrganizationWorkflow] = []
    @State private var workflowIssue: String?
    @State private var selectedWorkflowID = ""
    @State private var intent: OrganizationIntent = .summarize
    @State private var scope: OrganizationContextScope = .selection
    @State private var instructions = ""
    @State private var session = OrganizationPreviewSession()
    @State private var operation: Task<Void, Never>?
    @State private var errorMessage: String?
    @State private var cancelled = false
    @State private var includedExpanded = true
    @State private var settingsExpanded = false
    @State private var panel: Panel?
    @State private var discardAction: DiscardAction?

    private enum Panel {
        case inspect(OrganizationRequestInspection)
        case workflows(OrganizationWorkflowDraft)
    }

    private enum DiscardAction { case close, restore }

    var body: some View {
        VStack(spacing: 0) {
            // One modal surface. Inspecting freezes the exact request at the moment
            // of the click, even if an in-flight generation finishes while reading.
            switch panel {
            case .inspect(let inspection):
                OrganizationRequestInspector(inspection: inspection) { panel = nil }
            case .workflows(let edit):
                OrganizationWorkflowEditor(workflows: edit.workflows, seed: edit.seed, onClose: { panel = nil }) { updated in
                    savedWorkflowsRaw = try edit.encodedReplacement(updated, current: savedWorkflowsRaw)
                }
            case nil:
                organizer
            }
        }
        .frame(minWidth: 660, idealWidth: 760, minHeight: 560, idealHeight: 740)
        .background(Color(nsColor: .windowBackgroundColor))
        .onChange(of: savedWorkflowsRaw, initial: true) { _, raw in
            do {
                workflows = try OrganizationWorkflowLibrary.decode(raw)
                workflowIssue = nil
            } catch {
                workflows = []
                workflowIssue = "Saved workflows could not be read. The stored library has been preserved."
            }
            reconcileWorkflowSelection()
        }
        .onChange(of: intent) { _, _ in settingsChanged() }
        .onChange(of: scope) { _, _ in settingsChanged() }
        .onChange(of: instructions) { _, _ in settingsChanged() }
        .onDisappear { operation?.cancel() }
        .interactiveDismissDisabled(session.busy || session.hasEdits || panel != nil)
    }

    private var organizer: some View {
        let request = selection.request(intent: intent, scope: scope, instructions: instructions)
        let preview = session.matchingPreview(for: request)
        let issue = preview == nil ? validationIssue(request) : nil
        let editIssue = preview?.editIssue
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("Organize with Codex", systemImage: "sparkles")
                    .font(.title2.bold())
                Spacer()
                Button("Inspect request", systemImage: "doc.text.magnifyingglass") {
                    let inspection = session.inspection(for: request)
                    do {
                        if !session.busy {
                            try selection.validateCurrent(inspection.outgoingRequest, in: modelContext)
                        }
                        panel = .inspect(inspection)
                    } catch { errorMessage = error.localizedDescription }
                }
            }
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if preview != nil {
                            HStack {
                                Text("\(intent.title) · \(scope.title)").font(.headline)
                                Spacer()
                                Button(settingsExpanded ? "Hide settings" : "Edit settings") {
                                    settingsExpanded.toggle()
                                }.disabled(session.busy)
                            }
                        }
                        if preview == nil || settingsExpanded {
                            controls
                        }
                        if let workflowIssue { Text(workflowIssue).font(.caption).foregroundStyle(.orange) }
                        if let issue { Text(issue).font(.callout).foregroundStyle(.orange) }
                        if preview == nil, let prior = session.preview {
                            Button("Return to previous settings", systemImage: "arrow.uturn.backward") {
                                restoreSettings(prior.request)
                            }
                            .disabled(session.busy)
                        }
                        OrganizationContextView(request: request, expanded: $includedExpanded)
                        if let preview {
                            OrganizationProposalEditor(
                                intent: preview.request.intent,
                                cards: request.cards,
                                proposal: Binding(
                                    get: { session.preview?.id == preview.id ? session.preview?.draft ?? preview.draft : preview.draft },
                                    set: { session.edit($0, id: preview.id); errorMessage = nil }
                                )
                            )
                            .disabled(session.busy)
                            .id(preview.id)
                        }
                    }
                    .padding(3)
                    .id("request")
                }
                .onChange(of: preview?.id) { _, newValue in
                    if newValue != nil { proxy.scrollTo("request", anchor: .top) }
                }
            }
            Divider()
            if let preview {
                HStack(alignment: .center, spacing: 12) {
                    TextField("Feedback for a new preview", text: $session.feedback, axis: .vertical)
                        .lineLimit(1...3)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityLabel("Revision feedback")
                        .onChange(of: session.feedback) { _, _ in errorMessage = nil }
                    if session.canRestore {
                        Button("Previous preview", systemImage: "arrow.uturn.backward") {
                            if session.hasEdits { discardAction = .restore }
                            else { restorePrevious() }
                        }
                        .help("Restore the preceding preview, including your edits")
                    }
                }.disabled(session.busy)
                if let editIssue {
                    Text(editIssue).font(.callout).foregroundStyle(.orange)
                } else if preview.request.intent == .extractTasks && preview.draft.tasks.isEmpty {
                    Text("No actionable tasks found. Try different instructions or select other cards.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                if session.feedback.utf8.count > OrganizationRequest.guidanceByteLimit {
                    Text("Shorten the feedback to 4,000 UTF-8 bytes.").font(.callout).foregroundStyle(.orange)
                }
            }
            if let errorMessage {
                Text(errorMessage).foregroundStyle(.red).textSelection(.enabled)
            }
            HStack(spacing: 12) {
                Button(session.busy ? "Cancel generation" : "Close") {
                    if session.busy { operation?.cancel() }
                    else if session.hasEdits { discardAction = .close }
                    else { dismiss() }
                }.keyboardShortcut(.cancelAction)
                if cancelled {
                    Text("Generation cancelled.").font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                if session.busy {
                    ProgressView().controlSize(.small)
                    Text("Preparing a preview…").foregroundStyle(.secondary)
                } else if let preview {
                    Button(session.hasFeedback ? "Revise preview" : "Generate again") { generate(request) }
                        .disabled(session.feedback.utf8.count > OrganizationRequest.guidanceByteLimit)
                    Button("Apply changes") {
                        do { try apply(preview.draft, preview.request); dismiss() }
                        catch { errorMessage = error.localizedDescription }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(editIssue != nil || (preview.request.intent == .extractTasks && preview.draft.tasks.isEmpty))
                    .help("Apply the displayed preview. Feedback only goes to Codex when you revise.")
                } else {
                    Button("Generate preview") { generate(request) }
                        .buttonStyle(.borderedProminent)
                        .disabled(issue != nil)
                }
            }
        }
        .padding(24)
        .alert("Discard your preview edits?", isPresented: Binding(
            get: { discardAction != nil }, set: { if !$0 { discardAction = nil } }
        ), presenting: discardAction) { action in
            Button("Keep Editing", role: .cancel) {}
            Button("Discard Edits", role: .destructive) {
                switch action {
                case .restore: restorePrevious()
                case .close: dismiss()
                }
            }
        } message: { _ in
            Text("The current draft and feedback will be lost. The canvas stays unchanged.")
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 12) {
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 12) {
                GridRow {
                    Text("Workflow")
                    HStack {
                        Picker("Workflow", selection: $selectedWorkflowID) {
                            Text("Custom settings").tag("")
                            ForEach(workflows) { Text($0.title).tag($0.id) }
                        }
                        .labelsHidden()
                        .frame(maxWidth: 250, alignment: .leading)
                        .onChange(of: selectedWorkflowID) { _, id in
                            guard let workflow = workflows.first(where: { $0.id == id }) else { return }
                            intent = workflow.intent
                            scope = workflow.scope
                            instructions = workflow.instructions
                        }
                        Button("Save workflow…") {
                            let seed = OrganizationWorkflow(id: UUID().uuidString, title: "My workflow",
                                                            intent: intent, scope: scope, instructions: instructions)
                            panel = .workflows(.init(workflows: workflows, seed: seed, source: savedWorkflowsRaw))
                        }
                        .disabled(workflows.count >= OrganizationWorkflowLibrary.maximumCount ||
                                  instructions.utf8.count > OrganizationRequest.guidanceByteLimit || workflowIssue != nil)
                        Button("Manage…") {
                            panel = .workflows(.init(workflows: workflows, seed: nil, source: savedWorkflowsRaw))
                        }.disabled(workflowIssue != nil)
                    }
                }
                GridRow {
                    Text("Action")
                    HStack {
                        ViewThatFits(in: .horizontal) {
                            actionPicker.pickerStyle(.segmented).fixedSize()
                            actionPicker.pickerStyle(.menu)
                        }
                        InformationButton(subject: intent.title, text: intent.explanation)
                    }
                }
                GridRow {
                    Text("Context")
                    Picker("Context", selection: $scope) {
                        ForEach(OrganizationContextScope.allCases) { Text($0.title).tag($0) }
                    }.labelsHidden().frame(maxWidth: 250, alignment: .leading)
                }
            }
            TextField("Instructions for this run (optional)", text: $instructions, axis: .vertical)
                .lineLimit(2...4)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel("Instructions for this run (optional)")
        }
        .disabled(session.busy)
    }

    private var actionPicker: some View {
        Picker("Action", selection: $intent) {
            ForEach(OrganizationIntent.allCases, id: \.self) { item in Text(item.title).tag(item) }
        }.labelsHidden()
    }

    private func validationIssue(_ request: OrganizationRequest) -> String? {
        do { try request.validate(); return nil }
        catch { return error.localizedDescription }
    }

    private func reconcileWorkflowSelection() {
        guard let workflow = workflows.first(where: { $0.id == selectedWorkflowID }),
              workflow.intent == intent, workflow.scope == scope, workflow.instructions == instructions else {
            selectedWorkflowID = ""
            return
        }
    }

    private func settingsChanged() {
        reconcileWorkflowSelection()
        errorMessage = nil
        cancelled = false
    }

    private func restoreSettings(_ request: OrganizationRequest) {
        intent = request.intent
        scope = request.contextScope
        instructions = request.instructions
        settingsExpanded = false
        includedExpanded = false
        errorMessage = nil
        cancelled = false
    }

    private func restorePrevious() {
        if let request = session.restorePrevious() { restoreSettings(request) }
    }

    private func generate(_ current: OrganizationRequest) {
        let request: OrganizationRequest
        do {
            guard let next = try session.begin(current) else { return }
            request = next
        } catch {
            errorMessage = error.localizedDescription
            return
        }
        errorMessage = nil
        cancelled = false
        operation = Task { @MainActor in
            defer { operation = nil }
            do {
                try Task.checkCancellation()
                try selection.validateCurrent(request, in: modelContext)
                let result = try await CodexOrganizationService().generate(request: request)
                try Task.checkCancellation()
                session.accept(result)
                includedExpanded = false
                settingsExpanded = false
            } catch {
                session.stop()
                if Task.isCancelled || error is CancellationError { cancelled = true }
                else { errorMessage = error.localizedDescription }
            }
        }
    }
}

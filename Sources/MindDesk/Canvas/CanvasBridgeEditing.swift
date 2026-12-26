import MindDeskCore
import SwiftData
import SwiftUI

/// Cheap bounds for transient gestures. Never rebuild or serialize the graph
/// while a pointer, magnification or scroll event is in flight.
struct CanvasEditingBounds {
    let paired: Bool

    var zoom: ClosedRange<Double> {
        paired ? WorkweftCanvasLimits.zoom : CanvasNodeMetrics.zoomMinimum...CanvasNodeMetrics.zoomMaximum
    }

    func position(_ value: Double) -> Double {
        guard paired, value.isFinite else { return value }
        return min(max(value, WorkweftCanvasLimits.position.lowerBound), WorkweftCanvasLimits.position.upperBound)
    }

    /// Near a world boundary, clamping a fitted camera offset alone can put
    /// the requested card outside the window. Limit the zoom instead so the
    /// card stays centered and the next user gesture starts at a legal offset.
    func maximumCenteredZoom(for bounds: CanvasFrameRect, surface: CGSize) -> Double {
        guard paired else { return zoom.upperBound }
        let range = WorkweftCanvasLimits.position
        func limit(center: Double, midpoint: Double) -> Double {
            if center > 0 { return (midpoint - range.lowerBound) / center }
            if center < 0 { return (range.upperBound - midpoint) / -center }
            return zoom.upperBound
        }
        let x = limit(center: bounds.x + bounds.width / 2, midpoint: surface.width / 2)
        let y = limit(center: bounds.y + bounds.height / 2, midpoint: surface.height / 2)
        return max(zoom.lowerBound, min(zoom.upperBound, x, y))
    }

    func size(width: Double, height: Double) -> CanvasNodeSize {
        guard paired else { return CanvasNodeSize(width: width, height: height) }
        let w = WorkweftCanvasLimits.width, h = WorkweftCanvasLimits.height
        return CanvasNodeSize(
            width: width.isFinite ? min(max(width, w.lowerBound), w.upperBound) : w.lowerBound,
            height: height.isFinite ? min(max(height, h.lowerBound), h.upperBound) : h.lowerBound
        )
    }

    func translation(_ delta: CGSize, starts: [String: CanvasNodeDragStart]) -> CGSize {
        guard paired, !starts.isEmpty else { return delta }
        // Clamp the translation once for the whole selection. Clamping each
        // card separately would distort a frame at the edge of the canvas.
        let range = WorkweftCanvasLimits.position
        var minX = -Double.infinity, minY = minX, maxX = Double.infinity, maxY = maxX
        for start in starts.values {
            minX = max(minX, range.lowerBound - start.x)
            minY = max(minY, range.lowerBound - start.y)
            maxX = min(maxX, range.upperBound - start.x)
            maxY = min(maxY, range.upperBound - start.y)
        }
        guard minX <= maxX, minY <= maxY else { return .zero }
        return CGSize(width: min(max(delta.width, minX), maxX), height: min(max(delta.height, minY), maxY))
    }
}

struct PairedCardText: Equatable {
    var title: String
    var body: String

    static func == (lhs: Self, rhs: Self) -> Bool {
        // A composed and a decomposed accent may look equal but count
        // differently under the bridge's scalar and byte limits.
        lhs.title.utf8.elementsEqual(rhs.title.utf8) && lhs.body.utf8.elementsEqual(rhs.body.utf8)
    }

    var validationMessage: String? {
        let titleCount = title.unicodeScalars.count
        let limit = WorkweftCanvasLimits.titleScalars
        guard limit.contains(titleCount) else {
            return "Use \(limit.lowerBound)–\(limit.upperBound) Unicode code points for the title. It has \(titleCount)."
        }
        let bodyCount = body.unicodeScalars.count
        guard bodyCount <= WorkweftCanvasLimits.bodyScalars else {
            return "Shorten the note to \(WorkweftCanvasLimits.bodyScalars) Unicode code points. It has \(bodyCount)."
        }
        return nil
    }

    func canRepair(_ original: Self) -> Bool {
        if original.validationMessage != nil { return true }
        // Escaped characters and emoji do not occupy one byte each on the wire.
        let encoder = JSONEncoder()
        guard let old = try? encoder.encode([original.title, original.body]),
              let new = try? encoder.encode([title, body]) else { return false }
        return new.count < old.count
    }
}

struct PairedCardDraft: Identifiable {
    let id: String
    let canvasID: String
    let original: PairedCardText
    let isFrame: Bool
    let readOnlyReason: String?

    init(_ node: CanvasNodeModel) {
        id = node.id
        canvasID = node.canvasId
        original = PairedCardText(title: node.title, body: node.body)
        isFrame = node.nodeType == .groupFrame
        if CanvasNoteCardEditingPolicy.isLinkedReference(objectType: node.objectType) {
            readOnlyReason = "Linked text is managed in Workweft."
        } else if node.locked {
            readOnlyReason = "This card is locked."
        } else {
            readOnlyReason = nil
        }
    }
}

@MainActor
enum CanvasBridgeEditing {
    static func requireCleanContext(_ canvas: CanvasModel, context: ModelContext) throws {
        guard canvas.modelContext === context, !canvas.isDeleted, canvas.workweftBridgeState != nil else {
            throw WorkweftBridgeError("The paired canvas is no longer available.")
        }
        guard !context.hasChanges else {
            throw WorkweftBridgeError("Finish saving other edits before changing this paired canvas.")
        }
    }

    /// Only called at commit boundaries. Includes hidden references, encoded
    /// size and relationships that cannot be inferred from visible counts.
    static func save(
        _ canvas: CanvasModel, context: ModelContext, allowingRepair: Bool = false
    ) throws -> String? {
        let warning = try validate(canvas, context: context, allowingRepair: allowingRepair)
        try context.save()
        return warning
    }

    private static func validate(
        _ canvas: CanvasModel, context: ModelContext, allowingRepair: @autoclosure () -> Bool,
        proposedText: WorkweftBridgeService.CardTextEdit? = nil
    ) throws -> String? {
        guard canvas.workweftBridgeState != nil else { return nil }
        do {
            try WorkweftBridgeService.validatePendingEdits(canvas, context: context, proposedText: proposedText)
            return nil
        } catch let error as WorkweftBridgeError {
            // Permit incremental corrections only if the persisted graph
            // already failed validation before this edit.
            guard allowingRepair(), try previouslyInvalid(canvas.id, in: context.container) else { throw error }
            return "Correction saved. More changes are needed before export. \(error.localizedDescription)"
        }
    }

    private static func previouslyInvalid(_ id: String, in container: ModelContainer) throws -> Bool {
        let previous = ModelContext(container)
        previous.autosaveEnabled = false
        guard let existing = try previous.fetch(FetchDescriptor<CanvasModel>(
            predicate: #Predicate { $0.id == id }
        )).first, existing.workweftBridgeState != nil else { return false }
        do {
            try WorkweftBridgeService.validatePendingEdits(existing, context: previous)
            return false
        } catch is WorkweftBridgeError {
            return true
        }
    }

    static func insert(
        _ node: CanvasNodeModel, canvas: CanvasModel, context: ModelContext
    ) throws {
        if canvas.workweftBridgeState != nil {
            try requireCleanContext(canvas, context: context)
            guard node.canvasId == canvas.id, node.nodeType == .note || node.nodeType == .groupFrame,
                  node.objectType == nil else { throw WorkweftBridgeError("Add only local notes or frames here.") }
            if let issue = PairedCardText(title: node.title, body: node.body).validationMessage {
                throw WorkweftBridgeError(issue)
            }
            guard WorkweftCanvasLimits.position.contains(node.x), WorkweftCanvasLimits.position.contains(node.y) else {
                throw WorkweftBridgeError("Pan closer to the canvas origin and try again.")
            }
        }
        context.insert(node)
        do { _ = try save(canvas, context: context) }
        catch { context.rollback(); throw error }
    }

    static func insert(_ edge: CanvasEdgeModel, canvas: CanvasModel, context: ModelContext) throws {
        if canvas.workweftBridgeState != nil {
            try requireCleanContext(canvas, context: context)
            guard edge.canvasId == canvas.id, edge.label.unicodeScalars.count <= WorkweftCanvasLimits.labelScalars else {
                throw WorkweftBridgeError("Use up to \(WorkweftCanvasLimits.labelScalars) Unicode code points for a link label.")
            }
        }
        context.insert(edge)
        do { _ = try save(canvas, context: context) }
        catch { context.rollback(); throw error }
    }

    static func saveText(
        _ text: PairedCardText, draft: PairedCardDraft, node: CanvasNodeModel,
        canvas: CanvasModel, context: ModelContext
    ) throws -> String? {
        try requireCleanContext(canvas, context: context)
        guard node.modelContext === context, !node.isDeleted, node.id == draft.id,
              node.canvasId == draft.canvasID, canvas.id == draft.canvasID,
              draft.readOnlyReason == nil, !node.locked,
              !CanvasNoteCardEditingPolicy.isLinkedReference(objectType: node.objectType),
              node.nodeType == (draft.isFrame ? .groupFrame : .note),
              PairedCardText(title: node.title, body: node.body) == draft.original else {
            throw WorkweftBridgeError("This card changed or is read-only. Copy your draft before closing.")
        }
        if let issue = text.validationMessage { throw WorkweftBridgeError(issue) }
        guard text != draft.original else { return nil }
        let warning = try validate(canvas, context: context, allowingRepair: text.canRepair(draft.original),
            proposedText: .init(nativeNodeID: node.id, title: text.title, body: text.body))
        let originalDate = node.updatedAt
        node.title = text.title
        node.body = text.body
        node.updatedAt = .now
        do {
            try context.save()
            return warning
        } catch {
            // Older SwiftData versions can clear hasChanges without refreshing
            // an observed instance. Restore its fields before discarding changes.
            node.title = draft.original.title
            node.body = draft.original.body
            node.updatedAt = originalDate
            context.rollback()
            throw error
        }
    }
}

/// Paired text stays in a draft until both the field and whole graph validate.
/// A rejected paste remains available to edit or copy, even after focus moves.
struct PairedCardTextSheet: View {
    let draft: PairedCardDraft
    let save: (PairedCardText) throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var text: PairedCardText
    @State private var errorMessage: String?
    @State private var confirmDiscard = false

    init(draft: PairedCardDraft, save: @escaping (PairedCardText) throws -> Void) {
        self.draft = draft
        self.save = save
        _text = State(initialValue: draft.original)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let reason = draft.readOnlyReason {
                Label(reason, systemImage: "lock").foregroundStyle(.secondary)
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(text.title).font(.title2.bold())
                        Text(text.body)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                }
                HStack {
                    Spacer()
                    Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
                }
            } else {
                let validation = text.validationMessage
                Label(draft.isFrame ? "Edit frame" : "Edit note", systemImage: "pencil")
                    .font(.title2.bold())
                TextField("Title", text: $text.title).textFieldStyle(.roundedBorder)
                    .accessibilityLabel("Card title")
                TextEditor(text: $text.body)
                    .frame(minHeight: 180)
                    .accessibilityLabel("Card text")
                    .overlay { RoundedRectangle(cornerRadius: 6).stroke(.quaternary).allowsHitTesting(false) }
                if let issue = validation ?? errorMessage {
                    Label(issue, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
                HStack {
                    Spacer()
                    Button("Cancel") {
                        if text == draft.original { dismiss() } else { confirmDiscard = true }
                    }
                    .keyboardShortcut(.cancelAction)
                    Button("Save") {
                        do { try save(text); dismiss() }
                        catch { errorMessage = error.localizedDescription }
                    }
                    .keyboardShortcut(.return, modifiers: .command)
                    .buttonStyle(.borderedProminent)
                    .disabled(text == draft.original || validation != nil)
                }
            }
        }
        .padding(22)
        .frame(width: 520)
        .frame(minHeight: 390, idealHeight: 420)
        .onChange(of: text) { _, _ in errorMessage = nil }
        .interactiveDismissDisabled(text != draft.original)
        .alert("Discard changes?", isPresented: $confirmDiscard) {
            Button("Keep Editing", role: .cancel) {}
            Button("Discard", role: .destructive) { dismiss() }
        } message: { Text("The saved card will keep its previous text.") }
    }
}

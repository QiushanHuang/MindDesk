import Foundation

/// The visible draft survives retries until a replacement actually succeeds.
/// Keep one previous version in memory for this sheet only.
struct OrganizationPreviewSession {
    struct Preview: Identifiable {
        let id = UUID()
        let request: OrganizationRequest
        let original: OrganizationProposal
        var draft: OrganizationProposal

        init(request: OrganizationRequest, proposal: OrganizationProposal) {
            self.request = request
            original = proposal
            draft = proposal
        }

        var editIssue: String? {
            do { try draft.validateEdits(for: request.intent); return nil }
            catch { return error.localizedDescription }
        }
    }

    private(set) var preview: Preview?
    private var previous: Preview?
    private var inFlight: OrganizationRequest?
    var feedback = ""

    var busy: Bool { inFlight != nil }
    var canRestore: Bool { previous != nil && !busy }
    var hasFeedback: Bool { !feedback.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var hasEdits: Bool { hasFeedback || preview?.draft != preview?.original }

    func matchingPreview(for request: OrganizationRequest) -> Preview? {
        guard let preview, preview.request.sourceID == request.sourceID,
              preview.request.workspaceID == request.workspaceID, preview.request.canvasID == request.canvasID,
              preview.request.intent == request.intent, preview.request.contextScope == request.contextScope,
              preview.request.instructions == request.instructions else { return nil }
        return preview
    }

    func inspection(for current: OrganizationRequest) -> OrganizationRequestInspection {
        let matching = matchingPreview(for: current)
        var revision: OrganizationRequest?
        if let matching, hasFeedback {
            revision = current
            revision?.previousProposal = matching.draft
            revision?.revisionFeedback = feedback
        }
        return .resolve(current: current, generated: matching?.request, inFlight: inFlight, revision: revision)
    }

    mutating func begin(_ current: OrganizationRequest) throws -> OrganizationRequest? {
        guard !busy else { return nil }
        let request = inspection(for: current).outgoingRequest
        try request.validate()
        inFlight = request
        return request
    }

    mutating func accept(_ result: OrganizationProposal) {
        guard let request = inFlight else { return }
        previous = preview
        preview = .init(request: request, proposal: result)
        feedback = ""
        inFlight = nil
    }

    mutating func stop() { inFlight = nil }

    mutating func edit(_ draft: OrganizationProposal, id: UUID) {
        guard !busy, preview?.id == id else { return }
        preview?.draft = draft
    }

    mutating func restorePrevious() -> OrganizationRequest? {
        guard !busy, let previous else { return nil }
        preview = previous
        self.previous = nil
        feedback = ""
        return previous.request
    }
}

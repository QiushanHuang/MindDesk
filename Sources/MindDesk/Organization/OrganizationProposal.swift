import Foundation

enum OrganizationIntent: String, Codable, CaseIterable, Sendable {
    case summarize, classify, extractTasks, arrange
}

struct OrganizationCard: Codable, Equatable, Identifiable, Sendable {
    static let unavailableKind = "unavailableReference"
    var id: String
    var title: String
    var body: String
    var kind: String
    var parentID: String? = nil
    var locked: Bool = false
}

enum OrganizationContextScope: String, Codable, CaseIterable, Identifiable, Sendable {
    case selection, neighbors
    var id: String { rawValue }
    var title: String { self == .selection ? "Selection + groups" : "Selection + neighbors" }
}

struct OrganizationLink: Codable, Equatable, Sendable {
    var id: String
    var sourceID: String
    var targetID: String
    var label: String
    var sourceArrow: String
    var targetArrow: String

    var directionSymbol: String {
        switch (sourceArrow == "arrow", targetArrow == "arrow") {
        case (true, true): "↔"
        case (true, false): "←"
        case (false, true): "→"
        case (false, false): "—"
        }
    }
}

struct OrganizationRequest: Codable, Equatable, Sendable {
    static let guidanceByteLimit = 4_000
    var workspaceID: String
    var canvasID: String
    var intent: OrganizationIntent
    var cards: [OrganizationCard]
    var sourceID: String = ""
    var contextScope: OrganizationContextScope = .selection
    var referenceCards: [OrganizationCard] = []
    var links: [OrganizationLink] = []
    var instructions: String = ""
    var revisionFeedback: String = ""
    var previousProposal: OrganizationProposal? = nil

    func validate() throws {
        guard !cards.isEmpty, cards.count <= 100, Set(cards.map(\.id)).count == cards.count else {
            throw OrganizationError.invalidInput("Choose between 1 and 100 distinct cards.")
        }
        try checkedText(workspaceID, maximum: 200)
        try checkedText(canvasID, maximum: 200)
        guard referenceCards.count <= 100, links.count <= 400,
              Set(referenceCards.map(\.id)).count == referenceCards.count,
              Set(cards.map(\.id)).isDisjoint(with: referenceCards.map(\.id)),
              Set(links.map(\.id)).count == links.count else {
            throw OrganizationError.invalidInput("The context is too large or contains ambiguous object IDs. Choose fewer cards or Selection + groups.")
        }
        try checkedText(instructions, maximum: Self.guidanceByteLimit, allowEmpty: true, field: "Instructions")
        try checkedText(revisionFeedback, maximum: Self.guidanceByteLimit, allowEmpty: true, field: "Feedback")
        let knownIDs = Set((cards + referenceCards).map(\.id))
        for link in links {
            guard knownIDs.contains(link.sourceID), knownIDs.contains(link.targetID) else { throw OrganizationError.invalidProposal }
            try checkedText(link.id, maximum: 200)
            try checkedText(link.label, maximum: 2_000, allowEmpty: true)
            try checkedText(link.sourceArrow, maximum: 40)
            try checkedText(link.targetArrow, maximum: 40)
        }
        for card in cards + referenceCards {
            guard card.kind != OrganizationCard.unavailableKind else {
                throw OrganizationError.invalidInput("A linked card is missing or outside this workspace. Exclude it from the selection or choose a smaller context.")
            }
            try checkedText(card.id, maximum: 200)
            try checkedText(card.title, maximum: 500, allowEmpty: true)
            try checkedText(card.body, maximum: 20_000, allowEmpty: true)
            try checkedText(card.kind, maximum: 100)
        }
        guard try JSONEncoder().encode(self).count <= 256_000 else {
            throw OrganizationError.invalidInput("Selected card content exceeds 256 KB. Choose fewer cards or a smaller context scope.")
        }
    }
}

struct OrganizationGroup: Codable, Equatable, Sendable {
    var name: String
    var cardIDs: [String]
}

struct OrganizationTask: Codable, Equatable, Sendable {
    var title: String
    var details: String
    var sourceCardIDs: [String]
}

struct OrganizationProposal: Codable, Equatable, Sendable {
    var summary: String
    var groups: [OrganizationGroup]
    var tasks: [OrganizationTask]

    func validate(for request: OrganizationRequest) throws {
        try request.validate()
        guard groups.count <= request.cards.count, tasks.count <= 50 else { throw OrganizationError.invalidProposal }
        switch request.intent {
        case .summarize: guard groups.isEmpty, tasks.isEmpty else { throw OrganizationError.invalidProposal }
        case .classify, .arrange: guard summary.isEmpty, tasks.isEmpty, !groups.isEmpty else { throw OrganizationError.invalidProposal }
        case .extractTasks: guard summary.isEmpty, groups.isEmpty else { throw OrganizationError.invalidProposal }
        }
        try validateEdits(for: request.intent)
        let ids = Set(request.cards.map(\.id))
        var placed = Set<String>()
        for group in groups {
            guard !group.cardIDs.isEmpty, group.cardIDs.count <= ids.count else { throw OrganizationError.invalidProposal }
            for id in group.cardIDs {
                guard ids.contains(id), placed.insert(id).inserted else { throw OrganizationError.invalidProposal }
            }
        }
        for task in tasks {
            guard !task.sourceCardIDs.isEmpty, Set(task.sourceCardIDs).count == task.sourceCardIDs.count,
                  Set(task.sourceCardIDs).isSubset(of: ids) else { throw OrganizationError.invalidProposal }
        }
    }

    /// Cheap inline checks for the editable fields. Full validation, including
    /// source ownership and request size, still runs before applying a preview.
    func validateEdits(for intent: OrganizationIntent) throws {
        try checkedText(summary, maximum: 12_000, allowEmpty: intent != .summarize, field: "Summary")
        for (index, group) in groups.enumerated() {
            try checkedText(group.name, maximum: 200, field: "Group \(index + 1) name")
        }
        for (index, task) in tasks.enumerated() {
            try checkedText(task.title, maximum: 500, field: "Task \(index + 1) title")
            try checkedText(task.details, maximum: 4_000, allowEmpty: true, field: "Task \(index + 1) details")
        }
    }

    // All properties are required; unused intent outputs must be empty.
    static let jsonSchema = #"{"type":"object","additionalProperties":false,"required":["summary","groups","tasks"],"properties":{"summary":{"type":"string"},"groups":{"type":"array","items":{"type":"object","additionalProperties":false,"required":["name","cardIDs"],"properties":{"name":{"type":"string"},"cardIDs":{"type":"array","items":{"type":"string"}}}}},"tasks":{"type":"array","items":{"type":"object","additionalProperties":false,"required":["title","details","sourceCardIDs"],"properties":{"title":{"type":"string"},"details":{"type":"string"},"sourceCardIDs":{"type":"array","items":{"type":"string"}}}}}}}"#
}

enum OrganizationError: LocalizedError {
    case invalidInput(String), invalidProposal, executableMissing, failed(Int32), timedOut, outputTooLarge
    var errorDescription: String? {
        switch self {
        case .invalidInput(let message): return message
        case .invalidProposal: return "Codex returned an invalid organization preview. No cards were changed."
        case .executableMissing: return "Local Codex was not found. Install Codex CLI and sign in before generating a preview."
        case .failed(127): return "Local Codex could not start because a required runtime (such as Node.js) was not found. Check the Codex CLI installation. No cards were changed."
        case .failed(let status): return "Local Codex exited with status \(status). Check the Codex CLI connection and sign-in status. No cards were changed."
        case .timedOut: return "Codex took too long. Try fewer cards. No cards were changed."
        case .outputTooLarge: return "Codex output exceeded the safety limit. No cards were changed."
        }
    }
}

private func checkedText(_ value: String, maximum: Int, allowEmpty: Bool = false, field: String = "Card text") throws {
    guard value.utf8.count <= maximum else {
        throw OrganizationError.invalidInput("\(field) exceeds \(maximum.formatted()) UTF-8 bytes.")
    }
    if !allowEmpty && value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        throw OrganizationError.invalidInput("\(field) can’t be blank.")
    }
}

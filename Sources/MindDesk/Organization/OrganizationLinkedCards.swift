import Foundation
import SwiftData

/// Resolve only the local fields used by the card renderer. Neither bookmarks,
/// file paths, snippet bodies nor the linked workspace's contents are inputs.
@MainActor
struct OrganizationLinkedCards {
    private var resources: [String: (name: String, note: String)] = [:]
    private var snippets = Set<String>()
    private var workspaces = Set<String>()

    init(canvas: CanvasModel, nodes: [CanvasNodeModel]) {
        guard let context = canvas.modelContext else { return }
        let owner = canvas.workspaceId
        var ids: [String: Set<String>] = [:]
        for node in nodes {
            if let type = node.objectType, let id = node.objectId {
                ids[type, default: []].insert(id)
            }
        }
        // A failed lookup leaves only that batch unavailable. An invalid
        // neighbor must not prevent a smaller scope from being used.
        for batch in Self.batches(ids["resourcePin"]) {
            var fetch = FetchDescriptor<ResourcePinModel>(predicate: #Predicate { batch.contains($0.id) })
            fetch.propertiesToFetch = [\.id, \.workspaceId, \.scopeRaw, \.title, \.originalName, \.customName, \.note]
            for item in (try? context.fetch(fetch)) ?? [] where item.isVisible(inWorkspace: owner) {
                resources[item.id] = (item.displayName, item.note)
            }
        }
        for batch in Self.batches(ids["snippet"]) {
            var fetch = FetchDescriptor<SnippetModel>(predicate: #Predicate { batch.contains($0.id) })
            fetch.propertiesToFetch = [\.id, \.scopeRaw, \.workspaceId]
            for item in (try? context.fetch(fetch)) ?? [] where item.isVisible(inWorkspace: owner) {
                snippets.insert(item.id)
            }
        }
        for batch in Self.batches(ids["workspace"]) {
            var fetch = FetchDescriptor<WorkspaceModel>(predicate: #Predicate { batch.contains($0.id) })
            fetch.propertiesToFetch = [\.id]
            for item in (try? context.fetch(fetch)) ?? [] { workspaces.insert(item.id) }
        }
    }

    private static func batches(_ ids: Set<String>?) -> [[String]] {
        guard let ids else { return [] }
        let all = Array(ids)
        return stride(from: 0, to: all.count, by: 200).map { Array(all[$0...].prefix(200)) }
    }

    func card(for node: CanvasNodeModel) -> OrganizationCard {
        let id = node.objectId ?? ""
        let title: String
        let body: String
        switch (node.nodeType, node.objectType) {
        case (.resource, "resourcePin") where !id.isEmpty:
            guard let source = resources[id] else { return unavailable(node) }
            title = source.name
            body = source.note
        case (.snippet, "snippet") where !id.isEmpty && snippets.contains(id),
             (.snippet, "workspace") where !id.isEmpty && workspaces.contains(id),
             (.snippet, "webURL"), (.note, nil), (.groupFrame, nil):
            // These cards show their own local title and editable description.
            title = node.title
            body = node.body
        default:
            return unavailable(node)
        }
        return OrganizationCard(id: node.id, title: title, body: body, kind: node.nodeTypeRaw,
                                parentID: node.parentNodeId, locked: node.locked)
    }

    private func unavailable(_ node: CanvasNodeModel) -> OrganizationCard {
        OrganizationCard(id: node.id, title: "Unavailable linked card", body: "", kind: OrganizationCard.unavailableKind,
                         parentID: node.parentNodeId, locked: node.locked)
    }
}

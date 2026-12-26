import Foundation
import SwiftData

/// Only Save creates a persistent project. A cancelled sheet has no model to clean up.
struct WorkspaceDraft: Equatable {
    var title = ""
    var details = ""

    static func suggestedTitle(in workspaces: [WorkspaceModel]) -> String {
        let names = Set(workspaces.map { $0.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
        let base = "New Workspace"
        var suggestion = base
        var suffix = 2
        while names.contains(suggestion.lowercased()) {
            suggestion = "\(base) \(suffix)"
            suffix += 1
        }
        return suggestion
    }

    func normalized(fallback: String) -> Self {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return Self(title: trimmed.isEmpty ? fallback : trimmed, details: details)
    }

    @MainActor
    func create(in context: ModelContext, alongside workspaces: [WorkspaceModel]) throws -> WorkspaceModel {
        let last = workspaces.lazy.map(\.sortIndex).max() ?? -1
        let workspace = WorkspaceModel(
            title: title, details: details, sortIndex: last == Int.max ? last : last + 1
        )
        context.insert(workspace)
        do {
            try context.save()
            return workspace
        } catch {
            context.rollback()
            throw error
        }
    }
}

import Foundation
import MindDeskCore

/// The sidebar and Home use the same order. Keep unpinned metadata out of the comparator.
struct PinnedResourceProjection {
    let all: [ResourcePinModel]
    let folders: [ResourcePinModel]
    let files: [ResourcePinModel]

    init(_ resources: [ResourcePinModel]) {
        all = ResourceListOrderingPolicy.ordered(resources.filter(\.isPinned))
        var folders = [ResourcePinModel]()
        var files = [ResourcePinModel]()
        for item in all {
            switch item.targetType {
            case .file: files.append(item)
            case .folder: folders.append(item)
            }
        }
        self.folders = folders
        self.files = files
    }
}

enum WorkspaceSidebarProjection {
    static func ordered(_ workspaces: [WorkspaceModel]) -> [WorkspaceModel] {
        let records = workspaces.map {
            WorkspaceSidebarOrderRecord(id: $0.id, isPinned: $0.isPinned, sortIndex: $0.sortIndex, updatedAt: $0.updatedAt)
        }
        let byID = Dictionary(workspaces.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return WorkspaceSidebarOrdering.ordered(records).compactMap { byID[$0.id] }
    }

    /// A move only changes sidebar order. Touching updatedAt would put untouched projects
    /// at the top of Home and change the next "Most Recent Workspace" launch.
    static func applyOrder(_ ids: [String], to workspaces: [WorkspaceModel]) {
        let byID = Dictionary(workspaces.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var pinned = 0, ordinary = 0
        for id in ids {
            guard let workspace = byID[id] else { continue }
            let index: Int
            if workspace.isPinned {
                index = pinned
                pinned += 1
            } else {
                index = ordinary
                ordinary += 1
            }
            if workspace.sortIndex != index { workspace.sortIndex = index }
        }
    }
}

/// Search needs relationship kinds, not the graph and cleanup records used by deletion.
enum QuickOpenRelationships {
    static func terms(
        nodes: [CanvasNodeModel], todos: [WorkspaceTodoModel],
        snippets: [SnippetModel], aliases: [FinderAliasRecordModel]
    ) -> [String: [String]] {
        var kinds = [String: Set<ResourceUsageKind>]()
        for node in nodes where node.objectType == "resourcePin" {
            if let id = node.objectId { kinds[id, default: []].insert(.canvasNode) }
        }
        for todo in todos {
            if let id = todo.linkedResourceId { kinds[id, default: []].insert(.todo) }
        }
        for snippet in snippets {
            if let id = snippet.workingDirectoryRef { kinds[id, default: []].insert(.snippetWorkingDirectory) }
        }
        for alias in aliases where alias.sourceObjectType == "resourcePin" {
            kinds[alias.sourceObjectId, default: []].insert(.alias)
        }
        return kinds.mapValues(ResourceRelationshipSearchTermPolicy.terms(forKinds:))
    }
}

struct QuickOpenSearchRequest: Equatable, Sendable {
    var query = ""
    var kind: QuickOpenRecordKind?
}

/// Each presentation gets its own worker. No SwiftData objects cross the actor boundary.
actor QuickOpenSearch {
    private var session: QuickOpenIndex.Session

    init(records: [QuickOpenRecord]) {
        session = .init(records: records)
    }

    func results(_ request: QuickOpenSearchRequest) -> [QuickOpenRecord] {
        session.results(for: request.query, kind: request.kind, limit: 20) { Task.isCancelled }
    }
}

/// Preserve the order of arrow keys and Return while a worker is ranking results.
/// A different query or filter must never inherit a queued open.
struct QuickOpenPendingKeys {
    private var input: QuickOpenSearchRequest?
    private var offset = 0
    private var open = false

    mutating func prepare(for request: QuickOpenSearchRequest) {
        if input != request {
            input = request
            offset = 0
            open = false
        }
    }

    mutating func move(_ delta: Int, for request: QuickOpenSearchRequest) {
        prepare(for: request)
        if !open { offset += delta }
    }

    mutating func submit(_ request: QuickOpenSearchRequest) {
        prepare(for: request)
        open = true
    }

    mutating func consume(for request: QuickOpenSearchRequest, count: Int) -> (index: Int, open: Bool) {
        guard input == request else { return (0, false) }
        defer { self = Self() }
        let index = QuickOpenSelectionPolicy.movedIndex(current: 0, delta: offset, resultCount: count)
        return (index, open && count > 0)
    }
}

/// "Used By" includes task links and the working folder of a workspace command,
/// even if neither record has been placed on a canvas.
enum WorkspaceResourceLinks {
    static func records(
        canvases: [CanvasModel], nodes: [CanvasNodeModel], todos: [WorkspaceTodoModel], snippets: [SnippetModel]
    ) -> [ResourceCanvasUsageRecord] {
        let byID = Dictionary(canvases.lazy.filter { $0.workweftBridgeState == nil }.map { ($0.id, $0.workspaceId) },
                              uniquingKeysWith: { first, _ in first })
        var result = [ResourceCanvasUsageRecord]()
        for node in nodes where node.objectType == "resourcePin" {
            if let id = node.objectId, let owner = byID[node.canvasId] {
                result.append(.init(resourceId: id, workspaceId: owner))
            }
        }
        for task in todos {
            if let id = task.linkedResourceId { result.append(.init(resourceId: id, workspaceId: task.workspaceId)) }
        }
        for snippet in snippets where snippet.scopeRaw == WorkbenchScope.workspace.rawValue &&
                                      snippet.kindRaw == SnippetKind.command.rawValue {
            if let id = snippet.workingDirectoryRef, let owner = snippet.workspaceId {
                result.append(.init(resourceId: id, workspaceId: owner))
            }
        }
        return result
    }
}

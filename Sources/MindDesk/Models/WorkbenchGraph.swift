import Foundation
import MindDeskCore
import SwiftData
import SwiftUI

/// Destructive changes and full exports intentionally see all references. Never use
/// an empty fallback on a failed read, or an unrelated workspace could lose a link.
struct WorkbenchGraph {
    let nodes: [CanvasNodeModel]
    let edges: [CanvasEdgeModel]
    let aliases: [FinderAliasRecordModel]

    @MainActor
    init(context: ModelContext) throws {
        nodes = try context.fetch(FetchDescriptor<CanvasNodeModel>())
        edges = try context.fetch(FetchDescriptor<CanvasEdgeModel>())
        aliases = try context.fetch(FetchDescriptor<FinderAliasRecordModel>())
    }

    func resourceIndex(canvases: [CanvasModel], todos: [WorkspaceTodoModel], snippets: [SnippetModel]) -> ReferenceIndex {
        let workspaces = Dictionary(uniqueKeysWithValues: canvases.map { ($0.id, $0.workspaceId) })
        return ReferenceIndex(
            canvasObjects: nodes.map {
                CanvasObjectReference(nodeId: $0.id, canvasId: $0.canvasId,
                                      workspaceId: workspaces[$0.canvasId] ?? "", objectType: $0.objectType, objectId: $0.objectId)
            },
            canvasEdges: edges.map {
                CanvasEdgeReference(edgeId: $0.id, canvasId: $0.canvasId,
                                    sourceNodeId: $0.sourceNodeId, targetNodeId: $0.targetNodeId)
            },
            todoLinks: todos.map {
                TodoResourceReference(todoId: $0.id, workspaceId: $0.workspaceId, linkedResourceId: $0.linkedResourceId)
            },
            snippetWorkingDirectories: snippets.map {
                SnippetWorkingDirectoryReference(snippetId: $0.id, resourceId: $0.workingDirectoryRef)
            },
            aliases: aliases.map {
                AliasObjectReference(aliasId: $0.id, sourceObjectType: $0.sourceObjectType, sourceObjectId: $0.sourceObjectId)
            }
        )
    }
}

enum CanvasRecordScope {
    static func nativeIDs(in canvases: [CanvasModel], workspaceIDs: Set<String>) -> [String] {
        canvases.compactMap { workspaceIDs.contains($0.workspaceId) && $0.workweftBridgeState == nil ? $0.id : nil }
    }

    static func nodes(in ids: [String]) -> FetchDescriptor<CanvasNodeModel> {
        if ids.count == 1, let id = ids.first {
            return FetchDescriptor(predicate: #Predicate { $0.canvasId == id })
        }
        return FetchDescriptor(predicate: #Predicate { ids.contains($0.canvasId) })
    }

    static func edges(in ids: [String]) -> FetchDescriptor<CanvasEdgeModel> {
        if ids.count == 1, let id = ids.first {
            return FetchDescriptor(predicate: #Predicate { $0.canvasId == id })
        }
        return FetchDescriptor(predicate: #Predicate { ids.contains($0.canvasId) })
    }

    static func resourceNodes(in ids: [String]?) -> FetchDescriptor<CanvasNodeModel> {
        if let ids {
            return FetchDescriptor(predicate: #Predicate { $0.objectType == "resourcePin" && ids.contains($0.canvasId) })
        }
        return FetchDescriptor(predicate: #Predicate { $0.objectType == "resourcePin" })
    }

    static var searchableNodes: FetchDescriptor<CanvasNodeModel> {
        FetchDescriptor(predicate: #Predicate { $0.objectType == "webURL" || $0.objectType == "resourcePin" })
    }
}

/// Install SwiftData observers only where their records are actually visible.
struct VisibleCanvasGraph<Content: View>: View {
    @Query private var nodes: [CanvasNodeModel]
    @Query private var edges: [CanvasEdgeModel]
    private let content: ([CanvasNodeModel], [CanvasEdgeModel]) -> Content

    init(ids: [String], @ViewBuilder content: @escaping ([CanvasNodeModel], [CanvasEdgeModel]) -> Content) {
        _nodes = Query(CanvasRecordScope.nodes(in: ids))
        _edges = Query(CanvasRecordScope.edges(in: ids))
        self.content = content
    }

    var body: some View { content(nodes, edges) }
}

struct ResourceLinks<Content: View>: View {
    @Query private var nodes: [CanvasNodeModel]
    private let content: ([CanvasNodeModel]) -> Content

    init(ids: [String]? = nil, @ViewBuilder content: @escaping ([CanvasNodeModel]) -> Content) {
        _nodes = Query(CanvasRecordScope.resourceNodes(in: ids))
        self.content = content
    }

    var body: some View { content(nodes) }
}

struct WorkspaceRemovalRequest: Equatable {
    let id: String
    let title: String
    let plan: WorkspaceDeletionPlan
    let canvasIDs: Set<String>
    let resourceIDs: Set<String>
    let snippetIDs: Set<String>
    let aliasIDs: Set<String>
    let groupIDs: Set<String>
    let taskIDs: Set<String>

    var message: String {
        WorkspaceDeletionImpactMessagePolicy.message(
            workspaceTitle: title, workspacePinCount: resourceIDs.count, workspaceSnippetCount: snippetIDs.count,
            canvasMapCount: canvasIDs.count, deletionPlan: plan, aliasRecordCount: aliasIDs.count,
            todoGroupCount: groupIDs.count, todoCount: taskIDs.count
        )
    }

    init(workspace: WorkspaceModel, graph: WorkbenchGraph, canvases: [CanvasModel],
         resources: [ResourcePinModel], snippets: [SnippetModel],
         todos: [WorkspaceTodoModel], groups: [WorkspaceTodoGroupModel]) {
        let workspaceID = workspace.id
        let privateResources = Set(resources.compactMap { item in
            item.scopeRaw == "workspace" && item.workspaceId == workspaceID ? item.id : nil
        })
        let privateSnippets = Set(snippets.compactMap { item in
            item.scopeRaw == "workspace" && item.workspaceId == workspaceID ? item.id : nil
        })
        id = workspaceID
        title = workspace.title
        resourceIDs = privateResources
        snippetIDs = privateSnippets
        canvasIDs = Set(canvases.compactMap { $0.workspaceId == workspaceID ? $0.id : nil })
        groupIDs = Set(groups.compactMap { $0.workspaceId == workspaceID ? $0.id : nil })
        taskIDs = Set(todos.compactMap { $0.workspaceId == workspaceID ? $0.id : nil })
        aliasIDs = Set(graph.aliases.compactMap {
            let attached = ($0.sourceObjectType == "resourcePin" && privateResources.contains($0.sourceObjectId)) ||
                ($0.sourceObjectType == "snippet" && privateSnippets.contains($0.sourceObjectId))
            return attached ? $0.id : nil
        })
        plan = WorkspaceDeletionPolicy.plan(
            workspaceId: workspaceID,
            canvases: canvases.map { WorkspaceDeletionCanvasRecord(id: $0.id, workspaceId: $0.workspaceId) },
            nodes: graph.nodes.map {
                WorkspaceDeletionNodeRecord(id: $0.id, canvasId: $0.canvasId, objectType: $0.objectType, objectId: $0.objectId)
            },
            edges: graph.edges.map {
                WorkspaceDeletionEdgeRecord(id: $0.id, canvasId: $0.canvasId,
                                            sourceNodeId: $0.sourceNodeId, targetNodeId: $0.targetNodeId)
            },
            snippets: snippets.map { WorkspaceDeletionSnippetRecord(id: $0.id, workingDirectoryRef: $0.workingDirectoryRef) },
            resourceIds: privateResources, snippetIds: privateSnippets
        )
    }
}

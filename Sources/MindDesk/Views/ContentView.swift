import MindDeskCore
import AppKit
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

enum SidebarSelection: Hashable {
    case home
    case global
    case pinnedFolders
    case pinnedFiles
    case resource(String)
    case snippets
    case workspace(String)
}

enum PinnedSidebarSection: Equatable, Sendable {
    case folders
    case files
}

enum PinnedSidebarNavigationPolicy {
    nonisolated static func sectionSelection(for section: PinnedSidebarSection) -> SidebarSelection {
        switch section {
        case .folders:
            return .pinnedFolders
        case .files:
            return .pinnedFiles
        }
    }

    nonisolated static func resourceSelection(resourceID: String) -> SidebarSelection {
        .resource(resourceID)
    }
}

enum WorkspaceSidebarSelectionPolicy {
    nonisolated static func selectionAfterDeletingWorkspace(
        currentSelection: SidebarSelection?,
        deletedWorkspaceID: String,
        orderedWorkspaceIDs: [String]
    ) -> SidebarSelection? {
        guard let currentSelection,
              case .workspace(let currentWorkspaceID) = currentSelection,
              currentWorkspaceID == deletedWorkspaceID else {
            return currentSelection
        }

        guard let nextWorkspaceID = orderedWorkspaceIDs.first(where: { $0 != deletedWorkspaceID }) else {
            return .home
        }
        return .workspace(nextWorkspaceID)
    }
}

enum WorkspaceContextMenuPresentationPolicy {
    nonisolated static let renameTitle = "Rename"
    nonisolated static let moveUpTitle = "Move Up"
    nonisolated static let moveDownTitle = "Move Down"
    nonisolated static let deleteMetadataTitle = "Delete MindDesk Metadata"

    nonisolated static func pinToggleTitle(isPinned: Bool) -> String {
        isPinned ? "Unpin from Top" : "Pin to Top"
    }

    nonisolated static func menuTitles(isPinned: Bool) -> [String] {
        [
            renameTitle,
            pinToggleTitle(isPinned: isPinned),
            moveUpTitle,
            moveDownTitle,
            deleteMetadataTitle
        ]
    }
}

enum WorkspaceDeletionImpactMessagePolicy {
    nonisolated static func message(
        workspaceTitle: String,
        workspacePinCount: Int,
        workspaceSnippetCount: Int,
        canvasMapCount: Int,
        deletionPlan: WorkspaceDeletionPlan,
        aliasRecordCount: Int,
        todoGroupCount: Int,
        todoCount: Int
    ) -> String {
        """
        This removes \(workspaceTitle) from MindDesk metadata only.

        Workspace pins: \(workspacePinCount)
        Workspace snippets: \(workspaceSnippetCount)
        Canvas maps: \(canvasMapCount)
        Canvas cards/references: \(deletionPlan.nodeIds.count)
        Links: \(deletionPlan.edgeIds.count)
        Command working directories cleared: \(deletionPlan.snippetIdsClearingWorkingDirectory.count)
        Alias records marked missing: \(aliasRecordCount)
        Todo groups/tasks: \(todoGroupCount)/\(todoCount)
        Finder items affected: 0
        """
    }
}

private struct ManifestExportOptions {
    let scope: ManifestExportScope
    let includesUsageDates: Bool
}

struct MindDeskFocusedCommands {
    var sheetIsOpen: Bool
    var transferInProgress: Bool
    var newWorkspace: () -> Void
    var quickOpen: () -> Void
    var importManifest: () -> Void
    var exportManifest: () -> Void
    var workweftBridge: (() -> Void)? = nil
}

private struct MindDeskFocusedCommandsKey: FocusedValueKey {
    typealias Value = MindDeskFocusedCommands
}

private struct WorkspaceTabKey: FocusedValueKey {
    typealias Value = Binding<WorkspaceDetailTab>
}

extension FocusedValues {
    var workspaceTab: Binding<WorkspaceDetailTab>? {
        get { self[WorkspaceTabKey.self] }
        set { self[WorkspaceTabKey.self] = newValue }
    }

    var mindDeskCommands: MindDeskFocusedCommands? {
        get { self[MindDeskFocusedCommandsKey.self] }
        set { self[MindDeskFocusedCommandsKey.self] = newValue }
    }
}

struct ContentView: View {
    @Environment(\.taskDueDays) private var taskDays
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \WorkspaceModel.updatedAt, order: .reverse) private var workspaces: [WorkspaceModel]
    @Query(sort: \ResourcePinModel.updatedAt, order: .reverse) private var resources: [ResourcePinModel]
    @Query(sort: \SnippetModel.updatedAt, order: .reverse) private var snippets: [SnippetModel]
    @Query(sort: \WorkspaceTodoModel.updatedAt, order: .reverse) private var todos: [WorkspaceTodoModel]
    @Query(sort: \WorkspaceTodoGroupModel.updatedAt, order: .reverse) private var todoGroups: [WorkspaceTodoGroupModel]
    @Query private var canvases: [CanvasModel]
    @AppStorage(AppPreferenceKeys.canvasDefaultZoomPercent) private var canvasDefaultZoomPercent = AppPreferenceDefaults.canvasDefaultZoomPercent
    @AppStorage(AppPreferenceKeys.startupDestination) private var startupDestinationRaw = AppPreferenceDefaults.startupDestination
    @AppStorage(AppPreferenceKeys.manifestExportScope) private var manifestExportScopeRaw = AppPreferenceDefaults.manifestExportScope
    @AppStorage(AppPreferenceKeys.manifestExportIncludesUsageDates) private var manifestExportIncludesUsageDates = AppPreferenceDefaults.manifestExportIncludesUsageDates
    private(set) var clipboardService: ClipboardService = ClipboardService()

    @StateObject private var workspaceWindowScopeController = WorkspaceWindowScopeController()
    @State private var selection: SidebarSelection? = .home
    @State private var inspectorSelection: InspectorSelection?
    @State private var status = WorkbenchStatus()
    @State private var sheetIsOpen = false
    @State private var importing: Task<Void, Never>?
    @State private var workspaceCanvasTabActive = false
    @State private var pinnedFoldersExpanded = true
    @State private var pinnedFilesExpanded = true
    @State private var renamingWorkspace: WorkspaceModel?
    @State private var isCreatingWorkspace = false
    @State private var workspaceToDelete: WorkspaceRemovalRequest?
    @State private var renamingResource: ResourcePinModel?
    @State private var resourceRemovalRequest: ResourceRemovalRequest?
    @State private var editingSnippet: SnippetModel?
    @State private var snippetToDelete: SnippetModel?
    @State private var pinnedFoldersDropTarget = false
    @State private var pinnedFilesDropTarget = false
    @State private var isInspectorVisible = false
    @State private var quickOpenPresentation: QuickOpenPresentation?
    @State private var bridgePresentation: WorkweftBridgePresentation?
    @State private var didApplyStartupDestination = false

    private var defaultCanvasZoom: Double {
        CanvasZoomBaseline.actualZoom(
            percent: canvasDefaultZoomPercent,
            standardBaseline: CanvasZoomBaseline.standardBaseline,
            minimum: CanvasZoomBaseline.minimumZoom,
            maximum: CanvasZoomBaseline.maximumZoom
        )
    }

    private var primaryCanvasSceneObservation: WorkspacePrimaryCanvasSceneObservation {
        guard case let .workspace(workspaceID) = selection,
              workspaces.contains(where: { $0.id == workspaceID })
        else {
            return WorkspacePrimaryCanvasSceneObservation(
                workspaceID: nil,
                fingerprint: nil
            )
        }
        let canvasIDs = canvases
            .filter { $0.workspaceId == workspaceID && $0.workweftBridgeState == nil }
            .map(\.id)
        return WorkspacePrimaryCanvasSceneObservation(
            workspaceID: workspaceID,
            fingerprint: WorkspacePrimaryCanvasFingerprint.make(
                canvasIDs: canvasIDs
            )
        )
    }

    var body: some View {
        let pinned = PinnedResourceProjection(resources)
        NavigationSplitView {
            List(selection: $selection) {
                Section("Workbench") {
                    Label("Home", systemImage: "house")
                        .tag(SidebarSelection.home)
                    Label("Global Library", systemImage: "tray.full")
                        .tag(SidebarSelection.global)
                    Label("Snippet Library", systemImage: "text.quote")
                        .tag(SidebarSelection.snippets)
                }

                Section("Pinned") {
                    DisclosureGroup(isExpanded: $pinnedFoldersExpanded) {
                        ForEach(pinned.folders) { resource in
                            SidebarResourceRow(
                                resource: resource,
                                onCopy: { copyResourcePath(resource) },
                                onOpen: { openResource(resource) }
                            )
                                .tag(PinnedSidebarNavigationPolicy.resourceSelection(resourceID: resource.id))
                                .contextMenu {
                                    resourceContextMenu(for: resource)
                                }
                        }
                    } label: {
                        HStack {
                            Label("Folders", systemImage: "folder")
                            Spacer()
                            Button {
                                selection = PinnedSidebarNavigationPolicy.sectionSelection(for: .folders)
                            } label: {
                                Image(systemName: "list.bullet")
                            }
                            .buttonStyle(.plain)
                            .help("Open folders list")
                            .accessibilityLabel("Open pinned folders")
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            selection = PinnedSidebarNavigationPolicy.sectionSelection(for: .folders)
                        }
                    }
                    .tag(SidebarSelection.pinnedFolders)
                    .onDrop(of: [UTType.fileURL.identifier], isTargeted: $pinnedFoldersDropTarget) { providers in
                        FileDropLoader.loadFileURLs(from: providers) { urls in
                            importPinnedDrop(urls, targetFilter: .folder)
                        }
                    }

                    DisclosureGroup(isExpanded: $pinnedFilesExpanded) {
                        ForEach(pinned.files) { resource in
                            SidebarResourceRow(
                                resource: resource,
                                onCopy: { copyResourcePath(resource) },
                                onOpen: { openResource(resource) }
                            )
                                .tag(PinnedSidebarNavigationPolicy.resourceSelection(resourceID: resource.id))
                                .contextMenu {
                                    resourceContextMenu(for: resource)
                                }
                        }
                    } label: {
                        HStack {
                            Label("Files", systemImage: "doc")
                            Spacer()
                            Button {
                                selection = PinnedSidebarNavigationPolicy.sectionSelection(for: .files)
                            } label: {
                                Image(systemName: "list.bullet")
                            }
                            .buttonStyle(.plain)
                            .help("Open files list")
                            .accessibilityLabel("Open pinned files")
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            selection = PinnedSidebarNavigationPolicy.sectionSelection(for: .files)
                        }
                    }
                    .tag(SidebarSelection.pinnedFiles)
                    .onDrop(of: [UTType.fileURL.identifier], isTargeted: $pinnedFilesDropTarget) { providers in
                        FileDropLoader.loadFileURLs(from: providers) { urls in
                            importPinnedDrop(urls, targetFilter: .file)
                        }
                    }
                }

                Section("Workspaces") {
                    ForEach(orderedWorkspaces) { workspace in
                        SidebarWorkspaceRow(workspace: workspace)
                            .tag(SidebarSelection.workspace(workspace.id))
                            .contextMenu {
                                workspaceContextMenu(for: workspace)
                            }
                    }
                    .onMove(perform: moveWorkspaces)
                }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(
                min: WorkbenchSidebarMetrics.minimumWidth,
                ideal: WorkbenchSidebarMetrics.idealWidth,
                max: WorkbenchSidebarMetrics.maximumWidth
            )
            .navigationTitle("MindDesk")
            .toolbar {
                Button {
                    addWorkspace()
                } label: {
                    Label("New Workspace", systemImage: "plus")
                }
                .help("New Workspace (⌘N)")
            }
        } detail: {
            HStack(spacing: 0) {
                detailView(pinned: pinned)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                if shouldShowInspector {
                    Divider()
                    InspectorView(
                        selection: inspectorSelection,
                        resources: resources,
                        snippets: snippets,
                        onClose: { isInspectorVisible = false },
                        onCopyResourcePath: copyResourcePath,
                        onCopySnippet: copySnippet,
                        onEditSnippet: { editingSnippet = $0 }
                    )
                    .frame(width: 300)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                WorkbenchStatusBar(status: status)
            }
            .toolbar {
                Button {
                    openQuickOpen()
                } label: {
                    Label("Quick Open", systemImage: "magnifyingglass")
                }
                .help("Quick Open (⌘K)")
                Menu {
                    Button(action: importManifest) {
                        Label("Import Manifest…", systemImage: "square.and.arrow.down")
                    }
                    Button(action: exportManifest) {
                        Label("Export Manifest…", systemImage: "square.and.arrow.up")
                    }
                    if let workspace = selectedBridgeWorkspace {
                        Divider()
                        Button {
                            bridgePresentation = WorkweftBridgePresentation(workspace: workspace)
                        } label: {
                            Label("Workweft Canvas Bridge…", systemImage: "arrow.left.arrow.right")
                        }
                    }
                } label: {
                    Text("Import & Export")
                }
                .accessibilityLabel("Import & Export")
                .help("Import or export a manifest, or open the Workweft bridge")
                .disabled(status.isTransferring)
                if !workspaceCanvasTabActive || isInspectorVisible {
                    Button {
                        isInspectorVisible.toggle()
                    } label: {
                        Label(isInspectorVisible ? "Hide Inspector" : "Show Inspector", systemImage: "sidebar.right")
                    }
                    .help(isInspectorVisible ? "Hide Inspector" : "Show Inspector")
                }
            }
            .navigationTitle(detailNavigationTitle)
            .onAppear {
                do {
                    try SeedData.seedIfNeeded(context: modelContext)
                } catch {
                    setStatus(error.localizedDescription)
                }
                applyStartupDestinationIfNeeded()
            }
            .onChange(of: workspaces.map(\.id)) { _, _ in
                applyStartupDestinationIfNeeded()
            }
            .onChange(of: selection) { _, newValue in
                if case let .resource(id) = newValue {
                    inspectorSelection = .resource(id)
                } else if newValue != .snippets || inspectorSelection?.isSnippet != true {
                    inspectorSelection = nil
                    isInspectorVisible = false
                }
                if case .workspace = newValue { return }
                workspaceCanvasTabActive = false
            }
            .onChange(of: primaryCanvasSceneObservation, initial: true) {
                previous,
                current in
                workspaceWindowScopeController.reducePrimaryCanvasSceneObservation(
                    from: previous,
                    to: current,
                    store: .live(container: modelContext.container, initialZoom: defaultCanvasZoom),
                    onTerminalOutcome: handlePrimaryCanvasTerminalOutcome
                )
            }
        }
        .onDisappear { importing?.cancel() }
        .sheet(isPresented: $isCreatingWorkspace) {
            WorkspaceRenameSheet(suggestedTitle: WorkspaceDraft.suggestedTitle(in: workspaces), create: createWorkspace)
        }
        .sheet(item: $renamingWorkspace) { workspace in
            WorkspaceRenameSheet(workspace: workspace) {
                try saveWorkspaceRename(workspace)
            }
        }
        .sheet(item: $renamingResource) { resource in
            ResourceRenameSheet(resource: resource) {
                try saveResourceRename(resource)
            }
        }
        .sheet(item: $editingSnippet) { snippet in
            SnippetEditor(snippet: snippet, scope: snippet.scope, workspaceId: snippet.workspaceId, resources: resources) { draft in
                try saveSnippet(snippet, draft: draft)
            }
        }
        .onOpenURL { url in
            do {
                let request = try WorkweftNavigation(url: url)
                try WorkweftBridgePresentation.requireAvailable(
                    current: bridgePresentation, sheetIsOpen: sheetIsOpen, transferInProgress: status.isTransferring
                )
                let target = try WorkweftBridgeService.navigationTarget(request, context: modelContext)
                guard let workspace = workspaces.first(where: { $0.id == request.workspaceID }) else {
                    throw WorkweftBridgeError("The paired workspace is missing.")
                }
                bridgePresentation = WorkweftBridgePresentation(workspace: workspace, navigationTarget: target)
            } catch { setStatus(error.localizedDescription) }
        }
        .sheet(item: $bridgePresentation) { presentation in
            WorkweftBridgeSheet(workspace: presentation.workspace, navigationTarget: presentation.navigationTarget)
        }
        .sheet(item: $quickOpenPresentation) { presentation in
            QuickOpenPanel(
                records: presentation.records,
                onOpen: openQuickOpenRecord
            )
        }
        .alert("Delete workspace metadata?", isPresented: Binding(
            get: { workspaceToDelete != nil },
            set: { if !$0 { workspaceToDelete = nil } }
        )) {
            Button("Delete MindDesk Metadata", role: .destructive) {
                if let workspaceToDelete {
                    deleteWorkspace(workspaceToDelete)
                }
                workspaceToDelete = nil
            }
            Button("Cancel", role: .cancel) {
                workspaceToDelete = nil
            }
        } message: {
            if let workspaceToDelete {
                Text(workspaceToDelete.message)
            }
        }
        .alert("Remove source metadata?", isPresented: Binding(
            get: { resourceRemovalRequest != nil },
            set: { if !$0 { resourceRemovalRequest = nil } }
        )) {
            Button("Remove From MindDesk", role: .destructive) {
                if let resourceRemovalRequest {
                    removeResourceFromLibrary(resourceRemovalRequest)
                }
                resourceRemovalRequest = nil
            }
            Button("Cancel", role: .cancel) {
                resourceRemovalRequest = nil
            }
        } message: {
            if let resourceRemovalRequest {
                Text(resourceRemovalRequest.message)
            }
        }
        .alert("Delete snippet metadata?", isPresented: Binding(
            get: { snippetToDelete != nil },
            set: { if !$0 { snippetToDelete = nil } }
        )) {
            Button("Delete From MindDesk", role: .destructive) {
                if let snippetToDelete {
                    deleteSnippet(snippetToDelete)
                }
                snippetToDelete = nil
            }
            Button("Cancel", role: .cancel) {
                snippetToDelete = nil
            }
        } message: {
            if let snippetToDelete {
                Text("This removes \(snippetToDelete.title), related canvas snippet cards, and MindDesk alias metadata. Finder files and folders are not deleted, renamed, or moved.")
            }
        }
        .background(WorkbenchSheetObserver(isOpen: $sheetIsOpen))
        .focusedSceneValue(\.mindDeskCommands, MindDeskFocusedCommands(
            sheetIsOpen: sheetIsOpen,
            transferInProgress: status.isTransferring,
            newWorkspace: addWorkspace,
            quickOpen: openQuickOpen,
            importManifest: importManifest,
            exportManifest: exportManifest,
            workweftBridge: selectedBridgeWorkspace.map { workspace in
                { bridgePresentation = WorkweftBridgePresentation(workspace: workspace) }
            }
        ))
    }

    private var selectedBridgeWorkspace: WorkspaceModel? {
        guard case .workspace(let workspaceID) = selection else { return nil }
        return workspaces.first { $0.id == workspaceID }
    }

    private var shouldShowInspector: Bool {
        isInspectorVisible
    }

    private var detailNavigationTitle: String {
        switch selection ?? .home {
        case .home:
            return "Home"
        case .global:
            return "Global Library"
        case .pinnedFolders:
            return "Pinned Folders"
        case .pinnedFiles:
            return "Pinned Files"
        case .resource(let id):
            return resources.first(where: { $0.id == id })?.displayName ?? "Resource"
        case .snippets:
            return "Snippet Library"
        case .workspace(let id):
            return workspaces.first(where: { $0.id == id })?.title ?? "Workspace"
        }
    }

    private var orderedWorkspaces: [WorkspaceModel] {
        WorkspaceSidebarProjection.ordered(workspaces)
    }

    private var quickOpenRecords: [QuickOpenRecord] {
        get throws {
            let nodes = try modelContext.fetch(CanvasRecordScope.searchableNodes)
            let aliases = try modelContext.fetch(FetchDescriptor<FinderAliasRecordModel>(
                predicate: #Predicate { $0.sourceObjectType == "resourcePin" }
            ))
            let workspaceTitleByID = Dictionary(
                workspaces.map { ($0.id, $0.title) },
                uniquingKeysWith: { first, _ in first }
            )
            let workspaceRecords = orderedWorkspaces.map {
                QuickOpenRecord(
                    id: "workspace:\($0.id)",
                    kind: .workspace,
                    title: $0.title,
                    subtitle: $0.details,
                    location: "Workspace"
                )
            }
            let resourceRelationshipTermsByResourceID = QuickOpenRelationships.terms(
                nodes: nodes, todos: todos, snippets: snippets, aliases: aliases
            )
            let resourceRecords = ResourceListOrderingPolicy.ordered(resources).map {
                QuickOpenRecord(
                    id: "resource:\($0.id)",
                    kind: .resource,
                    title: $0.displayName,
                    subtitle: $0.displayPath,
                    location: QuickOpenLocationText.resourceLocation(
                        scopeRaw: $0.scopeRaw,
                        workspaceId: $0.workspaceId,
                        workspaceTitleByID: workspaceTitleByID
                    ),
                    relatedSearchTerms: resourceRelationshipTermsByResourceID[$0.id] ?? []
                )
            }
            let snippetRecords = snippets.map { snippet in
                let record = QuickOpenRecord(
                    id: "snippet:\(snippet.id)",
                    kind: .snippet,
                    title: snippet.title,
                    subtitle: snippet.details,
                    location: QuickOpenLocationText.resourceLocation(
                        scopeRaw: snippet.scopeRaw,
                        workspaceId: snippet.workspaceId,
                        workspaceTitleByID: workspaceTitleByID
                    )
                )
                return (date: snippet.updatedAt, item: record)
            }.sorted {
                if $0.date != $1.date { return $0.date > $1.date }
                let byTitle = $0.item.title.localizedCaseInsensitiveCompare($1.item.title)
                return byTitle != .orderedSame ? byTitle == .orderedAscending : $0.item.id < $1.item.id
            }.map(\.item)
            let webCardRecords = QuickOpenWebCardRecordPolicy.records(
                workspaces: workspaces,
                canvases: canvases,
                nodes: nodes
            )
            return QuickOpenCatalogOrdering.emptyQueryRecords(
                workspaces: workspaceRecords,
                resources: resourceRecords,
                snippets: snippetRecords,
                webCards: webCardRecords
            )
        }
    }

    private func applyStartupDestinationIfNeeded() {
        guard !didApplyStartupDestination else { return }

        switch AppStartupDestination.resolved(startupDestinationRaw) {
        case .home:
            selection = .home
            didApplyStartupDestination = true
        case .mostRecentWorkspace:
            if let workspace = mostRecentWorkspace {
                selection = .workspace(workspace.id)
                didApplyStartupDestination = true
            } else {
                selection = .home
            }
        case .globalLibrary:
            selection = .global
            didApplyStartupDestination = true
        case .pinnedFolders:
            selection = .pinnedFolders
            didApplyStartupDestination = true
        case .pinnedFiles:
            selection = .pinnedFiles
            didApplyStartupDestination = true
        case .snippets:
            selection = .snippets
            didApplyStartupDestination = true
        }
    }

    private var mostRecentWorkspace: WorkspaceModel? {
        recentWorkspaces.first
    }

    private var recentWorkspaces: [WorkspaceModel] {
        HomeRecentWorkspacePresentationPolicy.orderedWorkspaces(workspaces)
    }

    private func homeWorkspaceBriefs(
        for workspaces: [WorkspaceModel], nodes: [CanvasNodeModel], edges: [CanvasEdgeModel]
    ) -> [String: WorkspaceReentryBrief] {
        WorkspaceReentryBriefMapper.briefsByWorkspaceID(
            workspaces: workspaces,
            resources: resources,
            snippets: snippets,
            todos: todos,
            canvases: canvases,
            nodes: nodes,
            edges: edges,
            now: taskDays.today
        )
    }

    @ViewBuilder
    private func detailView(pinned: PinnedResourceProjection) -> some View {
        switch selection ?? .home {
        case .home:
            let recent = recentWorkspaces
            let ids = CanvasRecordScope.nativeIDs(in: canvases, workspaceIDs: Set(recent.map(\.id)))
            VisibleCanvasGraph(ids: ids) { nodes, edges in
                HomeView(
                    workspaces: recent,
                    workspaceBriefsByID: homeWorkspaceBriefs(for: recent, nodes: nodes, edges: edges),
                    resources: pinned.all,
                    snippets: snippets,
                    onSelectWorkspace: { selection = .workspace($0.id) },
                    onSelectResource: { selection = .resource($0.id) },
                    onOpenResource: { openResource($0) },
                    onCopyResourcePath: { copyResourcePath($0) },
                    onInspectResource: {
                        showInspector(.resource($0.id))
                        setStatus("Showing info for \($0.displayName)")
                    },
                    onCopySnippet: copySnippet,
                    onEditSnippet: { editingSnippet = $0 },
                    onDeleteSnippet: { snippetToDelete = $0 },
                    onInspectSnippet: { showInspector(.snippet($0.id)) },
                    onCreateWorkspace: addWorkspace,
                    onShowResources: { selection = .global },
                    onShowSnippets: { selection = .snippets },
                    onReconnectResource: { ResourceReauthorizationService.chooseReplacement(for: $0, in: modelContext, onStatus: setStatus) }
                )
            }
        case .global:
            ResourceLinks { nodes in
                GlobalLibraryView(
                    title: "Global Library",
                    resources: resources,
                    knownResources: resources,
                    workspaces: workspaces,
                    canvases: canvases,
                    nodes: nodes,
                    snippets: snippets,
                    todos: todos,
                    onSelectResource: { selection = .resource($0.id) },
                    onStatus: setStatus,
                    onInspect: showInspector,
                    onRemove: beginResourceRemoval,
                    onEditSnippet: { editingSnippet = $0 },
                    onDeleteSnippet: { snippetToDelete = $0 },
                    onSelectWorkspace: { selection = .workspace($0) },
                    clipboardService: clipboardService
                )
            }
        case .pinnedFolders:
            ResourceListView(
                title: "Pinned Folders",
                resources: pinned.folders,
                knownResources: resources,
                scope: .global,
                workspaceId: nil,
                targetFilter: .folder,
                pinImported: true,
                onSelect: { selection = .resource($0.id) },
                onStatus: setStatus,
                onInspect: showInspector,
                onRemove: beginResourceRemoval,
                clipboardService: clipboardService
            )
            .padding()
        case .pinnedFiles:
            ResourceListView(
                title: "Pinned Files",
                resources: pinned.files,
                knownResources: resources,
                scope: .global,
                workspaceId: nil,
                targetFilter: .file,
                pinImported: true,
                onSelect: { selection = .resource($0.id) },
                onStatus: setStatus,
                onInspect: showInspector,
                onRemove: beginResourceRemoval,
                clipboardService: clipboardService
            )
            .padding()
        case .resource(let id):
            if let resource = resources.first(where: { $0.id == id }) {
                ResourcePreviewView(
                    resource: resource,
                    onStatus: setStatus,
                    onInspect: showInspector,
                    onRemove: beginResourceRemoval,
                    clipboardService: clipboardService
                )
            } else {
                ContentUnavailableView("Pinned item missing", systemImage: "questionmark.folder")
            }
        case .snippets:
            SnippetLibraryView(
                snippets: snippets,
                resources: resources,
                scope: nil,
                workspaceId: nil,
                onStatus: setStatus,
                onInspect: showInspector,
                onEdit: { editingSnippet = $0 },
                onDelete: { snippetToDelete = $0 },
                clipboardService: clipboardService
            )
            .padding(.horizontal, 24)
            .padding(.top, 22)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        case .workspace(let id):
            if let workspace = workspaces.first(where: { $0.id == id }) {
                WorkspaceDetailView(
                    workspaceWindowScopeController: self.workspaceWindowScopeController,
                    workspace: workspace,
                    canvasNodeTarget: workspaceWindowScopeController.activeCanvasNodeTarget,
                    workspaces: workspaces,
                    resources: resources,
                    snippets: snippets,
                    todos: todos,
                    todoGroups: todoGroups,
                    canvases: canvases,
                    onStatus: setStatus,
                    onInspect: showInspector,
                    onCanvasTabActiveChange: setWorkspaceCanvasTabActive,
                    onRenameWorkspace: { renamingWorkspace = $0 },
                    onDeleteWorkspace: beginWorkspaceRemoval,
                    onToggleWorkspacePinned: { toggleWorkspacePinned($0) },
                    onRemoveResource: beginResourceRemoval,
                    onEditSnippet: { editingSnippet = $0 },
                    onDeleteSnippet: { snippetToDelete = $0 },
                    onSelectWorkspace: { selection = .workspace($0) },
                    onRetryPrimaryCanvas: retryPrimaryCanvas,
                    onPreviewResource: { selection = .resource($0.id) },
                    onCopySnippet: copySnippet,
                    clipboardService: clipboardService
                )
            } else {
                ContentUnavailableView("Workspace missing", systemImage: "questionmark.folder")
            }
        }
    }

    private func handlePrimaryCanvasTerminalOutcome(
        _ outcome: WorkspacePrimaryCanvasTerminalOutcome
    ) {
        guard case let .recoverableError(message) = outcome.kind else {
            return
        }
        setStatus(message)
    }

    private func retryPrimaryCanvas() {
        guard let fingerprint = primaryCanvasSceneObservation.fingerprint else {
            return
        }
        _ = workspaceWindowScopeController.retryPrimaryCanvasResolution(
            fingerprint: fingerprint,
            store: .live(container: modelContext.container, initialZoom: defaultCanvasZoom),
            onTerminalOutcome: handlePrimaryCanvasTerminalOutcome
        )
    }

    private func showInspector(_ selection: InspectorSelection) {
        inspectorSelection = selection
        isInspectorVisible = true
    }

    private func setWorkspaceCanvasTabActive(_ isActive: Bool) {
        workspaceCanvasTabActive = isActive
        if isActive {
            isInspectorVisible = false
            inspectorSelection = nil
        }
    }

    @ViewBuilder
    private func workspaceContextMenu(for workspace: WorkspaceModel) -> some View {
        Button(WorkspaceContextMenuPresentationPolicy.renameTitle) {
            renamingWorkspace = workspace
        }
        Button(WorkspaceContextMenuPresentationPolicy.pinToggleTitle(isPinned: workspace.isPinned)) {
            toggleWorkspacePinned(workspace)
        }
        Button(WorkspaceContextMenuPresentationPolicy.moveUpTitle) {
            moveWorkspace(workspace, direction: .up)
        }
        .disabled(!canMoveWorkspace(workspace, direction: .up))
        Button(WorkspaceContextMenuPresentationPolicy.moveDownTitle) {
            moveWorkspace(workspace, direction: .down)
        }
        .disabled(!canMoveWorkspace(workspace, direction: .down))
        Divider()
        Button(WorkspaceContextMenuPresentationPolicy.deleteMetadataTitle, role: .destructive) {
            beginWorkspaceRemoval(workspace)
        }
    }

    @ViewBuilder
    private func resourceContextMenu(for resource: ResourcePinModel) -> some View {
        if resource.needsReconnect {
            Button("Reconnect…") {
                ResourceReauthorizationService.chooseReplacement(for: resource, in: modelContext, onStatus: setStatus)
            }
        } else {
            if resource.targetType == .folder {
                Button("Open in Finder") { openResource(resource) }
            }
            Button("Reveal in Finder") { revealResource(resource) }
        }
        Button("Copy Full Path") {
            copyResourcePath(resource)
        }
        Button("Rename in MindDesk") {
            renamingResource = resource
        }
        Button(resource.isPinned ? "Unpin Shortcut" : "Pin Shortcut") {
            toggleResourcePinned(resource)
        }
        Divider()
        Button("Remove from MindDesk", role: .destructive) {
            beginResourceRemoval(resource)
        }
    }

    private func toggleResourcePinned(_ resource: ResourcePinModel) {
        resource.isPinned.toggle()
        resource.updatedAt = .now
        resource.refreshSearchText()
        do {
            try modelContext.save()
            setStatus(resource.isPinned ? "Pinned \(resource.displayName)" : "Unpinned \(resource.displayName)")
        } catch {
            modelContext.rollback()
            setStatus(error.localizedDescription)
        }
    }

    private func importPinnedDrop(_ urls: [URL], targetFilter: ResourceTargetType? = nil) {
        guard !urls.isEmpty else {
            setStatus("Drop did not include files or folders.")
            return
        }
        let acceptedURLs = urls.filter { url in
            ResourceDropTargetPolicy.accepts(
                targetType: ResourceImportService.targetType(for: url).rawValue,
                targetFilter: targetFilter?.rawValue
            )
        }
        let skippedCount = urls.count - acceptedURLs.count
        guard !acceptedURLs.isEmpty else {
            let targetDescription = targetFilter == .folder ? "folders" : targetFilter == .file ? "files" : "files or folders"
            setStatus("Drop did not include matching \(targetDescription).")
            return
        }
        do {
            let summary = try ResourceImportService().importURLs(
                acceptedURLs,
                existingResources: resources,
                into: modelContext,
                scope: .global,
                workspaceId: nil,
                pinImported: true
            )
            let skippedText = skippedCount > 0 ? " Skipped \(skippedCount) unmatched item\(skippedCount == 1 ? "" : "s")." : ""
            setStatus("Pinned drop: \(summary.statusText)\(skippedText)")
        } catch {
            modelContext.rollback()
            setStatus(error.localizedDescription)
        }
    }

    private func addWorkspace() {
        isCreatingWorkspace = true
    }

    private func createWorkspace(_ draft: WorkspaceDraft) throws {
        do {
            let workspace = try draft.create(in: modelContext, alongside: workspaces)
            selection = .workspace(workspace.id)
            setStatus("Created workspace: \(workspace.title)")
        } catch {
            setStatus(error.localizedDescription)
            throw error
        }
    }

    private func setStatus(_ message: String) {
        status.message = message
    }

    private func openQuickOpen() {
        guard quickOpenPresentation == nil else { return }
        do {
            quickOpenPresentation = try QuickOpenPresentation(records: quickOpenRecords)
        } catch {
            setStatus("Couldn’t load Quick Open. Try again.")
        }
    }

    private func openQuickOpenRecord(_ record: QuickOpenRecord) {
        if let action = QuickOpenDirectOpenActionPolicy.action(for: record) {
            selection = action.selection
            if let inspectorSelection = action.inspectorSelection {
                showInspector(inspectorSelection)
            }
            setStatus(action.statusMessage)
        } else {
            let nodeID = QuickOpenRecordPayloadPolicy.payloadID(from: record)
            let nodes: [CanvasNodeModel]
            do {
                nodes = try modelContext.fetch(FetchDescriptor(predicate: #Predicate { $0.id == nodeID }))
            } catch {
                workspaceWindowScopeController.clearCanvasNodeOpenFlow()
                setStatus("Couldn’t check this web page card. Try again.")
                return
            }
            let action = QuickOpenWebCardOpenActionPolicy.action(
                for: QuickOpenWebCardDeepLinkPolicy.result(
                    for: record,
                    workspaces: workspaces,
                    canvases: canvases,
                    nodes: nodes
                ),
                recordTitle: record.title
            )
            if action.clearsPendingCanvasNodeRequest {
                workspaceWindowScopeController.clearCanvasNodeOpenFlow()
            }
            guard let target = action.target else {
                setStatus(action.statusMessage)
                return
            }
            let observationAlreadyTargetsWorkspace =
                primaryCanvasSceneObservation.workspaceID == target.workspaceID
            let pendingTarget = workspaceWindowScopeController.claimCanvasNodeTarget(
                workspaceID: target.workspaceID,
                canvasID: target.canvasID,
                nodeID: target.nodeID
            )
            selection = .workspace(target.workspaceID)
            if observationAlreadyTargetsWorkspace,
               workspaceWindowScopeController.canvasNodeLaunchCorrelation == nil,
               let focus = workspaceWindowScopeController.pendingFocus,
               focus.workspaceID == pendingTarget.workspaceID,
               let fingerprint = primaryCanvasSceneObservation.fingerprint {
                _ = workspaceWindowScopeController
                    .startPrimaryCanvasResolutionForActiveCanvasNodeTarget(
                        for: focus,
                        fingerprint: fingerprint,
                        store: .live(container: modelContext.container, initialZoom: defaultCanvasZoom),
                        onTerminalOutcome: handlePrimaryCanvasTerminalOutcome
                    )
            }
            setStatus(action.statusMessage)
        }
    }

    private func saveWorkspaceRename(_ workspace: WorkspaceModel) throws {
        do {
            let trimmedTitle = workspace.title.trimmingCharacters(in: .whitespacesAndNewlines)
            workspace.title = trimmedTitle.isEmpty ? "Untitled Workspace" : trimmedTitle
            workspace.updatedAt = .now
            try modelContext.save()
            setStatus("Renamed workspace: \(workspace.title)")
        } catch {
            modelContext.rollback()
            setStatus(error.localizedDescription)
            throw error
        }
    }

    private func saveResourceRename(_ resource: ResourcePinModel) throws {
        do {
            resource.updatedAt = .now
            try modelContext.save()
            setStatus("Renamed MindDesk metadata: \(resource.displayName)")
        } catch {
            modelContext.rollback()
            setStatus(error.localizedDescription)
            throw error
        }
    }

    private func copySnippet(_ snippet: SnippetModel) {
        clipboardService.copy(snippet.body)
        snippet.lastCopiedAt = .now
        snippet.updatedAt = .now
        do {
            try modelContext.save()
            setStatus("Copied \(snippet.kind.rawValue): \(snippet.title)")
        } catch {
            modelContext.rollback()
            setStatus(error.localizedDescription)
        }
    }

    private func saveSnippet(_ snippet: SnippetModel, draft: SnippetEditorDraft) throws {
        do {
            snippet.workspaceId = draft.scope == .workspace ? draft.workspaceId : nil
            snippet.title = draft.title
            snippet.kindRaw = draft.kind.rawValue
            snippet.body = draft.body
            snippet.details = draft.details
            snippet.tags = draft.tags
            snippet.scopeRaw = draft.scope.rawValue
            snippet.workingDirectoryRef = draft.kind == .command ? draft.workingDirectoryRef : nil
            snippet.requiresConfirmation = draft.kind == .command
            snippet.updatedAt = .now
            try modelContext.save()
            setStatus("Updated snippet: \(snippet.title)")
        } catch {
            modelContext.rollback()
            setStatus(error.localizedDescription)
            throw error
        }
    }

    private func toggleWorkspacePinned(_ workspace: WorkspaceModel) {
        workspace.isPinned.toggle()
        workspace.updatedAt = .now
        if workspace.isPinned {
            workspace.sortIndex = 0
        } else {
            let maximum = workspaces.lazy.filter { !$0.isPinned }.map(\.sortIndex).max() ?? -1
            workspace.sortIndex = maximum == Int.max ? maximum : maximum + 1
        }
        renumberWorkspaceSection(isPinned: workspace.isPinned)
        do {
            try modelContext.save()
            setStatus(workspace.isPinned ? "Pinned workspace: \(workspace.title)" : "Unpinned workspace: \(workspace.title)")
        } catch {
            modelContext.rollback()
            setStatus(error.localizedDescription)
        }
    }

    private func canMoveWorkspace(_ workspace: WorkspaceModel, direction: SidebarMoveDirection) -> Bool {
        let ids = orderedWorkspaces.filter { $0.isPinned == workspace.isPinned }.map(\.id)
        return WorkspaceSidebarOrdering.movedIDs(ids, moving: workspace.id, direction: direction) != ids
    }

    private func moveWorkspace(_ workspace: WorkspaceModel, direction: SidebarMoveDirection) {
        let peers = orderedWorkspaces.filter { $0.isPinned == workspace.isPinned }
        let movedIds = WorkspaceSidebarOrdering.movedIDs(peers.map(\.id), moving: workspace.id, direction: direction)
        guard movedIds != peers.map(\.id) else { return }
        WorkspaceSidebarProjection.applyOrder(movedIds, to: peers)
        do {
            try modelContext.save()
            setStatus("Reordered workspace: \(workspace.title)")
        } catch {
            modelContext.rollback()
            setStatus(error.localizedDescription)
        }
    }

    private func moveWorkspaces(fromOffsets source: IndexSet, toOffset destination: Int) {
        let ids = orderedWorkspaces.map(\.id)
        let movedIds = WorkspaceSidebarOrdering.movedIDs(ids, fromOffsets: source, toOffset: destination)
        guard movedIds != ids else { return }
        let pinnedIds = Set(workspaces.filter(\.isPinned).map(\.id))
        guard WorkspaceSidebarOrdering.keepsPinnedPrefix(movedIds, pinnedIDs: pinnedIds) else {
            setStatus("Drag sorting keeps pinned workspaces in the pinned section")
            return
        }

        WorkspaceSidebarProjection.applyOrder(movedIds, to: workspaces)
        do {
            try modelContext.save()
            setStatus("Reordered workspaces")
        } catch {
            modelContext.rollback()
            setStatus(error.localizedDescription)
        }
    }

    private func renumberWorkspaceSection(isPinned: Bool) {
        let peers = orderedWorkspaces.filter { $0.isPinned == isPinned }
        for (index, workspace) in peers.enumerated() where workspace.sortIndex != index {
            workspace.sortIndex = index
        }
    }

    private func removalRequest(for workspace: WorkspaceModel, graph: WorkbenchGraph) -> WorkspaceRemovalRequest {
        WorkspaceRemovalRequest(workspace: workspace, graph: graph, canvases: canvases, resources: resources,
                                snippets: snippets, todos: todos, groups: todoGroups)
    }

    private func beginWorkspaceRemoval(_ workspace: WorkspaceModel) {
        do {
            workspaceToDelete = try removalRequest(for: workspace, graph: WorkbenchGraph(context: modelContext))
        } catch {
            setStatus("Couldn’t check the workspace’s links. No records were removed.")
        }
    }

    private func deleteWorkspace(_ request: WorkspaceRemovalRequest) {
        let workspaceID = request.id
        let orderedWorkspaceIDs = orderedWorkspaces.map(\.id)
        do {
            let graph = try WorkbenchGraph(context: modelContext)
            guard let workspace = workspaces.first(where: { $0.id == request.id }),
                  removalRequest(for: workspace, graph: graph) == request else {
                setStatus("The workspace or its links changed. Review the removal again.")
                return
            }
            let deletionPlan = request.plan
            let nodeIds = Set(deletionPlan.nodeIds)
            let edgeIds = Set(deletionPlan.edgeIds)
            let snippetIdsClearingWorkingDirectory = Set(deletionPlan.snippetIdsClearingWorkingDirectory)
            let now = Date.now

            for edge in graph.edges where edgeIds.contains(edge.id) {
                modelContext.delete(edge)
            }
            for node in graph.nodes where nodeIds.contains(node.id) {
                modelContext.delete(node)
            }
            for canvas in canvases where request.canvasIDs.contains(canvas.id) {
                modelContext.delete(canvas)
            }
            for alias in graph.aliases where request.aliasIDs.contains(alias.id) {
                alias.status = .missing
            }
            for snippet in snippets where snippetIdsClearingWorkingDirectory.contains(snippet.id) {
                snippet.workingDirectoryRef = nil
                snippet.updatedAt = now
            }
            for resource in resources where request.resourceIDs.contains(resource.id) {
                modelContext.delete(resource)
            }
            for snippet in snippets where request.snippetIDs.contains(snippet.id) {
                modelContext.delete(snippet)
            }
            for todo in todos where request.taskIDs.contains(todo.id) {
                modelContext.delete(todo)
            }
            for group in todoGroups where request.groupIDs.contains(group.id) {
                modelContext.delete(group)
            }
            modelContext.delete(workspace)
            try modelContext.save()
            selection = WorkspaceSidebarSelectionPolicy.selectionAfterDeletingWorkspace(
                currentSelection: selection,
                deletedWorkspaceID: workspaceID,
                orderedWorkspaceIDs: orderedWorkspaceIDs
            )
            inspectorSelection = nil
            workspaceCanvasTabActive = false
            let workingDirectoryStatus = snippetIdsClearingWorkingDirectory.isEmpty
                ? ""
                : " Cleared \(snippetIdsClearingWorkingDirectory.count) command working directory reference\(snippetIdsClearingWorkingDirectory.count == 1 ? "" : "s")."
            setStatus("Deleted MindDesk workspace metadata. Finder items affected: 0.\(workingDirectoryStatus)")
        } catch {
            modelContext.rollback()
            setStatus(error.localizedDescription)
        }
    }

    private func openResource(_ resource: ResourcePinModel) {
        guard !resource.needsReconnect else {
            selection = .resource(resource.id)
            setStatus("Reconnect this resource to open it in Finder.")
            return
        }
        performResource(resource, actionName: resource.targetType == .folder ? "Opened in Finder" : "Revealed in Finder") { url in
            switch ResourceFinderRouting.doubleClickAction(forTargetType: resource.targetTypeRaw) {
            case .open:
                try FinderService().open(url)
            case .reveal:
                try FinderService().reveal(url)
            }
            resource.lastOpenedAt = .now
        }
    }

    private func revealResource(_ resource: ResourcePinModel) {
        performResource(resource, actionName: "Revealed") { url in
            try FinderService().reveal(url)
        }
    }

    private func copyResourcePath(_ resource: ResourcePinModel) {
        clipboardService.copy(resource.displayPath)
        setStatus("Copied path: \(resource.displayPath)")
    }

    private func performResource(_ resource: ResourcePinModel, actionName: String, action: (URL) throws -> Void) {
        ResourceFinderAccess.perform(
            resource, actionName: actionName, in: modelContext, onStatus: setStatus, action: action
        )
    }

    private func beginResourceRemoval(_ resource: ResourcePinModel) {
        do {
            let graph = try WorkbenchGraph(context: modelContext)
            let index = graph.resourceIndex(canvases: canvases, todos: todos, snippets: snippets)
            let cleanup = CleanupPlan.deletingResource(resourceId: resource.id, index: index)
            resourceRemovalRequest = ResourceRemovalRequest(resource: resource, cleanup: cleanup)
        } catch {
            setStatus("Couldn’t check resource links. No records were removed.")
        }
    }

    private func removeResourceFromLibrary(_ request: ResourceRemovalRequest) {
        do {
            let graph = try WorkbenchGraph(context: modelContext)
            let index = graph.resourceIndex(canvases: canvases, todos: todos, snippets: snippets)
            guard let resource = resources.first(where: { $0.id == request.id }),
                  request.isCurrent(resource: resource, index: index) else {
                setStatus("The resource or its links changed. Review the removal again.")
                return
            }
            let cleanup = request.cleanup
            let resourceNodeIds = Set(cleanup.canvasNodeIdsToDelete)
            let resourceEdgeIds = Set(cleanup.canvasEdgeIdsToDelete)
            let todoIdsClearingLinkedResource = Set(cleanup.todoIdsClearingLinkedResource)
            let snippetIdsClearingWorkingDirectory = Set(cleanup.snippetIdsClearingWorkingDirectory)
            let aliasIdsMarkingMissing = Set(cleanup.aliasIdsMarkingMissing)
            for edge in graph.edges where resourceEdgeIds.contains(edge.id) || resourceNodeIds.contains(edge.sourceNodeId) || resourceNodeIds.contains(edge.targetNodeId) {
                modelContext.delete(edge)
            }
            for node in graph.nodes where resourceNodeIds.contains(node.id) {
                modelContext.delete(node)
            }
            for todo in todos where todoIdsClearingLinkedResource.contains(todo.id) {
                todo.linkedResourceId = nil
                todo.updatedAt = .now
            }
            for snippet in snippets where snippetIdsClearingWorkingDirectory.contains(snippet.id) {
                snippet.workingDirectoryRef = nil
                snippet.updatedAt = .now
            }
            for alias in graph.aliases where aliasIdsMarkingMissing.contains(alias.id) {
                alias.status = .missing
            }
            modelContext.delete(resource)
            try modelContext.save()
            if selection == .resource(request.id) { selection = .home }
            if inspectorSelection == .resource(request.id) {
                inspectorSelection = nil
                isInspectorVisible = false
            }
            setStatus("Removed \(request.displayName) from MindDesk metadata. Finder items affected: 0")
        } catch {
            modelContext.rollback()
            setStatus(error.localizedDescription)
        }
    }

    private func deleteSnippet(_ snippet: SnippetModel) {
        let id = snippet.id
        let title = snippet.title
        do {
            let graph = try WorkbenchGraph(context: modelContext)
            let snippetNodeIds = Set(graph.nodes.filter { $0.objectType == "snippet" && $0.objectId == snippet.id }.map(\.id))
            for edge in graph.edges where snippetNodeIds.contains(edge.sourceNodeId) || snippetNodeIds.contains(edge.targetNodeId) {
                modelContext.delete(edge)
            }
            for node in graph.nodes where snippetNodeIds.contains(node.id) {
                modelContext.delete(node)
            }
            for alias in graph.aliases where alias.sourceObjectType == "snippet" && alias.sourceObjectId == snippet.id {
                alias.status = .missing
            }
            modelContext.delete(snippet)
            try modelContext.save()
            if inspectorSelection == .snippet(id) {
                inspectorSelection = nil
                isInspectorVisible = false
            }
            setStatus("Deleted snippet metadata: \(title)")
        } catch {
            modelContext.rollback()
            setStatus(error.localizedDescription)
        }
    }

    private func exportManifest() {
        guard !status.isTransferring, let exportOptions = requestManifestExportOptions() else { return }
        let pairedCanvasCount = canvases.count { $0.workweftBridgeState != nil }
        let excludesPairedCanvases = exportOptions.scope == .completeWorkspaceMap && pairedCanvasCount > 0
        if excludesPairedCanvases && !confirmManifestWithoutPairedCanvases(count: pairedCanvasCount) { return }
        let url = excludesPairedCanvases
            ? FileDialogs.saveJSON(suggestedFilename: ImportExportService.manifestExportWithoutBridgeFilename)
            : FileDialogs.saveJSON()
        guard let url else { return }
        guard !excludesPairedCanvases || pairedCanvasCount == canvases.count(where: { $0.workweftBridgeState != nil }) else {
            setStatus("The paired canvases changed. Review the export again.")
            return
        }
        do {
            let manifest = try makeExportManifest(
                options: exportOptions,
                allowExcludingPairedCanvases: excludesPairedCanvases || exportOptions.scope == .globalLibraryOnly
            )
            status.isTransferring = true
            setStatus("Exporting MindDesk manifest…")
            Task { @MainActor [status] in
                defer { status.isTransferring = false }
                do {
                    try await Self.writeManifest(manifest, to: url)
                    let exclusion = excludesPairedCanvases ? " Workweft paired canvases were excluded." : ""
                    status.message = "Exported \(url.lastPathComponent).\(exclusion)"
                } catch {
                    status.message = "Couldn’t export the manifest. \(error.localizedDescription)"
                }
            }
        } catch {
            setStatus(error.localizedDescription)
        }
    }

    nonisolated static func writeManifest(_ manifest: ExportManifest, to url: URL) async throws {
        let data = try JSONEncoder.minddesk.encode(manifest)
        try data.write(to: url, options: .atomic)
    }

    private func confirmManifestWithoutPairedCanvases(count: Int) -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Workweft canvases are not included"
        alert.informativeText = "This JSON will exclude \(count) paired canvas\(count == 1 ? "" : "es") and their cards and links. Export each graph from Workweft Canvas Bridge and keep a raw MindDesk database backup to preserve the pairing state."
        alert.addButton(withTitle: "Export Without Workweft Canvases")
        alert.addButton(withTitle: "Cancel")
        return alert.runModal() == .alertFirstButtonReturn
    }

    private func makeExportManifest(options exportOptions: ManifestExportOptions, allowExcludingPairedCanvases: Bool) throws -> ExportManifest {
        let full = exportOptions.scope == .completeWorkspaceMap
        let graph = full ? try WorkbenchGraph(context: modelContext) : nil
        let baseManifest = try ImportExportService().makeManifest(
            workspaces: full ? workspaces : [],
            resources: full ? resources : resources.filter { $0.scopeRaw == "global" },
            snippets: full ? snippets : snippets.filter { $0.scopeRaw == "global" },
            canvases: full ? canvases : [],
            nodes: graph?.nodes ?? [],
            edges: graph?.edges ?? [],
            aliases: graph?.aliases ?? [],
            todoGroups: full ? todoGroups : [],
            todos: full ? todos : [],
            allowExcludingPairedCanvases: allowExcludingPairedCanvases
        )
        let scopedManifest = ExportManifestScopePolicy.manifest(
            from: baseManifest,
            scope: exportOptions.scope
        )
        return exportOptions.includesUsageDates
            ? scopedManifest
            : ExportManifestUsageDatePolicy.removingUsageDates(from: scopedManifest)
    }

    private func requestManifestExportOptions(
        title: String = "Export MindDesk JSON",
        message: String = "Choose what this export contains. Complete Workspace Map is the only portable backup-style JSON export.",
        help: String = ImportExportService.manifestExportOptionsHelpText
    ) -> ManifestExportOptions? {
        let currentScope = ManifestExportScope.resolved(manifestExportScopeRaw)
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "Export")
        alert.addButton(withTitle: "Cancel")

        let scopeLabel = NSTextField(labelWithString: "Scope")
        scopeLabel.alignment = .right
        scopeLabel.widthAnchor.constraint(equalToConstant: 118).isActive = true

        let scopePicker = NSPopUpButton(frame: .zero, pullsDown: false)
        for scope in ManifestExportScope.allCases {
            scopePicker.addItem(withTitle: exportScopeTitle(scope))
            scopePicker.lastItem?.representedObject = scope.rawValue
        }
        scopePicker.selectItem(withTitle: exportScopeTitle(currentScope))
        scopePicker.widthAnchor.constraint(equalToConstant: 260).isActive = true

        let scopeRow = NSStackView(views: [scopeLabel, scopePicker])
        scopeRow.orientation = .horizontal
        scopeRow.alignment = .centerY
        scopeRow.spacing = 8

        let includeUsageDates = NSButton(
            checkboxWithTitle: "Include usage dates such as last opened or last run",
            target: nil,
            action: nil
        )
        includeUsageDates.state = manifestExportIncludesUsageDates ? .on : .off

        let helpText = NSTextField(wrappingLabelWithString: help)
        helpText.textColor = .secondaryLabelColor

        let stack = NSStackView(views: [scopeRow, includeUsageDates, helpText])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.widthAnchor.constraint(equalToConstant: 420).isActive = true
        alert.accessoryView = stack

        guard alert.runModal() == .alertFirstButtonReturn else { return nil }
        let scopeRaw = scopePicker.selectedItem?.representedObject as? String
        let scope = ManifestExportScope.resolved(scopeRaw ?? currentScope.rawValue)
        let includesUsageDates = includeUsageDates.state == .on
        manifestExportScopeRaw = scope.rawValue
        manifestExportIncludesUsageDates = includesUsageDates
        return ManifestExportOptions(scope: scope, includesUsageDates: includesUsageDates)
    }

    private func exportScopeTitle(_ scope: ManifestExportScope) -> String {
        switch scope {
        case .completeWorkspaceMap:
            "Complete Workspace Map"
        case .globalLibraryOnly:
            "Global Library Only"
        }
    }

    private func importManifest() {
        guard !status.isTransferring, let url = FileDialogs.openJSON() else { return }
        status.isTransferring = true
        setStatus("Importing MindDesk manifest…")
        importing = Task { @MainActor in
            defer {
                status.isTransferring = false
                importing = nil
            }
            let manifest: ExportManifest
            do {
                manifest = try await Self.loadManifest(from: url)
                try Task.checkCancellation()
            } catch is CancellationError {
                return
            } catch {
                setStatus(error.localizedDescription)
                return
            }
            do {
                let summary = try ManifestImportService().importRecords(from: manifest, into: modelContext)
                let authorizationNote = summary.resources > 0 ? " Resources require reauthorization." : ""
                setStatus("Imported \(summary.statusText).\(authorizationNote)")
            } catch {
                modelContext.rollback()
                setStatus(error.localizedDescription)
            }
        }
    }

    nonisolated private static func loadManifest(from url: URL) async throws -> ExportManifest {
        try Task.checkCancellation()
        return try ImportExportService().decodeManifest(from: url)
    }

}

enum InspectorSelection: Hashable {
    case resource(String)
    case snippet(String)
    case node(String)

    var isSnippet: Bool {
        if case .snippet = self { return true }
        return false
    }
}

enum QuickOpenCatalogDescriptor {
    static let searchableKinds: [QuickOpenRecordKind] = [.workspace, .resource, .snippet, .webCard]
    static let emptyCatalogText = "Create a workspace or add a resource, snippet, or web page card."
    static let queryHintText = "Try a title, path, URL, or kind."

    static var searchHelpText: String {
        let targets = QuickOpenCatalogDescriptor.searchableKinds.map(\.searchHelpPhrase)
        return "Search \(formattedList(targets))."
    }

    private static func formattedList(_ values: [String]) -> String {
        switch values.count {
        case 0:
            return "MindDesk items"
        case 1:
            return values[0]
        case 2:
            return values.joined(separator: " and ")
        default:
            return "\(values.dropLast().joined(separator: ", ")), and \(values[values.count - 1])"
        }
    }
}

enum QuickOpenCatalogOrdering {
    static let emptyQueryKindOrder: [QuickOpenRecordKind] = [.workspace, .resource, .snippet, .webCard]

    static func emptyQueryRecords(
        workspaces: [QuickOpenRecord],
        resources: [QuickOpenRecord],
        snippets: [QuickOpenRecord],
        webCards: [QuickOpenRecord]
    ) -> [QuickOpenRecord] {
        workspaces + resources + snippets + webCards
    }
}

enum QuickOpenScrollAnchor: Equatable {
    case center

    var unitPoint: UnitPoint {
        switch self {
        case .center:
            return .center
        }
    }
}

struct QuickOpenScrollTarget: Equatable {
    var id: String
    var anchor: QuickOpenScrollAnchor
}

enum QuickOpenScrollFollowPolicy {
    static func target(selectedIndex: Int, results: [QuickOpenRecord]) -> QuickOpenScrollTarget? {
        guard !results.isEmpty else { return nil }
        let index = QuickOpenSelectionPolicy.normalizedIndex(selectedIndex, resultCount: results.count)
        return QuickOpenScrollTarget(id: results[index].id, anchor: .center)
    }
}

enum QuickOpenKeyCommandAction: Equatable {
    case openSelected
    case dismiss
    case moveSelection(delta: Int)
    case ignore
}

enum QuickOpenKeyCommandPolicy {
    static func shouldHandle(modifiers: NSEvent.ModifierFlags, hasMarkedText: Bool) -> Bool {
        // Let the input method confirm/cancel candidates and let AppKit extend text selections.
        !hasMarkedText && modifiers.intersection([.command, .control, .option, .shift]).isEmpty
    }

    static func action(forKeyCode keyCode: UInt16) -> QuickOpenKeyCommandAction {
        switch keyCode {
        case 36, 76:
            return .openSelected
        case 53:
            return .dismiss
        case 125:
            return .moveSelection(delta: 1)
        case 126:
            return .moveSelection(delta: -1)
        default:
            return .ignore
        }
    }
}

enum QuickOpenSelectedRecordPolicy {
    static func selectedRecord(in results: [QuickOpenRecord], selectedIndex: Int) -> QuickOpenRecord? {
        guard !results.isEmpty else { return nil }
        let index = QuickOpenSelectionPolicy.normalizedIndex(selectedIndex, resultCount: results.count)
        return results[index]
    }
}

/// One sheet item owns both its lifetime and its catalog, including the very first ⌘K.
final class QuickOpenPresentation: Identifiable {
    let id = UUID()
    let records: [QuickOpenRecord]

    init(records: [QuickOpenRecord]) {
        self.records = records
    }
}

struct QuickOpenDirectOpenAction: Equatable {
    var selection: SidebarSelection
    var inspectorSelection: InspectorSelection?
    var statusMessage: String
}

enum QuickOpenDirectOpenActionPolicy {
    static func action(for record: QuickOpenRecord) -> QuickOpenDirectOpenAction? {
        let id = QuickOpenRecordPayloadPolicy.payloadID(from: record)
        switch record.kind {
        case .workspace:
            return QuickOpenDirectOpenAction(
                selection: .workspace(id),
                inspectorSelection: nil,
                statusMessage: "Opened workspace: \(record.title)"
            )
        case .resource:
            return QuickOpenDirectOpenAction(
                selection: .resource(id),
                inspectorSelection: nil,
                statusMessage: "Opened resource record: \(record.title)"
            )
        case .snippet:
            return QuickOpenDirectOpenAction(
                selection: .snippets,
                inspectorSelection: .snippet(id),
                statusMessage: "Showing snippet: \(record.title)"
            )
        case .webCard:
            return nil
        }
    }
}

enum QuickOpenRecordPayloadPolicy {
    static func payloadID(from record: QuickOpenRecord) -> String {
        record.id.split(separator: ":", maxSplits: 1).last.map(String.init) ?? record.id
    }
}

struct QuickOpenResultRowPresentation: Equatable {
    var systemImage: String
    var titleText: String
    var kindText: String
    var subtitleText: String
    var locationText: String?
    var accessibilityLabel: String

    init(record: QuickOpenRecord) {
        systemImage = record.kind.systemImage
        titleText = record.title
        kindText = record.kind.title
        subtitleText = record.subtitle.isEmpty ? record.kind.title : record.subtitle
        let trimmedLocation = record.location.trimmingCharacters(in: .whitespacesAndNewlines)
        locationText = trimmedLocation.isEmpty ? nil : record.location
        accessibilityLabel = [
            kindText,
            titleText,
            record.subtitle,
            locationText == kindText ? nil : locationText
        ]
            .compactMap { $0 }
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .joined(separator: ", ")
    }
}

struct QuickOpenPanel: View {
    @Environment(\.dismiss) private var dismiss
    let records: [QuickOpenRecord]
    let onOpen: (QuickOpenRecord) -> Void
    @FocusState private var isSearchFocused: Bool
    @State private var query = ""
    @State private var results: [QuickOpenRecord]
    @State private var selectedIndex = 0
    @State private var kindFilter: QuickOpenRecordKind?
    @State private var search: QuickOpenSearch
    @State private var completed = QuickOpenSearchRequest()
    @State private var pendingKeys = QuickOpenPendingKeys()

    init(records: [QuickOpenRecord], onOpen: @escaping (QuickOpenRecord) -> Void) {
        self.records = records
        self.onOpen = onOpen
        _results = State(initialValue: Array(records.prefix(20)))
        _search = State(initialValue: QuickOpenSearch(records: records))
    }

    private var request: QuickOpenSearchRequest {
        QuickOpenSearchRequest(query: query, kind: kindFilter)
    }

    var body: some View {
        let input = request
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Search MindDesk", text: $query)
                    .textFieldStyle(.plain)
                    .font(.title3)
                    .focused($isSearchFocused)
                    .accessibilityLabel("Quick Open search")
                    .help(QuickOpenCatalogDescriptor.searchHelpText)
                if !query.isEmpty {
                    Button {
                        query = ""
                        isSearchFocused = true
                    } label: {
                        Label("Clear search", systemImage: "xmark.circle.fill").labelStyle(.iconOnly)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("Clear search")
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 14)

            Picker("Filter by content type", selection: $kindFilter) {
                Text("All").tag(nil as QuickOpenRecordKind?)
                ForEach(QuickOpenCatalogDescriptor.searchableKinds, id: \.self) { kind in
                    Text(kind.title).tag(Optional(kind))
                }
            }
            .labelsHidden()
            .accessibilityLabel("Filter by content type")
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
            Divider()
            if results.isEmpty && completed == input {
                ContentUnavailableView {
                    Label(records.isEmpty ? "No MindDesk items yet" : "No matches", systemImage: "magnifyingglass")
                } description: {
                    Text(records.isEmpty ? QuickOpenCatalogDescriptor.emptyCatalogText : QuickOpenCatalogDescriptor.queryHintText)
                } actions: {
                    if kindFilter != nil {
                        Button("Search All Types") { kindFilter = nil }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                resultList
                    .allowsHitTesting(completed == input)
                    .accessibilityHidden(completed != input)
            }
            Divider()
            HStack(spacing: 14) {
                if completed != input {
                    Text("Searching…")
                } else if !results.isEmpty {
                    Text("\(selectedIndex + 1) / \(results.count)").monospacedDigit()
                        .accessibilityLabel("Result \(selectedIndex + 1) of \(results.count) shown")
                }
                Spacer()
                Text("↑ ↓  Navigate")
                Text("↩  Open")
                Button("Esc  Close") { dismiss() }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close Quick Open")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 18)
            .frame(height: 34)
        }
        .frame(width: 620, height: 490)
        .background(QuickOpenKeyMonitor { event in handleKeyDown(event) })
        .onAppear { isSearchFocused = true }
        .onChange(of: kindFilter) { _, _ in isSearchFocused = true }
        .task(id: input) {
            pendingKeys.prepare(for: input)
            guard completed != input else { return }
            let matches = await search.results(input)
            guard !Task.isCancelled, input == request else { return }
            let pending = pendingKeys.consume(for: input, count: matches.count)
            selectedIndex = pending.index
            results = matches
            completed = input
            if pending.open { openSelectedResult() }
        }
        .onMoveCommand { direction in
            switch direction {
            case .down: moveSelection(by: 1)
            case .up: moveSelection(by: -1)
            default: break
            }
        }
    }

    private var resultList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(Array(results.enumerated()), id: \.element.id) { index, record in
                        Button {
                            guard completed == request else { return }
                            onOpen(record)
                            dismiss()
                        } label: {
                            QuickOpenResultRow(record: record, selected: selectedIndex == index)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selectedIndex == index ? [.isSelected] : [])
                        .id(record.id)
                    }
                }
                .padding(8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onChange(of: selectedIndex) { _, _ in
                scrollSelectedResult(with: proxy, results: results)
            }
            .onChange(of: completed) { _, _ in
                scrollSelectedResult(with: proxy, results: results)
            }
        }
    }

    private func moveSelection(by delta: Int) {
        guard completed == request else {
            pendingKeys.move(delta, for: request)
            return
        }
        selectedIndex = QuickOpenSelectionPolicy.movedIndex(
            current: selectedIndex, delta: delta, resultCount: results.count
        )
    }

    private func handleKeyDown(_ event: NSEvent) -> Bool {
        let editor = event.window?.firstResponder as? NSTextInputClient
        guard QuickOpenKeyCommandPolicy.shouldHandle(
            modifiers: event.modifierFlags, hasMarkedText: editor?.hasMarkedText() == true
        ) else { return false }
        switch QuickOpenKeyCommandPolicy.action(forKeyCode: event.keyCode) {
        case .openSelected:
            openSelectedResult()
        case .dismiss:
            dismiss()
        case .moveSelection(let delta):
            moveSelection(by: delta)
        case .ignore:
            return false
        }
        return true
    }

    private func scrollSelectedResult(with proxy: ScrollViewProxy, results: [QuickOpenRecord]) {
        guard let target = QuickOpenScrollFollowPolicy.target(selectedIndex: selectedIndex, results: results) else { return }
        proxy.scrollTo(target.id, anchor: target.anchor.unitPoint)
    }

    private func openSelectedResult() {
        guard completed == request else {
            pendingKeys.submit(request)
            return
        }
        guard let record = QuickOpenSelectedRecordPolicy.selectedRecord(in: results, selectedIndex: selectedIndex) else { return }
        onOpen(record)
        dismiss()
    }
}

private struct QuickOpenResultRow: View {
    let record: QuickOpenRecord
    let selected: Bool
    @State private var hovered = false

    var body: some View {
        let item = QuickOpenResultRowPresentation(record: record)
        HStack(spacing: 12) {
            Image(systemName: item.systemImage)
                .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.titleText)
                    .font(.body.weight(.medium))
                    .lineLimit(1)
                if !record.subtitle.isEmpty {
                    Text(record.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(record.kind == .resource ? .middle : .tail)
                }
            }
            .layoutPriority(1)
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 3) {
                Text(item.kindText).font(.caption.weight(.medium))
                if let location = item.locationText, location != item.kindText {
                    Text(location).font(.caption)
                        .lineLimit(1).truncationMode(.middle)
                }
            }
            .foregroundStyle(.secondary)
            .frame(maxWidth: 185, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: 49)
        .contentShape(Rectangle())
        .background(
            selected ? Color.accentColor.opacity(0.15) : Color.secondary.opacity(hovered ? 0.09 : 0),
            in: RoundedRectangle(cornerRadius: 8)
        )
        .onHover { hovered = $0 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.accessibilityLabel)
        .help(item.accessibilityLabel)
    }
}

private struct QuickOpenKeyMonitor: NSViewRepresentable {
    let onKeyDown: (NSEvent) -> Bool

    func makeNSView(context _: Context) -> QuickOpenKeyMonitorView {
        let view = QuickOpenKeyMonitorView()
        view.onKeyDown = onKeyDown
        view.installMonitorIfNeeded()
        return view
    }

    func updateNSView(_ nsView: QuickOpenKeyMonitorView, context _: Context) {
        nsView.onKeyDown = onKeyDown
    }

    static func dismantleNSView(_ nsView: QuickOpenKeyMonitorView, coordinator _: ()) {
        nsView.removeMonitor()
    }
}

private final class QuickOpenKeyMonitorView: NSView {
    var onKeyDown: ((NSEvent) -> Bool)?
    private var monitor: Any?

    override func hitTest(_: NSPoint) -> NSView? {
        nil
    }

    func installMonitorIfNeeded() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self,
                  let window,
                  event.window === window else {
                return event
            }
            return onKeyDown?(event) == true ? nil : event
        }
    }

    func removeMonitor() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }
}

private extension QuickOpenRecordKind {
    var systemImage: String {
        switch self {
        case .workspace: "rectangle.3.group"
        case .resource: "folder"
        case .webCard: "globe"
        case .snippet: "text.quote"
        }
    }

    var title: String {
        switch self {
        case .workspace: "Workspace"
        case .resource: "Resource"
        case .webCard: "Web Page Card"
        case .snippet: "Snippet"
        }
    }

    var searchHelpPhrase: String {
        switch self {
        case .workspace: "workspaces"
        case .resource: "resources"
        case .webCard: "web page cards"
        case .snippet: "snippets"
        }
    }
}

enum QuickOpenLocationText {
    static func resourceLocation(
        scopeRaw: String,
        workspaceId: String?,
        workspaceTitleByID: [String: String]
    ) -> String {
        switch WorkbenchScope(rawValue: scopeRaw) ?? .global {
        case .global:
            return "Global Library"
        case .workspace:
            guard let workspaceId,
                  let title = workspaceTitleByID[workspaceId]?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !title.isEmpty else {
                return "Workspace"
            }
            return "Workspace: \(title)"
        }
    }

    static func webCardLocation(workspaceTitle: String, canvasTitle: String) -> String {
        "Canvas: \(displayTitle(workspaceTitle, fallback: "Untitled Workspace")) / \(displayTitle(canvasTitle, fallback: "Untitled Canvas"))"
    }

    private static func displayTitle(_ title: String, fallback: String) -> String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? fallback : trimmed
    }
}

struct SidebarWorkspaceRow: View {
    let workspace: WorkspaceModel

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: workspace.isPinned ? "pin.fill" : "rectangle.3.group")
                .accessibilityHidden(true)
                .foregroundStyle(workspace.isPinned ? Color.accentColor : Color.secondary)
                .frame(width: 16)
            Text(workspace.title)
                .lineLimit(1)
            Spacer(minLength: 4)
        }
        .help(workspace.details.isEmpty ? workspace.title : workspace.details)
    }
}

struct SidebarResourceRow: View {
    let resource: ResourcePinModel
    let onCopy: () -> Void
    let onOpen: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: resource.targetType == .folder ? "folder" : "doc")
                .foregroundStyle(.secondary)
                .frame(width: 16)
            VStack(alignment: .leading, spacing: 1) {
                Text(resource.displayName)
                    .lineLimit(1)
                Text(resource.displayPath)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 4)
            Button(action: onCopy) {
                Image(systemName: "doc.on.doc")
                    .font(.caption)
                    .frame(width: 20, height: 20)
            }
            .buttonStyle(.borderless)
            .help("Copy full path")
            .accessibilityLabel("Copy path for \(resource.displayName)")
        }
        .contentShape(Rectangle())
        .onTapGesture(count: 2, perform: onOpen)
        .help(resource.displayPath)
    }
}

struct WorkspaceRenameSheet: View {
    @Environment(\.dismiss) private var dismiss
    @FocusState private var titleFocused: Bool
    private let onSave: (WorkspaceDraft) throws -> Void
    private let suggestedTitle: String?
    @State private var draft: WorkspaceDraft
    @State private var saveError: String?

    init(workspace: WorkspaceModel, onSave: @escaping () throws -> Void) {
        suggestedTitle = nil
        _draft = State(initialValue: WorkspaceDraft(title: workspace.title, details: workspace.details))
        self.onSave = { draft in
            workspace.title = draft.title
            workspace.details = draft.details
            try onSave()
        }
    }

    init(suggestedTitle: String, create: @escaping (WorkspaceDraft) throws -> Void) {
        self.suggestedTitle = suggestedTitle
        _draft = State(initialValue: WorkspaceDraft())
        onSave = create
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(suggestedTitle == nil ? "Rename Workspace" : "New Workspace")
                .font(.title2.bold())
            LabeledContent("Title") {
                TextField(suggestedTitle ?? "Title", text: $draft.title)
                    .focused($titleFocused)
                    .accessibilityLabel("Workspace title")
            }
            LabeledContent("Description") {
                TextField("Optional", text: $draft.details, axis: .vertical)
                    .lineLimit(3...6)
                    .accessibilityLabel("Workspace description")
            }
            if let saveError {
                Label(saveError, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(suggestedTitle == nil ? "Save" : "Create") {
                    do {
                        try onSave(draft.normalized(fallback: suggestedTitle ?? "Untitled Workspace"))
                        dismiss()
                    } catch {
                        saveError = "Couldn’t save this workspace. Your changes are still here."
                    }
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(width: 460)
        .onAppear { titleFocused = true }
    }
}

struct ResourceRenameSheet: View {
    @Environment(\.dismiss) private var dismiss
    let resource: ResourcePinModel
    let onSave: () throws -> Void
    @State private var saveError: String?
    @State private var title: String
    @State private var note: String

    init(resource: ResourcePinModel, onSave: @escaping () throws -> Void) {
        self.resource = resource
        self.onSave = onSave
        _title = State(initialValue: resource.customName.isEmpty ? resource.title : resource.customName)
        _note = State(initialValue: resource.note)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Rename Resource")
                .font(.title2.bold())
            LabeledContent("Title in MindDesk") {
                TextField("Title", text: $title)
                    .accessibilityLabel("Title in MindDesk")
            }
            Text("Original: \(resource.originalName.isEmpty ? resource.displayPath : resource.originalName)")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(resource.displayPath)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .truncationMode(.middle)
                .textSelection(.enabled)
            LabeledContent("Note") {
                TextField("Optional", text: $note, axis: .vertical)
                    .lineLimit(3...6)
                    .accessibilityLabel("Resource note")
            }
            if let saveError {
                Label(saveError, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    resource.applyRename(titleInput: title, note: note)
                    do {
                        try onSave()
                        dismiss()
                    } catch {
                        saveError = "Couldn’t save this resource. Your changes are still here."
                    }
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding()
        .frame(width: 460)
    }
}

struct WorkspaceReentryBriefDisplayText: Equatable, Sendable {
    var canvasValue: String
    var canvasDetail: String
    var taskValue: String
    var taskDetail: String
    var resourceValue: String
    var resourceDetail: String
    var snippetValue: String
    var snippetDetail: String
}

enum WorkspaceReentryBriefDisplayPolicy {
    nonisolated static let degradedDetailText = "Details skipped"
    nonisolated static let degradedReferenceText = "Reference checks skipped"

    nonisolated static func text(
        for brief: WorkspaceReentryBrief,
        taskTitles: [String],
        resourceIssueTitles: [String],
        snippetTitles: [String]
    ) -> WorkspaceReentryBriefDisplayText {
        if brief.isLargeDataDegraded {
            return WorkspaceReentryBriefDisplayText(
                canvasValue: "Large workspace - counts only",
                canvasDetail: "Detailed checks paused",
                taskValue: taskValue(openTaskCount: brief.openTaskCount),
                taskDetail: "Next task ranking skipped",
                resourceValue: degradedResourceValue(resourceIssueCount: brief.resourceIssueCount),
                resourceDetail: degradedReferenceText,
                snippetValue: "Recent snippets not summarized",
                snippetDetail: degradedDetailText
            )
        }
        return WorkspaceReentryBriefDisplayText(
            canvasValue: "\(brief.canvasSummary.cardCount) card\(brief.canvasSummary.cardCount == 1 ? "" : "s") · \(brief.canvasSummary.validLinkCount) link\(brief.canvasSummary.validLinkCount == 1 ? "" : "s")",
            canvasDetail: canvasDetail(unresolvedReferenceCount: brief.unresolvedReferenceCount),
            taskValue: taskValue(openTaskCount: brief.openTaskCount),
            taskDetail: joined(taskTitles),
            resourceValue: resourceValue(resourceIssueCount: brief.resourceIssueCount),
            resourceDetail: joined(resourceIssueTitles),
            snippetValue: snippetValue(snippetTitles: snippetTitles),
            snippetDetail: joined(snippetTitles)
        )
    }

    nonisolated private static func canvasDetail(unresolvedReferenceCount: Int) -> String {
        if unresolvedReferenceCount > 0 {
            return "\(unresolvedReferenceCount) unresolved reference\(unresolvedReferenceCount == 1 ? "" : "s")"
        }
        return "Workspace map"
    }

    nonisolated private static func taskValue(openTaskCount: Int) -> String {
        if openTaskCount == 0 {
            return "No open tasks"
        }
        return "\(openTaskCount) open task\(openTaskCount == 1 ? "" : "s")"
    }

    nonisolated private static func resourceValue(resourceIssueCount: Int) -> String {
        if resourceIssueCount == 0 {
            return "No resource issues"
        }
        return "\(resourceIssueCount) resource issue\(resourceIssueCount == 1 ? "" : "s")"
    }

    nonisolated private static func degradedResourceValue(resourceIssueCount: Int) -> String {
        if resourceIssueCount == 0 {
            return degradedReferenceText
        }
        return "\(resourceIssueCount) known resource issue\(resourceIssueCount == 1 ? "" : "s")"
    }

    nonisolated private static func snippetValue(snippetTitles: [String]) -> String {
        if snippetTitles.isEmpty {
            return "No recent snippets"
        }
        return "\(snippetTitles.count) recent snippet\(snippetTitles.count == 1 ? "" : "s")"
    }

    nonisolated private static func joined(_ titles: [String]) -> String {
        titles.isEmpty ? "None" : titles.joined(separator: ", ")
    }
}

enum WorkspaceReentryEntryKind: Equatable, Sendable {
    case canvas
    case nextTasks
    case resources
    case snippets
}

struct WorkspaceReentryEntryAction: Equatable, Sendable {
    var isEnabled: Bool
    var targetTab: String?
    var opensTaskPanel: Bool
    var statusMessage: String?
}

struct WorkspaceTodoPanelOpenRequest: Equatable, Sendable {
    var id: Int
    var workspaceID: String
}

struct WorkspaceCanvasNodeOpenTarget: Equatable, Sendable {
    var workspaceID: String
    var canvasID: String
    var nodeID: String
}

enum WorkspaceResourceDisplayPolicy {
    static func resources(
        forWorkspaceID workspaceID: String,
        resources: [ResourcePinModel],
        todos: [WorkspaceTodoModel],
        canvases: [CanvasModel],
        nodes: [CanvasNodeModel]
    ) -> [ResourcePinModel] {
        let workspaceCanvasIDs = Set(canvases.filter { $0.workspaceId == workspaceID }.map(\.id))
        let canvasResourceIDs = nodes.reduce(into: Set<String>()) { result, node in
            guard workspaceCanvasIDs.contains(node.canvasId),
                  node.objectType == "resourcePin",
                  let objectId = node.objectId else {
                return
            }
            result.insert(objectId)
        }
        let linkedTaskResourceIDs = todos.reduce(into: Set<String>()) { result, todo in
            guard todo.workspaceId == workspaceID,
                  let linkedResourceId = todo.linkedResourceId else {
                return
            }
            result.insert(linkedResourceId)
        }
        let usedResourceIDs = canvasResourceIDs.union(linkedTaskResourceIDs)

        return resources.filter { resource in
            switch resource.scopeRaw {
            case WorkbenchScope.workspace.rawValue:
                return resource.workspaceId == workspaceID
            case WorkbenchScope.global.rawValue:
                return usedResourceIDs.contains(resource.id)
            default:
                return false
            }
        }
    }
}

enum WorkspaceResourceRemovalPolicy {
    static func canRemoveFromWorkspaceResources(_ resource: ResourcePinModel) -> Bool {
        resource.scopeRaw == WorkbenchScope.workspace.rawValue
    }

    static func blockedStatus(for resource: ResourcePinModel) -> String {
        "Global resources are shared. Remove this workspace's canvas card or task link, or manage \(resource.displayName) in Global Library."
    }
}

enum QuickOpenWebCardRecordPolicy {
    static func records(
        workspaces: [WorkspaceModel],
        canvases: [CanvasModel],
        nodes: [CanvasNodeModel]
    ) -> [QuickOpenRecord] {
        let workspacesByID = Dictionary(
            workspaces.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let canvasesByID = Dictionary(
            canvases.lazy.filter { $0.workweftBridgeState == nil }.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )

        return nodes.compactMap { node -> QuickOpenRecord? in
            guard node.objectType == WorkbenchObjectKind.webURL.rawValue,
                  WorkbenchObjectReferencePolicy.isCompatible(
                      nodeType: node.nodeTypeRaw,
                      objectType: WorkbenchObjectKind.webURL.rawValue
                  ),
                  let url = normalizedURL(for: node),
                  let canvas = canvasesByID[node.canvasId],
                  let workspace = workspacesByID[canvas.workspaceId] else {
                return nil
            }
            return QuickOpenRecord(
                id: "webCard:\(node.id)",
                kind: .webCard,
                title: node.title,
                subtitle: url.absoluteString,
                location: QuickOpenLocationText.webCardLocation(
                    workspaceTitle: workspace.title,
                    canvasTitle: canvas.title
                )
            )
        }.sorted {
            let titleComparison = $0.title.localizedCaseInsensitiveCompare($1.title)
            if titleComparison != .orderedSame { return titleComparison == .orderedAscending }
            let subtitleComparison = $0.subtitle.localizedCaseInsensitiveCompare($1.subtitle)
            if subtitleComparison != .orderedSame { return subtitleComparison == .orderedAscending }
            return $0.id < $1.id
        }
    }

    static func normalizedURL(for node: CanvasNodeModel) -> URL? {
        let trimmedObjectID = node.objectId?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let trimmedObjectID, !trimmedObjectID.isEmpty {
            return WebCardURL.normalized(trimmedObjectID)
        }
        return WebCardURL.normalized(node.body)
    }
}

enum QuickOpenWebCardDeepLinkBlockedReason: Equatable, Sendable {
    case unsupportedRecordKind
    case missingNode
    case incompatibleNode
    case invalidURL
    case missingCanvas
    case missingWorkspace

    var statusMessage: String {
        switch self {
        case .unsupportedRecordKind:
            "Selected item is not a web page card."
        case .missingNode:
            "Web page card is no longer available."
        case .invalidURL:
            "Web page card has an invalid URL."
        case .missingCanvas:
            "Workspace map for this web page card is no longer available."
        case .missingWorkspace:
            "Workspace for this web page card is no longer available."
        case .incompatibleNode:
            "This item is no longer a web page card."
        }
    }
}

enum QuickOpenWebCardDeepLinkResult: Equatable, Sendable {
    case ready(WorkspaceCanvasNodeOpenTarget)
    case blocked(QuickOpenWebCardDeepLinkBlockedReason)
}

struct QuickOpenWebCardOpenAction: Equatable, Sendable {
    var target: WorkspaceCanvasNodeOpenTarget?
    var statusMessage: String
    var clearsPendingCanvasNodeRequest: Bool
}

enum QuickOpenWebCardOpenActionPolicy {
    static func action(
        for result: QuickOpenWebCardDeepLinkResult,
        recordTitle: String
    ) -> QuickOpenWebCardOpenAction {
        switch result {
        case .ready(let target):
            return QuickOpenWebCardOpenAction(
                target: target,
                statusMessage: "Showing web page card: \(recordTitle)",
                clearsPendingCanvasNodeRequest: false
            )
        case .blocked(let reason):
            return QuickOpenWebCardOpenAction(
                target: nil,
                statusMessage: reason.statusMessage,
                clearsPendingCanvasNodeRequest: true
            )
        }
    }
}

enum QuickOpenWebCardDeepLinkPolicy {
    static func target(
        for record: QuickOpenRecord,
        workspaces: [WorkspaceModel],
        canvases: [CanvasModel],
        nodes: [CanvasNodeModel]
    ) -> WorkspaceCanvasNodeOpenTarget? {
        guard case .ready(let target) = result(
            for: record,
            workspaces: workspaces,
            canvases: canvases,
            nodes: nodes
        ) else {
            return nil
        }
        return target
    }

    static func result(
        for record: QuickOpenRecord,
        workspaces: [WorkspaceModel],
        canvases: [CanvasModel],
        nodes: [CanvasNodeModel]
    ) -> QuickOpenWebCardDeepLinkResult {
        guard record.kind == .webCard else { return .blocked(.unsupportedRecordKind) }
        let workspaceIDs = Set(workspaces.map(\.id))
        let nodeID = payloadID(from: record)
        guard let node = nodes.first(where: { $0.id == nodeID }) else {
            return .blocked(.missingNode)
        }
        guard node.objectType == WorkbenchObjectKind.webURL.rawValue,
              WorkbenchObjectReferencePolicy.isCompatible(
                nodeType: node.nodeTypeRaw,
                objectType: WorkbenchObjectKind.webURL.rawValue
              ) else {
            return .blocked(.incompatibleNode)
        }
        guard QuickOpenWebCardRecordPolicy.normalizedURL(for: node) != nil else {
            return .blocked(.invalidURL)
        }
        guard let canvas = canvases.first(where: { $0.id == node.canvasId && $0.workweftBridgeState == nil }) else {
            return .blocked(.missingCanvas)
        }
        guard workspaceIDs.contains(canvas.workspaceId) else {
            return .blocked(.missingWorkspace)
        }
        return .ready(WorkspaceCanvasNodeOpenTarget(
            workspaceID: canvas.workspaceId,
            canvasID: canvas.id,
            nodeID: node.id
        ))
    }

    private static func payloadID(from record: QuickOpenRecord) -> String {
        record.id.split(separator: ":", maxSplits: 1).last.map(String.init) ?? record.id
    }
}

enum WorkspaceTodoPanelOpenRequestPolicy {
    nonisolated static func nextRequest(
        after currentRequest: WorkspaceTodoPanelOpenRequest?,
        workspaceID: String
    ) -> WorkspaceTodoPanelOpenRequest {
        WorkspaceTodoPanelOpenRequest(
            id: (currentRequest?.id ?? 0) + 1,
            workspaceID: workspaceID
        )
    }

    nonisolated static func shouldHandle(
        _ request: WorkspaceTodoPanelOpenRequest?,
        forWorkspaceID workspaceID: String,
        handledRequestID: Int
    ) -> Bool {
        guard let request, request.workspaceID == workspaceID else {
            return false
        }
        return request.id > handledRequestID
    }
}

enum WorkspaceReentryEntryActionPolicy {
    nonisolated static let canvasTab = "Canvas"
    nonisolated static let tasksTab = "Tasks"
    nonisolated static let resourcesTab = "Resources"
    nonisolated static let snippetsTab = "Snippets"

    nonisolated static func action(
        for entry: WorkspaceReentryEntryKind,
        brief: WorkspaceReentryBrief,
        visibleTaskTitles: [String] = []
    ) -> WorkspaceReentryEntryAction {
        switch entry {
        case .canvas:
            return WorkspaceReentryEntryAction(
                isEnabled: true,
                targetTab: canvasTab,
                opensTaskPanel: false,
                statusMessage: nil
            )
        case .nextTasks:
            guard brief.openTaskCount > 0 else {
                return WorkspaceReentryEntryAction(
                    isEnabled: false,
                    targetTab: nil,
                    opensTaskPanel: false,
                    statusMessage: "No open workspace tasks"
                )
            }
            if brief.isLargeDataDegraded {
                return WorkspaceReentryEntryAction(
                    isEnabled: true,
                    targetTab: tasksTab,
                    opensTaskPanel: false,
                    statusMessage: taskStatusMessageForLargeData(openTaskCount: brief.openTaskCount)
                )
            }
            return WorkspaceReentryEntryAction(
                isEnabled: true,
                targetTab: tasksTab,
                opensTaskPanel: false,
                statusMessage: taskStatusMessage(
                    openTaskCount: brief.openTaskCount,
                    visibleTaskTitles: visibleTaskTitles
                )
            )
        case .resources:
            return WorkspaceReentryEntryAction(
                isEnabled: true,
                targetTab: resourcesTab,
                opensTaskPanel: false,
                statusMessage: nil
            )
        case .snippets:
            return WorkspaceReentryEntryAction(
                isEnabled: true,
                targetTab: snippetsTab,
                opensTaskPanel: false,
                statusMessage: nil
            )
        }
    }

    nonisolated private static func taskStatusMessage(
        openTaskCount: Int,
        visibleTaskTitles: [String]
    ) -> String {
        let noun = openTaskCount == 1 ? "task" : "tasks"
        guard !visibleTaskTitles.isEmpty else {
            return "Showing \(openTaskCount) workspace \(noun)"
        }
        return "Showing \(openTaskCount) workspace \(noun): \(visibleTaskTitles.joined(separator: ", "))"
    }

    nonisolated private static func taskStatusMessageForLargeData(openTaskCount: Int) -> String {
        let noun = openTaskCount == 1 ? "task" : "tasks"
        return "Showing \(openTaskCount) workspace \(noun). Details paused for large workspace."
    }
}

struct GlobalLibraryResourceSectionDescriptor: Equatable, Identifiable {
    let id: String
    let title: String
    let targetFilter: ResourceTargetType
    let pinImported: Bool

    func acceptsDrop(targetType: ResourceTargetType) -> Bool {
        ResourceDropTargetPolicy.accepts(
            targetType: targetType.rawValue,
            targetFilter: self.targetFilter.rawValue
        )
    }
}

enum GlobalLibraryResourceSectionPolicy {
    static let sections = [
        GlobalLibraryResourceSectionDescriptor(
            id: "folders",
            title: "Folders",
            targetFilter: .folder,
            pinImported: false
        ),
        GlobalLibraryResourceSectionDescriptor(
            id: "files",
            title: "Files",
            targetFilter: .file,
            pinImported: false
        )
    ]
}

struct GlobalLibraryView: View {
    let title: String
    let resources: [ResourcePinModel]
    let knownResources: [ResourcePinModel]
    let workspaces: [WorkspaceModel]
    let canvases: [CanvasModel]
    let nodes: [CanvasNodeModel]
    let snippets: [SnippetModel]
    let todos: [WorkspaceTodoModel]
    let onSelectResource: (ResourcePinModel) -> Void
    let onStatus: (String) -> Void
    let onInspect: (InspectorSelection) -> Void
    let onRemove: (ResourcePinModel) -> Void
    let onEditSnippet: (SnippetModel) -> Void
    let onDeleteSnippet: (SnippetModel) -> Void
    let onSelectWorkspace: (String) -> Void
    private(set) var clipboardService: ClipboardService = ClipboardService()
    @State private var workspaceFilterId = ""

    private var selectedWorkspaceFilterId: String? {
        workspaceFilterId.isEmpty ? nil : workspaceFilterId
    }

    private var displayRecords: [GlobalResourceLibraryRecord] {
        GlobalResourceLibrary.displayRecords(
            resources: resources.map(resourceLibraryRecord),
            workspaces: workspaces.map { WorkspaceLibraryRecord(id: $0.id, title: $0.title) },
            canvasUsages: WorkspaceResourceLinks.records(canvases: canvases, nodes: nodes, todos: todos, snippets: snippets),
            workspaceFilterId: selectedWorkspaceFilterId
        )
    }

    private func displayResources(from records: [GlobalResourceLibraryRecord]) -> [ResourcePinModel] {
        let resourceById = Dictionary(uniqueKeysWithValues: resources.map { ($0.id, $0) })
        return records.compactMap { resourceById[$0.resource.id] }
    }

    private func workspaceUsageByResourceID(from records: [GlobalResourceLibraryRecord]) -> [String: [ResourceWorkspaceUsage]] {
        Dictionary(uniqueKeysWithValues: records.map { record in
            let usage = zip(record.workspaceIDs, record.workspaceTitles).map {
                ResourceWorkspaceUsage(id: $0.0, title: $0.1)
            }
            return (record.resource.id, usage)
        })
    }

    private var workspaceFilter: some View {
        HStack(spacing: 6) {
            Picker("Resources used by", selection: $workspaceFilterId) {
                Text("All Workspaces").tag("")
                ForEach(workspaces) { workspace in
                    Text(workspace.title).tag(workspace.id)
                }
            }
            .pickerStyle(.menu)
            .frame(maxWidth: 284)
            if selectedWorkspaceFilterId != nil {
                Button { workspaceFilterId = "" } label: {
                    Label("Clear workspace filter", systemImage: "xmark.circle.fill").labelStyle(.iconOnly)
                }
                .buttonStyle(.borderless)
                .help("Clear workspace filter")
            }
        }
    }

    var body: some View {
        let records = displayRecords
        let displayedResources = displayResources(from: records)
        let usageByResourceID = workspaceUsageByResourceID(from: records)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ViewThatFits(in: .horizontal) {
                    HStack {
                        Text(title).font(.title.bold()).fixedSize()
                        Spacer()
                        workspaceFilter.fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text(title).font(.title.bold())
                        workspaceFilter
                    }
                }
                ForEach(GlobalLibraryResourceSectionPolicy.sections) { section in
                    ResourceListView(
                        title: section.title,
                        resources: displayedResources,
                        knownResources: knownResources,
                        scope: .global,
                        workspaceId: nil,
                        targetFilter: section.targetFilter,
                        pinImported: section.pinImported,
                        onSelect: onSelectResource,
                        onStatus: onStatus,
                        onInspect: onInspect,
                        onRemove: onRemove,
                        clipboardService: clipboardService,
                        workspaceUsageByResourceID: usageByResourceID,
                        onSelectWorkspace: onSelectWorkspace,
                        listMinHeight: 122,
                        listMaxHeight: 240,
                        compactEmptyState: true
                    )
                }
                Divider()
                SnippetLibraryView(
                    snippets: snippets.filter { $0.scopeRaw == WorkbenchScope.global.rawValue },
                    resources: resources,
                    scope: .global,
                    workspaceId: nil,
                    onStatus: onStatus,
                    onInspect: onInspect,
                    onEdit: onEditSnippet,
                    onDelete: onDeleteSnippet,
                    clipboardService: clipboardService,
                    listMinHeight: 160,
                    listMaxHeight: 320,
                    compactEmptyState: true
                )
            }
            .padding(.horizontal, 24)
            .padding(.top, 22)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onChange(of: workspaces.map(\.id)) { _, ids in
            if !ids.contains(workspaceFilterId) { workspaceFilterId = "" }
        }
    }

    private func resourceLibraryRecord(for resource: ResourcePinModel) -> ResourceLibraryRecord {
        ResourceLibraryRecord(
            id: resource.id,
            targetType: resource.targetTypeRaw,
            title: resource.title,
            originalName: resource.originalName,
            customName: resource.customName,
            displayPath: resource.displayPath,
            lastResolvedPath: resource.lastResolvedPath,
            isPinned: resource.isPinned,
            updatedAt: resource.updatedAt,
            sortIndex: resource.sortIndex,
            scope: resource.scopeRaw,
            workspaceId: resource.workspaceId
        )
    }
}

struct WorkspaceDetailView: View {
    @Environment(\.taskDueDays) private var taskDays
    @Environment(\.modelContext) private var modelContext
    let workspaceWindowScopeController: WorkspaceWindowScopeController
    let workspace: WorkspaceModel
    let canvasNodeTarget: PendingWorkspaceCanvasNodeTarget?
    let workspaces: [WorkspaceModel]
    let resources: [ResourcePinModel]
    let snippets: [SnippetModel]
    let todos: [WorkspaceTodoModel]
    let todoGroups: [WorkspaceTodoGroupModel]
    let canvases: [CanvasModel]
    let onStatus: (String) -> Void
    let onInspect: (InspectorSelection) -> Void
    let onCanvasTabActiveChange: (Bool) -> Void
    let onRenameWorkspace: (WorkspaceModel) -> Void
    let onDeleteWorkspace: (WorkspaceModel) -> Void
    let onToggleWorkspacePinned: (WorkspaceModel) -> Void
    let onRemoveResource: (ResourcePinModel) -> Void
    let onEditSnippet: (SnippetModel) -> Void
    let onDeleteSnippet: (SnippetModel) -> Void
    let onSelectWorkspace: (String) -> Void
    let onRetryPrimaryCanvas: () -> Void
    let onPreviewResource: (ResourcePinModel) -> Void
    let onCopySnippet: (SnippetModel) -> Void
    private(set) var clipboardService: ClipboardService = ClipboardService()
    @AppStorage(AppPreferenceKeys.workspaceOpenDestination) private var workspaceOpenDestinationRaw = AppPreferenceDefaults.workspaceOpenDestination
    @State private var tab = WorkspaceDetailTab.defaultTab
    @State private var initializedWorkspaceTabForWorkspaceID: String?
    @State private var openTodoPanelRequest: WorkspaceTodoPanelOpenRequest?
    @State private var targetedTaskID: String?
    @State private var isTasksTabOpen = true
    @State private var isTasksDoneColumnOpen = true

    private func workspaceResourceTabResources(_ nodes: [CanvasNodeModel]) -> [ResourcePinModel] {
        WorkspaceResourceDisplayPolicy.resources(
            forWorkspaceID: workspace.id,
            resources: resources,
            todos: todos,
            canvases: canvases,
            nodes: nodes
        )
    }

    private func removeWorkspaceResourceFromResourcesTab(_ resource: ResourcePinModel) {
        guard WorkspaceResourceRemovalPolicy.canRemoveFromWorkspaceResources(resource) else {
            onStatus(WorkspaceResourceRemovalPolicy.blockedStatus(for: resource))
            return
        }
        onRemoveResource(resource)
    }

    private var workspaceAvailableResources: [ResourcePinModel] {
        let id = workspace.id
        return resources.filter { $0.isVisible(inWorkspace: id) }
    }

    private var workspaceSnippets: [SnippetModel] {
        let id = workspace.id
        return snippets.filter { $0.isVisible(inWorkspace: id) }
    }

    private var workspaceTodos: [WorkspaceTodoModel] {
        let id = workspace.id
        return todos.filter { $0.workspaceId == id }
    }

    private var workspaceTodoGroups: [WorkspaceTodoGroupModel] {
        let id = workspace.id
        return todoGroups.filter { $0.workspaceId == id }
    }

    private var workspaceCanvas: CanvasModel? {
        guard case let .ready(canvasID) = primaryCanvasAvailability else {
            return nil
        }
        let exactMatches = canvases.filter {
            $0.id == canvasID && $0.workspaceId == workspace.id && $0.workweftBridgeState == nil
        }
        guard exactMatches.count == 1 else {
            return nil
        }
        return exactMatches[0]
    }

    private var primaryCanvasAvailability: WorkspacePrimaryCanvasAvailability {
        WorkspacePrimaryCanvasPresentation.availability(
            controller: workspaceWindowScopeController,
            canvases: canvases.filter { $0.workweftBridgeState == nil }.map {
                WorkspacePrimaryCanvasQueryRecord(
                    id: $0.id,
                    workspaceID: $0.workspaceId
                )
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                workspaceViewPicker
                Spacer(minLength: 0)
                workspaceActionButtons
            }

            switch tab {
            case .overview:
                VisibleCanvasGraph(ids: CanvasRecordScope.nativeIDs(in: canvases, workspaceIDs: [workspace.id])) { nodes, edges in
                    VStack(alignment: .leading, spacing: 12) {
                        let brief = WorkspaceReentryBriefMapper.brief(
                            for: workspace, resources: resources, snippets: snippets, todos: todos,
                            canvases: canvases, nodes: nodes, edges: edges, now: taskDays.today
                        )
                        let items = WorkspaceOverviewItems(brief: brief, todos: todos, resources: resources, snippets: snippets)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(workspace.title).font(.title.bold()).lineLimit(1)
                                .help(workspace.title).accessibilityAddTraits(.isHeader)
                            if !workspace.details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                Text(workspace.details).foregroundStyle(.secondary).lineLimit(2)
                                    .help(workspace.details).textSelection(.enabled)
                            }
                        }
                        .padding(.top, 6)
                        WorkspaceResumeBriefView(
                            brief: brief, items: items,
                            thumbnail: WorkspaceMapThumbnail(brief: brief, canvases: canvases, nodes: nodes, edges: edges),
                            onShowCanvas: { activateTab(.canvas) },
                            onShowTasks: { id in
                                showWorkspaceTasksFromResumeBrief(brief, tasks: items.tasks, targetID: id)
                            },
                            onShowResources: { activateTab(.resources) },
                            onShowSnippets: { activateTab(.snippets) },
                            onPreviewResource: onPreviewResource, onCopySnippet: onCopySnippet,
                            onInspectSnippet: { onInspect(.snippet($0.id)) }
                        )
                    }
                }
            case .tasks:
                WorkspaceTodoBoardView(
                    workspaceId: workspace.id,
                    resources: workspaceAvailableResources,
                    todos: workspaceTodos,
                    groups: workspaceTodoGroups,
                    isOpen: $isTasksTabOpen,
                    isDoneColumnOpen: $isTasksDoneColumnOpen,
                    onStatus: onStatus,
                    presentation: .fullHeightTab,
                    initialTaskID: targetedTaskID
                )
            case .resources:
                ResourceLinks(ids: CanvasRecordScope.nativeIDs(in: canvases, workspaceIDs: [workspace.id])) { nodes in
                    ResourceListView(title: "Workspace Resources", resources: workspaceResourceTabResources(nodes), knownResources: resources, scope: .workspace, workspaceId: workspace.id, targetFilter: nil, pinImported: false, onSelect: nil, onStatus: onStatus, onInspect: onInspect, onRemove: removeWorkspaceResourceFromResourcesTab, clipboardService: clipboardService, canRemove: WorkspaceResourceRemovalPolicy.canRemoveFromWorkspaceResources)
                }
            case .snippets:
                SnippetLibraryView(snippets: workspaceSnippets, resources: workspaceAvailableResources, scope: .workspace, workspaceId: workspace.id, onStatus: onStatus, onInspect: onInspect, onEdit: onEditSnippet, onDelete: onDeleteSnippet, clipboardService: clipboardService)
            case .canvas:
                if let canvas = workspaceCanvas,
                   let canvasScope = workspaceWindowScopeController.boundCanvas,
                   canvasScope.canvasID == canvas.id,
                   canvasScope.focus.workspaceID == workspace.id {
                    VisibleCanvasGraph(ids: [canvas.id]) { nodes, edges in
                        WorkspaceCanvasView(
                            workspaceWindowScopeController: workspaceWindowScopeController,
                            canvasScope: canvasScope,
                            nodeOwnershipReader: .live(container: modelContext.container),
                            canvas: canvas,
                            resources: workspaceAvailableResources,
                            allResources: resources,
                            workspaces: workspaces,
                            snippets: workspaceSnippets,
                            todos: workspaceTodos,
                            todoGroups: workspaceTodoGroups,
                            nodes: nodes,
                            edges: edges,
                            openTodoPanelRequest: openTodoPanelRequest,
                            onOpenTodoPanelRequestHandled: handleOpenTodoPanelRequestHandled,
                            onStatus: onStatus,
                            onInspect: onInspect,
                            onOpenWorkspace: onSelectWorkspace,
                            clipboardService: clipboardService
                        )
                    }
                    .id(canvas.id)
                } else {
                    primaryCanvasUnavailableView
                }
            }
        }
        .padding(.horizontal)
        .padding(.bottom, 0)
        .padding(.top, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .focusedSceneValue(\.workspaceTab, $tab)
        .onAppear {
            applyWorkspaceOpenDestinationIfNeeded()
            onCanvasTabActiveChange(tab.activatesCanvas)
            markWorkspaceOpened()
        }
        .onChange(of: workspace.id) { _, _ in
            targetedTaskID = nil
            openTodoPanelRequest = nil
            tab = WorkspaceDetailTab.tabAfterWorkspaceChange(
                from: tab,
                openDestinationRaw: workspaceOpenDestinationRaw
            )
            activateCanvasForNodeTargetIfNeeded(canvasNodeTarget)
            initializedWorkspaceTabForWorkspaceID = workspace.id
            onCanvasTabActiveChange(tab.activatesCanvas)
            markWorkspaceOpened()
        }
        .onChange(of: canvasNodeTarget, initial: true) { _, target in
            activateCanvasForNodeTargetIfNeeded(target)
        }
        .onChange(of: tab) { _, newValue in
            if newValue != .tasks { targetedTaskID = nil }
            onCanvasTabActiveChange(newValue.activatesCanvas)
        }
    }

    private func applyWorkspaceOpenDestinationIfNeeded() {
        guard initializedWorkspaceTabForWorkspaceID != workspace.id else { return }
        tab = WorkspaceDetailTab.defaultTab(for: workspaceOpenDestinationRaw)
        activateCanvasForNodeTargetIfNeeded(canvasNodeTarget)
        initializedWorkspaceTabForWorkspaceID = workspace.id
    }

    private func activateCanvasForNodeTargetIfNeeded(
        _ target: PendingWorkspaceCanvasNodeTarget?
    ) {
        guard target?.workspaceID == workspace.id else {
            return
        }
        tab = .canvas
        onCanvasTabActiveChange(true)
    }

    private var workspaceActionButtons: some View {
        Menu {
            Button {
                onToggleWorkspacePinned(workspace)
            } label: {
                Label(workspace.isPinned ? "Unpin Workspace" : "Pin Workspace", systemImage: workspace.isPinned ? "pin.slash" : "pin")
            }
            Button {
                onRenameWorkspace(workspace)
            } label: {
                Label("Rename", systemImage: "pencil")
            }
            Button(role: .destructive) {
                onDeleteWorkspace(workspace)
            } label: {
                Label("Delete Workspace…", systemImage: "trash")
            }
        } label: {
            Label("Workspace Actions", systemImage: "ellipsis.circle")
                .labelStyle(.iconOnly)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("Workspace actions")
        .accessibilityLabel("Workspace actions for \(workspace.title)")
    }

    private var workspaceViewPicker: some View {
        ViewThatFits(in: .horizontal) {
            Picker("View", selection: $tab) {
                ForEach(WorkspaceDetailTab.allCases) { tab in
                    Text(tab.title).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .fixedSize()
            Picker("View", selection: $tab) {
                ForEach(WorkspaceDetailTab.allCases) { tab in
                    Text(tab.title).tag(tab)
                }
            }
            .pickerStyle(.menu)
        }
        .labelsHidden()
        .accessibilityLabel("Workspace view")
        .help("Switch workspace views with ⌥⌘1 – ⌥⌘5")
    }

    @ViewBuilder
    private var primaryCanvasUnavailableView: some View {
        VStack(spacing: 12) {
            switch primaryCanvasAvailability {
            case .checking:
                ProgressView("Checking Canvas…")
            case .preparing:
                ProgressView("Preparing Canvas…")
            case .missing:
                Image(systemName: "rectangle.slash")
                    .font(.title)
                    .foregroundStyle(.secondary)
                Text(WorkspacePrimaryCanvasPresentation.missingTitle)
                    .font(.headline)
                Text(WorkspacePrimaryCanvasPresentation.missingMessage)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button("Try Again", action: onRetryPrimaryCanvas)
            case .duplicate:
                Image(systemName: "exclamationmark.triangle")
                    .font(.title)
                    .foregroundStyle(.secondary)
                Text(WorkspacePrimaryCanvasPresentation.duplicateTitle)
                    .font(.headline)
                Text(WorkspacePrimaryCanvasPresentation.duplicateMessage)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            case let .recoverableError(message):
                Image(systemName: "exclamationmark.circle")
                    .font(.title)
                    .foregroundStyle(.secondary)
                Text(WorkspacePrimaryCanvasPresentation.unavailableTitle)
                    .font(.headline)
                Text(message)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button("Try Again", action: onRetryPrimaryCanvas)
            case .ready, .unavailable:
                Image(systemName: "rectangle.slash")
                    .font(.title)
                    .foregroundStyle(.secondary)
                Text(WorkspacePrimaryCanvasPresentation.unavailableTitle)
                    .font(.headline)
                Text(WorkspacePrimaryCanvasPresentation.unavailableMessage)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func markWorkspaceOpened() {
        workspace.lastOpenedAt = .now
        do {
            try modelContext.save()
        } catch {
            modelContext.rollback()
            onStatus(error.localizedDescription)
        }
    }

    private func activateTab(_ nextTab: WorkspaceDetailTab) {
        tab = nextTab
    }

    private func activateTab(titled title: String) {
        guard let nextTab = WorkspaceDetailTab.allCases.first(where: { $0.title == title }) else { return }
        activateTab(nextTab)
    }

    private func showWorkspaceTasksFromResumeBrief(
        _ reentryBrief: WorkspaceReentryBrief, tasks: [WorkspaceTodoModel], targetID: String?
    ) {
        let action = WorkspaceReentryEntryActionPolicy.action(
            for: .nextTasks,
            brief: reentryBrief,
            visibleTaskTitles: tasks.map(\.title)
        )

        guard action.isEnabled else {
            if let statusMessage = action.statusMessage {
                onStatus(statusMessage)
            }
            return
        }
        if let targetTab = action.targetTab {
            targetedTaskID = tasks.first { $0.id == targetID && $0.workspaceId == workspace.id }?.id
            activateTab(titled: targetTab)
        }
        if action.opensTaskPanel {
            openTodoPanelRequest = WorkspaceTodoPanelOpenRequestPolicy.nextRequest(
                after: openTodoPanelRequest,
                workspaceID: workspace.id
            )
        }
        if let statusMessage = action.statusMessage {
            onStatus(statusMessage)
        }
    }

    private func handleOpenTodoPanelRequestHandled(_ request: WorkspaceTodoPanelOpenRequest) {
        guard openTodoPanelRequest == request else { return }
        openTodoPanelRequest = nil
    }

}

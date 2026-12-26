import MindDeskCore
import AppKit
import Quartz
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct ResourceWorkspaceUsage: Identifiable, Hashable {
    let id: String
    let title: String
}

enum ResourceListOrderingPolicy {
    static func ordered(_ resources: [ResourcePinModel]) -> [ResourcePinModel] {
        guard resources.count > 1 else { return resources }
        // SwiftData property reads and trimming names inside the comparator
        // otherwise repeat at every step of the sort.
        var ranks = resources.map { (item: $0, index: $0.sortIndex, date: $0.updatedAt) }
        ranks.sort { $0.index == $1.index ? $0.date > $1.date : $0.index < $1.index }
        var result: [ResourcePinModel] = []
        result.reserveCapacity(ranks.count)
        var start = 0
        while start < ranks.count {
            var end = start + 1
            while end < ranks.count, ranks[start].index == ranks[end].index, ranks[start].date == ranks[end].date {
                end += 1
            }
            if end == start + 1 {
                result.append(ranks[start].item)
            } else {
                // Only a genuine tie needs display names. Compute each once.
                var ties = ranks[start..<end].map { (item: $0.item, name: $0.item.displayName, id: $0.item.id) }
                ties.sort {
                    let comparison = $0.name.localizedCaseInsensitiveCompare($1.name)
                    return comparison == .orderedSame ? $0.id < $1.id : comparison == .orderedAscending
                }
                result.append(contentsOf: ties.lazy.map(\.item))
            }
            start = end
        }
        return result
    }
}

enum ResourceListFilteringPolicy {
    static func visible(
        _ resources: [ResourcePinModel],
        targetFilter: ResourceTargetType?,
        searchText: String,
        workspaceUsageByResourceID: [String: [ResourceWorkspaceUsage]]
    ) -> [ResourcePinModel] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let matching = resources.filter { resource in
            if let targetFilter, resource.targetType != targetFilter { return false }
            guard !query.isEmpty else { return true }
            let stored = resource.searchText
            let cached = stored.isEmpty ? [
                resource.title,
                resource.originalName,
                resource.customName,
                resource.displayPath,
                resource.note,
                resource.tagsText
            ].joined(separator: " ").lowercased() : stored
            guard let workspaces = workspaceUsageByResourceID[resource.id], !workspaces.isEmpty else {
                return cached.contains(query)
            }
            let usage = workspaces.map(\.title).joined(separator: " ").lowercased()
            return "\(cached) \(usage)".contains(query)
        }
        return ResourceListOrderingPolicy.ordered(matching)
    }
}

enum ResourceRowActionID: String, Equatable, Sendable {
    case open
    case reveal
    case copyPath
    case pinToggle
    case details
    case rename
    case createAlias
    case reauthorize
    case remove
}

struct ResourceRowActionPresentation: Equatable, Identifiable, Sendable {
    let id: ResourceRowActionID
    let title: String
    let systemImage: String?
    let helpText: String
}

enum ResourceRowActionPresentationPolicy {
    static let renameTitle = "Rename in MindDesk"
    static let createAliasTitle = "Create Finder Alias"
    static let reauthorizeTitle = "Reauthorize"
    static let removeTitle = "Remove from MindDesk"

    static func primaryActions(isPinned: Bool) -> [ResourceRowActionPresentation] {
        [
            ResourceRowActionPresentation(id: .open, title: "Open", systemImage: "arrow.up.forward.app", helpText: "Open"),
            ResourceRowActionPresentation(
                id: .pinToggle,
                title: isPinned ? "Unpin" : "Pin",
                systemImage: isPinned ? "pin.slash" : "pin",
                helpText: isPinned ? "Unpin" : "Pin"
            )
        ]
    }

    static func moreMenuActions(canRemove: Bool) -> [ResourceRowActionPresentation] {
        var actions = [
            ResourceRowActionPresentation(id: .reveal, title: "Reveal in Finder", systemImage: nil, helpText: "Reveal in Finder"),
            ResourceRowActionPresentation(id: .copyPath, title: "Copy Full Path", systemImage: nil, helpText: "Copy full path"),
            ResourceRowActionPresentation(id: .details, title: "Details", systemImage: nil, helpText: "Details"),
            ResourceRowActionPresentation(id: .rename, title: renameTitle, systemImage: nil, helpText: renameTitle),
            ResourceRowActionPresentation(id: .createAlias, title: createAliasTitle, systemImage: nil, helpText: createAliasTitle),
            ResourceRowActionPresentation(id: .reauthorize, title: reauthorizeTitle, systemImage: nil, helpText: reauthorizeTitle)
        ]
        if canRemove {
            actions.append(ResourceRowActionPresentation(id: .remove, title: removeTitle, systemImage: nil, helpText: removeTitle))
        }
        return actions
    }

    static func moreMenuTitles(canRemove: Bool) -> [String] {
        moreMenuActions(canRemove: canRemove).map(\.title)
    }

    static func contextMenuActions(isPinned: Bool, canRemove: Bool) -> [ResourceRowActionPresentation] {
        var actions = [
            ResourceRowActionPresentation(id: .open, title: "Open in Finder", systemImage: nil, helpText: "Open"),
            ResourceRowActionPresentation(id: .reveal, title: "Reveal in Finder", systemImage: nil, helpText: "Reveal"),
            ResourceRowActionPresentation(id: .copyPath, title: "Copy Full Path", systemImage: nil, helpText: "Copy full path"),
            ResourceRowActionPresentation(id: .pinToggle, title: isPinned ? "Unpin" : "Pin", systemImage: nil, helpText: isPinned ? "Unpin" : "Pin"),
            ResourceRowActionPresentation(id: .details, title: "Details", systemImage: nil, helpText: "Details"),
            ResourceRowActionPresentation(id: .rename, title: renameTitle, systemImage: nil, helpText: renameTitle),
            ResourceRowActionPresentation(id: .createAlias, title: createAliasTitle, systemImage: nil, helpText: createAliasTitle),
            ResourceRowActionPresentation(id: .reauthorize, title: reauthorizeTitle, systemImage: nil, helpText: reauthorizeTitle)
        ]
        if canRemove {
            actions.append(ResourceRowActionPresentation(id: .remove, title: removeTitle, systemImage: nil, helpText: removeTitle))
        }
        return actions
    }

    static func contextMenuTitles(isPinned: Bool, canRemove: Bool) -> [String] {
        contextMenuActions(isPinned: isPinned, canRemove: canRemove).map(\.title)
    }
}

enum ResourceRowGestureActionPolicy {
    static let doubleClickActionID: ResourceRowActionID = .open
}

@MainActor
enum ResourceFinderAccess {
    static func show(_ resource: ResourcePinModel, open: Bool, in context: ModelContext, onStatus: (String) -> Void) {
        let opensFolder = open && ResourceFinderRouting.doubleClickAction(forTargetType: resource.targetTypeRaw) == .open
        perform(resource, actionName: opensFolder ? "Opened in Finder" : "Revealed in Finder",
                in: context, onStatus: onStatus) { url in
            if opensFolder { try FinderService().open(url) }
            else { try FinderService().reveal(url) }
            if open { resource.lastOpenedAt = .now }
        }
    }

    static func perform(_ resource: ResourcePinModel, actionName: String, in context: ModelContext,
                        onStatus: (String) -> Void, action: (URL) throws -> Void) {
        let service = BookmarkService()
        let url: URL
        do {
            url = try service.resolveAuthorizedBookmark(resource.securityScopedBookmarkData,
                                                         fallbackPath: resource.lastResolvedPath,
                                                         statusRaw: resource.statusRaw).url
            try service.access(url) { try action(url) }
        } catch {
            resource.status = ResourceAccessStatusResolver.failureStatus(for: error, fallbackPath: resource.lastResolvedPath)
            do { try context.save() } catch { context.rollback() }
            onStatus(error.localizedDescription)
            return
        }
        // A successful Finder action cannot be rolled back by a later metadata save failure.
        recordAccess(resource, path: url.path, actionName: actionName, onStatus: onStatus,
                     save: { try context.save() }, rollback: { context.rollback() })
    }

    static func recordAccess(_ resource: ResourcePinModel, path: String, actionName: String,
                             onStatus: (String) -> Void, save: () throws -> Void, rollback: () -> Void) {
        let message = "\(actionName) \(resource.displayName)"
        if resource.lastResolvedPath != path || resource.displayPath != path {
            resource.lastResolvedPath = path
            resource.displayPath = path
            resource.refreshSearchText()
        }
        resource.status = .available
        resource.updatedAt = .now
        do {
            try save()
            onStatus(message)
        } catch {
            rollback()
            onStatus("\(message), but could not update metadata. \(error.localizedDescription)")
        }
    }
}

struct ResourceListView: View {
    @Environment(\.modelContext) private var modelContext
    let title: String
    let resources: [ResourcePinModel]
    let knownResources: [ResourcePinModel]
    let scope: WorkbenchScope
    let workspaceId: String?
    let targetFilter: ResourceTargetType?
    let pinImported: Bool
    let onSelect: ((ResourcePinModel) -> Void)?
    let onStatus: (String) -> Void
    let onInspect: (InspectorSelection) -> Void
    let onRemove: (ResourcePinModel) -> Void
    private(set) var clipboardService: ClipboardService = ClipboardService()
    var canRemove: (ResourcePinModel) -> Bool = { _ in true }
    var workspaceUsageByResourceID: [String: [ResourceWorkspaceUsage]] = [:]
    var onSelectWorkspace: ((String) -> Void)?
    var listMinHeight: CGFloat = 220
    var listMaxHeight: CGFloat?
    var compactEmptyState = false
    @State private var searchText = ""
    @State private var isDropTarget = false
    @State private var renamingResource: ResourcePinModel?

    private var filteredResources: [ResourcePinModel] {
        ResourceListFilteringPolicy.visible(resources, targetFilter: targetFilter, searchText: searchText,
                                            workspaceUsageByResourceID: workspaceUsageByResourceID)
    }

    var body: some View {
        let visibleResources = filteredResources
        VStack(alignment: .leading, spacing: 10) {
            LibrarySectionHeader(title: title, count: visibleResources.count,
                                 prompt: "Search resources", query: $searchText) {
                Button(action: addResource) {
                    Label("Add Resource", systemImage: "plus")
                }
                .help("Add resource")
            }

            GeometryReader { proxy in
                let compact = proxy.size.width < ResourceListLayout.compactWidthThreshold
                VStack(spacing: 0) {
                    if !compact {
                        ResourceListHeader(showsWorkspaces: !workspaceUsageByResourceID.isEmpty)
                    }
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            if visibleResources.isEmpty {
                                ResourceEmptyState(title: searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? emptyTitle : "No matching resources")
                                    .frame(maxWidth: .infinity, minHeight: compactEmptyState ? 72 : 112)
                            } else {
                                ForEach(visibleResources) { resource in
                                    ResourceRowView(
                                        resource: resource,
                                        workspaceUsage: workspaceUsageByResourceID[resource.id, default: []],
                                        compact: compact,
                                        showsWorkspaces: !workspaceUsageByResourceID.isEmpty,
                                        onOpen: { performResourceAction(resource, action: .open) },
                                        onReveal: { performResourceAction(resource, action: .reveal) },
                                        onCopy: { performResourceAction(resource, action: .copy) },
                                        onAlias: { createAlias(for: resource) },
                                        onReauthorize: { reauthorize(resource) },
                                        onInspect: {
                                            onInspect(.resource(resource.id))
                                            onStatus("Showing info for \(resource.displayName)")
                                        },
                                        onSelect: {
                                            onSelect?(resource)
                                        },
                                        onRename: { renamingResource = resource },
                                        onTogglePin: { togglePin(resource) },
                                        canRemove: canRemove(resource),
                                        onRemove: { onRemove(resource) },
                                        onSelectWorkspace: onSelectWorkspace
                                    )
                                }
                            }
                        }
                    }
                }
            }
            .frame(minHeight: visibleResources.isEmpty && compactEmptyState ? min(listMinHeight, 112) : listMinHeight, maxHeight: listMaxHeight)
            .background(.background)
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .stroke(isDropTarget ? Color.accentColor : Color.secondary.opacity(0.18), lineWidth: isDropTarget ? 2 : 1)
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .onDrop(of: [UTType.fileURL.identifier], isTargeted: $isDropTarget) { providers in
                FileDropLoader.loadFileURLs(from: providers) { urls in
                    importDropped(urls)
                }
            }
        }
        .sheet(item: $renamingResource) { resource in
            ResourceRenameSheet(resource: resource) {
                do {
                    try modelContext.save()
                    onStatus("Renamed MindDesk metadata: \(resource.displayName)")
                } catch {
                    modelContext.rollback()
                    onStatus(error.localizedDescription)
                    throw error
                }
            }
        }
    }

    private var emptyTitle: String {
        if let targetFilter {
            return targetFilter == .folder ? "No folders yet" : "No files yet"
        }
        return "No resources yet"
    }

    enum ResourceAction: Equatable {
        case open
        case reveal
        case copy
    }

    private func addResource() {
        let url: URL?
        switch targetFilter {
        case .folder:
            url = FileDialogs.chooseDirectory(message: "Choose a folder to pin in MindDesk.")
        case .file:
            url = FileDialogs.chooseFile(message: "Choose a file to pin in MindDesk.")
        case nil:
            url = FileDialogs.chooseResource()
        }
        guard let url else { return }
        do {
            let summary = try ResourceImportService().importURLs(
                [url],
                existingResources: knownResources,
                into: modelContext,
                scope: scope,
                workspaceId: workspaceId,
                pinImported: pinImported
            )
            onStatus(summary.statusText)
        } catch {
            modelContext.rollback()
            onStatus(error.localizedDescription)
        }
    }

    private func importDropped(_ urls: [URL]) {
        guard !urls.isEmpty else {
            onStatus("Drop did not include files or folders.")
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
            onStatus("Drop did not include matching \(targetDescription).")
            return
        }
        do {
            let summary = try ResourceImportService().importURLs(
                acceptedURLs,
                existingResources: knownResources,
                into: modelContext,
                scope: scope,
                workspaceId: workspaceId,
                pinImported: pinImported
            )
            let skippedText = skippedCount > 0 ? " Skipped \(skippedCount) unmatched item\(skippedCount == 1 ? "" : "s")." : ""
            onStatus("\(summary.statusText)\(skippedText)")
        } catch {
            modelContext.rollback()
            onStatus(error.localizedDescription)
        }
    }

    func performResourceAction(_ resource: ResourcePinModel, action: ResourceAction) {
        if action == .copy {
            clipboardService.copy(resource.displayPath)
            onStatus("Copied path: \(resource.displayPath)")
            return
        }

        ResourceFinderAccess.show(resource, open: action == .open, in: modelContext, onStatus: onStatus)
    }

    private func createAlias(for resource: ResourcePinModel) {
        guard let requestedAliasURL = FileDialogs.saveAlias(defaultName: "\(resource.effectiveName) alias") else { return }
        let destination = requestedAliasURL.deletingLastPathComponent()
        let name = requestedAliasURL.lastPathComponent
        let bookmarkService = BookmarkService()

        do {
            let resolved = try bookmarkService.resolveAuthorizedBookmark(
                resource.securityScopedBookmarkData,
                fallbackPath: resource.lastResolvedPath,
                statusRaw: resource.statusRaw
            )
            let aliasURL = try bookmarkService.access(resolved.url) {
                try bookmarkService.access(destination) {
                    try AliasService().createAlias(source: resolved.url, destinationDirectory: destination, name: name)
                }
            }
            let aliasRecord = FinderAliasRecordModel(
                sourceObjectType: "resourcePin",
                sourceObjectId: resource.id,
                aliasDisplayPath: aliasURL.path,
                aliasFileBookmarkData: try? bookmarkService.makeBookmark(for: aliasURL),
                aliasTargetBookmarkData: resource.securityScopedBookmarkData
            )
            modelContext.insert(aliasRecord)
            do {
                try modelContext.save()
            } catch {
                modelContext.rollback()
                onStatus("Created Finder alias, but could not save its record. \(error.localizedDescription)")
                return
            }
            MindDeskHiddenMaintenanceLogger.log(.finderAliasCreateResult(
                sourceObjectType: aliasRecord.sourceObjectType,
                status: aliasRecord.statusRaw,
                hasAliasBookmark: aliasRecord.aliasFileBookmarkData != nil,
                hasTargetBookmark: aliasRecord.aliasTargetBookmarkData != nil
            ))
            onStatus("Created Finder alias: \(aliasURL.path)")
        } catch {
            let failed = FinderAliasRecordModel(sourceObjectType: "resourcePin", sourceObjectId: resource.id, aliasDisplayPath: requestedAliasURL.path, status: .failed)
            modelContext.insert(failed)
            do {
                try modelContext.save()
                MindDeskHiddenMaintenanceLogger.log(.finderAliasCreateResult(
                    sourceObjectType: failed.sourceObjectType,
                    status: failed.statusRaw,
                    hasAliasBookmark: failed.aliasFileBookmarkData != nil,
                    hasTargetBookmark: failed.aliasTargetBookmarkData != nil
                ))
            } catch {
                modelContext.rollback()
            }
            onStatus(error.localizedDescription)
        }
    }

    private func reauthorize(_ resource: ResourcePinModel) {
        ResourceReauthorizationService.chooseReplacement(for: resource, in: modelContext, onStatus: onStatus)
    }

    private func togglePin(_ resource: ResourcePinModel) {
        resource.isPinned.toggle()
        resource.updatedAt = .now
        resource.refreshSearchText()
        do {
            try modelContext.save()
            onStatus(resource.isPinned ? "Pinned \(resource.displayName)" : "Unpinned \(resource.displayName)")
        } catch {
            modelContext.rollback()
            onStatus(error.localizedDescription)
        }
    }
}

struct ResourcePreviewView: View {
    @Environment(\.modelContext) private var modelContext
    let resource: ResourcePinModel
    let onStatus: (String) -> Void
    let onInspect: (InspectorSelection) -> Void
    let onRemove: (ResourcePinModel) -> Void
    private(set) var clipboardService: ClipboardService = ClipboardService()
    @State private var preview: (request: ResourcePreviewRequest, items: [FolderPreviewItem], error: String?)?
    @State private var refreshRevision = 0
    @State private var renamingResource: ResourcePinModel?

    var body: some View {
        let request = ResourcePreviewRequest(resource, revision: refreshRevision)
        VStack(alignment: .leading, spacing: 14) {
            resourceHeader
            Divider()
            if request.isFolder {
                folderPreview(request)
                    .task(id: request) { await loadFolderContents(request) }
            } else {
                filePreview(request)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onChange(of: request) { _, current in
            if preview?.request != current { preview = nil }
        }
        .onDisappear { preview = nil }
        .sheet(item: $renamingResource) { resource in
            ResourceRenameSheet(resource: resource) {
                do {
                    try modelContext.save()
                    onStatus("Renamed MindDesk metadata: \(resource.displayName)")
                } catch {
                    modelContext.rollback()
                    onStatus(error.localizedDescription)
                    throw error
                }
            }
        }
    }

    private var resourceHeader: some View {
        let canOpen = ResourceAuthorizationPolicy.canAccessFileSystem(
            status: resource.statusRaw, hasBookmarkData: resource.securityScopedBookmarkData != nil)
        return HStack(alignment: .top, spacing: 10) {
            Image(systemName: resource.targetType == .folder ? "folder.fill" : "doc.fill")
                .font(.system(size: 30))
                .foregroundStyle(resource.targetType == .folder ? Color.accentColor : Color.secondary)
                .frame(width: 40)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(resource.displayName)
                        .font(.title2.bold())
                        .lineLimit(2)
                        .truncationMode(.middle)
                        .help(resource.displayName)
                    if resource.isPinned {
                        Label("Pinned", systemImage: "pin.fill")
                            .labelStyle(.iconOnly)
                            .font(.caption)
                            .foregroundStyle(Color.accentColor)
                            .help("Pinned")
                    }
                }
                Text(resource.displayPath)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                if !resource.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(resource.note)
                        .font(.callout)
                        .lineLimit(3)
                        .textSelection(.enabled)
                }
            }

            Spacer(minLength: 2)

            HStack(spacing: 8) {
                if canOpen {
                    Button {
                        performResourceAction(.open)
                    } label: {
                        Label(resource.targetType == .folder ? "Open Folder" : "Show in Finder", systemImage: "arrow.up.forward.app")
                    }
                }
                Menu {
                    Button("Copy Full Path") { performResourceAction(.copy) }
                    if canOpen && resource.targetType == .folder {
                        Button("Reveal in Finder") { performResourceAction(.reveal) }
                    }
                    Button("Show Details") {
                        onInspect(.resource(resource.id))
                        onStatus("Showing info for \(resource.displayName)")
                    }
                    Button("Rename in MindDesk") { renamingResource = resource }
                    Button(resource.isPinned ? "Unpin Shortcut" : "Pin Shortcut") { togglePin() }
                    Button("Reconnect…", action: reconnectResource)
                    Divider()
                    Button("Remove from MindDesk…", role: .destructive) { onRemove(resource) }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .help("More actions")
                .accessibilityLabel("More actions for \(resource.displayName)")
            }
            .buttonStyle(.bordered)
        }
    }

    private func folderPreview(_ request: ResourcePreviewRequest) -> some View {
        let loaded = preview?.request == request
        let folderItems = loaded ? (preview?.items ?? []) : []
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Folder Contents")
                    .font(.headline)
                Spacer()
                Button { refreshRevision &+= 1 } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.bordered)
                .disabled(!loaded)
            }

            if !loaded {
                ProgressView("Loading folder…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let previewError = preview?.error {
                ContentUnavailableView {
                    Label("Folder unavailable", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(previewError)
                } actions: {
                    Button("Reconnect Folder…", action: reconnectResource)
                }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if folderItems.isEmpty {
                ContentUnavailableView("Folder is empty", systemImage: "folder")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(folderItems) { item in
                    FolderPreviewRow(item: item)
                        .contentShape(Rectangle())
                        .onTapGesture(count: 2) {
                            openPreviewItem(item)
                        }
                        .contextMenu {
                            Button(item.isDirectory ? "Open in Finder" : "Reveal in Finder") {
                                openPreviewItem(item)
                            }
                            Button("Copy Full Path") {
                                copyFolderPreviewItemPath(item)
                            }
                        }
                }
                .listStyle(.inset)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
    }

    private func filePreview(_ request: ResourcePreviewRequest) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Quick Preview")
                .font(.headline)

            if preview?.request == request, let previewError = preview?.error {
                ContentUnavailableView {
                    Label("Preview unavailable", systemImage: "doc")
                } description: {
                    Text(previewError)
                } actions: {
                    Button("Reconnect File…", action: reconnectResource)
                }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if !ResourceAuthorizationPolicy.canAccessFileSystem(status: resource.statusRaw, hasBookmarkData: resource.securityScopedBookmarkData != nil) {
                ContentUnavailableView {
                    Label("Reauthorization required", systemImage: "lock")
                } description: {
                    Text(resource.displayPath)
                } actions: {
                    Button("Reconnect File…", action: reconnectResource)
                }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                QuickLookPreview(
                    bookmarkData: resource.securityScopedBookmarkData,
                    fallbackPath: resource.lastResolvedPath,
                    statusRaw: resource.statusRaw
                ) { message in
                    preview = (request, [], message)
                }
                .id(request.id)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay {
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.secondary.opacity(0.2), lineWidth: 1)
                }
            }
        }
    }

    private enum ResourcePreviewAction: Equatable {
        case open
        case reveal
        case copy
    }

    private func reconnectResource() {
        ResourceReauthorizationService.chooseReplacement(for: resource, in: modelContext, onStatus: onStatus)
    }

    func copyFolderPreviewItemPath(_ item: FolderPreviewItem) {
        clipboardService.copy(item.path)
        onStatus("Copied path: \(item.path)")
    }

    private func performResourceAction(_ action: ResourcePreviewAction) {
        if action == .copy {
            clipboardService.copy(resource.displayPath)
            onStatus("Copied path: \(resource.displayPath)")
            return
        }

        ResourceFinderAccess.show(resource, open: action == .open, in: modelContext, onStatus: onStatus)
    }

    private func loadFolderContents(_ request: ResourcePreviewRequest) async {
        do {
            let items = try await request.contents()
            guard !Task.isCancelled else { return }
            preview = (request, items, nil)
        } catch {
            guard !Task.isCancelled else { return }
            preview = (request, [], error.localizedDescription)
        }
    }

    private func openPreviewItem(_ item: FolderPreviewItem) {
        let bookmarkService = BookmarkService()
        do {
            let resolved = try bookmarkService.resolveAuthorizedBookmark(
                resource.securityScopedBookmarkData,
                fallbackPath: resource.lastResolvedPath,
                statusRaw: resource.statusRaw
            )
            guard item.url.deletingLastPathComponent().standardizedFileURL.path == resolved.url.standardizedFileURL.path else {
                onStatus("The folder changed. Refresh its contents and try again.")
                return
            }
            try bookmarkService.access(resolved.url) {
                if item.isDirectory {
                    try FinderService().open(item.url)
                    onStatus("Opened \(item.name) in Finder")
                } else {
                    try FinderService().reveal(item.url)
                    onStatus("Revealed \(item.name) in Finder")
                }
            }
        } catch {
            onStatus(error.localizedDescription)
        }
    }

    private func togglePin() {
        resource.isPinned.toggle()
        resource.updatedAt = .now
        resource.refreshSearchText()
        do {
            try modelContext.save()
            onStatus(resource.isPinned ? "Pinned \(resource.displayName)" : "Unpinned \(resource.displayName)")
        } catch {
            modelContext.rollback()
            onStatus(error.localizedDescription)
        }
    }
}

private struct ResourceEmptyState: View {
    let title: String

    var body: some View {
        Label(title, systemImage: "tray")
            .font(.callout)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.vertical, 18)
    }
}

private struct FolderPreviewRow: View {
    let item: FolderPreviewItem

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: item.isDirectory ? "folder" : "doc")
                .foregroundStyle(item.isDirectory ? Color.accentColor : Color.secondary)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .lineLimit(1)
                Text(item.path)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            if let sizeText {
                Text(sizeText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .padding(.vertical, 3)
    }

    private var sizeText: String? {
        guard !item.isDirectory, let size = item.size else { return nil }
        return ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
    }
}

private struct QuickLookPreview: NSViewRepresentable {
    let bookmarkData: Data?
    let fallbackPath: String
    let statusRaw: String
    let onUnavailable: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> QuickLookPreviewContainerView {
        QuickLookPreviewContainerView()
    }

    func updateNSView(_ nsView: QuickLookPreviewContainerView, context: Context) {
        guard let previewView = nsView.previewView else {
            context.coordinator.reportPreviewUnavailable(onUnavailable: onUnavailable)
            return
        }
        context.coordinator.update(
            bookmarkData: bookmarkData,
            fallbackPath: fallbackPath,
            statusRaw: statusRaw,
            onUnavailable: onUnavailable,
            in: previewView
        )
    }

    static func dismantleNSView(_ nsView: QuickLookPreviewContainerView, coordinator: Coordinator) {
        if let previewView = nsView.previewView {
            coordinator.stop(in: previewView)
            previewView.close()
        }
    }

    final class QuickLookPreviewContainerView: NSView {
        let previewView: QLPreviewView?

        override init(frame frameRect: NSRect) {
            let previewView = QLPreviewView(frame: .zero, style: .normal)
            self.previewView = previewView
            super.init(frame: frameRect)
            if let previewView {
                previewView.shouldCloseWithWindow = false
                previewView.autostarts = false
                previewView.translatesAutoresizingMaskIntoConstraints = false
                addSubview(previewView)
                NSLayoutConstraint.activate([
                    previewView.leadingAnchor.constraint(equalTo: leadingAnchor),
                    previewView.trailingAnchor.constraint(equalTo: trailingAnchor),
                    previewView.topAnchor.constraint(equalTo: topAnchor),
                    previewView.bottomAnchor.constraint(equalTo: bottomAnchor)
                ])
            } else {
                let fallback = NSTextField(wrappingLabelWithString: "Preview unavailable.")
                fallback.alignment = .center
                fallback.textColor = .secondaryLabelColor
                fallback.translatesAutoresizingMaskIntoConstraints = false
                addSubview(fallback)
                NSLayoutConstraint.activate([
                    fallback.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 16),
                    fallback.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -16),
                    fallback.centerXAnchor.constraint(equalTo: centerXAnchor),
                    fallback.centerYAnchor.constraint(equalTo: centerYAnchor)
                ])
            }
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            nil
        }
    }

    @MainActor
    final class Coordinator {
        private struct ActiveResource: Equatable {
            let bookmarkData: Data?
            let fallbackPath: String
            let statusRaw: String
        }

        private var activeResource: ActiveResource?
        private var activeURL: URL?
        private var didAccess = false
        private var didReportPreviewUnavailable = false

        func update(bookmarkData: Data?, fallbackPath: String, statusRaw: String, onUnavailable: @escaping (String) -> Void, in previewView: QLPreviewView) {
            didReportPreviewUnavailable = false
            let resource = ActiveResource(bookmarkData: bookmarkData, fallbackPath: fallbackPath, statusRaw: statusRaw)
            // SwiftUI updates for pinning or inspector edits must not restart the preview.
            guard activeResource != resource else { return }

            stop(in: previewView)
            do {
                let resolved = try BookmarkService().resolveAuthorizedBookmark(bookmarkData, fallbackPath: fallbackPath, statusRaw: statusRaw)
                let didStartAccess = resolved.url.startAccessingSecurityScopedResource()
                guard FileManager.default.fileExists(atPath: resolved.url.path) else {
                    if didStartAccess {
                        resolved.url.stopAccessingSecurityScopedResource()
                    }
                    activeResource = resource
                    reportUnavailable("Missing file: \(resolved.url.path)", for: resource, onUnavailable: onUnavailable)
                    return
                }
                activeResource = resource
                activeURL = resolved.url
                didAccess = didStartAccess
                previewView.previewItem = resolved.url as NSURL
            } catch {
                activeResource = resource
                reportUnavailable(error.localizedDescription, for: resource, onUnavailable: onUnavailable)
            }
        }

        private func reportUnavailable(_ message: String, for resource: ActiveResource, onUnavailable: @escaping (String) -> Void) {
            Task { @MainActor [weak self] in
                guard self?.activeResource == resource else { return }
                onUnavailable(message)
            }
        }

        func reportPreviewUnavailable(onUnavailable: @escaping (String) -> Void) {
            guard !didReportPreviewUnavailable else { return }
            didReportPreviewUnavailable = true
            Task { @MainActor [weak self] in
                guard self?.didReportPreviewUnavailable == true else { return }
                onUnavailable("Quick Look preview is unavailable.")
            }
        }

        func stop(in previewView: QLPreviewView) {
            previewView.previewItem = nil
            if didAccess {
                activeURL?.stopAccessingSecurityScopedResource()
            }
            activeResource = nil
            activeURL = nil
            didAccess = false
        }
    }
}

private enum ResourceListLayout {
    static let compactWidthThreshold: CGFloat = 900
    static let nameMinWidth: CGFloat = 180
    static let nameMaxWidth: CGFloat = 240
    static let statusWidth: CGFloat = 106
    static let workspacesWidth: CGFloat = 166
    static let actionsWidth: CGFloat = 156
}

private struct ResourceListHeader: View {
    let showsWorkspaces: Bool

    var body: some View {
        HStack(spacing: 10) {
            Text("Name")
                .frame(minWidth: ResourceListLayout.nameMinWidth,
                       maxWidth: ResourceListLayout.nameMaxWidth, alignment: .leading)
            Text("Status")
                .frame(width: ResourceListLayout.statusWidth, alignment: .leading)
            if showsWorkspaces {
                Text("Workspaces")
                    .frame(width: ResourceListLayout.workspacesWidth, alignment: .leading)
            }
            Text("Path")
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("Actions")
                .frame(width: ResourceListLayout.actionsWidth, alignment: .leading)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(.quaternary.opacity(0.28))
        .accessibilityHidden(true)
    }
}

private struct ResourceRowView: View {
    let resource: ResourcePinModel
    let workspaceUsage: [ResourceWorkspaceUsage]
    let compact: Bool
    let showsWorkspaces: Bool
    let onOpen: () -> Void
    let onReveal: () -> Void
    let onCopy: () -> Void
    let onAlias: () -> Void
    let onReauthorize: () -> Void
    let onInspect: () -> Void
    let onSelect: () -> Void
    let onRename: () -> Void
    let onTogglePin: () -> Void
    let canRemove: Bool
    let onRemove: () -> Void
    let onSelectWorkspace: ((String) -> Void)?

    private var access: ResourceAccessPresentation {
        ResourceAccessPresentation(status: resource.status, hasBookmark: resource.securityScopedBookmarkData != nil)
    }

    var body: some View {
        Group {
            if compact {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .center, spacing: 8) {
                        resourceName.frame(maxWidth: .infinity, alignment: .leading)
                        actionBar
                    }
                    resourcePath
                    if access.requiresReconnect || !workspaceUsage.isEmpty {
                        HStack(spacing: 8) {
                            if access.requiresReconnect { resourceStatus.fixedSize() }
                            if !workspaceUsage.isEmpty {
                                workspaceLinks
                            }
                        }
                    }
                }
            } else {
                HStack(spacing: 10) {
                    resourceName
                        .frame(minWidth: ResourceListLayout.nameMinWidth,
                               maxWidth: ResourceListLayout.nameMaxWidth, alignment: .leading)
                    resourceStatus
                        .frame(width: ResourceListLayout.statusWidth, alignment: .leading)
                    if showsWorkspaces {
                        workspaceLinks.frame(width: ResourceListLayout.workspacesWidth, alignment: .leading)
                    }
                    resourcePath
                    actionBar
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, compact ? 11 : 8)
        .contentShape(Rectangle())
        .onTapGesture(perform: onSelect)
        .simultaneousGesture(TapGesture(count: 2).onEnded { _ in
            guard !access.requiresReconnect else { return }
            perform(ResourceRowGestureActionPolicy.doubleClickActionID)
        })
        .contextMenu {
            ForEach(ResourceRowActionPresentationPolicy.contextMenuActions(isPinned: resource.isPinned, canRemove: canRemove)) { action in
                if action.id != .reveal || resource.targetType == .folder {
                    if action.id == .remove {
                        Divider()
                        Button(action.title, role: .destructive) {
                            perform(action.id)
                        }
                    } else {
                        Button(action.id == .open && resource.targetType == .file ? "Show in Finder" : action.title) {
                            perform(action.id)
                        }
                        .disabled(access.requiresReconnect && [.open, .reveal, .createAlias].contains(action.id))
                    }
                }
            }
        }
        Divider()
    }

    private var resourceName: some View {
        HStack(spacing: 8) {
            Image(systemName: resource.targetType == .folder ? "folder" : "doc")
                .foregroundStyle(resource.isPinned ? Color.accentColor : Color.secondary)
                .frame(width: 18)
                .accessibilityHidden(true)
            Text(resource.displayName)
                .font(.callout.weight(.medium))
                .lineLimit(compact ? 2 : 1)
                .truncationMode(.middle)
                .help(resource.displayName)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(resource.targetType == .folder ? "Folder" : "File"): \(resource.displayName)")
    }

    private var resourceStatus: some View {
        HStack(spacing: 4) {
            if access.requiresReconnect { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange) }
            Text(access.label)
        }
        .font(.caption)
        .foregroundStyle(access.requiresReconnect ? Color.primary : Color.secondary)
        .lineLimit(1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Status: \(access.label)")
    }

    private var workspaceLinks: some View {
        WorkspaceUsageColumn(usage: workspaceUsage, onSelectWorkspace: onSelectWorkspace)
    }

    private var resourcePath: some View {
        Text(resource.displayPath)
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .truncationMode(.middle)
            .textSelection(.enabled)
            .help(resource.displayPath)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var actionBar: some View {
        HStack(spacing: 5) {
            ForEach(ResourceRowActionPresentationPolicy.primaryActions(isPinned: resource.isPinned)) { action in
                if action.id == .open && access.requiresReconnect {
                    Button("Reconnect…", action: onReauthorize)
                        .help("Reconnect \(resource.displayName)")
                        .accessibilityLabel("Reconnect \(resource.displayName)")
                } else if action.id == .open {
                    Button { perform(action.id) } label: {
                        Label(resource.targetType == .folder ? "Open" : "Show", systemImage: action.systemImage ?? "arrow.up.forward.app")
                    }
                    .help(resource.targetType == .folder ? "Open folder in Finder" : "Show file in Finder")
                    .accessibilityLabel("\(resource.targetType == .folder ? "Open folder" : "Show file") in Finder: \(resource.displayName)")
                } else {
                    iconButton(action.systemImage ?? "circle", action.helpText) {
                        perform(action.id)
                    }
                }
            }
            Menu {
                ForEach(ResourceRowActionPresentationPolicy.moreMenuActions(canRemove: canRemove)) { action in
                    if action.id != .reveal || resource.targetType == .folder {
                        if action.id == .remove {
                            Divider()
                            Button(action.title, role: .destructive) {
                                perform(action.id)
                            }
                        } else {
                            Button(action.title) {
                                perform(action.id)
                            }
                            .disabled(access.requiresReconnect && [.reveal, .createAlias].contains(action.id))
                        }
                    }
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .frame(width: 24, height: 24)
            }
            .menuStyle(.borderlessButton)
            .help("More actions")
            .accessibilityLabel("More actions for \(resource.displayName)")
        }
        .frame(width: ResourceListLayout.actionsWidth, alignment: .leading)
    }

    private func perform(_ actionID: ResourceRowActionID) {
        switch actionID {
        case .open:
            onOpen()
        case .reveal:
            onReveal()
        case .copyPath:
            onCopy()
        case .pinToggle:
            onTogglePin()
        case .details:
            onInspect()
        case .rename:
            onRename()
        case .createAlias:
            onAlias()
        case .reauthorize:
            onReauthorize()
        case .remove:
            onRemove()
        }
    }

    private func iconButton(_ systemImage: String, _ help: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .frame(width: 24, height: 24)
        }
        .buttonStyle(.borderless)
        .help(help)
        .accessibilityLabel("\(help): \(resource.displayName)")
    }
}

private struct WorkspaceUsageColumn: View {
    let usage: [ResourceWorkspaceUsage]
    let onSelectWorkspace: ((String) -> Void)?

    var body: some View {
        if usage.isEmpty {
            Text("—")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            ViewThatFits(in: .horizontal) {
                links(visibleCount: 2).fixedSize()
                links(visibleCount: 1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func links(visibleCount: Int) -> some View {
        HStack(spacing: 8) {
            ForEach(usage.prefix(visibleCount)) { workspace in
                Button { onSelectWorkspace?(workspace.id) } label: {
                    Text(workspace.title)
                        .font(.caption)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .buttonStyle(.plain)
                .foregroundStyle(onSelectWorkspace == nil ? Color.secondary : Color.accentColor)
                .disabled(onSelectWorkspace == nil)
                .help("Open workspace: \(workspace.title)")
                .accessibilityLabel("Open workspace: \(workspace.title)")
            }
            if usage.count > visibleCount {
                Menu("+\(usage.count - visibleCount)") {
                    ForEach(usage.dropFirst(visibleCount)) { workspace in
                        Button(workspace.title) { onSelectWorkspace?(workspace.id) }
                    }
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .disabled(onSelectWorkspace == nil)
                .accessibilityLabel("\(usage.count - visibleCount) more workspaces")
                .help("More workspaces")
            }
        }
    }
}

enum FileDropLoader {
    static func loadFileURLs(from providers: [NSItemProvider], completion: @escaping ([URL]) -> Void) -> Bool {
        let fileProviders = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
        guard !fileProviders.isEmpty else { return false }

        let group = DispatchGroup()
        let store = DropURLStore()

        for (index, provider) in fileProviders.enumerated() {
            group.enter()
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                defer { group.leave() }
                let url: URL?
                if let data = item as? Data {
                    url = URL(dataRepresentation: data, relativeTo: nil)
                } else if let nsURL = item as? NSURL {
                    url = nsURL as URL
                } else if let string = item as? String {
                    url = URL(string: string)
                } else {
                    url = nil
                }

                if let url, url.isFileURL {
                    store.append(url, at: index)
                }
            }
        }

        group.notify(queue: .main) {
            completion(store.values)
        }
        return true
    }
}

private final class DropURLStore: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [Int: URL] = [:]

    var values: [URL] {
        lock.lock()
        defer { lock.unlock() }
        return storage.keys.sorted().compactMap { storage[$0] }
    }

    func append(_ url: URL, at index: Int) {
        lock.lock()
        storage[index] = url
        lock.unlock()
    }
}

enum SnippetCreationActionID: String, Equatable, Sendable {
    case prompt
    case command
}

struct SnippetCreationActionPresentation: Equatable, Identifiable, Sendable {
    let id: SnippetCreationActionID
    let title: String
    let systemImage: String
    let helpText: String
}

enum SnippetCreationPresentationPolicy {
    static let creationActions = [
        SnippetCreationActionPresentation(
            id: .prompt,
            title: "New Prompt",
            systemImage: "text.quote",
            helpText: "Create prompt snippet"
        ),
        SnippetCreationActionPresentation(
            id: .command,
            title: "New Command",
            systemImage: "terminal",
            helpText: "Create command snippet"
        )
    ]

    static func initialKind(for actionID: SnippetCreationActionID) -> SnippetKind {
        switch actionID {
        case .prompt:
            .prompt
        case .command:
            .command
        }
    }
}

enum SnippetActionID: String, Equatable, Sendable {
    case copy
    case edit
    case delete
}

struct SnippetActionPresentation: Equatable, Identifiable, Sendable {
    let id: SnippetActionID
    let title: String
    let systemImage: String
    let helpText: String
}

enum SnippetActionPresentationPolicy {
    static let managementActions = [
        SnippetActionPresentation(id: .copy, title: "Copy", systemImage: "doc.on.doc", helpText: "Copy snippet"),
        SnippetActionPresentation(id: .edit, title: "Edit", systemImage: "pencil", helpText: "Edit snippet"),
        SnippetActionPresentation(id: .delete, title: "Delete Snippet", systemImage: "trash", helpText: "Delete snippet")
    ]

    static var nonDestructiveManagementActions: [SnippetActionPresentation] {
        managementActions.filter { $0.id != .delete }
    }

    static var destructiveManagementActions: [SnippetActionPresentation] {
        managementActions.filter { $0.id == .delete }
    }
}

enum SnippetExpansionActionID: String, Equatable, Sendable {
    case toggleExpanded
}

enum SnippetExpansionPresentationPolicy {
    static let doubleClickActionID: SnippetExpansionActionID = .toggleExpanded
    static let expandedEditAction = SnippetActionPresentation(
        id: .edit,
        title: "Edit",
        systemImage: "pencil",
        helpText: "Edit full snippet"
    )

    static func bodyText(for body: String) -> String {
        body.isEmpty ? "No snippet body." : body
    }
}

enum SnippetActionCardReadabilityPolicy {
    nonisolated static func titleLineLimit(compact: Bool) -> Int {
        compact ? 3 : 2
    }

    nonisolated static func subtitleLineLimit(compact: Bool) -> Int {
        compact ? 2 : 2
    }

    nonisolated static func expandedBodyLineLimit(compact _: Bool) -> Int? {
        nil
    }

    nonisolated static func minimumHeight(compact: Bool, isExpanded: Bool) -> CGFloat {
        guard compact else { return 64 }
        return isExpanded ? 176 : 128
    }
}

enum SnippetListFilteringPolicy {
    static func visible(
        _ snippets: [SnippetModel],
        scope: WorkbenchScope?,
        workspaceId: String?,
        searchText: String
    ) -> [SnippetModel] {
        var byID: [String: SnippetModel] = [:]
        var records: [SnippetLibraryRecord] = []
        for snippet in snippets {
            if scope == .workspace, let workspaceId {
                guard snippet.isVisible(inWorkspace: workspaceId) else { continue }
            } else if scope != nil {
                guard snippet.scopeRaw == WorkbenchScope.global.rawValue else { continue }
            }
            guard searchText.isEmpty || snippet.title.localizedCaseInsensitiveContains(searchText) ||
                snippet.body.localizedCaseInsensitiveContains(searchText) ||
                snippet.details.localizedCaseInsensitiveContains(searchText) else { continue }
            let id = snippet.id
            byID[id] = snippet
            records.append(SnippetLibraryRecord(id: id, scope: snippet.scopeRaw, workspaceId: snippet.workspaceId,
                                                title: snippet.title, updatedAt: snippet.updatedAt))
        }
        return SnippetLibraryFiltering.ordered(records).compactMap { byID[$0.id] }
    }
}

struct SnippetLibraryView: View {
    @Environment(\.modelContext) private var modelContext
    let snippets: [SnippetModel]
    let resources: [ResourcePinModel]
    let scope: WorkbenchScope?
    let workspaceId: String?
    let onStatus: (String) -> Void
    let onInspect: (InspectorSelection) -> Void
    let onEdit: (SnippetModel) -> Void
    let onDelete: (SnippetModel) -> Void
    private(set) var clipboardService: ClipboardService = ClipboardService()
    var listMinHeight: CGFloat = 220
    var listMaxHeight: CGFloat?
    var compactEmptyState = false
    @State private var searchText = ""
    @State private var creatingSnippetKind: SnippetKind?
    @State private var pendingRun: CommandRunRequest?

    private var filteredSnippets: [SnippetModel] {
        SnippetListFilteringPolicy.visible(snippets, scope: scope, workspaceId: workspaceId, searchText: searchText)
    }

    var body: some View {
        let visibleSnippets = filteredSnippets
        VStack(alignment: .leading, spacing: 10) {
            LibrarySectionHeader(title: "Snippets", count: visibleSnippets.count, prompt: "Search snippets", query: $searchText) {
                ForEach(SnippetCreationPresentationPolicy.creationActions) { action in
                    Button {
                        creatingSnippetKind = SnippetCreationPresentationPolicy.initialKind(for: action.id)
                    } label: {
                        Label(action.title, systemImage: action.systemImage)
                    }
                    .help(action.helpText)
                }
            }
            SnippetRows(snippets: visibleSnippets, queryIsEmpty: searchText.isEmpty, compactEmptyState: compactEmptyState,
                        onCopy: copy, onEdit: onEdit, onDelete: onDelete, onInspect: onInspect,
                        prepareRun: prepareRun)
            .frame(minHeight: visibleSnippets.isEmpty && compactEmptyState ? min(listMinHeight, 112) : listMinHeight, maxHeight: listMaxHeight)
        }
        .sheet(item: $creatingSnippetKind) { kind in
            SnippetEditor(initialKind: kind, scope: scope ?? .global, workspaceId: workspaceId, resources: resources) { draft in
                let snippet = draft.makeSnippet()
                modelContext.insert(snippet)
                do {
                    try modelContext.save()
                    onStatus("Created snippet: \(snippet.title)")
                } catch {
                    modelContext.rollback()
                    onStatus(error.localizedDescription)
                    throw error
                }
            }
        }
        .sheet(item: $pendingRun) { request in
            CommandReviewSheet(request: request) { run(request) }
        }
    }

    func copy(_ snippet: SnippetModel) {
        clipboardService.copy(snippet.body)
        snippet.lastCopiedAt = .now
        snippet.updatedAt = .now
        let context = snippet.modelContext
        do {
            try context?.save()
            onStatus("Copied \(snippet.kind.rawValue): \(snippet.title)")
        } catch {
            context?.rollback()
            onStatus("Copied \(snippet.kind.rawValue), but could not update metadata. \(error.localizedDescription)")
        }
    }

    // Visible snippet actions are the only entry points to the ordinary macOS Terminal bridge.
    private func openTerminal(_ snippet: SnippetModel, directory: String) {
        do {
            try TerminalService().prefill(command: snippet.body, workingDirectory: directory)
            snippet.lastUsedAt = .now
            do {
                try modelContext.save()
                onStatus("Opened Terminal with command prefilled at \(directory)")
            } catch {
                modelContext.rollback()
                onStatus("Opened Terminal with command prefilled, but could not update metadata. \(error.localizedDescription)")
            }
        } catch {
            onStatus("Terminal automation failed. \(error.localizedDescription)")
        }
    }

    private func prepareRun(_ snippet: SnippetModel, action: CommandRunRequest.Action) {
        guard snippet.kindRaw == SnippetKind.command.rawValue else { return }
        guard !snippet.body.utf8.contains(0), !snippet.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            onStatus("Enter a nonempty command without null characters before opening Terminal.")
            return
        }
        do {
            let request = CommandRunRequest(snippet: snippet,
                                            workingDirectory: try resolvedWorkingDirectory(for: snippet),
                                            action: action)
            guard action == .prefill || CommandRunConfirmationPolicy.shouldConfirm(
                kind: snippet.kindRaw, requiresConfirmation: snippet.requiresConfirmation
            ) else {
                onStatus("Unable to review this command.")
                return
            }
            pendingRun = request
        } catch {
            onStatus("Could not resolve working directory. \(error.localizedDescription)")
        }
    }

    private func run(_ request: CommandRunRequest) {
        guard let snippet = snippets.first(where: { !$0.isDeleted && $0.id == request.snippetID }),
              request.matches(snippet, directory: request.workingDirectory) else {
            onStatus("The command changed. Review it again before continuing.")
            return
        }
        do {
            let current = try resolvedWorkingDirectory(for: snippet)
            guard request.matches(snippet, directory: current) else {
                onStatus("The working folder changed. Review the command again.")
                return
            }
        } catch {
            onStatus("Could not resolve working directory. \(error.localizedDescription)")
            return
        }
        if request.action == .prefill {
            openTerminal(snippet, directory: request.workingDirectory)
            return
        }
        do {
            try TerminalService().run(command: snippet.body, workingDirectory: request.workingDirectory)
            snippet.lastUsedAt = .now
            do {
                try modelContext.save()
                onStatus("Requested Terminal run: \(snippet.title)")
            } catch {
                modelContext.rollback()
                onStatus("Requested Terminal run, but could not update metadata. \(error.localizedDescription)")
            }
        } catch {
            let runError = error
            clipboardService.copy(snippet.body)
            snippet.lastCopiedAt = .now
            snippet.updatedAt = .now
            do {
                try TerminalService().prefill(command: snippet.body, workingDirectory: request.workingDirectory)
                do {
                    try modelContext.save()
                    onStatus("Terminal run failed; copied command and opened Terminal with command prefilled at \(request.workingDirectory). \(runError.localizedDescription)")
                } catch {
                    modelContext.rollback()
                    onStatus("Terminal run failed; copied command and opened Terminal with command prefilled, but could not update metadata. \(error.localizedDescription)")
                }
            } catch {
                let prefillError = error
                do {
                    try TerminalService().open(at: request.workingDirectory)
                    do {
                        try modelContext.save()
                        onStatus("Terminal run failed; copied command and opened Terminal at \(request.workingDirectory). Could not prefill command: \(prefillError.localizedDescription). \(runError.localizedDescription)")
                    } catch {
                        modelContext.rollback()
                        onStatus("Terminal run failed; copied command and opened Terminal, but could not update metadata. \(error.localizedDescription)")
                    }
                } catch {
                    modelContext.rollback()
                    onStatus("Terminal run failed; copied command. Could not open Terminal at \(request.workingDirectory): \(error.localizedDescription)")
                }
            }
        }
    }

    private func resolvedWorkingDirectory(for snippet: SnippetModel) throws -> String {
        guard let scope = WorkbenchScope(rawValue: snippet.scopeRaw) else {
            throw WorkbenchError.invalidWorkingDirectory("The command’s workspace is unavailable.")
        }
        let policy = CommandDirectoryPolicy(scope: scope, workspaceID: snippet.workspaceId)
        guard let resource = try policy.folder(for: snippet.workingDirectoryRef, in: resources) else {
            return FileManager.default.homeDirectoryForCurrentUser.path
        }

        let bookmarkService = BookmarkService()
        let resolved = try bookmarkService.resolveAuthorizedBookmark(
            resource.securityScopedBookmarkData,
            fallbackPath: resource.lastResolvedPath,
            statusRaw: resource.statusRaw
        )
        var isDirectory: ObjCBool = false
        try bookmarkService.access(resolved.url) {
            guard FileManager.default.fileExists(atPath: resolved.url.path, isDirectory: &isDirectory), isDirectory.boolValue else {
                throw WorkbenchError.missingPath(resolved.url.path)
            }
        }

        return resolved.url.path
    }
}

/// Expanding a card should not re-filter and sort the entire library.
private struct SnippetRows: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let snippets: [SnippetModel]
    let queryIsEmpty: Bool
    let compactEmptyState: Bool
    let onCopy: (SnippetModel) -> Void
    let onEdit: (SnippetModel) -> Void
    let onDelete: (SnippetModel) -> Void
    let onInspect: (InspectorSelection) -> Void
    let prepareRun: (SnippetModel, CommandRunRequest.Action) -> Void
    @State private var expanded = Set<String>()

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 8) {
                if snippets.isEmpty {
                    ResourceEmptyState(title: queryIsEmpty ? "No snippets yet" : "No matching snippets")
                        .frame(maxWidth: .infinity, minHeight: compactEmptyState ? 72 : 112)
                } else {
                    ForEach(snippets) { snippet in
                        SnippetActionCard(
                            snippet: snippet, isExpanded: expanded.contains(snippet.id),
                            onToggleExpanded: { toggle(snippet.id) },
                            onCopy: { onCopy(snippet) },
                            onEdit: { onEdit(snippet) },
                            onDelete: { onDelete(snippet) },
                            onInspect: { onInspect(.snippet(snippet.id)) },
                            onOpenTerminal: snippet.kind == .command ? { prepareRun(snippet, .prefill) } : nil,
                            onRun: snippet.kind == .command ? { prepareRun(snippet, .run) } : nil
                        )
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func toggle(_ id: String) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.16)) {
            if !expanded.insert(id).inserted { expanded.remove(id) }
        }
    }
}

struct SnippetActionCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let snippet: SnippetModel
    let isExpanded: Bool
    var compact = false
    let onToggleExpanded: () -> Void
    let onCopy: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void
    let onInspect: () -> Void
    let onOpenTerminal: (() -> Void)?
    let onRun: (() -> Void)?
    @StateObject private var feedback = TransientFeedbackController()

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 8 : 10) {
            ViewThatFits(in: .horizontal) {
                if !compact {
                    HStack(alignment: .top, spacing: 10) {
                        snippetHeading.frame(minWidth: 218, maxWidth: .infinity, alignment: .leading)
                        actionBar
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    snippetHeading
                    actionBar.frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            if isExpanded { expandedContent }
        }
        .padding(12)
        .frame(
            maxWidth: .infinity,
            minHeight: SnippetActionCardReadabilityPolicy.minimumHeight(compact: compact, isExpanded: isExpanded),
            alignment: .topLeading
        )
        .background(.background, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.quaternary).allowsHitTesting(false))
        .contentShape(Rectangle())
        .simultaneousGesture(TapGesture(count: 2).onEnded {
            performExpansionGestureAction(SnippetExpansionPresentationPolicy.doubleClickActionID)
        })
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: feedback.message)
        .onDisappear { feedback.cancel() }
        .contextMenu {
            ForEach(SnippetActionPresentationPolicy.managementActions) { action in
                if action.id == .delete {
                    Button(action.title, role: .destructive) {
                        performSnippetManagementAction(action.id)
                    }
                } else {
                    Button(action.title) {
                        performSnippetManagementAction(action.id)
                    }
                }
            }
            Button(isExpanded ? "Collapse" : "Expand", action: onToggleExpanded)
            Button("Details", action: onInspect)
            if let onOpenTerminal {
                Button("Open Terminal", action: onOpenTerminal)
            }
            if let onRun {
                Button("Run Command", action: onRun)
            }
        }
    }

    private var snippetHeading: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: snippet.kind == .prompt ? "text.quote" : "terminal")
                .font(.title3)
                .frame(width: 24)
                .foregroundStyle(snippet.kind == .prompt ? Color.secondary : Color.accentColor)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(snippet.title)
                    .font(.headline)
                    .lineLimit(SnippetActionCardReadabilityPolicy.titleLineLimit(compact: compact))
                    .help(snippet.title)
                Text(snippetSubtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(SnippetActionCardReadabilityPolicy.subtitleLineLimit(compact: compact))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var actionBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: compact ? 4 : 5) {
                primaryActionButtons
                secondaryActionButtons
            }
            .fixedSize()

            VStack(alignment: .trailing, spacing: 6) {
                HStack(spacing: compact ? 4 : 5) {
                    primaryActionButtons
                }
                HStack(spacing: compact ? 4 : 5) {
                    secondaryActionButtons
                }
            }
            .fixedSize()
        }
    }

    private var primaryActionButtons: some View {
        Group {
            Button(action: onToggleExpanded) {
                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
            }
            .buttonStyle(CardIconButtonStyle())
            .help(isExpanded ? "Collapse snippet" : "Expand snippet")
            .accessibilityLabel(isExpanded ? "Collapse snippet" : "Expand snippet")

            Button {
                performSnippetManagementAction(.copy)
            } label: {
                Label(feedback.message ?? "Copy", systemImage: feedback.message == nil ? "doc.on.doc" : "checkmark")
                    .frame(minWidth: 60)
            }
            .help("Copy snippet")
            .accessibilityLabel("\(feedback.message ?? "Copy") \(snippet.title)")
        }
    }

    private var secondaryActionButtons: some View {
        Group {
            if let onRun {
                Button("Run…", action: onRun)
                .help("Run command")
                .accessibilityLabel("Run command: \(snippet.title)")
            }

            Menu {
                Button("Edit", action: onEdit)
                Button("Details", action: onInspect)
                if let onOpenTerminal {
                    Button("Open Terminal with Command", action: onOpenTerminal)
                }
                Divider()
                Button("Delete Snippet…", role: .destructive, action: onDelete)
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .help("More snippet actions")
            .accessibilityLabel("More actions for \(snippet.title)")
        }
    }

    private var expandedContent: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !snippet.details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(snippet.details)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(SnippetExpansionPresentationPolicy.bodyText(for: snippet.body))
                .font(.system(.caption, design: snippet.kind == .command ? .monospaced : .default))
                .lineLimit(SnippetActionCardReadabilityPolicy.expandedBodyLineLimit(compact: compact))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

            let editAction = SnippetExpansionPresentationPolicy.expandedEditAction
            Button {
                performSnippetManagementAction(editAction.id)
            } label: {
                Label(editAction.title, systemImage: editAction.systemImage)
            }
            .help(editAction.helpText)
            .buttonStyle(.borderless)
        }
        .padding(.top, 2)
    }

    private var snippetSubtitle: String {
        let kind = snippet.kind.rawValue.capitalized
        if isExpanded || snippet.details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return kind
        }
        return "\(kind) · \(snippet.details)"
    }

    private func showFeedback(_ text: String) {
        feedback.show(text)
    }

    private func performSnippetManagementAction(_ actionID: SnippetActionID) {
        switch actionID {
        case .copy:
            onCopy()
            showFeedback("Copied")
        case .edit:
            onEdit()
        case .delete:
            onDelete()
        }
    }

    private func performExpansionGestureAction(_ actionID: SnippetExpansionActionID) {
        switch actionID {
        case .toggleExpanded:
            onToggleExpanded()
        }
    }
}

struct SnippetEditorDraft {
    var title: String
    var kind: SnippetKind
    var body: String
    var details: String
    var tags: [String]
    var scope: WorkbenchScope
    var workspaceId: String?
    var requiresConfirmation: Bool
    var workingDirectoryRef: String?

    func makeSnippet() -> SnippetModel {
        SnippetModel(
            workspaceId: scope == .workspace ? workspaceId : nil,
            title: title,
            kind: kind,
            body: body,
            details: details,
            tags: tags,
            scope: scope,
            workingDirectoryRef: kind == .command ? workingDirectoryRef : nil,
            requiresConfirmation: kind == .command
        )
    }
}

struct SnippetEditor: View {
    @Environment(\.dismiss) private var dismiss
    let snippet: SnippetModel?
    let scope: WorkbenchScope
    let workspaceId: String?
    let resources: [ResourcePinModel]
    let onSave: (SnippetEditorDraft) throws -> Void

    @State private var title = ""
    @State private var kind: SnippetKind = .prompt
    @State private var snippetBody = ""
    @State private var details = ""
    @State private var tags = ""
    @State private var workingDirectoryRef: String?
    @State private var saveError: String?
    @FocusState private var titleFocused: Bool

    private var directoryPolicy: CommandDirectoryPolicy {
        CommandDirectoryPolicy(scope: scope, workspaceID: workspaceId)
    }

    init(
        snippet: SnippetModel? = nil,
        initialKind: SnippetKind = .prompt,
        scope: WorkbenchScope,
        workspaceId: String?,
        resources: [ResourcePinModel],
        onSave: @escaping (SnippetEditorDraft) throws -> Void
    ) {
        self.snippet = snippet
        self.scope = scope
        self.workspaceId = workspaceId
        self.resources = resources
        self.onSave = onSave
        _title = State(initialValue: snippet?.title ?? "")
        _kind = State(initialValue: snippet?.kind ?? initialKind)
        _snippetBody = State(initialValue: snippet?.body ?? "")
        _details = State(initialValue: snippet?.details ?? "")
        _tags = State(initialValue: snippet?.tags.joined(separator: ", ") ?? "")
        let ref = snippet?.workingDirectoryRef
        _workingDirectoryRef = State(initialValue: CommandWorkingDirectoryPolicy.allowsHomeFallback(workingDirectoryRef: ref) ? nil : ref)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(snippet == nil ? "New Snippet" : "Edit Snippet")
                .font(.title2.bold())
            LabeledContent("Title") {
                TextField("Title", text: $title)
                    .focused($titleFocused)
                    .accessibilityLabel("Snippet title")
            }
            Picker("Kind", selection: $kind) {
                ForEach(SnippetKind.allCases) { kind in
                    Text(kind.rawValue.capitalized).tag(kind)
                }
            }
            .pickerStyle(.segmented)
            LabeledContent("Tags") {
                TextField("Optional", text: $tags)
                    .accessibilityLabel("Snippet tags")
            }
            LabeledContent("Description") {
                TextField("Optional", text: $details, axis: .vertical)
                    .lineLimit(1...3)
                    .accessibilityLabel("Snippet description")
            }
            Text("Content").font(.callout.weight(.medium))
            TextEditor(text: $snippetBody)
                .font(.system(.body, design: kind == .command ? .monospaced : .default))
                .autocorrectionDisabled(kind == .command)
                .padding(6)
                .background(.background, in: RoundedRectangle(cornerRadius: 6))
                .frame(minHeight: 132)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(.quaternary).allowsHitTesting(false))
                .accessibilityLabel("Snippet content")
            if kind == .command {
                CommandDirectoryPicker(resources: resources, policy: directoryPolicy, selection: $workingDirectoryRef)
                commandSafetyNotice
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save", action: save)
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(minWidth: 460, idealWidth: 560, minHeight: 490, idealHeight: 590)
        .onAppear { if snippet == nil { titleFocused = true } }
        .alert("Couldn’t save snippet", isPresented: Binding(
            get: { saveError != nil },
            set: { if !$0 { saveError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(saveError ?? "")
        }
    }

    private var commandSafetyNotice: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "checkmark.shield")
                .foregroundStyle(.secondary)
            Text("Running a command requires confirmation.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func save() {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let folder = kind == .command ? try directoryPolicy.folder(for: workingDirectoryRef, in: resources) : nil
            let draft = SnippetEditorDraft(
                title: name.isEmpty ? "Untitled Snippet" : name, kind: kind, body: snippetBody, details: details,
                tags: tags.split(separator: ",").map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty },
                scope: scope, workspaceId: workspaceId, requiresConfirmation: kind == .command,
                workingDirectoryRef: folder?.id
            )
            try onSave(draft)
            dismiss()
        } catch {
            saveError = error.localizedDescription
        }
    }
}

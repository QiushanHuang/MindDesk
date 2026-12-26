import MindDeskCore
import SwiftUI

struct HomeView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let workspaces: [WorkspaceModel]
    let workspaceBriefsByID: [String: WorkspaceReentryBrief]
    let resources: [ResourcePinModel]
    let snippets: [SnippetModel]
    let onSelectWorkspace: (WorkspaceModel) -> Void
    let onSelectResource: (ResourcePinModel) -> Void
    let onOpenResource: (ResourcePinModel) -> Void
    let onCopyResourcePath: (ResourcePinModel) -> Void
    let onInspectResource: (ResourcePinModel) -> Void
    let onCopySnippet: (SnippetModel) -> Void
    let onEditSnippet: (SnippetModel) -> Void
    let onDeleteSnippet: (SnippetModel) -> Void
    let onInspectSnippet: (SnippetModel) -> Void
    var onCreateWorkspace: () -> Void = {}
    var onShowResources: () -> Void = {}
    var onShowSnippets: () -> Void = {}
    var onReconnectResource: ((ResourcePinModel) -> Void)?
    @State private var expandedSnippetIDs: Set<String> = []

    var body: some View {
        GeometryReader { geometry in
            let width = min(geometry.size.width, 1220) - 48
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    DashboardSection(title: "Recent Workspaces", actionTitle: "New Workspace", systemImage: "plus",
                                     action: workspaces.isEmpty ? nil : onCreateWorkspace) {
                        if workspaces.isEmpty {
                            DashboardEmptyState(title: "No workspaces yet", systemImage: "rectangle.3.group",
                                                actionTitle: "New Workspace", action: onCreateWorkspace, prominent: true)
                        } else {
                            CardGrid(count: min(workspaces.count, 6), width: width, minimum: 340) {
                                ForEach(workspaces.prefix(6)) { workspace in
                                    HomeWorkspaceResumeCard(
                                        workspace: workspace, brief: workspaceBriefsByID[workspace.id],
                                        onSelect: { onSelectWorkspace(workspace) }
                                    )
                                }
                            }
                        }
                    }
                    DashboardSection(title: "Pinned Resources", actionTitle: "Global Library",
                                     action: resources.isEmpty ? nil : onShowResources) {
                        if resources.isEmpty {
                            DashboardEmptyState(title: "No pinned resources", systemImage: "pin",
                                                actionTitle: "Browse Resources", action: onShowResources)
                        } else {
                            CardGrid(count: min(resources.count, 8), width: width) {
                                ForEach(resources.prefix(8)) { resource in
                                    HomeResourceCard(
                                        resource: resource, onSelect: { onSelectResource(resource) },
                                        onOpen: { onOpenResource(resource) }, onCopy: { onCopyResourcePath(resource) },
                                        onInspect: { onInspectResource(resource) },
                                        onReconnect: { (onReconnectResource ?? onSelectResource)(resource) }
                                    )
                                }
                            }
                        }
                    }
                    DashboardSection(title: "Recent Snippets", actionTitle: "Snippet Library",
                                     action: snippets.isEmpty ? nil : onShowSnippets) {
                        if snippets.isEmpty {
                            DashboardEmptyState(title: "No snippets yet", systemImage: "text.quote",
                                                actionTitle: "Browse Snippets", action: onShowSnippets)
                        } else {
                            CardGrid(count: min(snippets.count, 8), width: width, minimum: 270) {
                                ForEach(snippets.prefix(8)) { snippet in
                                    SnippetActionCard(
                                        snippet: snippet, isExpanded: expandedSnippetIDs.contains(snippet.id), compact: true,
                                        onToggleExpanded: { toggleSnippet(snippet) }, onCopy: { onCopySnippet(snippet) },
                                        onEdit: { onEditSnippet(snippet) }, onDelete: { onDeleteSnippet(snippet) },
                                        onInspect: { onInspectSnippet(snippet) }, onOpenTerminal: nil, onRun: nil
                                    )
                                }
                            }
                        }
                    }
                }
                .padding(24)
                .frame(maxWidth: 1220, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func toggleSnippet(_ snippet: SnippetModel) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.16)) {
            if expandedSnippetIDs.contains(snippet.id) {
                expandedSnippetIDs.remove(snippet.id)
            } else {
                expandedSnippetIDs.insert(snippet.id)
            }
        }
    }
}

enum HomeRecentWorkspacePresentationPolicy {
    nonisolated static let workspaceLimit = 6
    nonisolated static let visibleBadgeLimit = 2

    nonisolated static func orderedWorkspaces(
        _ workspaces: [WorkspaceModel],
        limit: Int = workspaceLimit
    ) -> [WorkspaceModel] {
        let records = workspaces.map {
            WorkspaceRecencyRecord(id: $0.id, lastOpenedAt: $0.lastOpenedAt, updatedAt: $0.updatedAt)
        }
        let orderedIDs = WorkspaceRecencyOrdering.recent(records, limit: limit).map(\.id)
        let byID = Dictionary(uniqueKeysWithValues: workspaces.map { ($0.id, $0) })
        return orderedIDs.compactMap { byID[$0] }
    }

    nonisolated static func visibleBadges(
        for brief: WorkspaceReentryBrief?,
        limit: Int = visibleBadgeLimit
    ) -> [WorkspaceReentryBadge] {
        guard let brief else { return [] }
        return Array(brief.badges.prefix(max(0, limit)))
    }

    nonisolated static func taskSummary(for brief: WorkspaceReentryBrief?) -> String? {
        guard let brief, brief.openTaskCount > 0 else { return nil }
        return "\(brief.openTaskCount) open"
    }
}

struct HomeWorkspaceResumeCard: View {
    let workspace: WorkspaceModel
    let brief: WorkspaceReentryBrief?
    let onSelect: () -> Void

    private var displayText: WorkspaceReentryBriefDisplayText? {
        guard let brief else { return nil }
        return WorkspaceReentryBriefDisplayPolicy.text(
            for: brief,
            taskTitles: [],
            resourceIssueTitles: [],
            snippetTitles: []
        )
    }

    private var canvasText: String {
        displayText?.canvasValue ?? "Canvas"
    }

    private var taskText: String? {
        HomeRecentWorkspacePresentationPolicy.taskSummary(for: brief)
    }

    @State private var hovered = false

    var body: some View {
        let badges = HomeRecentWorkspacePresentationPolicy.visibleBadges(for: brief)
        let hasDeadline = badges.contains { $0.kind == .overdueTasks || $0.kind == .dueSoonTasks }
        Button(action: onSelect) {
            HStack(spacing: 14) {
                Image(systemName: workspace.isPinned ? "pin.fill" : "rectangle.3.group")
                    .font(.title2.weight(.medium))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 42, height: 42)
                    .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 11))
                    .accessibilityLabel(workspace.isPinned ? "Pinned workspace" : "Workspace")
                VStack(alignment: .leading, spacing: 7) {
                    Text(workspace.title).font(.headline).lineLimit(1)
                    if !workspace.details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(workspace.details).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                    }
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 10) {
                            Label(canvasText, systemImage: "rectangle.connected.to.line.below")
                            if hasDeadline, let taskText { Text(taskText) }
                            ForEach(badges) { WorkspaceResumeBadgeView(badge: $0) }
                        }
                        .fixedSize()
                        HStack(spacing: 6) {
                            ForEach(badges) { WorkspaceResumeBadgeView(badge: $0) }
                            if badges.isEmpty { Text(canvasText).lineLimit(1) }
                        }
                    }
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                }
                .layoutPriority(1)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.callout.weight(.semibold))
                    .foregroundStyle(.secondary).accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 102, alignment: .leading)
            .background(Color.accentColor.opacity(hovered ? 0.115 : 0.055), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.accentColor.opacity(hovered ? 0.38 : 0.14)))
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .help(workspace.details.isEmpty ? workspace.title : "\(workspace.title)\n\(workspace.details)")
        .accessibilityElement(children: .combine)
        .accessibilityHint("Open workspace")
    }
}

struct WorkspaceResumeBadgeView: View {
    let badge: WorkspaceReentryBadge

    private var label: String {
        switch badge.kind {
        case .overdueTasks:
            return "\(badge.count) overdue"
        case .dueSoonTasks:
            return "\(badge.count) due soon"
        case .openTasks:
            return "\(badge.count) open"
        case .resourceIssues:
            return "\(badge.count) issue\(badge.count == 1 ? "" : "s")"
        }
    }

    private var systemImage: String {
        switch badge.kind {
        case .overdueTasks:
            return "exclamationmark.circle"
        case .dueSoonTasks:
            return "clock"
        case .openTasks:
            return "circle"
        case .resourceIssues:
            return "exclamationmark.triangle"
        }
    }

    private var tint: Color {
        switch badge.kind {
        case .overdueTasks:
            return .red
        case .dueSoonTasks, .resourceIssues:
            return .orange
        case .openTasks:
            return .secondary
        }
    }

    var body: some View {
        Label {
            Text(label).foregroundStyle(.primary)
        } icon: {
            Image(systemName: systemImage).foregroundStyle(tint)
        }
            .font(.caption.weight(.medium))
            .lineLimit(1)
            .padding(.horizontal, 7)
            .frame(height: 22)
            .background(tint.opacity(0.12))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .help(label)
            .accessibilityLabel(label)
    }
}

struct HomeResourceCard: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let resource: ResourcePinModel
    let onSelect: () -> Void
    let onOpen: () -> Void
    let onCopy: () -> Void
    let onInspect: () -> Void
    let onReconnect: () -> Void
    @StateObject private var feedback = TransientFeedbackController()

    var body: some View {
        let access = ResourceAccessPresentation(status: resource.status, hasBookmark: resource.securityScopedBookmarkData != nil)
        ZStack(alignment: .bottomTrailing) {
            Button(action: onSelect) {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: resource.targetType == .folder ? "folder" : "doc")
                        .font(.title3)
                        .frame(width: 24)
                        .foregroundStyle(resource.targetType == .folder ? Color.accentColor : Color.secondary)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(resource.displayName)
                            .font(.headline)
                            .lineLimit(1)
                            .help(resource.displayName)
                        Text(resource.displayPath)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .truncationMode(.middle)
                            .help(resource.displayPath)
                    }
                    Spacer(minLength: 0)
                }
                .padding(12)
                .padding(.bottom, 28)
                .frame(maxWidth: .infinity, minHeight: 110, alignment: .topLeading)
                .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.secondary.opacity(0.16)))
                .contentShape(RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)
            .simultaneousGesture(TapGesture(count: 2).onEnded { _ in
                if !access.requiresReconnect { onOpen() }
            })

            HStack(spacing: 5) {
                if access.requiresReconnect {
                    Button(action: onReconnect) {
                        Label("Reconnect", systemImage: "exclamationmark.triangle")
                            .font(.caption.weight(.medium)).lineLimit(1).foregroundStyle(.primary)
                    }
                    .buttonStyle(.borderless)
                    .help("\(access.label) · Reconnect \(resource.displayName)")
                    .accessibilityLabel("Reconnect \(resource.displayName)")
                    Spacer(minLength: 2)
                } else {
                    Button(action: onOpen) {
                        Image(systemName: "arrow.up.forward.app")
                    }
                    .buttonStyle(CardIconButtonStyle())
                    .help(resource.targetType == .folder ? "Open in Finder" : "Reveal in Finder")
                    .accessibilityLabel(resource.targetType == .folder ? "Open in Finder" : "Reveal in Finder")
                }
                Button {
                    onCopy()
                    showFeedback("Copied")
                } label: {
                    Image(systemName: "doc.on.doc")
                }
                .buttonStyle(CardIconButtonStyle())
                .help("Copy full path")
                .accessibilityLabel("Copy full path")
                Button(action: onInspect) {
                    Image(systemName: "info.circle")
                }
                .buttonStyle(CardIconButtonStyle())
                .help("Show details")
                .accessibilityLabel("Show details")
            }
            .padding(8)

            if let message = feedback.message {
                Text(message)
                    .font(.caption2.bold())
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(Color.accentColor.opacity(0.92))
                    .foregroundStyle(.white)
                    .clipShape(Capsule())
                    .padding(.bottom, 36)
                    .padding(.trailing, 8)
                    .transition(reduceMotion ? .identity : .opacity.combined(with: .scale))
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: feedback.message)
        .onDisappear { feedback.cancel() }
        .contextMenu {
            if access.requiresReconnect {
                Button("Reconnect…", action: onReconnect)
            } else {
                Button(resource.targetType == .folder ? "Open in Finder" : "Reveal in Finder", action: onOpen)
            }
            Button("Copy Full Path") {
                onCopy()
                showFeedback("Copied")
            }
            Button("Details", action: onInspect)
        }
    }

    private func showFeedback(_ text: String) {
        feedback.show(text)
    }
}

private struct DashboardSection<Content: View>: View {
    let title: String
    let actionTitle: String
    var systemImage = "chevron.right"
    let action: (() -> Void)?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(title).font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
                Spacer()
                if let action {
                    Button(action: action) {
                        HStack(spacing: 4) {
                            Text(actionTitle)
                            Image(systemName: systemImage)
                                .font(.caption.bold())
                        }
                        .foregroundStyle(Color.accentColor)
                    }
                    .buttonStyle(.borderless)
                }
            }
            content
        }
    }
}

enum HomeGridLayout {
    static func columns(count: Int, width: CGFloat, minimum: CGFloat) -> Int {
        guard width.isFinite, minimum.isFinite, minimum > 0, count > 1 else { return 1 }
        let capacity = Int(max(1, min(4, (width + 12) / (minimum + 12))))
        let columns = min(capacity, count)
        return columns == 3 && count == 4 ? 2 : columns
    }
}

private struct CardGrid<Content: View>: View {
    let count: Int
    let width: CGFloat
    var minimum: CGFloat = 232
    @ViewBuilder var content: Content

    var body: some View {
        let columns = HomeGridLayout.columns(count: count, width: width, minimum: minimum)
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: columns), spacing: 12) {
            content
        }
    }
}

struct DashboardEmptyState: View {
    let title: String
    let systemImage: String
    let actionTitle: String
    let action: () -> Void
    var prominent = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .frame(width: 20)
                .foregroundStyle(.secondary)
            Text(title).foregroundStyle(.secondary)
            Spacer(minLength: 8)
            if prominent {
                Button(actionTitle, action: action).buttonStyle(.borderedProminent)
            } else {
                Button(actionTitle, action: action)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.secondary.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .contain)
    }
}

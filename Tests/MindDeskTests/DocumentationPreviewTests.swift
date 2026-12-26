import AppKit
import MindDeskCore
import SwiftData
import SwiftUI
import XCTest
@testable import MindDesk

/// Opt-in documentation renderer. Only synthetic in-memory data is used.
@MainActor
final class DocumentationPreviewTests: XCTestCase {
    func testRenderDocumentationPreviews() async throws {
        guard let directory = ProcessInfo.processInfo.environment["MINDDESK_DOCUMENTATION_PREVIEWS"] else {
            throw XCTSkip("Opt-in documentation images")
        }
        let output = URL(fileURLWithPath: directory, isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let container = try ModelContainer(
            for: WorkspaceModel.self, ResourcePinModel.self, SnippetModel.self,
            WorkspaceTodoModel.self, WorkspaceTodoGroupModel.self,
            CanvasModel.self, CanvasNodeModel.self, CanvasEdgeModel.self, FinderAliasRecordModel.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = container.mainContext
        let workspace = WorkspaceModel(id: "demo-project", title: "Research project", details: "Compare two approaches and plan the next experiment.")
        let canvas = CanvasModel(id: "demo-canvas", workspaceId: workspace.id, title: "Research map", viewportX: 24, viewportY: 24, zoom: 1, animationsEnabled: false)
        context.insert(workspace); context.insert(canvas)
        let nodes = [
            CanvasNodeModel(id: "references", canvasId: canvas.id, title: "01 · Understand the problem", nodeType: .groupFrame, x: 30, y: 45, width: 700, height: 300, zIndex: -1),
            CanvasNodeModel(id: "question", canvasId: canvas.id, title: "Research question", body: "Which approach is easier to reproduce?\nCompare setup time and clarity of results.", nodeType: .note, x: 60, y: 105, width: 290, height: 170, parentNodeId: "references", accentColorRaw: "blue"),
            CanvasNodeModel(id: "reading", canvasId: canvas.id, title: "Reading notes", body: "Approach A: fewer preparation steps.\nApproach B: more control over the inputs.\nKeep the evaluation conditions identical.", nodeType: .note, x: 395, y: 105, width: 300, height: 190, parentNodeId: "references", accentColorRaw: "green"),
            CanvasNodeModel(id: "next", canvasId: canvas.id, title: "02 · Next experiment", nodeType: .groupFrame, x: 30, y: 410, width: 700, height: 290, zIndex: -1),
            CanvasNodeModel(id: "plan", canvasId: canvas.id, title: "Comparison plan", body: "1. Use the same input sample.\n2. Record setup and processing time.\n3. Save the result beside the notes.", nodeType: .note, x: 60, y: 470, width: 290, height: 185, parentNodeId: "next", accentColorRaw: "orange"),
            CanvasNodeModel(id: "decision", canvasId: canvas.id, title: "Decision to make", body: "Choose the approach with a repeatable workflow.\nWrite down the trade-offs before proceeding.", nodeType: .note, x: 395, y: 470, width: 300, height: 170, parentNodeId: "next", accentColorRaw: "purple")
        ]
        for node in nodes { context.insert(node) }
        let edge = CanvasEdgeModel(id: "demo-link", canvasId: canvas.id, sourceNodeId: "reading", targetNodeId: "plan", label: "test the comparison", animated: false)
        context.insert(edge)
        let groups = [
            WorkspaceTodoGroupModel(id: "todo-experiment", workspaceId: workspace.id, title: "Next experiment", sortIndex: 0),
            WorkspaceTodoGroupModel(id: "todo-reading", workspaceId: workspace.id, title: "Reading", sortIndex: 1)
        ]
        let todos = [
            WorkspaceTodoModel(id: "task1", workspaceId: workspace.id, groupId: groups[0].id, title: "Prepare the shared input sample", details: "Use the same conditions for both approaches.", isPinned: true, sortIndex: 0),
            WorkspaceTodoModel(id: "task2", workspaceId: workspace.id, groupId: groups[0].id, title: "Run the comparison and record timing", details: "Save results beside the comparison notes.", sortIndex: 1),
            WorkspaceTodoModel(id: "task3", workspaceId: workspace.id, groupId: groups[0].id, title: "Write down the trade-offs", details: "Compare repeatability and setup effort.", sortIndex: 2),
            WorkspaceTodoModel(id: "task4", workspaceId: workspace.id, groupId: groups[0].id, title: "Define the comparison question", isCompleted: true, sortIndex: 3)
        ]
        for group in groups { context.insert(group) }
        for todo in todos { context.insert(todo) }
        try context.save()
        let settingsName = "MindDesk.DocumentationPreview." + UUID().uuidString
        let settings = try XCTUnwrap(UserDefaults(suiteName: settingsName))
        defer { settings.removePersistentDomain(forName: settingsName) }
        let controller = WorkspaceWindowScopeController()
        let focus = controller.focus(workspaceID: workspace.id)
        guard case let .bound(scope) = controller.bind(.unique(canvasID: canvas.id), for: focus) else {
            return XCTFail("Demo canvas could not bind")
        }
        let canvasView = WorkspaceCanvasView(
            workspaceWindowScopeController: controller, canvasScope: scope,
            nodeOwnershipReader: .live(container: container), canvas: canvas,
            resources: [], allResources: [], workspaces: [workspace], snippets: [],
            todos: todos, todoGroups: groups, nodes: nodes, edges: [edge],
            openTodoPanelRequest: nil, onOpenTodoPanelRequestHandled: { _ in },
            onStatus: { _ in }, onInspect: { _ in }, onOpenWorkspace: { _ in }
        )
        try await render(canvasView.padding(24).modelContainer(container).defaultAppStorage(settings), size: CGSize(width: 1200, height: 840), to: output.appendingPathComponent("canvas.png"))
        if ProcessInfo.processInfo.environment["MINDDESK_CANVAS_ZOOM_PREVIEWS"] == "1" {
            for zoom in [0.175, 0.35, 0.7, 1.4] {
                canvas.zoom = zoom
                try await render(canvasView.padding(24).modelContainer(container).defaultAppStorage(settings),
                    size: CGSize(width: 1200, height: 840),
                    to: output.appendingPathComponent("canvas-zoom-\(zoom).png"))
            }
            canvas.zoom = 0.7
            try await render(canvasView.padding(24).modelContainer(container).defaultAppStorage(settings),
                size: CGSize(width: 800, height: 620), to: output.appendingPathComponent("canvas-compact.png"))
            try await render(canvasView.padding(24).modelContainer(container).defaultAppStorage(settings),
                size: CGSize(width: 1200, height: 840), to: output.appendingPathComponent("canvas-dark.png"), scheme: .dark)
            canvas.zoom = 1
        }
        let taskView = WorkspaceTodoBoardView(
            workspaceId: workspace.id, resources: [], todos: todos, groups: groups,
            isOpen: .constant(true), isDoneColumnOpen: .constant(true), onStatus: { _ in },
            expandedHeight: 360
        )
        try await render(taskView.padding(24).modelContainer(container).defaultAppStorage(settings), size: CGSize(width: 1180, height: 408), to: output.appendingPathComponent("tasks.png"))
        let selection = OrganizationSelection(canvas: canvas, nodes: nodes.filter { $0.nodeType == .note }, contextNodes: nodes, edges: [edge])
        try await render(OrganizationSheet(selection: selection, apply: { _, _ in }).modelContainer(container).defaultAppStorage(settings), size: CGSize(width: 860, height: 820), to: output.appendingPathComponent("organizer.png"))
        try await render(OrganizationSheet(selection: selection, apply: { _, _ in }).modelContainer(container).defaultAppStorage(settings), size: CGSize(width: 860, height: 820), to: output.appendingPathComponent("organizer-dark.png"), scheme: .dark)
        try await render(OrganizationWorkflowEditor(workflows: [], seed: .init(id: "demo", title: "Weekly research plan", intent: .extractTasks, scope: .neighbors, instructions: "Keep observations separate from assumptions. Do not invent deadlines."), save: { _ in }), size: CGSize(width: 760, height: 560), to: output.appendingPathComponent("workflows.png"))
        try await render(QuickNoteCaptureSheet(save: { _, _ in }), size: CGSize(width: 560, height: 460), to: output.appendingPathComponent("quick-note.png"))
        if ProcessInfo.processInfo.environment["MINDDESK_POLISH_PREVIEWS"] == "1" {
            try await render(taskView.padding(20).modelContainer(container).defaultAppStorage(settings),
                size: CGSize(width: 700, height: 408), to: output.appendingPathComponent("tasks-compact.png"))
            let collapsedTaskView = WorkspaceTodoBoardView(workspaceId: workspace.id, resources: [], todos: todos, groups: groups,
                isOpen: .constant(false), isDoneColumnOpen: .constant(true), onStatus: { _ in })
            try await render(collapsedTaskView.padding(20).modelContainer(container).defaultAppStorage(settings),
                size: CGSize(width: 560, height: 90), to: output.appendingPathComponent("tasks-collapsed.png"))
            let shortTaskView = WorkspaceTodoBoardView(workspaceId: workspace.id, resources: [], todos: todos, groups: groups,
                isOpen: .constant(true), isDoneColumnOpen: .constant(true), onStatus: { _ in }, expandedHeight: 180)
            try await render(shortTaskView.padding(20).modelContainer(container).defaultAppStorage(settings),
                size: CGSize(width: 700, height: 220), to: output.appendingPathComponent("tasks-short-panel.png"))
            try await render(taskView.padding(24).modelContainer(container).defaultAppStorage(settings),
                size: CGSize(width: 1180, height: 408), to: output.appendingPathComponent("tasks-dark.png"), scheme: .dark)
            let resources = [
                ResourcePinModel(id: "demo-resource-folder", title: "Shared experiment references and source material", targetType: .folder,
                    displayPath: "/Demo/Research project/Shared experiment references and source material", lastResolvedPath: "/Demo/References", securityScopedBookmarkData: Data([0]), scope: .global),
                ResourcePinModel(id: "demo-resource-file", title: "Comparison notes", targetType: .file,
                    displayPath: "/Demo/Research project/Comparison notes and reproducibility checklist.pdf", lastResolvedPath: "/Demo/Comparison.pdf", scope: .global,
                    originalName: "Comparison notes and reproducibility checklist.pdf", status: .unavailable)
            ]
            for resource in resources { context.insert(resource) }
            let usages = [ResourceWorkspaceUsage(id: "a", title: "Research project"),
                          ResourceWorkspaceUsage(id: "b", title: "Long-running comparison study"),
                          ResourceWorkspaceUsage(id: "c", title: "Writing and publication")]
            let resourceView = ResourceListView(title: "Resources", resources: resources, knownResources: resources,
                scope: .global, workspaceId: nil, targetFilter: nil, pinImported: false,
                onSelect: { _ in }, onStatus: { _ in }, onInspect: { _ in }, onRemove: { _ in },
                workspaceUsageByResourceID: Dictionary(uniqueKeysWithValues: resources.map { ($0.id, usages) }),
                onSelectWorkspace: { _ in })
            for width in [360.0, 650.0, 1150.0] {
                try await render(resourceView.padding(24).modelContainer(container),
                    size: CGSize(width: width, height: 460), to: output.appendingPathComponent("resources-\(Int(width)).png"))
            }
            try await render(resourceView.padding(24).modelContainer(container),
                size: CGSize(width: 650, height: 460), to: output.appendingPathComponent("resources-dark.png"), scheme: .dark)
            let unavailableResource = ResourcePreviewView(resource: resources[1], onStatus: { _ in }, onInspect: { _ in }, onRemove: { _ in })
            try await render(unavailableResource.modelContainer(container), size: CGSize(width: 800, height: 600),
                to: output.appendingPathComponent("resource-reconnect.png"))
            let demoSnippets = [
                SnippetModel(id: "s-1", workspaceId: workspace.id, title: "Compare two methods", kind: .prompt,
                             body: "List shared assumptions and highlight differences in setup.", scope: .workspace),
                SnippetModel(id: "s-2", workspaceId: workspace.id, title: "Summarize the findings", kind: .prompt,
                             body: "Separate results from interpretation. Include open questions.", scope: .workspace)
            ]
            for snippet in demoSnippets { context.insert(snippet) }
            todos[0].linkedResourceId = resources[1].id
            todos[1].dueAt = Date().addingTimeInterval(36_000)
            try context.save()
            let briefs = WorkspaceReentryBriefMapper.briefsByWorkspaceID(
                workspaces: [workspace], resources: resources, snippets: demoSnippets, todos: todos,
                canvases: [canvas], nodes: nodes, edges: [edge], now: Date()
            )
            let homeView = HomeView(workspaces: [workspace], workspaceBriefsByID: briefs, resources: resources, snippets: demoSnippets,
                onSelectWorkspace: { _ in }, onSelectResource: { _ in }, onOpenResource: { _ in },
                onCopyResourcePath: { _ in }, onInspectResource: { _ in }, onCopySnippet: { _ in },
                onEditSnippet: { _ in }, onDeleteSnippet: { _ in }, onInspectSnippet: { _ in })
            try await render(homeView.modelContainer(container), size: CGSize(width: 800, height: 650),
                to: output.appendingPathComponent("home.png"))
            try await render(homeView.modelContainer(container), size: CGSize(width: 800, height: 650),
                to: output.appendingPathComponent("home-dark.png"), scheme: .dark)
            try await render(homeView.modelContainer(container), size: CGSize(width: 480, height: 710),
                to: output.appendingPathComponent("home-compact.png"))
            let records: [QuickOpenRecord] = [
                .init(id: "w", kind: .workspace, title: workspace.title, subtitle: workspace.details, location: "Workspace"),
                .init(id: "r1", kind: .resource, title: resources[0].displayName,
                      subtitle: resources[0].displayPath, location: "Global Library"),
                .init(id: "r2", kind: .resource, title: resources[1].displayName,
                      subtitle: resources[1].displayPath, location: workspace.title),
                .init(id: "s1", kind: .snippet, title: demoSnippets[0].title, subtitle: "", location: workspace.title),
                .init(id: "s2", kind: .snippet, title: demoSnippets[1].title, subtitle: "", location: workspace.title),
                .init(id: "web", kind: .webCard, title: "Field guide", subtitle: "https://example.org/guide",
                      location: "Canvas: Research project / Research map")
            ]
            for scheme in [ColorScheme.light, .dark] {
                let suffix = scheme == .dark ? "-dark" : ""
                try await render(QuickOpenPanel(records: records, onOpen: { _ in }),
                    size: CGSize(width: 620, height: 490), to: output.appendingPathComponent("quick-open\(suffix).png"), scheme: scheme)
            }
            try await render(WorkspaceRenameSheet(suggestedTitle: "New Workspace", create: { _ in }),
                size: CGSize(width: 460, height: 220), to: output.appendingPathComponent("new-workspace.png"))
            let inspector = InspectorView(selection: .snippet("s-2"), resources: resources,
                snippets: demoSnippets, onClose: {}, onCopyResourcePath: { _ in },
                onCopySnippet: { _ in }, onEditSnippet: { _ in })
            try await render(inspector.modelContainer(container), size: CGSize(width: 300, height: 400),
                             to: output.appendingPathComponent("inspector.png"))
            let emptyHome = HomeView(workspaces: [], workspaceBriefsByID: [:], resources: [], snippets: [],
                onSelectWorkspace: { _ in }, onSelectResource: { _ in }, onOpenResource: { _ in },
                onCopyResourcePath: { _ in }, onInspectResource: { _ in }, onCopySnippet: { _ in },
                onEditSnippet: { _ in }, onDeleteSnippet: { _ in }, onInspectSnippet: { _ in })
            try await render(emptyHome.modelContainer(container), size: CGSize(width: 800, height: 650),
                to: output.appendingPathComponent("home-empty.png"))
            for pane in AppSettingsPaneSelection.allCases {
                settings.set(pane.rawValue, forKey: AppSettingsPaneSelectionDescriptor.preferenceKey)
                // Settings native toolbar tabs are only installed by a Settings scene.
                // Snapshot the actual pane content without emulating a standalone TabView.
                try await render(settingsPane(pane).padding(20).defaultAppStorage(settings), size: CGSize(width: 720, height: 540),
                    to: output.appendingPathComponent("settings-\(pane.rawValue).png"))
            }
            settings.set(AppWorkspaceOpenDestination.overview.rawValue, forKey: AppPreferenceKeys.workspaceOpenDestination)
            let workspaceView = WorkspaceDetailView(workspaceWindowScopeController: controller, workspace: workspace,
                canvasNodeTarget: nil, workspaces: [workspace], resources: resources,
                snippets: demoSnippets, todos: todos, todoGroups: groups, canvases: [canvas],
                onStatus: { _ in }, onInspect: { _ in }, onCanvasTabActiveChange: { _ in },
                onRenameWorkspace: { _ in }, onDeleteWorkspace: { _ in }, onToggleWorkspacePinned: { _ in },
                onRemoveResource: { _ in }, onEditSnippet: { _ in }, onDeleteSnippet: { _ in },
                onSelectWorkspace: { _ in }, onRetryPrimaryCanvas: {},
                onPreviewResource: { _ in }, onCopySnippet: { _ in })
            try await render(workspaceView.modelContainer(container).defaultAppStorage(settings),
                size: CGSize(width: 900, height: 650), to: output.appendingPathComponent("workspace-overview.png"))
            try await render(workspaceView.modelContainer(container).defaultAppStorage(settings),
                size: CGSize(width: 620, height: 650), to: output.appendingPathComponent("workspace-overview-compact.png"))
            try await render(workspaceView.modelContainer(container).defaultAppStorage(settings),
                size: CGSize(width: 900, height: 650), to: output.appendingPathComponent("workspace-overview-dark.png"), scheme: .dark)
            try await render(SnippetEditor(initialKind: .command, scope: .global, workspaceId: nil, resources: resources, onSave: { _ in }),
                size: CGSize(width: 560, height: 590), to: output.appendingPathComponent("snippet-editor.png"))
            let command = SnippetModel(id: "demo-command", title: "Run a reproducible comparison", kind: .command,
                body: "python compare.py --config demo.json", details: "Shared comparison command", scope: .global)
            context.insert(command)
            let globalLibrary = GlobalLibraryView(
                title: "Global Library", resources: resources, knownResources: resources,
                workspaces: [workspace], canvases: [canvas], nodes: nodes, snippets: demoSnippets + [command],
                todos: todos, onSelectResource: { _ in }, onStatus: { _ in }, onInspect: { _ in },
                onRemove: { _ in }, onEditSnippet: { _ in }, onDeleteSnippet: { _ in }, onSelectWorkspace: { _ in }
            )
            for width in [400.0, 940.0] {
                try await render(globalLibrary.modelContainer(container).defaultAppStorage(settings),
                    size: CGSize(width: width, height: 840), to: output.appendingPathComponent("library-\(Int(width)).png"))
            }
            try await render(workspaceView.modelContainer(container).defaultAppStorage(settings).controlSize(.large),
                size: CGSize(width: 390, height: 580), to: output.appendingPathComponent("workspace-inspector.png"))
            try await render(WorkspaceTodoDetailView(todo: WorkspaceTodoModel(workspaceId: workspace.id, title: ""),
                resources: resources, isNew: true, onSave: {}).modelContainer(container),
                size: CGSize(width: 520, height: 400), to: output.appendingPathComponent("new-task.png"))
            try await render(CommandReviewSheet(request: .init(snippet: command, workingDirectory: "/Demo", action: .run),
                confirm: {}), size: CGSize(width: 540, height: 310), to: output.appendingPathComponent("command-review.png"))
            let proposed = WorkweftCanvasDocument(nodes: [
                .init(id: "frame", kind: "group", x: 0, y: 0, width: 750, height: 340, title: "Next experiment"),
                .init(id: "note", kind: "note", x: 32, y: 75, width: 285, height: 216, parentID: "frame", title: "Shared setup"),
                .init(id: "task:compare", kind: "task", refID: "compare", x: 423, y: 75, width: 285, height: 216, parentID: "frame")
            ], edges: [.init(id: "link", source: "note", target: "task:compare")])
            try await render(WorkweftProposedLayout(document: proposed, references: [
                .init(kind: "task", refID: "compare", title: "Compare the results")
            ], pending: 0), size: CGSize(width: 600, height: 420), to: output.appendingPathComponent("bridge-layout.png"))
            try await render(HelpBrowser(searchText: .constant("canvas"), selectedTopicID: .constant("canvas-performance")).padding(16),
                size: CGSize(width: 660, height: 560), to: output.appendingPathComponent("help-canvas.png"), scheme: .dark)
            for width in [360.0, 580.0] {
                let library = SnippetLibraryView(snippets: demoSnippets + [command], resources: resources, scope: nil,
                    workspaceId: nil, onStatus: { _ in }, onInspect: { _ in }, onEdit: { _ in }, onDelete: { _ in })
                try await render(library.padding(16).modelContainer(container).defaultAppStorage(settings),
                    size: CGSize(width: width, height: 560), to: output.appendingPathComponent("snippets-\(Int(width)).png"))
            }
            let moreTasks = (0..<24).map { index in WorkspaceTodoModel(
                id: "reading-\(index)", workspaceId: workspace.id, groupId: groups[1].id, title: "Review study \(index)",
                details: "Check the results before recording the conclusion.", sortIndex: index
            ) }
            for item in moreTasks { context.insert(item) }
            let targeting = WorkspaceTodoBoardView(workspaceId: workspace.id, resources: resources,
                todos: todos + moreTasks, groups: groups, isOpen: .constant(true), isDoneColumnOpen: .constant(true),
                onStatus: { _ in }, presentation: .fullHeightTab, initialTaskID: moreTasks[18].id)
            try await render(targeting.padding(20).modelContainer(container).defaultAppStorage(settings),
                size: CGSize(width: 820, height: 500), to: output.appendingPathComponent("tasks-target.png"))
            let commandCard = SnippetActionCard(snippet: command, isExpanded: false, compact: true,
                onToggleExpanded: {}, onCopy: {}, onEdit: {}, onDelete: {}, onInspect: {},
                onOpenTerminal: {}, onRun: {})
            for width in [244.0, 304.0] {
                try await render(commandCard.padding(12).modelContainer(container),
                    size: CGSize(width: width, height: 210), to: output.appendingPathComponent("command-card-\(Int(width - 24)).png"))
            }
            try await render(commandCard.padding(12).modelContainer(container),
                size: CGSize(width: 244, height: 210), to: output.appendingPathComponent("command-card-dark.png"), scheme: .dark)
            let listCommandCard = SnippetActionCard(snippet: command, isExpanded: false,
                onToggleExpanded: {}, onCopy: {}, onEdit: {}, onDelete: {}, onInspect: {},
                onOpenTerminal: {}, onRun: {})
            try await render(listCommandCard.padding(12).modelContainer(container),
                size: CGSize(width: 364, height: 180), to: output.appendingPathComponent("command-list-narrow.png"))
            try await render(shortTaskView.padding(20).modelContainer(container).defaultAppStorage(settings),
                size: CGSize(width: 520, height: 220), to: output.appendingPathComponent("tasks-inspector-width.png"))
        }
    }

    @ViewBuilder
    private func settingsPane(_ pane: AppSettingsPaneSelection) -> some View {
        switch pane {
        case .general: GeneralSettingsPane()
        case .appearance: AppearanceSettingsPane()
        case .canvas: CanvasSettingsPane()
        case .tasks: WorkspaceTaskSettingsPane()
        case .data: DataSettingsPane()
        case .help: HelpBrowser(searchText: .constant(""), selectedTopicID: .constant(MindDeskHelpCenterWindow.defaultTopicID))
        }
    }

    private func render<V: View>(_ view: V, size: CGSize, to url: URL, scheme: ColorScheme = .light) async throws {
        let host = NSHostingView(rootView: view
            .frame(width: size.width, height: size.height)
            .background(Color(nsColor: .windowBackgroundColor))
            .environment(\.controlActiveState, .active)
            .environment(\.colorScheme, scheme).preferredColorScheme(scheme))
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        host.setFrameSize(size)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(500))
        host.layoutSubtreeIfNeeded()
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        let data = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        try data.write(to: url)
        XCTAssertGreaterThanOrEqual(bitmap.pixelsWide, Int(size.width))
        XCTAssertGreaterThanOrEqual(bitmap.pixelsHigh, Int(size.height))
        var sampledColors = Set<String>()
        for y in stride(from: 0, to: bitmap.pixelsHigh, by: max(1, bitmap.pixelsHigh / 40)) {
            for x in stride(from: 0, to: bitmap.pixelsWide, by: max(1, bitmap.pixelsWide / 40)) {
                guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else { continue }
                sampledColors.insert("\(Int(color.redComponent * 255)),\(Int(color.greenComponent * 255)),\(Int(color.blueComponent * 255))")
            }
        }
        XCTAssertGreaterThan(sampledColors.count, 4, "Preview should contain rendered content: \(url.lastPathComponent)")
        window.close()
    }
}

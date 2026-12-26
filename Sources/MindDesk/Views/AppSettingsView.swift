import AppKit
import MindDeskCore
import SwiftUI

struct AppSettingsView: View {
    nonisolated static let resetAllSettingsButtonTitle = AppSettingsResetDescriptor.settingsPaneButtonTitle
    nonisolated static let resetAllSettingsHelpText = AppSettingsResetDescriptor.settingsPaneHelpText
    nonisolated static let resetAllSettingsAlertTitle = AppSettingsResetDescriptor.alertTitle
    nonisolated static let resetAllSettingsAlertInformativeText = AppSettingsResetDescriptor.alertInformativeText
    nonisolated static let resetAllSettingsConfirmButtonTitle = AppSettingsResetDescriptor.confirmButtonTitle
    nonisolated static let resetAllSettingsCancelButtonTitle = AppSettingsResetDescriptor.cancelButtonTitle
    nonisolated static let portableJSONHelpText = ImportExportService.manifestExportOptionsHelpText
    nonisolated static let canvasScrollZoomDirectionTitle = CanvasScrollZoomDirectionSettingsDescriptor.title
    nonisolated static let canvasScrollZoomDirectionHelpText = CanvasScrollZoomDirectionSettingsDescriptor.helpText
    nonisolated static let canvasAnimationFrameRateTitle = CanvasAnimationFrameRateSettingsDescriptor.title
    nonisolated static let canvasAnimationFrameRateHelpText = CanvasAnimationFrameRateSettingsDescriptor.helpText
    nonisolated static let canvasZoomCommitCadenceTitle = CanvasZoomCommitCadenceSettingsDescriptor.title
    nonisolated static let canvasZoomCommitCadenceHelpText = CanvasZoomCommitCadenceSettingsDescriptor.helpText
    @AppStorage(AppSettingsPaneSelectionDescriptor.preferenceKey) private var selectedPaneRaw = AppSettingsPaneSelectionDescriptor.defaultRawValue

    var body: some View {
        TabView(selection: selectedPaneSelection) {
            GeneralSettingsPane()
                .tabItem {
                    Label("General", systemImage: "gearshape")
                }
                .tag(AppSettingsPaneSelection.general.rawValue)
            AppearanceSettingsPane()
                .tabItem {
                    Label("Appearance", systemImage: "textformat.size")
                }
                .tag(AppSettingsPaneSelection.appearance.rawValue)
            CanvasSettingsPane()
                .tabItem {
                    Label("Canvas", systemImage: "point.3.connected.trianglepath.dotted")
                }
                .tag(AppSettingsPaneSelection.canvas.rawValue)
            WorkspaceTaskSettingsPane()
                .tabItem {
                    Label("Tasks", systemImage: "checklist")
                }
                .tag(AppSettingsPaneSelection.tasks.rawValue)
            DataSettingsPane()
                .tabItem {
                    Label("Data", systemImage: "externaldrive")
                }
                .tag(AppSettingsPaneSelection.data.rawValue)
            MindDeskHelpCenterView()
                .tabItem {
                    Label("Help", systemImage: "questionmark.circle")
                }
                .tag(AppSettingsPaneSelection.help.rawValue)
        }
        .padding(20)
        .frame(minWidth: 620, idealWidth: 720, minHeight: 560, idealHeight: 640)
        .onAppear {
            selectedPaneRaw = AppSettingsPaneSelection.resolved(selectedPaneRaw).rawValue
        }
    }

    private var selectedPaneSelection: Binding<String> {
        Binding(
            get: { AppSettingsPaneSelection.resolved(selectedPaneRaw).rawValue },
            set: { selectedPaneRaw = AppSettingsPaneSelection.resolved($0).rawValue }
        )
    }
}

struct GeneralSettingsPane: View {
    @AppStorage(AppPreferenceKeys.startupDestination) private var startupDestinationRaw = AppPreferenceDefaults.startupDestination
    @AppStorage(AppPreferenceKeys.workspaceOpenDestination) private var workspaceOpenDestinationRaw = AppPreferenceDefaults.workspaceOpenDestination

    var body: some View {
        SettingsForm {
            Section {
                HStack {
                    Picker("Open MindDesk To", selection: startupDestinationSelection) {
                        ForEach(AppStartupDestination.allCases) { destination in
                            Text(destination.settingsTitle)
                                .tag(destination.rawValue)
                        }
                    }
                    SettingsHelpText("Most Recent Workspace opens the latest opened or updated workspace, or Home when there are no workspaces.", subject: "startup destination")
                }

                HStack {
                    Picker("Open Workspaces To", selection: workspaceOpenDestinationSelection) {
                        ForEach(AppWorkspaceOpenDestination.allCases) { destination in
                            Text(destination.settingsTitle)
                                .tag(destination.rawValue)
                        }
                    }
                    SettingsHelpText("Choose the first tab when opening a workspace.", subject: "workspace destination")
                }
            } header: {
                Text("Launch")
            }

            Section {
                SettingsInfoRow(
                    title: "Language",
                    value: "English",
                    description: "The interface is in English. Dates and numbers use your Mac’s regional settings."
                )
            } header: {
                Text("Language & Region")
            }

            Section {
                HStack {
                    Button(AppSettingsView.resetAllSettingsButtonTitle) {
                        resetAllSettings()
                    }
                    SettingsHelpText(AppSettingsView.resetAllSettingsHelpText, subject: "resetting settings")
                }
            } header: {
                Text("Reset")
            }
        }
        .onAppear {
            startupDestinationRaw = AppStartupDestination.resolved(startupDestinationRaw).rawValue
            workspaceOpenDestinationRaw = AppWorkspaceOpenDestination.resolved(workspaceOpenDestinationRaw).rawValue
        }
    }

    private var startupDestinationSelection: Binding<String> {
        Binding(
            get: { AppStartupDestination.resolved(startupDestinationRaw).rawValue },
            set: { startupDestinationRaw = AppStartupDestination.resolved($0).rawValue }
        )
    }

    private var workspaceOpenDestinationSelection: Binding<String> {
        Binding(
            get: { AppWorkspaceOpenDestination.resolved(workspaceOpenDestinationRaw).rawValue },
            set: { workspaceOpenDestinationRaw = AppWorkspaceOpenDestination.resolved($0).rawValue }
        )
    }

    private func resetAllSettings() {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = AppSettingsView.resetAllSettingsAlertTitle
        alert.informativeText = AppSettingsView.resetAllSettingsAlertInformativeText
        alert.addButton(withTitle: AppSettingsView.resetAllSettingsConfirmButtonTitle)
        alert.addButton(withTitle: AppSettingsView.resetAllSettingsCancelButtonTitle)

        AppSettingsResetFlow.resetAllSettings { _ in
            alert.runModal() == .alertFirstButtonReturn
        }
    }
}

struct AppearanceSettingsPane: View {
    @AppStorage(AppPreferenceKeys.appearanceMode) private var appearanceModeRaw = AppPreferenceDefaults.appearanceMode
    @AppStorage(AppPreferenceKeys.interfaceTextScale) private var interfaceTextScaleRaw = AppPreferenceDefaults.interfaceTextScale
    @AppStorage(AppPreferenceKeys.interfaceDensity) private var interfaceDensityRaw = AppPreferenceDefaults.interfaceDensity

    var body: some View {
        SettingsForm {
            Section {
                Picker("Appearance", selection: appearanceSelection) {
                    ForEach(AppAppearanceMode.allCases) { mode in
                        Text(mode.settingsTitle)
                            .tag(mode.rawValue)
                    }
                }
                .pickerStyle(.segmented)

                Picker("Text Scale", selection: textScaleSelection) {
                    ForEach(AppInterfaceTextScale.allCases) { scale in
                        Text(scale.settingsTitle)
                            .tag(scale.rawValue)
                    }
                }

                Picker("Control Density", selection: densitySelection) {
                    ForEach(AppInterfaceDensity.allCases) { density in
                        Text(density.settingsTitle)
                            .tag(density.rawValue)
                    }
                }

            } header: {
                Text("Interface")
            }
        }
        .onAppear {
            appearanceModeRaw = AppAppearanceMode.resolved(appearanceModeRaw).rawValue
            interfaceTextScaleRaw = AppInterfaceTextScale.resolved(interfaceTextScaleRaw).rawValue
            interfaceDensityRaw = AppInterfaceDensity.resolved(interfaceDensityRaw).rawValue
        }
    }

    private var appearanceSelection: Binding<String> {
        Binding(
            get: { AppAppearanceMode.resolved(appearanceModeRaw).rawValue },
            set: { appearanceModeRaw = AppAppearanceMode.resolved($0).rawValue }
        )
    }

    private var textScaleSelection: Binding<String> {
        Binding(
            get: { AppInterfaceTextScale.resolved(interfaceTextScaleRaw).rawValue },
            set: { interfaceTextScaleRaw = AppInterfaceTextScale.resolved($0).rawValue }
        )
    }

    private var densitySelection: Binding<String> {
        Binding(
            get: { AppInterfaceDensity.resolved(interfaceDensityRaw).rawValue },
            set: { interfaceDensityRaw = AppInterfaceDensity.resolved($0).rawValue }
        )
    }
}

struct CanvasSettingsPane: View {
    @AppStorage(CanvasScrollZoomDirectionSettingsDescriptor.preferenceKey) private var scrollZoomDirectionRaw = AppPreferenceDefaults.canvasScrollZoomDirection
    @AppStorage(AppPreferenceKeys.canvasDefaultZoomPercent) private var canvasDefaultZoomPercent = AppPreferenceDefaults.canvasDefaultZoomPercent
    @AppStorage(AppPreferenceKeys.canvasConnectSingleShot) private var canvasConnectSingleShot = AppPreferenceDefaults.canvasConnectSingleShot
    @AppStorage(CanvasAnimationFrameRateSettingsDescriptor.preferenceKey) private var canvasAnimationFrameRateRaw = AppPreferenceDefaults.canvasAnimationFrameRate
    @AppStorage(CanvasZoomCommitCadenceSettingsDescriptor.preferenceKey) private var canvasZoomCommitCadenceRaw = AppPreferenceDefaults.canvasZoomCommitCadence

    var body: some View {
        SettingsForm {
            Section {
                HStack(alignment: .top) {
                    Picker(AppSettingsView.canvasScrollZoomDirectionTitle, selection: scrollZoomDirectionSelection) {
                        ForEach(CanvasScrollZoomDirection.allCases) { direction in
                            Text(direction.title)
                                .tag(direction.rawValue)
                        }
                    }
                    .pickerStyle(.radioGroup)
                    SettingsHelpText(AppSettingsView.canvasScrollZoomDirectionHelpText, subject: "scroll zoom direction")
                }

                HStack {
                    Stepper(value: $canvasDefaultZoomPercent, in: 35...500, step: 25) {
                        Text("Canvas 100% Baseline: \(Int(canvasDefaultZoomPercent.rounded()))%")
                    }
                    SettingsHelpText("This actual zoom is shown as 100% in Canvas. It also sets the initial zoom and affects density-aware rendering.", subject: "canvas baseline")
                }

                HStack {
                    Toggle("Single-use Connect", isOn: $canvasConnectSingleShot)
                    SettingsHelpText("Return to Select after creating one link. Turn this off to keep building links.", subject: "single-use Connect")
                }

                HStack {
                    Picker(AppSettingsView.canvasAnimationFrameRateTitle, selection: animationFrameRateSelection) {
                        ForEach(CanvasAnimationFrameRate.allCases) { frameRate in
                            Text(frameRate.settingsTitle)
                                .tag(frameRate.rawValue)
                        }
                    }
                    .pickerStyle(.segmented)
                    SettingsHelpText(AppSettingsView.canvasAnimationFrameRateHelpText, subject: "animation smoothness")
                }

                HStack {
                    Picker(AppSettingsView.canvasZoomCommitCadenceTitle, selection: zoomCommitCadenceSelection) {
                        ForEach(CanvasZoomCommitCadence.allCases) { cadence in
                            Text(cadence.settingsTitle)
                                .tag(cadence.rawValue)
                        }
                    }
                    .pickerStyle(.segmented)
                    SettingsHelpText(AppSettingsView.canvasZoomCommitCadenceHelpText, subject: "zoom save timing")
                }
            } header: {
                Text("Canvas Interaction")
            }
        }
        .onAppear {
            scrollZoomDirectionRaw = CanvasScrollZoomDirection.resolved(scrollZoomDirectionRaw).rawValue
            canvasAnimationFrameRateRaw = CanvasAnimationFrameRate.resolved(canvasAnimationFrameRateRaw).rawValue
            canvasZoomCommitCadenceRaw = CanvasZoomCommitCadence.resolved(canvasZoomCommitCadenceRaw).rawValue
            canvasDefaultZoomPercent = canvasDefaultZoomPercent.isFinite
                ? min(max(canvasDefaultZoomPercent, 35), 500)
                : AppPreferenceDefaults.canvasDefaultZoomPercent
        }
    }

    private var scrollZoomDirectionSelection: Binding<String> {
        Binding(
            get: { CanvasScrollZoomDirection.resolved(scrollZoomDirectionRaw).rawValue },
            set: { scrollZoomDirectionRaw = CanvasScrollZoomDirection.resolved($0).rawValue }
        )
    }

    private var animationFrameRateSelection: Binding<String> {
        Binding(
            get: { CanvasAnimationFrameRate.resolved(canvasAnimationFrameRateRaw).rawValue },
            set: { canvasAnimationFrameRateRaw = CanvasAnimationFrameRate.resolved($0).rawValue }
        )
    }

    private var zoomCommitCadenceSelection: Binding<String> {
        Binding(
            get: { CanvasZoomCommitCadence.resolved(canvasZoomCommitCadenceRaw).rawValue },
            set: { canvasZoomCommitCadenceRaw = CanvasZoomCommitCadence.resolved($0).rawValue }
        )
    }
}

struct WorkspaceTaskSettingsPane: View {
    @AppStorage(AppPreferenceKeys.workspaceCanvasTodoPanelDefaultOpen) private var workspaceCanvasTodoPanelDefaultOpen = AppPreferenceDefaults.workspaceCanvasTodoPanelDefaultOpen
    @AppStorage(AppPreferenceKeys.workspaceCanvasTodoDoneColumnDefaultOpen) private var workspaceCanvasTodoDoneColumnDefaultOpen = AppPreferenceDefaults.workspaceCanvasTodoDoneColumnDefaultOpen

    var body: some View {
        SettingsForm {
            Section {
                Toggle("Open Task Panel By Default", isOn: $workspaceCanvasTodoPanelDefaultOpen)
                Toggle("Show Done Column By Default", isOn: $workspaceCanvasTodoDoneColumnDefaultOpen)

            } header: {
                Text("Task Defaults")
            }
        }
    }
}

struct DataSettingsPane: View {
    @AppStorage(AppPreferenceKeys.manifestExportScope) private var manifestExportScopeRaw = AppPreferenceDefaults.manifestExportScope
    @AppStorage(AppPreferenceKeys.manifestExportIncludesUsageDates) private var manifestExportIncludesUsageDates = AppPreferenceDefaults.manifestExportIncludesUsageDates

    private let layout = (try? PersistentStoreBootstrap.resolvedLayout()) ?? MindDeskStoreLayout(
        applicationSupportDirectory: URL(fileURLWithPath: NSHomeDirectory())
            .appendingPathComponent("Library/Application Support", isDirectory: true)
    )

    var body: some View {
        SettingsForm {
            Section {
                HStack {
                    Picker("Default Export Preset", selection: exportScopeSelection) {
                        ForEach(ManifestExportScope.allCases) { scope in
                            Text(scope.settingsTitle)
                                .tag(scope.rawValue)
                        }
                    }
                    SettingsHelpText("The Export command confirms these options before writing. Complete Workspace Map is the only backup-style JSON export; \(AppSettingsView.portableJSONHelpText)", subject: "JSON export")
                }

                Toggle("Include usage dates in JSON export", isOn: $manifestExportIncludesUsageDates)
                    .help("Usage dates include activity such as last opened or last run.")
            } header: {
                Text("Portable JSON")
            }

            Section {
                SettingsPathRow(title: "Store", url: layout.storeDirectory)
                SettingsPathRow(title: "Raw Backups", url: layout.backupDirectory)
                SettingsPathRow(title: "Quarantine", url: layout.quarantineDirectory)

            } header: {
                HStack {
                    Text("Local Storage")
                    SettingsHelpText("Raw SQLite backups are local recovery data, not shareable project exports. They may include private paths, snippets, notes, aliases, and bookmark blobs.", subject: "raw backups")
                }
            }

            Section {
                SettingsInfoRow(title: "Raw backup retention", value: "\(MindDeskStoreLayout.backupRetentionCount) newest folders", description: "Older raw backup folders are pruned after successful startup or migration backup housekeeping.")
                SettingsInfoRow(title: "Startup backup throttle", value: "30 minutes", description: "MindDesk avoids copying the raw store on every launch.")
            } header: {
                Text("Safety Policy")
            }
        }
        .onAppear {
            manifestExportScopeRaw = ManifestExportScope.resolved(manifestExportScopeRaw).rawValue
        }
    }

    private var exportScopeSelection: Binding<String> {
        Binding(
            get: { ManifestExportScope.resolved(manifestExportScopeRaw).rawValue },
            set: { manifestExportScopeRaw = ManifestExportScope.resolved($0).rawValue }
        )
    }
}

enum MindDeskHelpCenterWindow {
    nonisolated static let windowID = "minddesk-help"
    nonisolated static let commandTitle = "MindDesk Help"
    nonisolated static let searchPlaceholder = "Search Help"
    nonisolated static let defaultTopicID = MindDeskHelpCatalog.defaultTopics.first?.id ?? ""
    nonisolated static let topicIDs = MindDeskHelpCatalog.defaultTopics.map(\.id)

    nonisolated static func readerSections(for topic: MindDeskHelpTopic) -> [MindDeskHelpTopicReaderSection] {
        MindDeskHelpTopicReaderPolicy.sections(for: topic)
    }
}

enum MindDeskHelpCenterSelectionPolicy {
    nonisolated static func normalizedSelection(
        _ selectedTopicID: String,
        visibleTopics: [MindDeskHelpTopic]
    ) -> String {
        guard !visibleTopics.isEmpty else {
            return ""
        }
        if visibleTopics.contains(where: { $0.id == selectedTopicID }) {
            return selectedTopicID
        }
        return visibleTopics[0].id
    }

    nonisolated static func selectedTopic(
        selectedTopicID: String,
        visibleTopics: [MindDeskHelpTopic]
    ) -> MindDeskHelpTopic? {
        let normalizedTopicID = normalizedSelection(selectedTopicID, visibleTopics: visibleTopics)
        return visibleTopics.first { $0.id == normalizedTopicID }
    }

    nonisolated static func rowSelectionTag(for topic: MindDeskHelpTopic) -> String {
        topic.id
    }
}

struct MindDeskHelpCenterView: View {
    @SceneStorage("minddesk.help.searchText") private var searchText = ""
    @SceneStorage("minddesk.help.selectedTopicID") private var selectedTopicID = MindDeskHelpCenterWindow.defaultTopicID

    var body: some View {
        HelpBrowser(searchText: $searchText, selectedTopicID: $selectedTopicID)
    }
}

struct HelpBrowser: View {
    @Binding var searchText: String
    @Binding var selectedTopicID: String

    var body: some View {
        let topics = MindDeskHelpSearch.results(for: searchText, in: MindDeskHelpCatalog.defaultTopics, limit: 24)
        let selectedTopic = MindDeskHelpCenterSelectionPolicy.selectedTopic(
            selectedTopicID: selectedTopicID, visibleTopics: topics
        )
        VStack(alignment: .leading, spacing: 14) {
            LibrarySearchField(prompt: MindDeskHelpCenterWindow.searchPlaceholder, text: $searchText)
            if let selectedTopic {
                HStack(spacing: 18) {
                    List(selection: $selectedTopicID) {
                        ForEach(topics) { topic in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(topic.title).font(.body.weight(.medium))
                                Text(topic.summary)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(3)
                            }
                            .padding(.vertical, 5)
                            .tag(MindDeskHelpCenterSelectionPolicy.rowSelectionTag(for: topic))
                        }
                    }
                    .frame(minWidth: 180, idealWidth: 216, maxWidth: 240)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    ScrollView {
                        HelpTopicDetail(topic: selectedTopic)
                    }
                    .id(selectedTopic.id)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                ContentUnavailableView {
                    Label("No matching topics", systemImage: "magnifyingglass")
                } actions: {
                    Button("Clear Search") { searchText = "" }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onChange(of: topics.map(\.id), initial: true) { _, _ in
            let normalized = MindDeskHelpCenterSelectionPolicy.normalizedSelection(selectedTopicID, visibleTopics: topics)
            if selectedTopicID != normalized { selectedTopicID = normalized }
        }
    }
}

private struct SettingsForm<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        ScrollView {
            Form {
                content
            }
            .formStyle(.grouped)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

private struct SettingsHelpText: View {
    let text: String
    let subject: String

    init(_ text: String, subject: String) {
        self.text = text
        self.subject = subject
    }

    var body: some View {
        InformationButton(subject: subject, text: text)
    }
}

private struct SettingsInfoRow: View {
    let title: String
    let value: String
    let description: String

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            Text(value)
                .foregroundStyle(.secondary)
            InformationButton(subject: title, text: description)
        }
    }
}

private struct SettingsPathRow: View {
    let title: String
    let url: URL

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(url.path)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
            }
            Spacer()
            Button("Reveal") {
                reveal(url)
            }
            .accessibilityLabel("Reveal \(title) in Finder")
            .help(url.path)
        }
    }

    private func reveal(_ url: URL) {
        let fileManager = FileManager.default
        if fileManager.fileExists(atPath: url.path) {
            NSWorkspace.shared.activateFileViewerSelecting([url])
            return
        }
        var parent = url.deletingLastPathComponent()
        while !fileManager.fileExists(atPath: parent.path), parent.path != "/" {
            parent.deleteLastPathComponent()
        }
        NSWorkspace.shared.open(parent)
    }
}

private struct HelpTopicDetail: View {
    let topic: MindDeskHelpTopic
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(topic.title).font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
            Text(topic.summary).fixedSize(horizontal: false, vertical: true)
            switch topic.id {
            case "settings-defaults":
                helpHeading("Keyboard shortcuts")
                shortcut("New workspace", "⌘N")
                shortcut("Quick Open", "⌘K")
                shortcut("Workspace views", "⌥⌘1 – 5")
                shortcut("New task on the task board", "⇧⌘T")
                shortcut("Settings", "⌘,")
                helpHeading("Returning to a project")
                Text("Choose the first screen and the tab that opens with each workspace in General. Reordering the sidebar leaves your recent projects in place.")
                Text("Reset All Settings restores preferences. Your records, exports and recovery files stay in place.")
            case "canvas-performance":
                helpHeading("On the canvas")
                shortcut("Select, Connect, Box Select", "⌘1 – 3")
                shortcut("Add or remove a selection", "Shift-click")
                shortcut("Quick note", "⇧⌘N")
                shortcut("Zoom in or out", "⌘+ / ⌘−")
                shortcut("Reset zoom", "⌘0")
                helpHeading("When a map feels slow")
                Text("Use Fit Selection to focus on fewer cards. Set Link flow to Off to stop moving links. Reduce Motion, Low Power Mode, or an inactive window can pause them automatically.")
                Text("Zoom Save Timing changes when the view is saved after a gesture. You can change link animation separately in Canvas settings.")
            case "import-export":
                helpHeading("Move a project")
                shortcut("Import a manifest", "⇧⌘I")
                shortcut("Export a manifest", "⇧⌘E")
                Text("Choose Complete Workspace Map to include tasks and canvases. Global Library Only keeps shared resources and snippets. Both may include private text and paths.")
                Text("Original files and access permissions stay on this Mac. Use Reconnect to choose the matching file or folder after importing.")
                helpHeading("Workweft")
                Text("Use Workbench → Workweft Canvas Bridge to exchange paired layouts. A manifest excludes paired canvases. Keep a raw database backup to preserve the pairing.")
            default:
                EmptyView()
            }
            Divider()
            DisclosureGroup("Technical details", isExpanded: $expanded) {
                if expanded {
                    let sections = MindDeskHelpCenterWindow.readerSections(for: topic)
                    ForEach(sections) { section in
                        Text(verbatim: section.bodyMarkdown)
                            .font(.callout)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 8)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.trailing, 12)
        .padding(.bottom)
    }

    private func helpHeading(_ title: String) -> some View {
        Text(title).font(.headline).accessibilityAddTraits(.isHeader).padding(.top, 3)
    }

    private func shortcut(_ action: String, _ keys: String) -> some View {
        HStack {
            Text(action).fixedSize(horizontal: false, vertical: true)
            Spacer()
            Text(keys).font(.callout.weight(.medium)).fixedSize()
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 5))
        }
        .accessibilityElement(children: .combine)
    }
}

private extension AppAppearanceMode {
    var settingsTitle: String {
        switch self {
        case .system:
            "System"
        case .light:
            "Light"
        case .dark:
            "Dark"
        }
    }
}

private extension AppInterfaceTextScale {
    var settingsTitle: String {
        switch self {
        case .system:
            "Follow macOS"
        case .compact:
            "Compact"
        case .standard:
            "Standard"
        case .large:
            "Large"
        case .extraLarge:
            "Extra Large"
        }
    }
}

private extension AppInterfaceDensity {
    var settingsTitle: String {
        switch self {
        case .compact:
            "Compact"
        case .balanced:
            "Balanced"
        case .spacious:
            "Spacious"
        }
    }
}

private extension AppStartupDestination {
    var settingsTitle: String {
        switch self {
        case .home:
            "Home"
        case .mostRecentWorkspace:
            "Most Recent Workspace"
        case .globalLibrary:
            "Global Library"
        case .pinnedFolders:
            "Pinned Folders"
        case .pinnedFiles:
            "Pinned Files"
        case .snippets:
            "Snippet Library"
        }
    }
}

private extension AppWorkspaceOpenDestination {
    var settingsTitle: String {
        switch self {
        case .overview:
            "Overview"
        case .tasks:
            "Tasks"
        case .canvas:
            "Canvas"
        case .resources:
            "Resources"
        case .snippets:
            "Snippets"
        }
    }
}

private extension ManifestExportScope {
    var settingsTitle: String {
        switch self {
        case .completeWorkspaceMap:
            "Complete Workspace Map"
        case .globalLibraryOnly:
            "Global Library Only"
        }
    }
}

private extension CanvasAnimationFrameRate {
    var settingsTitle: String {
        switch self {
        case .reduced:
            "Reduced"
        case .balanced:
            "Balanced"
        case .smooth:
            "Smooth"
        }
    }
}

private extension CanvasZoomCommitCadence {
    var settingsTitle: String {
        switch self {
        case .responsive:
            "Responsive"
        case .balanced:
            "Balanced"
        case .relaxed:
            "Relaxed"
        }
    }
}

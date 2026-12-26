import MindDeskCore
import SwiftUI

/// Picker, Save and Run share the ownership rules used by Manifest validation.
struct CommandDirectoryPolicy {
    let scope: WorkbenchScope
    let workspaceID: String?

    private func includes(_ resource: ResourcePinModel) -> Bool {
        guard resource.targetTypeRaw == ResourceTargetType.folder.rawValue else { return false }
        if scope == .workspace, let workspaceID {
            return resource.isVisible(inWorkspace: workspaceID)
        }
        return resource.scopeRaw == WorkbenchScope.global.rawValue
    }

    func folders(in resources: [ResourcePinModel]) -> [ResourcePinModel] {
        ResourceListOrderingPolicy.ordered(resources.filter(includes))
    }

    /// Never silently replace a missing or out-of-scope selection with Home.
    func folder(for id: String?, in resources: [ResourcePinModel]) throws -> ResourcePinModel? {
        if CommandWorkingDirectoryPolicy.allowsHomeFallback(workingDirectoryRef: id) { return nil }
        guard let id, let folder = resources.first(where: { $0.id == id }), includes(folder) else {
            throw WorkbenchError.invalidWorkingDirectory(
                "The working folder is no longer available. Choose another folder or select Home Folder."
            )
        }
        return folder
    }
}

struct CommandDirectoryPicker: View {
    let resources: [ResourcePinModel]
    let policy: CommandDirectoryPolicy
    @Binding var selection: String?

    var body: some View {
        let folders = policy.folders(in: resources)
        let selected = selection.flatMap { id in folders.first { $0.id == id } }
        VStack(alignment: .leading, spacing: 6) {
            Picker("Working Directory", selection: $selection) {
                Text("Home Folder").tag(nil as String?)
                if let selection, selected == nil {
                    Text("Folder unavailable").tag(Optional(selection))
                }
                ForEach(folders) { resource in
                    Text(resource.displayName).tag(Optional(resource.id))
                }
            }
            if let selected {
                Text(selected.displayPath)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
            } else if selection != nil {
                Label("Choose a folder or select Home Folder.", systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
    }
}

/// A value snapshot keeps changes from another window out of an existing confirmation.
struct CommandRunRequest: Identifiable {
    enum Action { case prefill, run }

    let id = UUID()
    let snippetID: String
    let body: String
    let workingDirectory: String
    let action: Action
    private let scope: String
    private let workspaceID: String?
    private let directoryReference: String?

    init(snippet: SnippetModel, workingDirectory: String, action: Action) {
        snippetID = snippet.id
        body = snippet.body
        scope = snippet.scopeRaw
        workspaceID = snippet.workspaceId
        directoryReference = snippet.workingDirectoryRef
        self.workingDirectory = workingDirectory
        self.action = action
    }

    var preview: String {
        switch action {
        case .run: ShellQuoter.terminalCommand(command: body, workingDirectory: workingDirectory)
        case .prefill: ShellQuoter.terminalPrefillCommand(command: body, workingDirectory: workingDirectory)
        }
    }

    func matches(_ snippet: SnippetModel, directory: String) -> Bool {
        snippet.id == snippetID && snippet.kindRaw == SnippetKind.command.rawValue &&
            snippet.scopeRaw == scope && snippet.workspaceId == workspaceID &&
            snippet.workingDirectoryRef == directoryReference &&
            snippet.body.utf8.elementsEqual(body.utf8) && directory.utf8.elementsEqual(workingDirectory.utf8)
    }
}

struct CommandReviewSheet: View {
    @Environment(\.dismiss) private var dismiss
    let request: CommandRunRequest
    let confirm: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(request.action == .run ? "Run command in Terminal?" : "Prefill Terminal?", systemImage: "terminal")
                .font(.title3.weight(.semibold))
            Label(request.workingDirectory, systemImage: "folder")
                .font(.callout)
                .lineLimit(2)
                .truncationMode(.middle)
                .help(request.workingDirectory)
                .textSelection(.enabled)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(verbatim: request.body)
                        .font(.system(.body, design: .monospaced))
                        .textSelection(.enabled)
                    DisclosureGroup("Exact Terminal input") {
                        Text(verbatim: request.preview)
                            .font(.system(.callout, design: .monospaced))
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
            }
            .background(.background, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(.quaternary))
            Text(request.action == .run
                 ? "Terminal will run this command immediately."
                 : "Terminal will wait for you to press Return.")
                .font(.callout)
                .foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(request.action == .run ? "Run" : "Open Terminal",
                       role: request.action == .run ? .destructive : nil) {
                    dismiss()
                    confirm()
                }
                .buttonStyle(.borderedProminent)
                .tint(request.action == .run ? .red : .accentColor)
            }
        }
        .padding(20)
        .frame(minWidth: 440, idealWidth: 540, minHeight: 250, idealHeight: 310)
    }
}

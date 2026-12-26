import SwiftData
import SwiftUI

struct InspectorView: View {
    let selection: InspectorSelection?
    let resources: [ResourcePinModel]
    let snippets: [SnippetModel]
    let onClose: () -> Void
    let onCopyResourcePath: (ResourcePinModel) -> Void
    let onCopySnippet: (SnippetModel) -> Void
    let onEditSnippet: (SnippetModel) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Inspector").font(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                Button(action: onClose) {
                    Label("Close Inspector", systemImage: "xmark").labelStyle(.iconOnly)
                }
                .buttonStyle(.borderless)
                .help("Close Inspector")
            }
            .padding(16)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    switch selection {
                    case .resource(let id):
                        if let item = resources.first(where: { $0.id == id }) {
                            heading(item.displayName, icon: item.targetType == .folder ? "folder" : "doc")
                            Button { onCopyResourcePath(item) } label: {
                                Label("Copy Path", systemImage: "doc.on.doc")
                            }
                            field("Path", item.displayPath)
                            if !item.note.isEmpty { field("Notes", item.note) }
                            if !item.tags.isEmpty { field("Tags", item.tags.joined(separator: ", ")) }
                        } else {
                            Text("Resource unavailable").foregroundStyle(.secondary)
                        }
                    case .snippet(let id):
                        if let item = snippets.first(where: { $0.id == id }) {
                            heading(item.title, icon: item.kind == .prompt ? "text.quote" : "terminal")
                            HStack {
                                Button { onCopySnippet(item) } label: {
                                    Label("Copy", systemImage: "doc.on.doc")
                                }
                                Button { onEditSnippet(item) } label: {
                                    Label("Edit", systemImage: "pencil")
                                }
                            }
                            if !item.details.isEmpty { field("Description", item.details) }
                            field(item.kind.rawValue.capitalized, item.body, monospaced: item.kind == .command)
                            if !item.tags.isEmpty { field("Tags", item.tags.joined(separator: ", ")) }
                        } else {
                            Text("Snippet unavailable").foregroundStyle(.secondary)
                        }
                    case .node(let id):
                        InspectedNode(id: id) { node in
                            heading(node.title, icon: "rectangle.connected.to.line.below")
                            field("Type", node.nodeType == .groupFrame ? "Frame" : node.nodeType.rawValue.capitalized)
                            if !node.body.isEmpty { field("Content", node.body) }
                        }
                    case nil:
                        Label("Select an item to inspect.", systemImage: "info.circle").foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
            }
            .id(selection)
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func heading(_ title: String, icon: String) -> some View {
        Label(title, systemImage: icon)
            .font(.title3.weight(.semibold))
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
    }

    private func field(_ name: String, _ text: String, monospaced: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(name).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Text(verbatim: text)
                .font(monospaced ? .system(.callout, design: .monospaced) : .body)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
    }
}

private struct InspectedNode<Content: View>: View {
    @Query private var nodes: [CanvasNodeModel]
    let content: (CanvasNodeModel) -> Content

    init(id: String, @ViewBuilder content: @escaping (CanvasNodeModel) -> Content) {
        _nodes = Query(filter: #Predicate<CanvasNodeModel> { $0.id == id })
        self.content = content
    }

    var body: some View {
        if let node = nodes.first { content(node) }
        else { Text("Card unavailable").foregroundStyle(.secondary) }
    }
}

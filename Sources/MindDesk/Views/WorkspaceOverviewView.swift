import MindDeskCore
import SwiftUI

struct WorkspaceResumeBriefView: View {
    @Environment(\.taskDueDays) private var taskDays
    let brief: WorkspaceReentryBrief
    let items: WorkspaceOverviewItems
    let thumbnail: WorkspaceMapThumbnail?
    let onShowCanvas: () -> Void
    let onShowTasks: (String?) -> Void
    let onShowResources: () -> Void
    let onShowSnippets: () -> Void
    let onPreviewResource: (ResourcePinModel) -> Void
    let onCopySnippet: (SnippetModel) -> Void
    let onInspectSnippet: (SnippetModel) -> Void

    var body: some View {
        let text = WorkspaceReentryBriefDisplayPolicy.text(
            for: brief, taskTitles: items.tasks.map(\.title),
            resourceIssueTitles: items.resources.map(\.displayName),
            snippetTitles: items.snippets.map(\.title)
        )
        GeometryReader { geometry in
            let wide = geometry.size.width >= 700
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    let layout = wide ? AnyLayout(HStackLayout(alignment: .top, spacing: 16))
                                      : AnyLayout(VStackLayout(alignment: .leading, spacing: 16))
                    layout {
                        canvasPanel(text: text, wide: wide)
                        taskPanel(text: text, wide: wide)
                    }
                    layout {
                        resourcePanel(text: text)
                        snippetPanel(text: text)
                    }
                }
                .padding(.top, 4)
                .padding(.bottom, 20)
                .padding(.horizontal, 2)
            }
        }
    }

    private func canvasPanel(text: WorkspaceReentryBriefDisplayText, wide: Bool) -> some View {
        Button(action: onShowCanvas) {
            VStack(alignment: .leading, spacing: 12) {
                header("Canvas", image: "rectangle.connected.to.line.below", tint: .accentColor)
                ZStack {
                    RoundedRectangle(cornerRadius: 9)
                        .fill(Color.accentColor.opacity(0.055))
                    if let thumbnail {
                        WorkspaceMapImage(thumbnail: thumbnail)
                    } else {
                        Label(brief.canvasSummary.cardCount == 0 ? "Open Canvas" : text.canvasValue,
                              systemImage: "rectangle.3.group")
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding()
                    }
                }
                .frame(height: wide ? 132 : 116)
                HStack {
                    if thumbnail != nil || brief.canvasSummary.cardCount == 0 {
                        Text(text.canvasValue)
                    } else {
                        Text("\(brief.canvasSummary.cardCount) cards")
                    }
                    Spacer(minLength: 4)
                    if brief.isLargeDataDegraded || brief.unresolvedReferenceCount > 0 {
                        Text(text.canvasDetail).foregroundStyle(.secondary)
                    } else if let date = brief.canvasSummary.lastUpdatedAt {
                        Text(date, format: .dateTime.month(.abbreviated).day().year())
                            .foregroundStyle(.secondary)
                    }
                }
                .font(.callout)
                .monospacedDigit()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Open Canvas, \(text.canvasValue), \(text.canvasDetail)")
        .overviewPanel(minHeight: wide ? 232 : 0)
    }

    private func taskPanel(text: WorkspaceReentryBriefDisplayText, wide: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if brief.openTaskCount > 0 {
                Button { onShowTasks(nil) } label: {
                    header("Next Tasks", image: "checklist", tint: .teal, detail: "\(brief.openTaskCount) open")
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Show Tasks, \(text.taskValue)")
            } else {
                header("Next Tasks", image: "checklist", tint: .teal, navigates: false)
            }
            if items.tasks.isEmpty {
                message(brief.isLargeDataDegraded ? text.taskDetail : text.taskValue, image: "checkmark.circle")
            } else {
                ForEach(items.tasks) { task in
                    Divider()
                    Button { onShowTasks(task.id) } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Image(systemName: task.isPinned ? "pin.fill" : "circle")
                                .font(.caption)
                                .foregroundStyle(task.isPinned ? Color.accentColor : .secondary)
                                .frame(width: 14)
                                .accessibilityHidden(true)
                            Text(task.title).lineLimit(2).multilineTextAlignment(.leading)
                            Spacer(minLength: 4)
                            if let due = task.dueAt {
                                Text(due, format: .dateTime.month(.abbreviated).day())
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(taskDays.bucket(for: due) == .overdue ? Color.red : Color.secondary)
                                    .fixedSize()
                                    .help(due.formatted(date: .complete, time: .omitted))
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Show in Tasks · \(task.title)")
                    .accessibilityHint("Show this task in its group")
                }
            }
        }
        .overviewPanel(minHeight: wide ? 232 : 0)
    }

    private func resourcePanel(text: WorkspaceReentryBriefDisplayText) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Button(action: onShowResources) {
                header("Resources", image: "folder", tint: .orange,
                       detail: brief.resourceIssueCount > 0 ? text.resourceValue : nil)
            }
            .buttonStyle(.plain)
            if items.resources.isEmpty {
                message(text.resourceValue, image: brief.isLargeDataDegraded ? "info.circle" : "checkmark.circle")
            } else {
                ForEach(items.resources) { resource in
                    Divider()
                    Button { onPreviewResource(resource) } label: {
                        HStack {
                            Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
                            Text(resource.displayName).lineLimit(1).truncationMode(.middle)
                            Spacer(minLength: 4)
                            Text("Review").font(.callout).foregroundStyle(Color.accentColor)
                        }
                        .frame(minHeight: 24)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Review resource · \(resource.displayPath)")
                }
            }
        }
        .overviewPanel()
    }

    private func snippetPanel(text: WorkspaceReentryBriefDisplayText) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Button(action: onShowSnippets) {
                header("Recent Snippets", image: "text.quote", tint: .purple)
            }
            .buttonStyle(.plain)
            if items.snippets.isEmpty {
                message(text.snippetValue, image: "text.alignleft")
            } else {
                ForEach(items.snippets) { snippet in
                    Divider()
                    HStack {
                        Button { onInspectSnippet(snippet) } label: {
                            HStack {
                                Image(systemName: snippet.kind == .command ? "terminal" : "text.quote")
                                    .foregroundStyle(.secondary)
                                Text(snippet.title).lineLimit(1)
                                Spacer(minLength: 4)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("Inspect \(snippet.title)")
                        Button { onCopySnippet(snippet) } label: {
                            Label("Copy", systemImage: "doc.on.doc").labelStyle(.iconOnly)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Copy \(snippet.title)")
                        .help("Copy \(snippet.title)")
                    }
                    .frame(minHeight: 24)
                }
            }
        }
        .overviewPanel()
    }

    private func header(_ title: String, image: String, tint: Color, detail: String? = nil, navigates: Bool = true) -> some View {
        HStack(spacing: 9) {
            Image(systemName: image).foregroundStyle(tint).frame(width: 20)
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 4)
            if let detail {
                Text(detail).font(.callout).foregroundStyle(.secondary).monospacedDigit()
            }
            if navigates {
                Image(systemName: "chevron.right").font(.caption.bold())
                    .foregroundStyle(.secondary).accessibilityHidden(true)
            }
        }
        .frame(minHeight: 24)
        .contentShape(Rectangle())
    }

    private func message(_ text: String, image: String) -> some View {
        Label(text, systemImage: image)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
    }
}

private extension View {
    func overviewPanel(minHeight: CGFloat = 0) -> some View {
        padding(16)
            .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .topLeading)
            .background(.background.secondary, in: RoundedRectangle(cornerRadius: 13))
            .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(Color.secondary.opacity(0.16)))
    }
}

struct WorkspaceMapImage: View {
    let thumbnail: WorkspaceMapThumbnail

    var body: some View {
        Canvas { context, size in
            let bounds = thumbnail.bounds
            let scale = min((size.width - 24) / bounds.width, (size.height - 24) / bounds.height)
            guard scale.isFinite, scale > 0 else { return }
            let xOffset = (size.width - bounds.width * scale) / 2
            let yOffset = (size.height - bounds.height * scale) / 2
            func project(_ point: CGPoint) -> CGPoint {
                CGPoint(x: (point.x - bounds.minX) * scale + xOffset, y: (point.y - bounds.minY) * scale + yOffset)
            }
            var dots = Path()
            for x in stride(from: 9.0, to: size.width, by: 13) {
                for y in stride(from: 9.0, to: size.height, by: 13) {
                    dots.addEllipse(in: CGRect(x: x, y: y, width: 1.3, height: 1.3))
                }
            }
            context.fill(dots, with: .color(.secondary.opacity(0.24)))
            for groupPass in [true, false] {
                for card in thumbnail.cards where card.isGroup == groupPass {
                    let rect = CGRect(origin: project(card.frame.origin),
                                      size: CGSize(width: card.frame.width * scale, height: card.frame.height * scale))
                    let path = Path(roundedRect: rect, cornerRadius: min(3, rect.height / 6))
                    let tint = groupPass ? Color.secondary : Self.accent(card.accent)
                    context.fill(path, with: .color(tint.opacity(groupPass ? 0.08 : 0.48)))
                    context.stroke(path, with: .color(tint.opacity(groupPass ? 0.4 : 0.95)), lineWidth: 1)
                    if let title = card.label, rect.width >= 64, rect.height >= 25 {
                        let label = Text(verbatim: String(title.prefix(90))).font(.callout.weight(.medium))
                        var clipped = context
                        clipped.clip(to: path)
                        clipped.draw(clipped.resolve(label), in: CGRect(
                            x: rect.minX + 7, y: rect.minY + 5, width: rect.width - 14, height: 18
                        ))
                    }
                }
                if groupPass {
                    var links = Path()
                    for link in thumbnail.links {
                        links.move(to: project(link.start))
                        links.addLine(to: project(link.end))
                    }
                    context.stroke(links, with: .color(.secondary.opacity(0.8)), lineWidth: 1.3)
                }
            }
        }
        .accessibilityHidden(true)
    }

    private static func accent(_ raw: String) -> Color {
        if let style = CanvasNodeColorStyle(rawValue: raw) ?? CanvasNodeColorPreset.common.first(where: { $0.id == raw })?.style {
            return Color(red: style.red, green: style.green, blue: style.blue)
        }
        switch raw {
        case "green": return .green
        case "purple": return .purple
        case "orange": return .orange
        case "red": return .red
        default: return .blue
        }
    }
}

import SwiftUI

struct OrganizationContextView: View {
    let request: OrganizationRequest
    @Binding var expanded: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DisclosureGroup(isExpanded: $expanded) {
                if expanded {
                    let titles = cardTitles(request.cards + request.referenceCards)
                    LazyVStack(alignment: .leading, spacing: 10) {
                        ForEach(request.cards) { card in
                            cardRow(card, title: titles[card.id], reference: false)
                        }
                        ForEach(request.referenceCards) { card in
                            cardRow(card, title: titles[card.id], reference: true)
                        }
                        if !request.links.isEmpty { Divider() }
                        ForEach(request.links, id: \.id) { link in
                            let label = link.label.isEmpty ? "" : " · \(link.label)"
                            Text("\(titles[link.sourceID] ?? link.sourceID) \(link.directionSymbol) \(titles[link.targetID] ?? link.targetID)\(label)")
                                .font(.callout).foregroundStyle(.secondary).lineLimit(3)
                                .textSelection(.enabled)
                        }
                    }.padding(.top, 6)
                }
            } label: {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label(request.cards.count == 1 ? "1 editable card" : "\(request.cards.count) editable cards",
                              systemImage: "square.on.square")
                        Spacer()
                        let references = request.referenceCards.count
                        let links = request.links.count
                        Text("\(references) \(references == 1 ? "reference" : "references") · \(links) \(links == 1 ? "link" : "links")")
                    }.font(.callout.weight(.medium))
                    Text("Codex receives card text, links and instructions. Revisions include your draft and feedback. Linked files aren’t read.")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .background(Color.accentColor.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                .accessibilityHint("Show included cards and relationships")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func cardRow(_ card: OrganizationCard, title: String?, reference: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(title ?? card.id).font(.headline).lineLimit(2).help(title ?? card.id)
                if reference {
                    Label("Reference only", systemImage: "lock")
                        .font(.caption).foregroundStyle(.secondary).fixedSize()
                }
            }
            if !card.body.isEmpty {
                Text(card.body).font(.callout).foregroundStyle(.secondary)
                    .lineLimit(4).textSelection(.enabled)
            }
        }
    }
}

struct OrganizationProposalEditor: View {
    let intent: OrganizationIntent
    let cards: [OrganizationCard]
    @Binding var proposal: OrganizationProposal

    var body: some View {
        let titles = cardTitles(cards)
        VStack(alignment: .leading, spacing: 12) {
            Text("Preview · Nothing applied yet").font(.headline)
            switch intent {
            case .summarize:
                // Keep the editor mounted while its content is temporarily empty.
                TextEditor(text: $proposal.summary)
                    .font(.body)
                    .frame(minHeight: 156)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(.quaternary).allowsHitTesting(false))
                    .overlay(alignment: .topLeading) {
                        if proposal.summary.isEmpty {
                            Text("Write a summary…")
                                .foregroundStyle(.secondary)
                                .padding(8)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
                    .accessibilityLabel("Summary")
            case .classify, .arrange:
                Text("Grouped cards will move into new frames. Files and original text stay unchanged.")
                    .font(.callout).foregroundStyle(.secondary)
                let assigned = Set(proposal.groups.flatMap(\.cardIDs))
                let remaining = cards.count - assigned.count
                if remaining > 0 {
                    Text(remaining == 1 ? "1 ungrouped card will stay in place." : "\(remaining) ungrouped cards will stay in place.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                ForEach(proposal.groups.indices, id: \.self) { index in
                    GroupBox {
                        VStack(alignment: .leading, spacing: 6) {
                            TextField("Group name", text: $proposal.groups[index].name, axis: .vertical)
                                .lineLimit(1...3)
                                .font(.headline)
                                .accessibilityLabel("Group \(index + 1) name")
                            ForEach(proposal.groups[index].cardIDs, id: \.self) { id in
                                Text(titles[id] ?? id).font(.callout)
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            case .extractTasks:
                ForEach(proposal.tasks.indices, id: \.self) { index in
                    let task = proposal.tasks[index]
                    GroupBox {
                        VStack(alignment: .leading, spacing: 6) {
                            TextField("Task title", text: $proposal.tasks[index].title, axis: .vertical)
                                .lineLimit(1...3)
                                .font(.headline)
                                .help(task.title)
                                .accessibilityLabel("Task \(index + 1) title")
                            TextField("Task details", text: $proposal.tasks[index].details, axis: .vertical)
                                .font(.callout).lineLimit(1...6)
                                .accessibilityLabel("Task \(index + 1) details")
                            let sources = task.sourceCardIDs.map { titles[$0] ?? $0 }.joined(separator: ", ")
                            Label(sources, systemImage: "square.on.square")
                                .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                .help(sources)
                                .accessibilityLabel("Source cards: \(sources)")
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
    }
}

private func cardTitles(_ cards: [OrganizationCard]) -> [String: String] {
    Dictionary(cards.map { ($0.id, $0.title.isEmpty ? "Untitled card" : $0.title) },
               uniquingKeysWith: { first, _ in first })
}

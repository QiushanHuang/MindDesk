import SwiftUI

@MainActor
@Observable
final class WorkbenchStatus {
    var message = "Ready"
    var isTransferring = false
}

/// Status-only feedback must not invalidate the sidebar or rebuild the current page.
struct WorkbenchStatusBar: View {
    let status: WorkbenchStatus
    @State private var expanded = false

    var body: some View {
        HStack(spacing: 8) {
            if status.isTransferring {
                ProgressView().controlSize(.mini).accessibilityLabel("Transferring manifest")
            }
            Button { expanded.toggle() } label: {
                Text(verbatim: status.message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(status.message == "Ready")
            .help(status.message)
            .accessibilityHint("Show full status")
            .popover(isPresented: $expanded) {
                ScrollView {
                    Text(verbatim: status.message)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                }
                .frame(width: 390)
                .frame(maxHeight: 240)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 22)
        .background(.bar)
    }
}

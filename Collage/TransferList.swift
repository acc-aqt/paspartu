import CollageCore
import SwiftUI

/// Shows media that is still downloading, below the workspace.
struct TransferList: View {
    let transfers: [MediaTransfer]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(transfers, id: \.folder) { transfer in
                TransferRow(transfer: transfer)
            }
        }
        .background(.bar)
    }
}

private struct TransferRow: View {
    let transfer: MediaTransfer

    var body: some View {
        HStack(spacing: 12) {
            // Some apps report no progress until a file is complete, so this shows that something is happening.
            ProgressView()
                .controlSize(.small)
                .accessibilityHidden(true)
            Text("Downloading photos…")
            ProgressView(transfer.progress)
                .labelsHidden()
                .accessibilityLabel("Downloading photos…")
            Button("Cancel") { transfer.cancel() }
                .controlSize(.small)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}

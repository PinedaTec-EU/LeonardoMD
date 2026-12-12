import Foundation
import SwiftUI
import LeonardoSync

public struct SyncTransferProgressView: View {
    let spanish: Bool
    let remoteProgress: SyncTransferProgress?

    public init(spanish: Bool, remoteProgress: SyncTransferProgress? = nil) {
        self.spanish = spanish
        self.remoteProgress = remoteProgress
    }

    public var body: some View {
        if let progress = remoteProgress ?? SyncTransfers.shared.current {
            let title = progress.isUpload
                ? (spanish ? "Enviando…" : "Sending…")
                : (spanish ? "Descargando…" : "Downloading…")
            ProgressView(value: progress.fraction) {
                HStack {
                    Text(title)
                    Spacer()
                    if let speed = progress.bytesPerSecond {
                        Text(ByteCountFormatter.string(fromByteCount: Int64(speed), countStyle: .decimal) + "/s")
                            .monospacedDigit()
                    }
                }
                .font(.caption)
            }
            .progressViewStyle(.linear)
            .accessibilityIdentifier("sync-transfer-progress")
        }
    }
}

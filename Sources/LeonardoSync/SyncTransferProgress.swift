import Foundation
import Observation

public struct SyncTransferProgress: Codable, Equatable, Sendable {
    public let transferredBytes: Int64
    public let totalBytes: Int64?
    public let bytesPerSecond: Double?
    public let isUpload: Bool

    public var fraction: Double? {
        guard let totalBytes, totalBytes > 0 else { return nil }
        return min(1, Double(transferredBytes) / Double(totalBytes))
    }
}

@MainActor @Observable
public final class SyncTransfers {
    public static let shared = SyncTransfers()

    private struct Transfer {
        let fileKey: String?
        let startedAt: TimeInterval
        var sampledAt: TimeInterval?
        var progress: SyncTransferProgress
    }

    private let uptime: () -> TimeInterval
    private var active: [UUID: Transfer] = [:]
    public private(set) var current: SyncTransferProgress?

    init(uptime: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) {
        self.uptime = uptime
    }

    public func begin(isUpload: Bool, total: Int64? = nil, transferred: Int64 = 0, fileKey: String? = nil) -> UUID {
        let id = UUID()
        let now = uptime()
        let progress = SyncTransferProgress(transferredBytes: transferred, totalBytes: total,
            bytesPerSecond: nil, isUpload: isUpload)
        active[id] = Transfer(fileKey: fileKey, startedAt: now, progress: progress)
        updateCurrent()
        return id
    }

    public func progress(for fileKey: String) -> SyncTransferProgress? {
        active.values.filter { $0.fileKey == fileKey }.min { $0.startedAt < $1.startedAt }?.progress
    }

    public func record(_ id: UUID, bytes: Int64, total: Int64?) {
        guard var transfer = active[id], bytes > transfer.progress.transferredBytes else { return }
        let now = uptime()
        let elapsed = now - (transfer.sampledAt ?? transfer.startedAt)
        guard transfer.sampledAt == nil || elapsed >= 0.25 else { return }
        let delta = bytes - transfer.progress.transferredBytes
        transfer.progress = SyncTransferProgress(transferredBytes: bytes, totalBytes: total,
            bytesPerSecond: elapsed >= 0.05 ? Double(delta) / elapsed : nil, isUpload: transfer.progress.isUpload)
        transfer.sampledAt = now
        active[id] = transfer
        updateCurrent()
    }

    public func finish(_ id: UUID) {
        active[id] = nil
        updateCurrent()
    }

    private func updateCurrent() {
        let next = active.values.min { $0.startedAt < $1.startedAt }?.progress
        if next != current { current = next }
    }
}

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
        let startedAt: TimeInterval
        let isUpload: Bool
        var sampledAt: TimeInterval?
        var progress: SyncTransferProgress?
    }

    private var active: [UUID: Transfer] = [:]
    public private(set) var current: SyncTransferProgress?

    public func begin(isUpload: Bool, total: Int64? = nil) -> UUID {
        let id = UUID()
        let now = ProcessInfo.processInfo.systemUptime
        let progress = SyncTransferProgress(transferredBytes: 0, totalBytes: total,
            bytesPerSecond: nil, isUpload: isUpload)
        active[id] = Transfer(startedAt: now, isUpload: isUpload, progress: progress)
        updateCurrent()
        return id
    }

    public func record(_ id: UUID, bytes: Int64, total: Int64?) {
        guard var transfer = active[id], bytes > (transfer.progress?.transferredBytes ?? 0) else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let elapsed = now - (transfer.sampledAt ?? transfer.startedAt)
        guard transfer.sampledAt == nil || elapsed >= 0.25 else { return }
        let delta = bytes - (transfer.progress?.transferredBytes ?? 0)
        transfer.progress = SyncTransferProgress(transferredBytes: bytes, totalBytes: total,
            bytesPerSecond: elapsed >= 0.05 ? Double(delta) / elapsed : nil, isUpload: transfer.isUpload)
        transfer.sampledAt = now
        active[id] = transfer
        updateCurrent()
    }

    public func finish(_ id: UUID) {
        active[id] = nil
        updateCurrent()
    }

    private func updateCurrent() {
        current = active.values.max { ($0.sampledAt ?? $0.startedAt) < ($1.sampledAt ?? $1.startedAt) }?.progress
    }
}

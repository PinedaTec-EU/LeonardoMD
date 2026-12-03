import Foundation

/// Check early bytes individually so small responses can report a rate.
struct HTTPSDownloadProgressSampler {
    private let uptime: () -> TimeInterval
    private var nextCheck = 1
    private var lastSample: TimeInterval?

    init(uptime: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) {
        self.uptime = uptime
    }

    mutating func shouldSample(bytes: Int) -> Bool {
        guard bytes >= nextCheck else { return false }
        let now = uptime()
        // Clock checks are sparse on the hot path for large bodies.
        nextCheck = bytes + (bytes < 4 * 1_024 ? 1 : 1_024)
        if let lastSample, now - lastSample < 0.25 { return false }
        lastSample = now
        return true
    }
}

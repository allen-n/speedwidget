import Foundation

/// When an automatic paired speed test is worth its data. Pure, tested.
enum BurstPolicy {
    /// Automatic tests at most every 3 h (manual tests any time).
    static let interval: TimeInterval = 3 * 3600

    /// - online only
    /// - at least `interval` since the last test (persisted in history, so restarts do not trigger one)
    /// - skipped when real traffic in the last hour already reached the last measured speed:
    ///   the line has just proven itself for free, a test would add nothing
    static func shouldAutoTest(now: Date, lastTestAt: Date?, state: LinkState,
                               lastBurstMbps: Double?, recentPeakMbps: Double) -> Bool {
        guard state == .online else { return false }
        if let last = lastTestAt, now.timeIntervalSince(last) < interval { return false }
        if let mbps = lastBurstMbps, recentPeakMbps >= mbps { return false }
        return true
    }

    /// Time of the last test (ok or failed) in the history.
    static func lastTestAt(in samples: [Sample]) -> Date? {
        samples.last { $0.burstMbps != nil || $0.burstFailed == true || $0.uploadMbps != nil || $0.uploadFailed == true }?.t
    }
}

import Foundation

/// Stable / unstable / down rating over the last hour. Pure function of samples + events.
struct StabilityRating: Codable, Equatable {
    let label: String
    let score: Int
    let windowMinutes: Int
    let drops: Int
    let failedTests: Int
    let lostPings: Int
    let downMinutes: Int
    let pingMedianMs: Double?
    let pingP90Ms: Double?
    let reasons: [String]
    /// Start of the rated window: 1 h ago, or the last switch to a different network if later.
    let since: Date
}

enum Stability {
    static let window: TimeInterval = 3600
    static let stableFrom = 80
    static let penaltyDrop = 25
    static let penaltyFailedTest = 15
    static let penaltyLostPing = 5
    static let penaltyDownMinute = 10
    static let penaltyJitter = 20
    /// Jitter counts when p90 ping is > 2.5x the median AND above 500 ms.
    static let jitterRatio = 2.5
    static let jitterFloorMs = 500.0

    static func rate(state: LinkState, samples: [Sample], events: [ConnectionEvent], now: Date = Date()) -> StabilityRating {
        let lastSwitch = events.last { $0.note?.hasPrefix("network:") == true }?.t
        let from = max(now.addingTimeInterval(-window), lastSwitch ?? .distantPast)
        let s = samples.filter { $0.t >= from }
        let e = events.filter { $0.t >= from }
        let drops = e.filter(isDrop).count
        let failed = s.filter { $0.burstFailed == true || $0.uploadFailed == true }.count
        let lost = s.reduce(0) { $0 + ($1.pingFails ?? 0) }
        let down = s.filter { $0.state != .online }.count
        let pings = s.compactMap(\.pingMs).sorted()
        let median = percentile(pings, 0.5), p90 = percentile(pings, 0.9)
        let jittery = median.flatMap { m in p90.map { $0 > m * jitterRatio && $0 > jitterFloorMs } } ?? false

        var reasons: [String] = []
        if drops > 0 { reasons.append("\(drops) drop\(drops == 1 ? "" : "s")") }
        if down > 0 { reasons.append("\(down) min down") }
        if failed > 0 { reasons.append("\(failed) failed test\(failed == 1 ? "" : "s")") }
        if lost > 0 { reasons.append("\(lost) lost ping\(lost == 1 ? "" : "s")") }
        if jittery, let p90 { reasons.append("ping spikes to \(Int(p90)) ms") }

        let penalty = drops * penaltyDrop + failed * penaltyFailedTest + lost * penaltyLostPing
            + down * penaltyDownMinute + (jittery ? penaltyJitter : 0)
        let score = max(0, 100 - penalty)
        let label = state != .online ? "down" : score >= stableFrom ? "stable" : "unstable"
        return StabilityRating(label: label, score: score, windowMinutes: Int(window / 60), drops: drops,
                               failedTests: failed, lostPings: lost, downMinutes: down,
                               pingMedianMs: median, pingP90Ms: p90, reasons: reasons, since: from)
    }

    /// Plain-language explanation shown in the widget, e.g.
    /// "1 min without internet, ping jumped up to 2.4 s (normally 309 ms). Score 70/100, 80+ counts as stable."
    static func explain(_ r: StabilityRating) -> String {
        var parts: [String] = []
        if r.drops > 0 { parts.append("lost the connection \(r.drops)x") }
        if r.downMinutes > 0 { parts.append("\(r.downMinutes) min without internet") }
        if r.failedTests > 0 { parts.append("\(r.failedTests) speed test\(r.failedTests == 1 ? "" : "s") failed") }
        if r.lostPings > 0 { parts.append("\(r.lostPings) ping\(r.lostPings == 1 ? "" : "s") got no answer") }
        if r.reasons.contains(where: { $0.contains("spikes") }), let p90 = r.pingP90Ms, let med = r.pingMedianMs {
            parts.append("ping jumped up to \(seconds(p90)) (normally \(seconds(med)))")
        }
        let what = parts.isEmpty ? "No problems so far" : parts.joined(separator: ", ").prefix(1).uppercased() + parts.joined(separator: ", ").dropFirst()
        return "\(what). Score \(r.score)/100, \(stableFrom)+ counts as stable."
    }

    static func seconds(_ ms: Double) -> String {
        ms >= 1000 ? String(format: "%.1f s", ms / 1000) : "\(Int(ms)) ms"
    }

    /// A real loss of connectivity. Sleep ("sleep: ...", "offline (Mac asleep)") is not one.
    /// Also excludes startup / network-switch bookkeeping ("network: ...")
    /// and legacy events without a note (written before notes existed, mostly restart bookkeeping).
    static func isDrop(_ e: ConnectionEvent) -> Bool {
        guard let note = e.note else { return false }
        let bookkeeping = note.hasPrefix("network:") || note.hasPrefix("sleep:") || note.contains("asleep")
        return e.state != .online && !bookkeeping
    }

    static func percentile(_ sorted: [Double], _ p: Double) -> Double? {
        guard !sorted.isEmpty else { return nil }
        return sorted[min(Int(Double(sorted.count) * p), sorted.count - 1)]
    }
}

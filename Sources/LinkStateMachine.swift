import Foundation

/// Pure decision of the connection state.
/// - pathUp false: no usable interface at all -> offline
/// - path up, but `failsToNoInternet` pings in a row failed -> noInternet (e.g. hotspot without mobile data)
/// - a ping succeeded -> online
/// - no ping result yet -> keep the current state (no false events on startup or network switch)
enum LinkStateMachine {
    static let failsToNoInternet = 2

    static func next(current: LinkState, pathUp: Bool, pingOK: Bool?, failStreak: Int) -> LinkState {
        guard pathUp else { return .offline }
        switch pingOK {
        case .some(true): return .online
        case .some(false): return failStreak >= failsToNoInternet ? .noInternet : current == .offline ? .noInternet : current
        case .none: return current
        }
    }

    /// Ping interval: slow when healthy, fast while down so recovery shows up quickly.
    static func pingInterval(for state: LinkState) -> TimeInterval {
        state == .online ? 60 : 10
    }

    static func describeDowntime(_ seconds: TimeInterval) -> String {
        let s = Int(seconds.rounded())
        if s < 60 { return "\(s) s" }
        if s < 3600 { return "\(s / 60) min" }
        return String(format: "%dh %02dm", s / 3600, (s % 3600) / 60)
    }
}

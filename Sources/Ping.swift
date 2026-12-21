import Foundation
import Network

/// Latency with almost no data: time a bare TCP handshake (SYN, SYN-ACK, ACK) and close.
/// About 250 bytes on the wire per ping, no TLS, no HTTP.
enum Ping {
    /// Override with SPEEDWIDGET_PING_HOST to test failure handling against an unreachable address.
    static let host = ProcessInfo.processInfo.environment["SPEEDWIDGET_PING_HOST"] ?? "mensura.cdn-apple.com"
    static let port = ProcessInfo.processInfo.environment["SPEEDWIDGET_PING_PORT"]
        .flatMap(UInt16.init).flatMap(NWEndpoint.Port.init(rawValue:)) ?? 443
    static let timeout: TimeInterval = 10
    static let estimatedBytes = 250

    static func run() async -> Double? {
        await withCheckedContinuation { (cont: CheckedContinuation<Double?, Never>) in
            let conn = NWConnection(host: NWEndpoint.Host(host), port: port, using: .tcp)
            let start = Date()
            let once = Once()
            let finish: (Double?) -> Void = { value in
                guard once.claim() else { return }
                conn.cancel()
                cont.resume(returning: value)
            }
            conn.stateUpdateHandler = { state in
                switch state {
                case .ready: finish(Date().timeIntervalSince(start) * 1000)
                case .failed, .cancelled: finish(nil)
                default: break
                }
            }
            conn.start(queue: .global(qos: .utility))
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) { finish(nil) }
        }
    }
}

/// Thread-safe one-shot flag.
final class Once {
    private let lock = NSLock()
    private var done = false

    func claim() -> Bool {
        lock.lock(); defer { lock.unlock() }
        if done { return false }
        done = true
        return true
    }
}

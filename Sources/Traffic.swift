import Foundation

/// Zero-data throughput: reads the kernel's byte counters of one interface.
/// Sampled every few seconds, it shows the traffic you actually get right now.
final class TrafficMeter {
    private var lastRx: UInt32?
    private var lastTx: UInt32?
    private var lastTime: Date?
    private(set) var windowPeakRxMbps = 0.0
    private var windowRxBytes = 0.0
    private var windowTxBytes = 0.0
    private var windowStart = Date()

    /// Call every few seconds with the current default interface name.
    func sample(interface: String) {
        guard let (rx, tx) = Self.counters(for: interface) else { return }
        let now = Date()
        if let lastRx, let lastTx, let lastTime {
            let seconds = max(now.timeIntervalSince(lastTime), 0.001)
            let drx = Double(rx &- lastRx), dtx = Double(tx &- lastTx)
            windowRxBytes += drx
            windowTxBytes += dtx
            windowPeakRxMbps = max(windowPeakRxMbps, drx * 8 / seconds / 1_000_000)
        }
        (lastRx, lastTx, lastTime) = (rx, tx, now)
    }

    /// Returns (peak rx, avg rx, avg tx) in Mbps since the last call, and starts a new window.
    func closeWindow() -> (peak: Double, rxAvg: Double, txAvg: Double) {
        let seconds = max(Date().timeIntervalSince(windowStart), 0.001)
        let result = (windowPeakRxMbps, windowRxBytes * 8 / seconds / 1e6, windowTxBytes * 8 / seconds / 1e6)
        (windowPeakRxMbps, windowRxBytes, windowTxBytes, windowStart) = (0, 0, 0, Date())
        return result
    }

    /// Resets the counters, e.g. after the default interface changed.
    func reset() {
        (lastRx, lastTx, lastTime) = (nil, nil, nil)
    }

    static func counters(for interface: String) -> (UInt32, UInt32)? {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return nil }
        defer { freeifaddrs(head) }
        for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let ifa = ptr.pointee
            guard String(cString: ifa.ifa_name) == interface,
                  ifa.ifa_addr?.pointee.sa_family == UInt8(AF_LINK),
                  let data = ifa.ifa_data?.assumingMemoryBound(to: if_data.self) else { continue }
            return (data.pointee.ifi_ibytes, data.pointee.ifi_obytes)
        }
        return nil
    }
}

import Foundation

/// Mouse-over explanations: what a number is, what is good / bad, and the verdict for the current value.
/// Thresholds and sources (full quotes in docs/SOURCES.md):
/// - Ping: ITU-T G.114 (2003) - below 150 ms one-way "essentially transparent interactivity",
///   above 400 ms one-way "unacceptable". Ping here is a round trip (~2x one-way).
///   https://www.itu.int/rec/T-REC-G.114
/// - Download: Netflix help - HD "3 Mbps or higher", Full HD "5 Mbps", 4K "15 Mbps". https://help.netflix.com/en/node/306
/// - Wi-Fi RSSI: MetaGeek - -67 dBm "Very Good", -70 "Okay", -80 "Not Good", -90 "Unusable".
///   https://www.metageek.com/training/resources/understanding-rssi/
enum InfoText {
    /// Title line first, then explanation lines.
    typealias Tip = [String]

    static func verdict(ping ms: Double) -> String {
        ms < 100 ? "Good" : ms < 300 ? "OK" : ms < 800 ? "Bad" : "Very bad"
    }

    static func verdict(download mbps: Double) -> String {
        mbps < 3 ? "Bad" : mbps < 5 ? "OK" : mbps < 15 ? "Good" : "Very good"
    }

    static func verdict(rssi dbm: Int) -> String {
        dbm >= -67 ? "Good" : dbm >= -70 ? "OK" : dbm >= -80 ? "Weak" : "Unusable"
    }

    static func ping(_ ms: Double?) -> Tip {
        [title("Ping", ms.map { "\(Int($0)) ms" }, ms.map(verdict(ping:))),
         "Time for one round trip to Cloudflare (1.1.1.1), measured once a minute with a bare connection handshake (~250 bytes). Lower is better.",
         "Good: under 100 ms. OK: 100-300 ms. Bad: over 300 ms. Very bad: over 800 ms.",
         "Above ~300 ms video calls and remote desktops feel laggy.",
         "Source: ITU-T G.114 (150 ms one-way = transparent, 400 ms one-way = unacceptable)."]
    }

    static func download(_ mbps: Double?) -> Tip {
        [title("Download", mbps.map { String(format: "%.1f Mbps", $0) }, mbps.map(verdict(download:))),
         "Download speed from a tiny 256 KB test. On fast lines this is a lower bound - a short test cannot reach full speed.",
         "Bad: under 3 Mbps. OK: 3-5 (HD video). Good: 5-15 (Full HD). Very good: 15+ (4K).",
         "Source: Netflix help (HD 3 Mbps, Full HD 5 Mbps, 4K 15 Mbps)."]
    }

    static func stability(score: Int, label: String) -> Tip {
        [title("Stability", "\(score)/100", label.capitalized),
         "Starts at 100 for the last hour (or since you joined this network) and loses points per problem:",
         "drop -25, failed test -15, lost ping -5, minute down -10, ping spikes -20.",
         "Stable: 80 or more. Below 80: unstable. Down: no internet right now."]
    }

    static func count(_ name: String, _ value: Int, what: String, unit: String = "") -> Tip {
        [title(name, "\(value)\(unit)", value == 0 ? "Good" : "Bad"), what, "Good: 0. Anything above 0 means the connection had trouble."]
    }

    static func pingStat(_ name: String, _ ms: Double?, what: String) -> Tip {
        [title(name, ms.map { "\(Int($0)) ms" }, ms.map(verdict(ping:))), what,
         "Good: under 100 ms. OK: 100-300 ms. Bad: over 300 ms."]
    }

    static func rssi(_ dbm: Int, band: String, channel: Int, linkMbps: Double) -> Tip {
        [title("Wi-Fi signal", "\(dbm) dBm", verdict(rssi: dbm)),
         "Radio signal between this Mac and the Wi-Fi router (closer to 0 is stronger).",
         "Good: -67 or better (calls, video). OK: -70 (email, web). Weak: -80. Unusable: -90.",
         "\(band) channel \(channel). Link \(Int(linkMbps)) Mbps = radio speed to the router, not internet speed.",
         "Source: MetaGeek, Understanding RSSI."]
    }

    static func network(label: String, gateway: String, metered: Bool) -> Tip {
        ["Network: \(label)",
         "Router address \(gateway.isEmpty ? "unknown" : gateway).",
         metered ? "Metered: macOS treats this as limited data (hotspot or Low Data Mode), so apps should save data."
                 : "Not metered: macOS treats this connection as unlimited."]
    }

    static func publicIP(_ ip: String, location: String) -> Tip {
        ["Public IP: \(ip.isEmpty ? "unknown" : ip)",
         "The address the internet sees for you. Changes when you switch networks.",
         "\(location): the Cloudflare data center (and country) serving you - a rough location.",
         "Click to copy the IP."]
    }

    static func dataUsed(total: Int, tests: Int, testBytes: Int) -> Tip {
        ["Data this widget used today",
         "\(tests) speed test\(tests == 1 ? "" : "s") (~524 KB per paired test) = \(testBytes / 1000) KB; the rest is pings (~250 bytes each) and IP lookups.",
         "Automatic tests run at most every 3 hours. Clicking the card runs one now."]
    }

    static func speedTest(_ t: TestResult) -> Tip {
        let time = DateFormatter.localizedString(from: t.at, dateStyle: .medium, timeStyle: .short)
        guard let mbps = t.mbps else {
            return ["Speed test failed · \(time)", "A download or upload test did not finish - often the first sign the connection broke."]
        }
        return [title("Speed test", String(format: "%.1f Mbps", mbps), verdict(download: mbps)), time] + Array(download(mbps).dropFirst(2))
    }

    private static func title(_ name: String, _ value: String?, _ verdict: String?) -> String {
        [name + (value.map { ": \($0)" } ?? ": -"), verdict].compactMap { $0 }.joined(separator: " · ")
    }
}

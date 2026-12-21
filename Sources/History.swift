import Foundation

enum LinkState: String, Codable {
    case online
    case noInternet
    case offline

    var text: String {
        switch self {
        case .online: return "online"
        case .noInternet: return "no internet"
        case .offline: return "offline"
        }
    }
}

protocol Timestamped: Codable { var t: Date { get } }

/// One record per minute.
struct Sample: Timestamped {
    let t: Date
    let state: LinkState
    let pingMs: Double?
    let rxPeakMbps: Double
    let rxAvgMbps: Double
    let txAvgMbps: Double
    let burstMbps: Double?
    let bytesUsed: Int
    let link: String
    /// true when a speed test in this minute failed (often the first sign of a broken connection)
    var burstFailed: Bool? = nil
    /// TCP pings that got no answer in this minute
    var pingFails: Int? = nil
    /// Optional so existing download-only history remains readable.
    var uploadMbps: Double? = nil
    var uploadFailed: Bool? = nil
    var measurementSource: String? = nil
    var idleLatencyMs: Double? = nil
    var responsivenessRpm: Double? = nil
    var testCompletedAt: Date? = nil
    /// Latest attempt's error, distinct from the minute's aggregate failure flag.
    var testError: String? = nil
}

/// A change of state or network, written the moment it happens.
struct ConnectionEvent: Timestamped {
    let t: Date
    let state: LinkState
    let link: String
    /// human text, e.g. "back online (down 2 min)" or "speed test failed: timed out"
    var note: String? = nil
    /// true for a failed speed test
    var testFailed: Bool? = nil
}

/// Append-only JSONL file in Application Support that keeps the last 7 days.
final class JSONLStore<T: Timestamped> {
    static var keepSeconds: TimeInterval { 7 * 24 * 3600 }
    let fileURL: URL
    private(set) var items: [T] = []
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(name: String, directory: URL = defaultStoreDirectory()) {
        encoder.dateEncodingStrategy = .iso8601
        decoder.dateDecodingStrategy = .iso8601
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        fileURL = directory.appendingPathComponent(name)
        items = loadAndCompact()
    }

    func append(_ item: T) {
        items.append(item)
        guard var line = try? encoder.encode(item) else { return }
        line.append(0x0A)
        if let handle = try? FileHandle(forWritingTo: fileURL) {
            handle.seekToEndOfFile()
            handle.write(line)
            try? handle.close()
        } else {
            try? line.write(to: fileURL)
        }
    }

    func since(_ date: Date) -> [T] { items.filter { $0.t >= date } }

    private func loadAndCompact() -> [T] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        let cutoff = Date().addingTimeInterval(-Self.keepSeconds)
        let kept = data.split(separator: 0x0A)
            .compactMap { try? decoder.decode(T.self, from: Data($0)) }
            .filter { $0.t >= cutoff }
        let body = kept.compactMap { try? encoder.encode($0) }.map { $0 + [0x0A] }.reduce(Data(), +)
        try? body.write(to: fileURL)
        return kept
    }
}

/// Override with SPEEDWIDGET_DIR (used by tests to keep real history clean).
func defaultStoreDirectory() -> URL {
    if let dir = ProcessInfo.processInfo.environment["SPEEDWIDGET_DIR"] { return URL(fileURLWithPath: dir) }
    return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("speedwidget")
}

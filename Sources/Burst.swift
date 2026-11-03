import Foundation

struct BurstResult {
    let mbps: Double
    let bytesUsed: Int
}

/// One small download burst (256 KB) from Cloudflare's speed endpoint.
/// The rate is taken over the second half of the bytes only, so TCP slow start
/// at the beginning does not drag the number down as much.
enum Burst {
    static let bytes = 256_000
    /// Override with SPEEDWIDGET_BURST_URL to test failure handling.
    static let url = URL(string: ProcessInfo.processInfo.environment["SPEEDWIDGET_BURST_URL"]
        ?? "https://speed.cloudflare.com/__down?bytes=\(bytes)")!
    static let tlsOverheadEstimate = 6_000

    static func run() async throws -> BurstResult {
        let recorder = ChunkRecorder()
        let config = URLSessionConfiguration.ephemeral
        config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        config.timeoutIntervalForRequest = 20
        let session = URLSession(configuration: config, delegate: recorder, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let chunks = try await recorder.download(url, in: session)
        return BurstResult(mbps: try secondHalfMbps(chunks), bytesUsed: bytes + tlsOverheadEstimate)
    }

    /// Chunks are (time, cumulative bytes). Rate between the half-way chunk and the last chunk.
    static func secondHalfMbps(_ chunks: [(Date, Int)]) throws -> Double {
        guard let last = chunks.last, last.1 >= bytes,
              let half = chunks.first(where: { $0.1 >= bytes / 2 }) else {
            throw BurstError.incomplete(chunks.last?.1 ?? 0)
        }
        let seconds = max(last.0.timeIntervalSince(half.0), 0.001)
        return Double(last.1 - half.1) * 8 / seconds / 1_000_000
    }
}

enum BurstError: Error, CustomStringConvertible {
    case incomplete(Int)
    case badStatus(Int)

    var description: String {
        switch self {
        case .incomplete(let got): return "burst incomplete (\(got) bytes)"
        case .badStatus(let code): return "HTTP \(code)"
        }
    }
}

private final class ChunkRecorder: NSObject, URLSessionDataDelegate {
    private var chunks: [(Date, Int)] = []
    private var total = 0
    private var continuation: CheckedContinuation<[(Date, Int)], Error>?

    func download(_ url: URL, in session: URLSession) async throws -> [(Date, Int)] {
        try await withCheckedThrowingContinuation { cont in
            continuation = cont
            session.dataTask(with: url).resume()
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        total += data.count
        chunks.append((Date(), total))
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let code = (task.response as? HTTPURLResponse)?.statusCode ?? 0
        if let error { continuation?.resume(throwing: error) }
        else if code != 200 { continuation?.resume(throwing: BurstError.badStatus(code)) }
        else { continuation?.resume(returning: chunks) }
        continuation = nil
    }
}

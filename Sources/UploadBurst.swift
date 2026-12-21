import Foundation

/// Fixed-size upload estimate. Full request time includes setup and latency, so fast links read low.
enum UploadBurst {
    static let estimatedBytes = Burst.bytes + Burst.tlsOverheadEstimate
    /// Override for failure tests; never sends files or user data.
    static let url = URL(string: ProcessInfo.processInfo.environment["SPEEDWIDGET_UPLOAD_URL"]
        ?? "https://speed.cloudflare.com/__up?bytes=\(Burst.bytes)")!

    static func run() async throws -> BurstResult {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 20
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        let payload = Data(repeating: 0, count: Burst.bytes)
        let start = ProcessInfo.processInfo.systemUptime
        let (_, response) = try await session.upload(for: request, from: payload)
        let elapsed = ProcessInfo.processInfo.systemUptime - start
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw BurstError.badStatus((response as? HTTPURLResponse)?.statusCode ?? 0)
        }
        return BurstResult(mbps: try mbps(duration: elapsed), bytesUsed: estimatedBytes)
    }

    static func mbps(duration: TimeInterval) throws -> Double {
        guard duration.isFinite, duration > 0 else { throw BurstError.incomplete(0) }
        return Double(Burst.bytes) * 8 / duration / 1_000_000
    }
}

import Foundation

struct NetworkQualityError: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

struct NetworkQualityResult: Encodable {
    let downloadMbps: Double?
    let uploadMbps: Double?
    let idleLatencyMs: Double?
    let responsivenessRpm: Double?
    let error: String?
    let source = "networkQuality"

    // Keep the existing CLI download key; its source/meaning is now native throughput, not a tiny burst.
    enum CodingKeys: String, CodingKey {
        case downloadMbps = "burstMbps"
        case uploadMbps, idleLatencyMs, responsivenessRpm, error, source
    }

    static func parse(_ data: Data, exitStatus: Int32 = 0) throws -> Self {
        guard data.count <= 1_048_576,
              let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw NetworkQualityError("networkQuality returned invalid JSON")
        }
        func number(_ key: String, allowZero: Bool = false) -> Double? {
            guard let value = object[key] as? NSNumber, CFGetTypeID(value) != CFBooleanGetTypeID() else { return nil }
            let n = value.doubleValue
            return n.isFinite && (allowZero ? n >= 0 : n > 0) ? n : nil
        }
        let download = number("dl_throughput").map { $0 / 1_000_000 }
        let upload = number("ul_throughput").map { $0 / 1_000_000 }
        var error: String?
        if let code = object["error_code"], String(describing: code) != "0" {
            error = "networkQuality: \(object["error_domain"] ?? "error") (\(code))"
        } else if exitStatus != 0 {
            error = "networkQuality exited with status \(exitStatus)"
        } else if download == nil || upload == nil {
            error = "networkQuality did not return both download and upload throughput"
        }
        return Self(downloadMbps: download, uploadMbps: upload, idleLatencyMs: number("base_rtt", allowZero: true),
                    responsivenessRpm: number("responsiveness"), error: error)
    }
}

/// One manually requested system test. Blocking pipe I/O stays off the main queue.
final class NetworkQuality: @unchecked Sendable {
    static let arguments = ["-c", "-M", "30"]
    private let executable: URL
    private let timeout: TimeInterval
    private let lock = NSLock()
    private var active: Process?
    private var stopReason: String?

    init(executable: URL? = nil, timeout: TimeInterval = 45) {
        self.executable = executable ?? URL(fileURLWithPath:
            ProcessInfo.processInfo.environment["SPEEDWIDGET_NETWORK_QUALITY_EXECUTABLE"] ?? "/usr/bin/networkQuality")
        self.timeout = timeout
    }

    func run() async throws -> NetworkQualityResult {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                do { continuation.resume(returning: try self.runProcess()) }
                catch { continuation.resume(throwing: error) }
            }
        }
    }

    func cancel() {
        lock.lock()
        let process = active
        lock.unlock()
        if let process { stop(process, reason: "networkQuality cancelled") }
    }

    private func stop(_ process: Process, reason: String) {
        lock.lock()
        guard active === process, process.isRunning else { lock.unlock(); return }
        stopReason = reason
        process.terminate()
        lock.unlock()
        DispatchQueue.global().asyncAfter(deadline: .now() + 2) {
            self.lock.lock()
            defer { self.lock.unlock() }
            if self.active === process, process.isRunning { kill(process.processIdentifier, SIGKILL) }
        }
    }

    private func runProcess() throws -> NetworkQualityResult {
        let process = Process()
        let output = Pipe()
        process.executableURL = executable
        process.arguments = Self.arguments
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        lock.lock()
        guard active == nil else { lock.unlock(); throw NetworkQualityError("networkQuality is already running") }
        do { try process.run() }
        catch { lock.unlock(); throw NetworkQualityError("Cannot launch networkQuality: \(error.localizedDescription)") }
        active = process
        stopReason = nil
        lock.unlock()
        let deadline = DispatchWorkItem { self.stop(process, reason: "networkQuality timed out") }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: deadline)
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        deadline.cancel()
        lock.lock()
        let reason = stopReason
        active = nil
        lock.unlock()
        if let reason { throw NetworkQualityError(reason) }
        return try NetworkQualityResult.parse(data, exitStatus: process.terminationStatus)
    }
}

import Foundation

/// Plain-text log an AI (and you) can read: ~/Library/Application Support/speedwidget/widget.log
/// One line per entry with an ISO timestamp. Also mirrored to NSLog.
enum Log {
    static let url = defaultStoreDirectory().appendingPathComponent("widget.log")
    static let maxBytes = 1_000_000
    private static let stamp = ISO8601DateFormatter()

    static func write(_ message: String) {
        NSLog("speedwidget %@", message)
        let line = Data("\(stamp.string(from: Date())) \(message)\n".utf8)
        rotateIfLarge()
        if let h = try? FileHandle(forWritingTo: url) {
            h.seekToEndOfFile()
            h.write(line)
            try? h.close()
        } else {
            try? line.write(to: url)
        }
    }

    /// Keep the file small: when over 1 MB, move it to widget.log.1 (one generation).
    private static func rotateIfLarge() {
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
        guard size > maxBytes else { return }
        let old = url.appendingPathExtension("1")
        try? FileManager.default.removeItem(at: old)
        try? FileManager.default.moveItem(at: url, to: old)
    }
}

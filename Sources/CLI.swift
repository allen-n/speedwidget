import Foundation

/// Command line API (for Claude and scripts). All read commands cost 0 bytes of network.
///   speedwidget status            live status JSON; exit 2 if the widget is not running (status stale)
///   speedwidget history [hours]   per-minute samples as JSONL (default 6 h)
///   speedwidget events [hours]    connection events as JSONL (default 24 h)
///   speedwidget test              request a manual, data-heavy networkQuality test; print completed status
///   speedwidget --once            standalone networkQuality test (no background probe)
enum CLI {
    static let staleAfter: TimeInterval = 180
    static let testTimeout: TimeInterval = 65

    static func run(_ args: [String]) -> Int32? {
        guard let command = args.dropFirst().first else { return nil }
        let hours = args.count > 2 ? Double(args[2]) : nil
        switch command {
        case "status": return status()
        case "history": return dump(file: "history.jsonl", hours: hours ?? 6)
        case "events": return dump(file: "events.jsonl", hours: hours ?? 24)
        case "test": return test()
        case "help", "--help", "-h": print(usage); return 0
        default: return nil
        }
    }

    static let usage = """
    speedwidget status | history [hours] | events [hours] | test | --once
    test / --once: manual Apple networkQuality test; can use substantial data.
    status file: \(StatusFile().url.path)
    """

    static func status() -> Int32 {
        guard let data = try? Data(contentsOf: StatusFile().url), let text = String(data: data, encoding: .utf8) else {
            FileHandle.standardError.write("no status file - widget never ran\n".data(using: .utf8)!)
            return 2
        }
        print(text)
        guard let updated = updatedAt(data), Date().timeIntervalSince(updated) < staleAfter else {
            FileHandle.standardError.write("STALE: status older than \(Int(staleAfter)) s - widget not running\n".data(using: .utf8)!)
            return 2
        }
        return 0
    }

    static func dump(file: String, hours: Double) -> Int32 {
        let url = defaultStoreDirectory().appendingPathComponent(file)
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return 2 }
        let cutoff = Date().addingTimeInterval(-hours * 3600)
        let formatter = ISO8601DateFormatter()
        for line in text.split(separator: "\n") {
            guard let range = line.range(of: #""t":"([^"]+)""#, options: .regularExpression) else { continue }
            let stamp = line[range].dropFirst(5).dropLast()
            if let date = formatter.date(from: String(stamp)), date >= cutoff { print(line) }
        }
        return 0
    }

    static func test() -> Int32 {
        let before = Date()
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        DistributedNotificationCenter.default().postNotificationName(
            Monitor.runNowNotification, object: nil, userInfo: nil, deliverImmediately: true)
        while Date().timeIntervalSince(before) < testTimeout {
            Thread.sleep(forTimeInterval: 1)
            guard let data = try? Data(contentsOf: StatusFile().url),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  obj["testing"] as? Bool == false,
                  let at = (obj["testCompletedAt"] as? String).flatMap({ formatter.date(from: $0) }),
                  at > before else { continue }
            print(String(data: data, encoding: .utf8)!)
            return obj["lastFailedTest"] == nil ? 0 : 1
        }
        FileHandle.standardError.write("no new test result within \(Int(testTimeout)) s (widget running?)\n".data(using: .utf8)!)
        return 1
    }

    private static func updatedAt(_ data: Data) -> Date? {
        let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        return (obj?["updatedAt"] as? String).flatMap { ISO8601DateFormatter().date(from: $0) }
    }
}

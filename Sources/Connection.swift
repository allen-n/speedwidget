import CoreWLAN
import Foundation
import Network

/// Everything known about the current connection. Local facts cost 0 bytes;
/// public IP + Cloudflare location come from one ~200 byte trace, fetched only on network change.
struct ConnectionInfo {
    var interface = "?"
    var kind = "offline"
    var isMetered = false
    var gateway = ""
    var wifi: WifiInfo?
    var publicIP = ""
    var location = ""

    static let hotspotGatewayPrefix = "172.20.10."

    var isHotspot: Bool { gateway.hasPrefix(Self.hotspotGatewayPrefix) }

    /// Identity of the network: type + router address. Nil until the router is known.
    /// The metered flag is deliberately not part of it (it can flip on the same network).
    var networkKey: String? {
        gateway.isEmpty ? nil : "\(isHotspot ? "iPhone hotspot" : kind) via \(gateway)"
    }

    /// Short label used in history records and the first info line.
    var label: String {
        let base = isHotspot ? "iPhone hotspot" : kind
        return isMetered ? base + " · metered" : base
    }

    /// Second info line: radio quality for Wi-Fi, gateway otherwise.
    var radioLine: String {
        guard let wifi else { return gateway.isEmpty ? interface : "\(interface) via \(gateway)" }
        return "\(wifi.band) ch\(wifi.channel) · \(wifi.rssi) dBm · link \(Int(wifi.txRate)) Mbps"
    }

    var publicLine: String {
        publicIP.isEmpty ? "public IP unknown" : "\(publicIP) · \(location)"
    }
}

struct WifiInfo {
    let rssi: Int
    let noise: Int
    let txRate: Double
    let channel: Int
    let band: String

    static func current() -> WifiInfo? {
        guard let iface = CWWiFiClient.shared().interface(), iface.rssiValue() != 0 else { return nil }
        let bands: [CWChannelBand: String] = [.band2GHz: "2.4 GHz", .band5GHz: "5 GHz", .band6GHz: "6 GHz"]
        let channel = iface.wlanChannel()
        return WifiInfo(
            rssi: iface.rssiValue(), noise: iface.noiseMeasurement(), txRate: iface.transmitRate(),
            channel: channel?.channelNumber ?? 0, band: channel.flatMap { bands[$0.channelBand] } ?? "Wi-Fi"
        )
    }
}

enum ConnectionProbe {
    static let traceURL = URL(string: "https://1.1.1.1/cdn-cgi/trace")!

    /// Local facts from the path, 0 bytes.
    static func local(from path: NWPath) -> ConnectionInfo {
        var info = ConnectionInfo()
        guard path.status == .satisfied else { return info }
        let iface = path.availableInterfaces.first
        info.interface = iface?.name ?? "?"
        info.kind = kindName(iface?.type)
        info.isMetered = path.isExpensive || path.isConstrained
        info.gateway = defaultGateway()
        info.wifi = iface?.type == .wifi ? WifiInfo.current() : nil
        return info
    }

    /// Public IP + Cloudflare colo/country. One tiny request.
    static func publicInfo() async -> (ip: String, location: String)? {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 10
        guard let (data, _) = try? await URLSession(configuration: config).data(from: traceURL),
              let text = String(data: data, encoding: .utf8) else { return nil }
        let pairs = Dictionary(text.split(separator: "\n").compactMap { line -> (String, String)? in
            let parts = line.split(separator: "=", maxSplits: 1).map(String.init)
            return parts.count == 2 ? (parts[0], parts[1]) : nil
        }, uniquingKeysWith: { a, _ in a })
        return (pairs["ip"] ?? "", "\(pairs["colo"] ?? "?") \(pairs["loc"] ?? "")")
    }

    private static func kindName(_ type: NWInterface.InterfaceType?) -> String {
        switch type {
        case .wifi: return "Wi-Fi"
        case .wiredEthernet: return "Ethernet"
        case .cellular: return "Cellular"
        default: return "Other"
        }
    }

    private static func defaultGateway() -> String {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/sbin/route")
        proc.arguments = ["-n", "get", "default"]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = FileHandle.nullDevice
        guard (try? proc.run()) != nil else { return "" }
        proc.waitUntilExit()
        let out = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        let line = out.split(separator: "\n").first { $0.contains("gateway:") }
        return line?.split(separator: ":").last?.trimmingCharacters(in: .whitespaces) ?? ""
    }
}

import CoreWLAN
import Foundation
import Network

/// Local connection facts, read without external requests.
/// Legacy public-IP/location properties remain only for old renderer fixtures; no lookup is performed.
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
    /// Local facts from the path, 0 bytes.
    static func local(from path: NWPath) -> ConnectionInfo {
        var info = ConnectionInfo()
        guard path.status == .satisfied else { return info }
        let iface = path.availableInterfaces.first
        info.interface = iface?.name ?? "?"
        info.kind = kindName(iface?.type)
        info.isMetered = path.isExpensive || path.isConstrained
        info.gateway = Gateway.defaultIPv4()
        info.wifi = iface?.type == .wifi ? WifiInfo.current() : nil
        return info
    }

    private static func kindName(_ type: NWInterface.InterfaceType?) -> String {
        switch type {
        case .wifi: return "Wi-Fi"
        case .wiredEthernet: return "Ethernet"
        case .cellular: return "Cellular"
        default: return "Other"
        }
    }
}

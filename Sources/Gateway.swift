import Darwin
import Foundation

/// IPv4 default gateway read straight from the kernel routing table (sysctl NET_RT_FLAGS).
/// 0 bytes of network, no child process, works inside the App Sandbox.
enum Gateway {
    /// Address of the primary (not interface-scoped) IPv4 default route, "" if there is none.
    static func defaultIPv4() -> String {
        guard let table = routingTable() else { return "" }
        return table.withUnsafeBytes { raw in parse(raw) }
    }

    private static func routingTable() -> [UInt8]? {
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, AF_INET, NET_RT_FLAGS, RTF_GATEWAY]
        var size = 0
        guard sysctl(&mib, UInt32(mib.count), nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, UInt32(mib.count), &buffer, &size, nil, 0) == 0 else { return nil }
        return Array(buffer.prefix(size))
    }

    /// Walks the rt_msghdr records; returns the gateway of the first unscoped route to 0.0.0.0.
    private static func parse(_ raw: UnsafeRawBufferPointer) -> String {
        var offset = 0
        while offset + MemoryLayout<rt_msghdr>.size <= raw.count {
            let header = raw.loadUnaligned(fromByteOffset: offset, as: rt_msghdr.self)
            let length = Int(header.rtm_msglen)
            guard length > 0 else { break }
            defer { offset += length }
            guard header.rtm_flags & RTF_IFSCOPE == 0,
                  header.rtm_addrs & RTA_DST != 0, header.rtm_addrs & RTA_GATEWAY != 0 else { continue }
            let addrs = offset + MemoryLayout<rt_msghdr>.size
            guard let (dst, next) = ipv4(raw, at: addrs, end: offset + length), dst == "0.0.0.0",
                  let (gateway, _) = ipv4(raw, at: next, end: offset + length) else { continue }
            return gateway
        }
        return ""
    }

    /// Reads one sockaddr; returns its IPv4 text (nil if it is not AF_INET) and the offset of the next one.
    private static func ipv4(_ raw: UnsafeRawBufferPointer, at offset: Int, end: Int) -> (String, Int)? {
        guard offset + 2 <= end else { return nil }
        let length = Int(raw[offset])
        let next = offset + (length == 0 ? 4 : (length + 3) & ~3)
        guard raw[offset + 1] == UInt8(AF_INET), offset + MemoryLayout<sockaddr_in>.size <= end else { return nil }
        let sin = raw.loadUnaligned(fromByteOffset: offset, as: sockaddr_in.self)
        var addr = sin.sin_addr
        var text = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
        guard inet_ntop(AF_INET, &addr, &text, socklen_t(INET_ADDRSTRLEN)) != nil else { return nil }
        return (String(cString: text), next)
    }
}

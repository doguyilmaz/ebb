import Darwin
import Foundation
import SystemConfiguration

enum SystemActivityNetworkReader {
    static func read(names: inout [String: String]) -> SystemActivityNetworkCounter? {
        let ipv4 = SCDynamicStoreCopyValue(nil, "State:/Network/Global/IPv4" as CFString) as? [String: Any]
        let ipv6 = SCDynamicStoreCopyValue(nil, "State:/Network/Global/IPv6" as CFString) as? [String: Any]
        guard let bsd = (ipv4?["PrimaryInterface"] ?? ipv6?["PrimaryInterface"]) as? String else { return nil }
        let index = if_nametoindex(bsd)
        guard index > 0, index <= UInt16.max else { return nil }
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, AF_UNSPEC, NET_RT_IFLIST2, 0]
        var size = 0
        guard sysctl(&mib, UInt32(mib.count), nil, &size, nil, 0) == 0, size > 0, size <= 2_097_152 else { return nil }
        var bytes = [UInt8](repeating: 0, count: size)
        let status = bytes.withUnsafeMutableBytes { buffer in
            sysctl(&mib, UInt32(mib.count), buffer.baseAddress, &size, nil, 0)
        }
        guard status == 0, size <= bytes.count else { return nil }
        if size < bytes.count { bytes.removeLast(bytes.count - size) }
        guard let counters = SystemActivityRouteParser.counters(in: bytes, index: UInt16(index)) else { return nil }
        let id = "\(bsd):\(index)"
        if names[id] == nil {
            if names.count >= 32 { names.removeAll(keepingCapacity: true) }
            names[id] = displayName(bsd)
        }
        return SystemActivityNetworkCounter(id: id, name: names[id] ?? bsd, counters: counters)
    }

    private static func displayName(_ bsd: String) -> String {
        if bsd.hasPrefix("utun") || bsd.hasPrefix("ppp") { return "VPN (\(bsd))" }
        if let interfaces = SCNetworkInterfaceCopyAll() as? [SCNetworkInterface],
           let interface = interfaces.first(where: { SCNetworkInterfaceGetBSDName($0) as String? == bsd }) {
            let type = SCNetworkInterfaceGetInterfaceType(interface)
            if type == kSCNetworkInterfaceTypeIEEE80211 { return "Wi-Fi (\(bsd))" }
            if type == kSCNetworkInterfaceTypeEthernet { return "Ethernet (\(bsd))" }
        }
        return bsd
    }
}

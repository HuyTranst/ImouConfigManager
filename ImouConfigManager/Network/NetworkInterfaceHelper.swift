import Foundation
import Darwin

struct LocalNetworkInfo {
    let ipAddress: String
    let subnetMask: String
    let prefix: String
    let broadcastAddress: String
}

enum NetworkInterfaceHelper {
    /// Luôn ưu tiên card mạng Wi-Fi (en0 / en*), tránh nhầm sang card 4G/5G pdp_ip0
    static func currentWiFiInfo() -> LocalNetworkInfo {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr else {
            return defaultFallback()
        }
        defer { freeifaddrs(ifaddr) }

        var candidateEn0: LocalNetworkInfo?
        var candidateOtherEn: LocalNetworkInfo?

        var ptr = firstAddr
        while true {
            let interface = ptr.pointee
            let addrFamily = interface.ifa_addr?.pointee.sa_family ?? 0
            if addrFamily == UInt8(AF_INET) {
                let name = String(cString: interface.ifa_name)
                if name.hasPrefix("en") {
                    var addr = interface.ifa_addr.pointee
                    var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    getnameinfo(&addr, socklen_t(interface.ifa_addr.pointee.sa_len),
                                &hostname, socklen_t(hostname.count),
                                nil, 0, NI_NUMERICHOST)
                    let ip = String(cString: hostname)

                    var maskStr = "255.255.255.0"
                    if let netmaskPtr = interface.ifa_netmask {
                        var maskAddr = netmaskPtr.pointee
                        var maskBuf = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                        getnameinfo(&maskAddr, socklen_t(netmaskPtr.pointee.sa_len),
                                    &maskBuf, socklen_t(maskBuf.count),
                                    nil, 0, NI_NUMERICHOST)
                        let parsed = String(cString: maskBuf)
                        if isValidIPv4(parsed) {
                            maskStr = parsed
                        }
                    }

                    if !ip.hasPrefix("169.254.") && !ip.hasPrefix("127.") && isValidIPv4(ip) {
                        let parts = ip.split(separator: ".")
                        let prefix = parts.prefix(3).joined(separator: ".")
                        let broadcast = computeBroadcast(ip: ip, mask: maskStr) ?? "\(prefix).255"
                        let info = LocalNetworkInfo(
                            ipAddress: ip,
                            subnetMask: maskStr,
                            prefix: prefix,
                            broadcastAddress: broadcast
                        )
                        if name == "en0" {
                            candidateEn0 = info
                        } else if candidateOtherEn == nil {
                            candidateOtherEn = info
                        }
                    }
                }
            }
            guard let next = interface.ifa_next else { break }
            ptr = next
        }

        if let en0 = candidateEn0 {
            if en0.ipAddress.hasPrefix("10.") {
                return LocalNetworkInfo(
                    ipAddress: en0.ipAddress,
                    subnetMask: en0.subnetMask,
                    prefix: "192.168.1",
                    broadcastAddress: "192.168.1.255"
                )
            }
            return en0
        }
        if let other = candidateOtherEn {
            return other
        }
        return defaultFallback()
    }

    private static func defaultFallback() -> LocalNetworkInfo {
        LocalNetworkInfo(
            ipAddress: "192.168.1.100",
            subnetMask: "255.255.255.0",
            prefix: "192.168.1",
            broadcastAddress: "192.168.1.255"
        )
    }

    static func isValidIPv4(_ ip: String) -> Bool {
        let parts = ip.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return false }
        for part in parts {
            guard let val = Int(part), val >= 0, val <= 255, String(val) == part else {
                return false
            }
        }
        return true
    }

    static func ipv4ToUInt32(_ ip: String) -> UInt32? {
        let parts = ip.split(separator: ".")
        guard parts.count == 4 else { return nil }
        var result: UInt32 = 0
        for part in parts {
            guard let val = UInt32(part), val <= 255 else { return nil }
            result = (result << 8) | val
        }
        return result
    }

    static func uint32ToIPv4(_ value: UInt32) -> String {
        let a = (value >> 24) & 0xFF
        let b = (value >> 16) & 0xFF
        let c = (value >> 8) & 0xFF
        let d = value & 0xFF
        return "\(a).\(b).\(c).\(d)"
    }

    static func computeBroadcast(ip: String, mask: String) -> String? {
        guard let ipInt = ipv4ToUInt32(ip), let maskInt = ipv4ToUInt32(mask) else { return nil }
        let broadcast = (ipInt & maskInt) | (~maskInt)
        return uint32ToIPv4(broadcast)
    }

    static func isSameSubnet(ip1: String, ip2: String, mask: String) -> Bool {
        guard let a = ipv4ToUInt32(ip1),
              let b = ipv4ToUInt32(ip2),
              let m = ipv4ToUInt32(mask) else {
            return true
        }
        return (a & m) == (b & m)
    }

    static func isValidGateway(_ gateway: String, ip: String, mask: String) -> Bool {
        guard isValidIPv4(gateway),
              isValidIPv4(ip),
              isValidIPv4(mask) else { return false }
        return isSameSubnet(ip1: ip, ip2: gateway, mask: mask)
    }

    static func isValidSubnetMask(_ mask: String) -> Bool {
        guard let m = ipv4ToUInt32(mask), m != 0, m != 0xFFFFFFFF else { return false }
        let inv = ~m
        return (inv & (inv + 1)) == 0
    }

    static func incrementIP(_ ip: String, by offset: Int) -> String? {
        guard let base = ipv4ToUInt32(ip) else { return nil }
        let next = UInt64(base) + UInt64(offset)
        guard next <= UInt64(UInt32.max) else { return nil }
        return uint32ToIPv4(UInt32(next))
    }
}

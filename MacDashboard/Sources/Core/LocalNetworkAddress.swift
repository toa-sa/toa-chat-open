import Darwin
import Foundation

enum LocalNetworkAddress {
    static func isPrivateIPv4(_ ip: String) -> Bool {
        let parts = ip.split(separator: ".").compactMap { Int($0) }
        guard parts.count == 4 else { return false }
        let first = parts[0], second = parts[1]
        if first == 10 { return true }
        if first == 192 && second == 168 { return true }
        if first == 172 && (16...31).contains(second) { return true }
        if first == 169 && second == 254 { return true }
        return false
    }

    static func pickIPv4(from addresses: [String]) -> String? {
        let candidates = addresses.filter { isPrivateIPv4($0) && $0 != "127.0.0.1" }
        return candidates.first(where: { $0.hasPrefix("192.168.") })
            ?? candidates.first(where: { $0.hasPrefix("10.") })
            ?? candidates.first(where: { $0.hasPrefix("172.") })
            ?? candidates.first
    }

    static func currentIPv4() -> String? {
        var addresses: [String] = []
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }
        var pointer: UnsafeMutablePointer<ifaddrs>? = first
        while let current = pointer {
            let flags = Int32(current.pointee.ifa_flags)
            if let address = current.pointee.ifa_addr, address.pointee.sa_family == UInt8(AF_INET),
               (flags & IFF_UP) != 0, (flags & IFF_LOOPBACK) == 0 {
                var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                if getnameinfo(address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                    let ip = String(cString: host)
                    if isPrivateIPv4(ip) { addresses.append(ip) }
                }
            }
            pointer = current.pointee.ifa_next
        }
        return pickIPv4(from: addresses)
    }
}

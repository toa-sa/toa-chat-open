import Darwin
import Foundation

struct LocalEndpoint: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    var name: String
    var url: String

    init(id: UUID = UUID(), name: String, url: String) {
        self.id = id
        self.name = name
        self.url = url
    }

    var host: String {
        (URL(string: url)?.host ?? "").lowercased()
    }

    /// أول ثلاثة أجزاء من عنوان IPv4، مثل 192.168.1.x
    var subnetPrefix: String? {
        LocalNetworkInfo.subnetPrefix(of: host)
    }

    var networkLabel: String? {
        guard let prefix = subnetPrefix else { return nil }
        return "\(prefix).x"
    }
}

enum LocalNetworkInfo {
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

    static func subnetPrefix(of ip: String) -> String? {
        let parts = ip.split(separator: ".")
        guard parts.count == 4 else { return nil }
        return parts.prefix(3).joined(separator: ".")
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

enum LocalEndpointSelection {
    static func resolved(
        _ endpoints: [LocalEndpoint],
        currentIPv4: String?,
        lastWorkingURL: String? = nil
    ) -> LocalEndpoint? {
        guard !endpoints.isEmpty else { return nil }
        if let lastWorkingURL, let remembered = endpoints.first(where: { $0.url == lastWorkingURL }) {
            return remembered
        }
        if let prefix = currentIPv4.flatMap(LocalNetworkInfo.subnetPrefix(of:)),
           let match = endpoints.first(where: { $0.subnetPrefix == prefix }) {
            return match
        }
        return endpoints.first
    }

    /// ترتيب المحاولة: آخر عنوان نجح، ثم العنوان المطابق لشبكة الآيفون، ثم الباقي.
    static func candidates(
        _ endpoints: [LocalEndpoint],
        currentIPv4: String?,
        lastWorkingURL: String? = nil
    ) -> [LocalEndpoint] {
        guard !endpoints.isEmpty else { return [] }
        var ordered: [LocalEndpoint] = []
        func add(_ endpoint: LocalEndpoint?) {
            guard let endpoint, !ordered.contains(where: { $0.id == endpoint.id }) else { return }
            ordered.append(endpoint)
        }
        if let lastWorkingURL, let remembered = endpoints.first(where: { $0.url == lastWorkingURL }) {
            add(remembered)
        }
        if let prefix = currentIPv4.flatMap(LocalNetworkInfo.subnetPrefix(of:)),
           let match = endpoints.first(where: { $0.subnetPrefix == prefix }) {
            add(match)
        }
        endpoints.forEach { add($0) }
        return ordered
    }
}

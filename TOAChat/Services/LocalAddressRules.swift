import Foundation

/// قواعد تمييز العناوين المحلية/الخاصة التي يُسمح لها بـHTTP بدون TLS.
enum LocalAddressRules {
    static func isLocalHost(_ rawHost: String) -> Bool {
        var host = rawHost.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if host.hasPrefix("["), host.hasSuffix("]") { host = String(host.dropFirst().dropLast()) }
        if host.isEmpty { return false }
        if host == "localhost" || host == "127.0.0.1" || host == "::1" { return true }
        if host.hasSuffix(".local") || host.hasSuffix(".lan") || host.hasSuffix(".home") || host.hasSuffix(".internal") {
            return true
        }
        // اسم جهاز بدون نقطة (مثل mac-studio) يُعتبر محليًا.
        if !host.contains(".") && !host.contains(":") { return true }

        if let ipv4 = parseIPv4(host) {
            let first = ipv4[0], second = ipv4[1]
            if first == 10 { return true }
            if first == 192 && second == 168 { return true }
            if first == 172 && (16...31).contains(second) { return true }
            if first == 169 && second == 254 { return true }
            return false
        }
        if host.contains(":") {
            // IPv6 محلية: ULA fc00::/7 أو link-local fe80::/10
            return host.hasPrefix("fc") || host.hasPrefix("fd") || host.hasPrefix("fe80:")
        }
        return false
    }

    static func isLocalServerURL(_ url: URL) -> Bool {
        guard let host = url.host else { return false }
        return isLocalHost(host)
    }

    private static func parseIPv4(_ host: String) -> [Int]? {
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return nil }
        var values: [Int] = []
        for part in parts {
            guard let value = Int(part), (0...255).contains(value), String(value) == String(part) else { return nil }
            values.append(value)
        }
        return values
    }
}

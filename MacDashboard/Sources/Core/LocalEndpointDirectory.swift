import Foundation

/// عنوان محلي محفوظ للماك على شبكة معيّنة (البيت أو الراوتر المتنقل مثلًا).
struct LocalEndpointEntry: Codable, Equatable, Identifiable, Sendable {
    var subnetPrefix: String
    var name: String
    var ip: String

    var id: String { subnetPrefix }

    func url(port: Int) -> String {
        "http://\(ip):\(port)"
    }
}

/// يحفظ عناوين الماك المحلية حسب بادئة الشبكة، حتى تبقى روابط البيت والمتنقل جاهزة للنسخ من لوحة الماك.
enum LocalEndpointDirectory {
    static let defaultsKey = "toachat.dashboard.localEndpoints"

    /// لا توجد عناوين افتراضية: تُسجَّل الشبكات تلقائيًا عند اتصال الماك بها.
    static let defaultSeeds: [LocalEndpointEntry] = []

    static func subnetPrefix(of ip: String) -> String? {
        let parts = ip.split(separator: ".")
        guard parts.count == 4 else { return nil }
        return parts.prefix(3).joined(separator: ".")
    }

    static func defaultName(for prefix: String) -> String {
        "شبكة \(prefix).x"
    }

    static func load(defaults: UserDefaults = .standard) -> [LocalEndpointEntry] {
        guard let data = defaults.data(forKey: defaultsKey),
              let decoded = try? JSONDecoder().decode([LocalEndpointEntry].self, from: data),
              !decoded.isEmpty else {
            return defaultSeeds
        }
        return decoded
    }

    @discardableResult
    static func record(ip: String, defaults: UserDefaults = .standard) -> [LocalEndpointEntry] {
        var entries = load(defaults: defaults)
        guard let prefix = subnetPrefix(of: ip), !ip.isEmpty else { return entries }
        if let index = entries.firstIndex(where: { $0.subnetPrefix == prefix }) {
            entries[index].ip = ip
        } else {
            entries.append(LocalEndpointEntry(subnetPrefix: prefix, name: defaultName(for: prefix), ip: ip))
        }
        if let data = try? JSONEncoder().encode(entries) {
            defaults.set(data, forKey: defaultsKey)
        }
        return entries
    }
}

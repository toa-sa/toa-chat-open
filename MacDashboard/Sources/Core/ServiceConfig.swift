import Foundation

struct ServiceConfig: Equatable, Sendable {
    let port: Int
    let hasRemote: Bool
    /// كلمة سر خدمة الماك. تُستخدم للفحص المحلي فقط — لا تُعرض ولا تُنسخ ولا تُسجَّل.
    let password: String
}

enum ServiceConfigError: Error, Equatable {
    case unreadable(String)
    case malformed
}

enum ServiceConfigReader {
    static func read(json: String) throws -> ServiceConfig {
        guard let data = json.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ServiceConfigError.malformed
        }
        let port = (object["port"] as? Int) ?? ServiceTool.defaultPort
        let remote = object["remote"] as? [String: Any] ?? [:]
        let password = (object["password"] as? String) ?? ""
        return ServiceConfig(port: port, hasRemote: !remote.isEmpty, password: password)
    }

    static func read(fromFile path: String, fileManager: FileManager = .default) throws -> ServiceConfig {
        guard let data = fileManager.contents(atPath: path),
              let text = String(data: data, encoding: .utf8) else {
            throw ServiceConfigError.unreadable(path)
        }
        return try read(json: text)
    }
}

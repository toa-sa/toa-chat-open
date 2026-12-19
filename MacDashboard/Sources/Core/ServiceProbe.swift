import Foundation

enum ServiceHealth: Equatable, Sendable {
    case running(version: String)
    case unauthorized
    case unreachable
}

/// يفحص خدمة الماك محليًا على 127.0.0.1 فقط. لا شبكة خارجية، ولا تسجيل لكلمة السر.
enum ServiceProbe {
    static func makeRequest(config: ServiceConfig) -> URLRequest {
        let url = URL(string: "http://127.0.0.1:\(config.port)/api/info")!
        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        let auth = Data("\(ServiceTool.directoryName):\(config.password)".utf8).base64EncodedString()
        request.setValue("Basic \(auth)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    static func probe(config: ServiceConfig, session: URLSession = .shared) async -> ServiceHealth {
        do {
            let (data, response) = try await session.data(for: makeRequest(config: config))
            guard let http = response as? HTTPURLResponse else { return .unreachable }
            switch http.statusCode {
            case 200:
                let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
                let version = object?["version"] as? String
                return .running(version: version ?? "")
            case 401:
                return .unauthorized
            default:
                return .unreachable
            }
        } catch {
            return .unreachable
        }
    }
}

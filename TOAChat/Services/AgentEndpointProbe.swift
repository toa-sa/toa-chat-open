import Foundation

/// فحص سريع لوصول العنوان قبل محاولة الاتصال الكامل، حتى لا ينتظر التطبيق طويلًا على عنوان غير متاح.
enum AgentEndpointProbe {
    static func isReachable(url: URL, password: String, timeout: TimeInterval = 3) async -> Bool {
        guard AgentServerClient.isAllowedServerURL(url) else { return false }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = timeout
        configuration.timeoutIntervalForResource = timeout
        configuration.waitsForConnectivity = false
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        var request = URLRequest(url: url.appendingPathComponent("api/info"))
        request.httpMethod = "GET"
        request.timeoutInterval = timeout
        let credentials = Data("\(AgentServerClient.protocolUsername):\(password)".utf8).base64EncodedString()
        request.setValue("Basic \(credentials)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        do {
            let (_, response) = try await session.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            return status == 200 || status == 401 || status == 403
        } catch {
            return false
        }
    }
}

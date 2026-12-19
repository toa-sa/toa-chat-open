import Foundation

enum RemoteAccessError: Error, Equatable {
    case cliUnavailable
    case commandFailed(String)
}

/// يشغّل ويطفي الباب العام لخدمة الماك.
///
/// تنبيه: `service set remote …` **يعيد تشغيل خدمة الماك**، وأي جلسة قائمة تنقطع لحظيًا.
/// الواجهة مسؤولة عن تأكيد المستخدم قبل أي تبديل.
final class RemoteAccessController: Sendable {
    private let runner: CommandRunning
    private let cliPath: String?
    private let configPath: String
    private let port: Int

    init(runner: CommandRunning, cliPath: String?, configPath: String, port: Int) {
        self.runner = runner
        self.cliPath = cliPath
        self.configPath = configPath
        self.port = port
    }

    func isOpen(fileManager: FileManager = .default) throws -> Bool {
        try ServiceConfigReader.read(fromFile: configPath, fileManager: fileManager).hasRemote
    }

    func open() throws { try setRemote(true) }
    func close() throws { try setRemote(false) }
    func openAsync() async throws { try await setRemoteAsync(true) }
    func closeAsync() async throws { try await setRemoteAsync(false) }

    private func setRemote(_ value: Bool) throws {
        guard let cliPath else { throw RemoteAccessError.cliUnavailable }
        let result = try runner.run(cliPath, ["service", "set", "remote", value ? "true" : "false"])
        try Self.validate(result)
    }

    private func setRemoteAsync(_ value: Bool) async throws {
        guard let cliPath else { throw RemoteAccessError.cliUnavailable }
        let runner = self.runner
        let result = try await Task.detached(priority: .userInitiated) {
            try runner.run(cliPath, ["service", "set", "remote", value ? "true" : "false"])
        }.value
        try Self.validate(result)
    }

    private static func validate(_ result: CommandResult) throws {
        guard result.exitCode == 0 else {
            let message = result.stderr.isEmpty ? result.stdout : result.stderr
            throw RemoteAccessError.commandFailed(message.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    /// الرابط العام الحالي من خدمة الماك نفسها. يرجع لا شيء إذا ما فيه رابط HTTPS.
    /// لا يُسجَّل ولا يُعرض أي سر.
    func currentURL(config: ServiceConfig, session: URLSession = .shared) async -> String? {
        do {
            let (data, response) = try await session.data(for: ServiceProbe.makeRequest(config: config))
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            let urls = (object?["urls"] as? [Any]) ?? []
            return urls.compactMap { $0 as? String }.first { $0.hasPrefix("https://") }
        } catch {
            return nil
        }
    }
}

import Foundation

enum TailscaleBackend: Equatable, Sendable {
    case running
    case stopped
    case needsLogin
    case unknown(String)
}

struct TailscaleInfo: Equatable, Sendable {
    let backend: TailscaleBackend
    let dnsName: String?
    let httpsEnabled: Bool
    let onlinePeers: Int
    let totalPeers: Int
    let exitNodeName: String?
    var serveConfigured: Bool
}

enum TailscaleError: Error, Equatable {
    case cliUnavailable
    case badOutput
}

/// يقرأ مخرجات Tailscale الحقيقية. لا يكتب ولا يغيّر أي إعداد.
enum TailscaleStatusParser {
    static func parseStatus(_ data: Data) -> TailscaleInfo? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }

        let rawState = (object["BackendState"] as? String) ?? ""
        let backend: TailscaleBackend
        switch rawState {
        case "Running": backend = .running
        case "Stopped": backend = .stopped
        case "NeedsLogin": backend = .needsLogin
        default: backend = .unknown(rawState)
        }

        var dnsName: String? = (object["Self"] as? [String: Any])?["DNSName"] as? String
        if let value = dnsName, value.hasSuffix(".") { dnsName = String(value.dropLast()) }
        if dnsName?.isEmpty == true { dnsName = nil }

        let certDomains = (object["CertDomains"] as? [Any]) ?? []
        let peers = (object["Peer"] as? [String: Any]) ?? [:]
        let online = peers.values.filter { ($0 as? [String: Any])?["Online"] as? Bool == true }.count
        let exitNode = peers.values
            .compactMap { $0 as? [String: Any] }
            .first { $0["ExitNode"] as? Bool == true }?["HostName"] as? String

        return TailscaleInfo(
            backend: backend,
            dnsName: dnsName,
            httpsEnabled: !certDomains.isEmpty,
            onlinePeers: online,
            totalPeers: peers.count,
            exitNodeName: exitNode,
            serveConfigured: false
        )
    }

    static func parseServe(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return false }
        if trimmed.localizedCaseInsensitiveContains("no serve config") { return false }
        if trimmed.localizedCaseInsensitiveContains("no serve") { return false }
        return true
    }
}

struct TailscaleReader: Sendable {
    let runner: CommandRunning
    let cliPath: String?

    func read() throws -> TailscaleInfo {
        guard let cliPath else { throw TailscaleError.cliUnavailable }
        let status = try runner.run(cliPath, ["status", "--json"])
        guard var info = TailscaleStatusParser.parseStatus(Data(status.stdout.utf8)) else {
            throw TailscaleError.badOutput
        }
        if let serve = try? runner.run(cliPath, ["serve", "status"]) {
            info.serveConfigured = TailscaleStatusParser.parseServe(serve.stdout)
        }
        return info
    }
}

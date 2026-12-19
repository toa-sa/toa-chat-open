import Foundation

final class AppSettings {
    static let agentServerURLKey = "agentServerURL"
    static let agentEndpointDidChange = Notification.Name("AgentEndpointDidChange")
    static let appLockEnabledKey = "appLockEnabled"
    static let transferConsentKey = "transferHasConfirmedConsent"
    static let arabicReplyKey = "arabicReplyDefault"
    static let webSearchKey = "webSearchEnabled"

    let defaults: UserDefaults
    let keychain: KeychainStore
    init(defaults: UserDefaults = .standard, keychain: KeychainStore = KeychainStoreImpl()) {
        self.defaults = defaults
        self.keychain = keychain
    }

    var agentServerURL: String? {
        get {
            if let stored = try? keychain.getString(KeychainKey.agentServerURL), !stored.isEmpty { return stored }
            if let legacy = defaults.string(forKey: Self.agentServerURLKey), !legacy.isEmpty {
                try? keychain.setString(legacy, for: KeychainKey.agentServerURL)
                defaults.removeObject(forKey: Self.agentServerURLKey)
                return legacy
            }
            return nil
        }
        set {
            try? keychain.setString(newValue, for: KeychainKey.agentServerURL)
            defaults.removeObject(forKey: Self.agentServerURLKey)
        }
    }
    var appLockEnabled: Bool {
        get { defaults.bool(forKey: Self.appLockEnabledKey) }
        set { defaults.set(newValue, forKey: Self.appLockEnabledKey) }
    }
    var themeMode: ThemeMode {
        get { ThemeManager.mode(from: defaults.string(forKey: ThemeManager.storageKey)) }
        set { defaults.set(newValue.rawValue, forKey: ThemeManager.storageKey) }
    }
    static var webSearchDefault: Bool {
        let d = UserDefaults.standard
        if d.object(forKey: webSearchKey) == nil { return true }
        return d.bool(forKey: webSearchKey)
    }
    static var arabicReplyDefault: Bool {
        let d = UserDefaults.standard
        if d.object(forKey: arabicReplyKey) == nil { return true }
        return d.bool(forKey: arabicReplyKey)
    }
    var agentPassword: String? {
        get { try? keychain.getString(KeychainKey.agentPassword) }
        set { try? keychain.setString(newValue, for: KeychainKey.agentPassword) }
    }
}


enum AgentEndpointMode: String, CaseIterable, Identifiable, Sendable {
    case local
    case tailscale
    case openTunnel

    var id: String { rawValue }

    var title: String {
        switch self {
        case .local: return "الشبكة المحلية"
        case .tailscale: return "Tailscale"
        case .openTunnel: return "OpenTunnel"
        }
    }

    var keychainKey: String {
        switch self {
        case .local: return KeychainKey.agentServerURLLocal
        case .tailscale: return KeychainKey.agentServerURLTailscale
        case .openTunnel: return KeychainKey.agentServerURLOpenTunnel
        }
    }

    var networkFailureHint: String {
        switch self {
        case .local:
            return "ما وصلنا للماك عبر الشبكة المحلية. تأكد أنك على شبكة البيت، أو أن Tailscale شغال والراوتر يعرض الشبكة، أو بدّل المسار إلى OpenTunnel."
        case .tailscale:
            return "ما وصلنا للماك عبر Tailscale. تأكد أن Tailscale شغال على الجوال وعلى الماك مع Serve، أو استخدم الشبكة المحلية مع Tailscale على الراوتر، أو بدّل المسار إلى OpenTunnel."
        case .openTunnel:
            return "ما وصلنا للماك عبر OpenTunnel. تأكد أن الباب العام مفتوح والرابط محدّث، أو افتحه من لوحة الاتصال."
        }
    }
}

enum AgentEndpointStore {
    static let modeKey = "agentEndpointMode"
    static let lastWorkingLocalKey = "agentLocalLastWorkingURL"

    static func inferredMode(for urlString: String) -> AgentEndpointMode {
        let host = (URL(string: urlString)?.host ?? "").lowercased()
        if host.hasSuffix(".ts.net") || host.hasPrefix("100.") || host.hasPrefix("fd7a:") { return .tailscale }
        if LocalAddressRules.isLocalHost(host) { return .local }
        return .openTunnel
    }

    static func localEndpoints(keychain: KeychainStore = KeychainStoreImpl()) -> [LocalEndpoint] {
        if let raw = try? keychain.getString(KeychainKey.agentServerURLLocalList),
           let data = raw.data(using: .utf8),
           let decoded = try? JSONDecoder().decode([LocalEndpoint].self, from: data),
           !decoded.isEmpty {
            return decoded
        }
        if let legacy = try? keychain.getString(KeychainKey.agentServerURLLocal) {
            let trimmed = legacy.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                let endpoint = LocalEndpoint(name: "الشبكة المحلية", url: trimmed)
                try? saveLocalEndpoints([endpoint], keychain: keychain, postNotification: false)
                return [endpoint]
            }
        }
        return []
    }

    static func saveLocalEndpoints(
        _ endpoints: [LocalEndpoint],
        keychain: KeychainStore = KeychainStoreImpl(),
        postNotification: Bool = true
    ) throws {
        let encoded = try JSONEncoder().encode(endpoints)
        try keychain.setString(String(data: encoded, encoding: .utf8), for: KeychainKey.agentServerURLLocalList)
        if let first = endpoints.first {
            try keychain.setString(first.url, for: KeychainKey.agentServerURLLocal)
        } else {
            try keychain.delete(KeychainKey.agentServerURLLocal)
        }
        if postNotification {
            NotificationCenter.default.post(name: AppSettings.agentEndpointDidChange, object: nil)
        }
    }

    static func lastWorkingLocalURL(defaults: UserDefaults = .standard) -> String? {
        let raw = defaults.string(forKey: lastWorkingLocalKey)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return raw.isEmpty ? nil : raw
    }

    static func rememberWorkingLocalURL(_ urlString: String, defaults: UserDefaults = .standard) {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        defaults.set(trimmed, forKey: lastWorkingLocalKey)
    }

    static func resolvedLocalEndpoint(
        currentIPv4: String? = LocalNetworkInfo.currentIPv4(),
        keychain: KeychainStore = KeychainStoreImpl(),
        defaults: UserDefaults = .standard
    ) -> LocalEndpoint? {
        LocalEndpointSelection.resolved(
            localEndpoints(keychain: keychain),
            currentIPv4: currentIPv4,
            lastWorkingURL: lastWorkingLocalURL(defaults: defaults)
        )
    }

    static func localEndpointCandidates(
        currentIPv4: String? = LocalNetworkInfo.currentIPv4(),
        keychain: KeychainStore = KeychainStoreImpl(),
        defaults: UserDefaults = .standard
    ) -> [LocalEndpoint] {
        LocalEndpointSelection.candidates(
            localEndpoints(keychain: keychain),
            currentIPv4: currentIPv4,
            lastWorkingURL: lastWorkingLocalURL(defaults: defaults)
        )
    }

    /// كل العناوين التي يجرّبها التطبيق بالترتيب للمسار النشط.
    static func connectionCandidateURLs(
        currentIPv4: String? = LocalNetworkInfo.currentIPv4(),
        keychain: KeychainStore = KeychainStoreImpl(),
        defaults: UserDefaults = .standard
    ) -> [String] {
        let mode = activeMode(keychain: keychain, defaults: defaults)
        switch mode {
        case .local:
            return localEndpointCandidates(currentIPv4: currentIPv4, keychain: keychain, defaults: defaults).map(\.url)
        case .tailscale, .openTunnel:
            let value = load(mode: mode, keychain: keychain)
            return value.isEmpty ? [] : [value]
        }
    }

    static func load(
        mode: AgentEndpointMode,
        keychain: KeychainStore = KeychainStoreImpl(),
        defaults: UserDefaults = .standard
    ) -> String {
        if mode == .local {
            return resolvedLocalEndpoint(keychain: keychain, defaults: defaults)?.url ?? ""
        }
        return (try? keychain.getString(mode.keychainKey)) ?? ""
    }

    static func save(
        _ value: String,
        mode: AgentEndpointMode,
        keychain: KeychainStore = KeychainStoreImpl(),
        defaults: UserDefaults = .standard
    ) {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if mode == .local {
            if trimmed.isEmpty {
                try? saveLocalEndpoints([], keychain: keychain, postNotification: false)
            } else {
                try? saveLocalEndpoints([LocalEndpoint(name: "الشبكة المحلية", url: trimmed)], keychain: keychain, postNotification: false)
            }
        } else if trimmed.isEmpty {
            try? keychain.delete(mode.keychainKey)
        } else {
            try? keychain.setString(trimmed, for: mode.keychainKey)
        }
        defaults.removeObject(forKey: AppSettings.agentServerURLKey)
        NotificationCenter.default.post(name: AppSettings.agentEndpointDidChange, object: nil)
    }

    static func activeMode(keychain: KeychainStore = KeychainStoreImpl(), defaults: UserDefaults = .standard) -> AgentEndpointMode {
        migrateIfNeeded(keychain: keychain, defaults: defaults)
        if let raw = defaults.string(forKey: modeKey), let mode = AgentEndpointMode(rawValue: raw) { return mode }
        return .local
    }

    static func setActiveMode(_ mode: AgentEndpointMode, defaults: UserDefaults = .standard) {
        defaults.set(mode.rawValue, forKey: modeKey)
        NotificationCenter.default.post(name: AppSettings.agentEndpointDidChange, object: nil)
    }

    static func load(keychain: KeychainStore = KeychainStoreImpl(), defaults: UserDefaults = .standard) -> String {
        migrateIfNeeded(keychain: keychain, defaults: defaults)
        let mode = activeMode(keychain: keychain, defaults: defaults)
        let current = load(mode: mode, keychain: keychain, defaults: defaults)
        if !current.isEmpty { return current }
        let others: [AgentEndpointMode]
        switch mode {
        case .local: others = [.tailscale, .openTunnel]
        case .tailscale: others = [.local, .openTunnel]
        case .openTunnel: others = [.local, .tailscale]
        }
        for other in others {
            let value = load(mode: other, keychain: keychain, defaults: defaults)
            if !value.isEmpty { return value }
        }
        return ""
    }

    static func save(_ value: String, keychain: KeychainStore = KeychainStoreImpl(), defaults: UserDefaults = .standard) {
        let mode = activeMode(keychain: keychain, defaults: defaults)
        save(value, mode: mode, keychain: keychain, defaults: defaults)
    }

    static func clear(keychain: KeychainStore = KeychainStoreImpl(), defaults: UserDefaults = .standard) {
        try? keychain.delete(KeychainKey.agentServerURL)
        try? keychain.delete(KeychainKey.agentServerURLLocalList)
        try? keychain.delete(KeychainKey.agentServerURLLocal)
        try? keychain.delete(KeychainKey.agentServerURLTailscale)
        try? keychain.delete(KeychainKey.agentServerURLOpenTunnel)
        defaults.removeObject(forKey: AppSettings.agentServerURLKey)
        defaults.removeObject(forKey: modeKey)
        defaults.removeObject(forKey: lastWorkingLocalKey)
        NotificationCenter.default.post(name: AppSettings.agentEndpointDidChange, object: nil)
    }

    private static func migrateIfNeeded(keychain: KeychainStore, defaults: UserDefaults) {
        var legacy = ""
        if let stored = try? keychain.getString(KeychainKey.agentServerURL), !stored.isEmpty {
            legacy = stored
        } else if let old = defaults.string(forKey: AppSettings.agentServerURLKey), !old.isEmpty {
            legacy = old
            try? keychain.setString(old, for: KeychainKey.agentServerURL)
            defaults.removeObject(forKey: AppSettings.agentServerURLKey)
        }
        guard !legacy.isEmpty else { return }
        let hasAnySlot = !localEndpoints(keychain: keychain).isEmpty || !load(mode: .tailscale, keychain: keychain).isEmpty || !load(mode: .openTunnel, keychain: keychain).isEmpty
        guard !hasAnySlot else { return }
        let mode = inferredMode(for: legacy)
        try? keychain.setString(legacy, for: mode.keychainKey)
        defaults.set(mode.rawValue, forKey: modeKey)
    }
}

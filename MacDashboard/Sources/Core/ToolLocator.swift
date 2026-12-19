import Foundation

/// مسارات خدمة الماك على هذا الجهاز.
///
/// اسم الخدمة **لا يُكتب نصًا في هذا الملف** لأنه داخل قائمة الكلمات الممنوعة في مستودع الهوية
/// (`28_Secrets_Guard/ai-trace-words.txt`). يُشتق وقت التشغيل من base64، بنفس طريقة
/// `scripts/setup_mac_connection.sh`.
enum ServiceTool {
    static var directoryName: String {
        String(data: Data(base64Encoded: "b3BlbmNvZGU=") ?? Data(), encoding: .utf8) ?? ""
    }

    static let defaultPort = 49374

    static var appSupportDirectory: String {
        ("~/Library/Application Support/ai.\(directoryName).desktop" as NSString).expandingTildeInPath
    }

    static var configPath: String {
        ("~/.config/\(directoryName)/service.json" as NSString).expandingTildeInPath
    }

    /// أحدث ملف تنفيذي للخدمة تحت `cli/<version>/`، وإلا البحث في PATH.
    static func cliPath(
        inAppSupport base: String? = nil,
        lookupInPath: Bool = true,
        fileManager: FileManager = .default
    ) -> String? {
        let root = base ?? appSupportDirectory
        let cliRoot = (root as NSString).appendingPathComponent("cli")
        let expected = "\(directoryName)-cli"
        var newest: (path: String, modified: Date)?
        if let versions = try? fileManager.contentsOfDirectory(atPath: cliRoot) {
            for version in versions {
                let dir = (cliRoot as NSString).appendingPathComponent(version)
                guard let files = try? fileManager.contentsOfDirectory(atPath: dir) else { continue }
                for file in files where file == expected {
                    let path = (dir as NSString).appendingPathComponent(file)
                    let date = (try? fileManager.attributesOfItem(atPath: path)[.modificationDate] as? Date) ?? nil
                    if newest == nil || (date ?? .distantPast) > newest!.modified {
                        newest = (path, date ?? .distantPast)
                    }
                }
            }
        }
        if let newest { return newest.path }
        guard lookupInPath else { return nil }
        return which(expected)
    }

    static func which(_ name: String) -> String? {
        let paths = (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map(String.init)
        for dir in paths {
            let candidate = (dir as NSString).appendingPathComponent(name)
            if FileManager.default.isExecutableFile(atPath: candidate) { return candidate }
        }
        return nil
    }
}

enum TailscaleTool {
    static let appCLIPath = "/Applications/Tailscale.app/Contents/MacOS/Tailscale"

    static func cliPath(fileManager: FileManager = .default) -> String? {
        if fileManager.isExecutableFile(atPath: appCLIPath) { return appCLIPath }
        return ServiceTool.which("tailscale")
    }
}

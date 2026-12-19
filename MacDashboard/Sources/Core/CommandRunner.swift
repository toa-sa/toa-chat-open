import Foundation

struct CommandResult: Equatable, Sendable {
    let exitCode: Int32
    let stdout: String
    let stderr: String
}

/// يشغّل أوامر محلية. الاختبارات تستخدم بديلًا لهذا البروتوكول.
protocol CommandRunning: Sendable {
    func run(_ executable: String, _ arguments: [String]) throws -> CommandResult
}

enum CommandError: Error, Equatable {
    case launchFailed(String)
}

struct ProcessRunner: CommandRunning {
    func run(_ executable: String, _ arguments: [String]) throws -> CommandResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        // التطبيقات الرسومية على الماك تنطلق بدون TERM/SHLVL، وبعض الأدوات مثل Tailscale CLI
        // ترفض العمل وقتها. نمرّر بيئة فيها الحد الأدنى المطلوب.
        var environment = ProcessInfo.processInfo.environment
        if environment["TERM"] == nil || environment["TERM"]?.isEmpty == true {
            environment["TERM"] = "xterm-256color"
        }
        if environment["SHLVL"] == nil {
            environment["SHLVL"] = "1"
        }
        process.environment = environment
        let out = Pipe()
        let err = Pipe()
        process.standardOutput = out
        process.standardError = err
        do {
            try process.run()
        } catch {
            throw CommandError.launchFailed(error.localizedDescription)
        }
        let outData = out.fileHandleForReading.readDataToEndOfFile()
        let errData = err.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return CommandResult(
            exitCode: process.terminationStatus,
            stdout: String(decoding: outData, as: UTF8.self),
            stderr: String(decoding: errData, as: UTF8.self)
        )
    }
}

import Foundation

struct PowerInfo: Equatable, Sendable {
    /// قيمة `sleep` في `pmset -g`: كم دقيقة قبل ما ينام الماك. لا شيء = غير معروفة.
    let sleepMinutes: Int?
    /// العمليات التي تمنع النوم الآن (من مخرجات pmset نفسها).
    let preventedBy: [String]
}

enum PowerInfoReader {
    static func parse(_ output: String) -> PowerInfo {
        var sleepMinutes: Int?
        var holders: [String] = []

        for line in output.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let fields = trimmed.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
            guard fields.count >= 2, fields[0] == "sleep", let value = Int(fields[1]) else { continue }
            sleepMinutes = value

            if let open = trimmed.firstIndex(of: "("),
               let close = trimmed.lastIndex(of: ")"),
               open < close {
                let inner = trimmed[trimmed.index(after: open)..<close]
                if let marker = inner.range(of: "prevented by") {
                    holders = inner[marker.upperBound...]
                        .split(separator: ",")
                        .map { $0.trimmingCharacters(in: .whitespaces) }
                        .filter { !$0.isEmpty }
                }
            }
        }

        return PowerInfo(sleepMinutes: sleepMinutes, preventedBy: holders)
    }

    static func read(runner: CommandRunning) throws -> PowerInfo {
        let result = try runner.run("/usr/bin/pmset", ["-g"])
        return parse(result.stdout)
    }
}

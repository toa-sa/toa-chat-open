import Foundation
@testable import TOAChatControl

/// بديل لمشغّل الأوامر في الاختبارات. يسجّل النداءات ويرجع نتائج معدة مسبقًا.
final class FakeRunner: CommandRunning, @unchecked Sendable {
    struct Call: Equatable {
        let executable: String
        let arguments: [String]
    }

    private(set) var calls: [Call] = []
    private var results: [CommandResult]
    private let fallback: CommandResult

    init(
        results: [CommandResult] = [],
        fallback: CommandResult = CommandResult(exitCode: 0, stdout: "", stderr: "")
    ) {
        self.results = results
        self.fallback = fallback
    }

    var lastCall: Call? { calls.last }

    func run(_ executable: String, _ arguments: [String]) throws -> CommandResult {
        calls.append(Call(executable: executable, arguments: arguments))
        if results.isEmpty { return fallback }
        return results.removeFirst()
    }
}

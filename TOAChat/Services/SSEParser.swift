import Foundation

struct SSEEvent: Equatable, Sendable {
    let event: String?
    let data: String
}

struct SSESessionParser {
    private var buffer: [UInt8] = []
    private var eventName: String?
    private var dataLines: [String] = []

    mutating func consume(_ data: Data) -> [SSEEvent] {
        buffer.append(contentsOf: data)
        var out: [SSEEvent] = []
        while let idx = buffer.firstIndex(of: 0x0A) {
            var lineBytes = Array(buffer[..<idx])
            buffer.removeSubrange(...idx)
            if lineBytes.last == 0x0D { lineBytes.removeLast() }
            let line = String(decoding: lineBytes, as: UTF8.self)
            processLine(line, into: &out)
        }
        return out
    }

    mutating func flush() -> [SSEEvent] {
        var out: [SSEEvent] = []
        if !buffer.isEmpty {
            var lineBytes = buffer
            buffer = []
            if lineBytes.last == 0x0D { lineBytes.removeLast() }
            processLine(String(decoding: lineBytes, as: UTF8.self), into: &out)
        }
        emit(into: &out)
        return out
    }

    private mutating func processLine(_ line: String, into out: inout [SSEEvent]) {
        if line.isEmpty { emit(into: &out); return }
        if line.hasPrefix(":") { return }
        let parts = line.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
        let field = String(parts[0])
        var value = parts.count > 1 ? String(parts[1]) : ""
        if value.hasPrefix(" ") { value.removeFirst() }
        switch field {
        case "event": eventName = value
        case "data": dataLines.append(value)
        default: break
        }
    }

    private mutating func emit(into out: inout [SSEEvent]) {
        defer { eventName = nil; dataLines = [] }
        guard !dataLines.isEmpty else { return }
        out.append(SSEEvent(event: eventName, data: dataLines.joined(separator: "\n")))
    }
}

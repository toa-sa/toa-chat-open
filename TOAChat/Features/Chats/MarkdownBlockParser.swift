import Foundation

enum MarkdownBlock: Equatable, Sendable {
    case paragraph(String)
    case heading(Int, String)
    case code(language: String?, text: String)
    case listItem(ordered: Bool, text: String)
    case quote(String)
}

enum MarkdownBlockParser {
    static func parse(_ text: String) -> [MarkdownBlock] {
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        var blocks: [MarkdownBlock] = []
        var paragraph: [String] = []
        var codeLines: [String] = []
        var codeLanguage: String?
        var inCode = false

        func flushParagraph() {
            let joined = paragraph.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if !joined.isEmpty { blocks.append(.paragraph(joined)) }
            paragraph.removeAll()
        }

        var i = 0
        while i < lines.count {
            let line = lines[i]
            if line.hasPrefix("```") {
                if inCode {
                    blocks.append(.code(language: codeLanguage, text: codeLines.joined(separator: "\n")))
                    codeLines.removeAll(); codeLanguage = nil; inCode = false
                } else {
                    flushParagraph()
                    let lang = String(line.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                    codeLanguage = lang.isEmpty ? nil : lang
                    inCode = true
                }
                i += 1; continue
            }
            if inCode { codeLines.append(line); i += 1; continue }
            if line.trimmingCharacters(in: .whitespaces).isEmpty { flushParagraph(); i += 1; continue }
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("> ") || trimmed == ">" {
                flushParagraph()
                var quoteLines: [String] = []
                while i < lines.count {
                    let q = lines[i].trimmingCharacters(in: .whitespaces)
                    if q.hasPrefix("> ") { quoteLines.append(String(q.dropFirst(2))); i += 1 }
                    else if q == ">" { quoteLines.append(""); i += 1 }
                    else { break }
                }
                blocks.append(.quote(quoteLines.joined(separator: "\n")))
                continue
            }
            if line.hasPrefix("#") {
                let hashes = line.prefix { $0 == "#" }
                let rest = line.dropFirst(hashes.count).trimmingCharacters(in: .whitespaces)
                if (1...6).contains(hashes.count), !rest.isEmpty {
                    flushParagraph(); blocks.append(.heading(hashes.count, rest)); i += 1; continue
                }
            }
            let bullets = ["• ", "■ ", "▪ ", "◦ ", "- ", "* "]
            if let bullet = bullets.first(where: { trimmed.hasPrefix($0) }) {
                flushParagraph(); blocks.append(.listItem(ordered: false, text: String(trimmed.dropFirst(bullet.count)))); i += 1; continue
            }
            if let dot = trimmed.firstIndex(of: "."), trimmed[..<dot].allSatisfy(\.isNumber), trimmed[trimmed.index(after: dot)...].hasPrefix(" ") {
                flushParagraph(); blocks.append(.listItem(ordered: true, text: String(trimmed[trimmed.index(dot, offsetBy: 2)...]))); i += 1; continue
            }
            paragraph.append(line)
            i += 1
        }
        if inCode { blocks.append(.code(language: codeLanguage, text: codeLines.joined(separator: "\n"))) }
        flushParagraph()
        return blocks
    }

    static func inline(_ text: String) -> String {
        var out = text
        out = out.replacingOccurrences(of: "**", with: "")
        out = out.replacingOccurrences(of: "__", with: "")
        out = out.replacingOccurrences(of: "`", with: "")
        return out
    }
}

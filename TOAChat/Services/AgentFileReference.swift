import Foundation

struct AgentFileReference: Identifiable, Hashable, Sendable {
    let path: String

    var id: String { path }
    var url: URL { URL(fileURLWithPath: path) }
    var name: String { url.lastPathComponent }
    var ext: String { url.pathExtension.lowercased() }

    init?(rawPath: String) {
        var value = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        value = value.trimmingCharacters(in: CharacterSet(charactersIn: "`\"'<>"))
        while let last = value.last, ",.;:،؛".contains(last) {
            value.removeLast()
        }
        guard value.hasPrefix("/"), !value.contains("\n") else { return nil }
        let standardized = URL(fileURLWithPath: value).standardizedFileURL.path
        guard !standardized.isEmpty, !URL(fileURLWithPath: standardized).pathExtension.isEmpty else { return nil }
        self.path = standardized
    }

    var isImage: Bool {
        ["png", "jpg", "jpeg", "gif", "webp", "heic", "heif", "bmp", "tiff", "tif"].contains(ext)
    }

    var typeLabel: String {
        switch ext {
        case "pdf": return "PDF"
        case "pptx", "ppt": return "PowerPoint"
        case "docx", "doc": return "Word"
        case "xlsx", "xls", "csv": return "Excel"
        case "png", "jpg", "jpeg", "gif", "webp", "heic", "heif", "bmp", "tiff", "tif": return "صورة"
        case "mp4", "mov", "m4v": return "فيديو"
        case "mp3", "wav", "m4a": return "صوت"
        case "zip", "rar", "7z": return "ملف مضغوط"
        case "": return "ملف"
        default: return ext.uppercased()
        }
    }

    var iconName: String {
        if isImage { return "photo" }
        switch ext {
        case "pdf": return "doc.richtext"
        case "pptx", "ppt": return "rectangle.on.rectangle"
        case "docx", "doc": return "doc.text"
        case "xlsx", "xls", "csv": return "tablecells"
        case "mp4", "mov", "m4v": return "film"
        case "mp3", "wav", "m4a": return "waveform"
        case "zip", "rar", "7z": return "archivebox"
        default: return "doc"
        }
    }

    func requestTarget(sessionDirectory: String) -> (directory: String, relativePath: String)? {
        let full = URL(fileURLWithPath: path).standardizedFileURL.path
        if !sessionDirectory.isEmpty {
            let dir = URL(fileURLWithPath: sessionDirectory).standardizedFileURL.path
            if full.hasPrefix(dir + "/") {
                let relative = String(full.dropFirst(dir.count + 1))
                if !relative.isEmpty, !relative.split(separator: "/").contains("..") {
                    return (dir, relative)
                }
            }
        }
        let parent = (full as NSString).deletingLastPathComponent
        let name = (full as NSString).lastPathComponent
        guard !parent.isEmpty, !name.isEmpty, name != ".", name != ".." else { return nil }
        return (parent, name)
    }
}

enum AgentFileReferenceParser {
    private static func decodedFileURLPath(_ raw: String) -> String? {
        guard let url = URL(string: raw) else {
            return raw.removingPercentEncoding?.replacingOccurrences(of: "file://", with: "")
        }
        let path = url.path
        return path.removingPercentEncoding ?? path
    }

    static func references(in text: String) -> [AgentFileReference] {
        var result: [AgentFileReference] = []
        var seen = Set<String>()
        let ns = text as NSString
        func append(_ rawPath: String) {
            guard let ref = AgentFileReference(rawPath: rawPath), seen.insert(ref.path).inserted else { return }
            result.append(ref)
        }

        if let regex = try? NSRegularExpression(pattern: #"\[[^\]]*\]\((file:\/\/[^)\n]+)\)"#) {
            for match in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
                let raw = ns.substring(with: match.range(at: 1))
                if let decoded = decodedFileURLPath(raw) { append(decoded) }
            }
        }

        if let regex = try? NSRegularExpression(pattern: #"file:\/\/[^\s\)\]<>"'`]+"#) {
            for match in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
                let raw = ns.substring(with: match.range)
                if let decoded = decodedFileURLPath(raw) { append(decoded) }
            }
        }

        let pattern = "(?m)(?:^|[\\s`\"'(\\[])((?:/Users|/private|/tmp|/Volumes|/Applications)/[^\\n`\"'<>]+?\\.[A-Za-z0-9]{1,12})(?=$|[\\s`\"'<>\\)\\],.;:،؛])"
        if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
            for match in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
                append(ns.substring(with: match.range(at: 1)))
            }
        }
        return result
    }
}

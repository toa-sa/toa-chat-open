import Foundation
import UIKit
import PDFKit
import UniformTypeIdentifiers
import AVFoundation

enum AttachmentProcessor {
    static func imageAttachment(name: String, data: Data) -> ChatAttachment? {
        guard let image = UIImage(data: data) else { return nil }
        let maxSide: CGFloat = 1024
        let scale = min(1, maxSide / max(image.size.width, image.size.height))
        let target = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: target)
        let resized = renderer.image { _ in image.draw(in: CGRect(origin: .zero, size: target)) }
        guard let jpeg = resized.jpegData(compressionQuality: 0.78) else { return nil }
        return ChatAttachment.fileBacked(name: name, mimeType: "image/jpeg", kind: "image", data: jpeg)
    }

    static func fileAttachment(url: URL) async -> ChatAttachment? {
        let ext = url.pathExtension.lowercased()
        let type = UTType(filenameExtension: ext)
        if type?.conforms(to: .movie) == true || type?.conforms(to: .video) == true || ["mp4", "mov", "m4v"].contains(ext) {
            return await videoAttachment(url: url)
        }
        return attachments(from: url).first
    }

    static func videoAttachment(url: URL, name: String? = nil) async -> ChatAttachment? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let finalName = name ?? url.lastPathComponent
        let asset = AVURLAsset(url: url)
        let outURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mp4")
        var videoData: Data?
        let presets = [AVAssetExportPreset1280x720, AVAssetExportPresetMediumQuality, AVAssetExportPresetLowQuality]
        for preset in presets {
            guard let export = AVAssetExportSession(asset: asset, presetName: preset) else { continue }
            do {
                try await export.export(to: outURL, as: .mp4)
                if let data = try? Data(contentsOf: outURL), data.count <= 14_000_000 {
                    videoData = data
                    break
                }
            } catch {}
            try? FileManager.default.removeItem(at: outURL)
        }
        try? FileManager.default.removeItem(at: outURL)
        var mime = "video/mp4"
        if videoData == nil, let raw = try? Data(contentsOf: url), raw.count <= 14_000_000 {
            videoData = raw
            if url.pathExtension.lowercased() == "mov" { mime = "video/quicktime" }
        }
        guard let data = videoData else { return nil }
        let frames = await extractVideoFrames(url: url, count: 4)
        return ChatAttachment.fileBacked(name: finalName, mimeType: mime, kind: "video", data: data, frames: frames)
    }

    private static func extractVideoFrames(url: URL, count: Int) async -> [Data] {
        let asset = AVURLAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 640, height: 640)
        guard let duration = try? await asset.load(.duration), duration.seconds > 0.05 else { return [] }
        var frames: [Data] = []
        for index in 0..<count {
            let seconds = duration.seconds * (Double(index) + 0.5) / Double(count)
            let time = CMTime(seconds: seconds, preferredTimescale: 600)
            if let (cgImage, _) = try? await generator.image(at: time) {
                let image = UIImage(cgImage: cgImage)
                if let jpeg = image.jpegData(compressionQuality: 0.65) {
                    frames.append(jpeg)
                }
            }
        }
        return frames
    }

    static func attachments(from url: URL) -> [ChatAttachment] {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        var coordinated: Data?
        var coordinationError: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { readURL in
            coordinated = try? Data(contentsOf: readURL)
        }
        guard let data = coordinated ?? (try? Data(contentsOf: url)), !data.isEmpty, data.count <= 40_000_000 else { return [] }
        let ext = url.pathExtension.lowercased()
        let name = url.lastPathComponent
        let type = UTType(filenameExtension: ext)

        if type?.conforms(to: .image) == true || looksLikeImage(data) {
            return imageAttachment(name: name, data: data).map { [$0] } ?? []
        }
        if ext == "pdf" || type?.conforms(to: .pdf) == true || data.starts(with: Data("%PDF".utf8)) {
            if let pdf = PDFDocument(data: data) {
                let text = (pdf.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty {
                    return [ChatAttachment(id: UUID(), name: name, mimeType: "application/pdf", kind: "text", data: nil, text: String(text.prefix(150_000)))]
                }
                let pageImages = renderPDFPages(pdf: pdf, baseName: name, maxPages: 5)
                if !pageImages.isEmpty { return pageImages }
            }
            return []
        }
        if ext == "rtf" || type?.conforms(to: .rtf) == true {
            if let attr = try? NSAttributedString(data: data, options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil) {
                let text = attr.string.trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty {
                    return [ChatAttachment(id: UUID(), name: name, mimeType: "application/rtf", kind: "text", data: nil, text: String(text.prefix(150_000)))]
                }
            }
        }
        if let text = String(data: data, encoding: .utf8) {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty && !trimmed.unicodeScalars.contains(where: { $0.value == 0 }) {
                return [ChatAttachment(id: UUID(), name: name, mimeType: "text/plain", kind: "text", data: nil, text: String(text.prefix(150_000)))]
            }
        }
        return []
    }

    private static func looksLikeImage(_ data: Data) -> Bool {
        let prefix = [UInt8](data.prefix(8))
        if prefix.starts(with: [0xFF, 0xD8, 0xFF]) { return true }
        if prefix.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return true }
        if prefix.starts(with: [0x47, 0x49, 0x46]) { return true }
        if prefix.count >= 2, prefix[0] == 0x42, prefix[1] == 0x4D { return true }
        return false
    }

    private static func renderPDFPages(pdf: PDFDocument, baseName: String, maxPages: Int) -> [ChatAttachment] {
        var result: [ChatAttachment] = []
        let count = min(pdf.pageCount, maxPages)
        for index in 0..<count {
            guard let page = pdf.page(at: index) else { continue }
            let bounds = page.bounds(for: .mediaBox)
            guard bounds.width > 0, bounds.height > 0 else { continue }
            let maxSide: CGFloat = 1400
            let scale = min(1, maxSide / max(bounds.width, bounds.height))
            let size = CGSize(width: bounds.width * scale, height: bounds.height * scale)
            let renderer = UIGraphicsImageRenderer(size: size)
            let image = renderer.image { ctx in
                UIColor.white.setFill()
                ctx.fill(CGRect(origin: .zero, size: size))
                ctx.cgContext.scaleBy(x: scale, y: scale)
                page.draw(with: .mediaBox, to: ctx.cgContext)
            }
            if let jpeg = image.jpegData(compressionQuality: 0.8) {
                result.append(ChatAttachment.fileBacked(name: "\(baseName) - صفحة \(index + 1)", mimeType: "image/jpeg", kind: "image", data: jpeg))
            }
        }
        return result
    }
}

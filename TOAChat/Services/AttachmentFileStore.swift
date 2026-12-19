import Foundation

import UIKit

enum AttachmentFileStore {
    nonisolated(unsafe) private static let memoryCache: NSCache<NSString, NSData> = {
        let cache = NSCache<NSString, NSData>()
        cache.countLimit = 40
        cache.totalCostLimit = 24_000_000
        return cache
    }()

    private static var directoryURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("TOAChat/Attachments", isDirectory: true)
    }

    private static func ensureDirectory() -> URL? {
        let url = directoryURL
        do {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
            try? (url as NSURL).setResourceValue(true, forKey: .isExcludedFromBackupKey)
            return url
        } catch {
            return nil
        }
    }

    static func save(_ data: Data, id: UUID, fileExtension: String) -> String? {
        guard let directory = ensureDirectory() else { return nil }
        let safeExtension = fileExtension.lowercased().filter { $0.isLetter || $0.isNumber }
        let fileName = id.uuidString + (safeExtension.isEmpty ? "" : "." + safeExtension)
        let url = directory.appendingPathComponent(fileName)
        do {
            try data.write(to: url, options: [.atomic, .completeFileProtection])
            if data.count <= 4_000_000 { memoryCache.setObject(data as NSData, forKey: fileName as NSString, cost: data.count) }
            return fileName
        } catch {
            return nil
        }
    }

    static func load(_ fileName: String) -> Data? {
        if let cached = memoryCache.object(forKey: fileName as NSString) { return cached as Data }
        let url = directoryURL.appendingPathComponent(fileName)
        guard let data = try? Data(contentsOf: url) else { return nil }
        if data.count <= 4_000_000 { memoryCache.setObject(data as NSData, forKey: fileName as NSString, cost: data.count) }
        return data
    }

    static func delete(_ fileName: String) {
        memoryCache.removeObject(forKey: fileName as NSString)
        let url = directoryURL.appendingPathComponent(fileName)
        try? FileManager.default.removeItem(at: url)
    }

    static func cleanupOrphans(referenced: Set<String>) {
        guard let files = try? FileManager.default.contentsOfDirectory(at: directoryURL, includingPropertiesForKeys: nil) else { return }
        for file in files where !referenced.contains(file.lastPathComponent) {
            try? FileManager.default.removeItem(at: file)
        }
    }

    static func cachedImage(_ fileName: String) -> UIImage? {
        if let existing = imageCache.object(forKey: fileName as NSString) { return existing }
        guard let data = load(fileName), let image = UIImage(data: data) else { return nil }
        imageCache.setObject(image, forKey: fileName as NSString)
        return image
    }

    nonisolated(unsafe) private static let imageCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 60
        return cache
    }()

    static func deleteAll() {
        memoryCache.removeAllObjects()
        imageCache.removeAllObjects()
        try? FileManager.default.removeItem(at: directoryURL)
    }
}

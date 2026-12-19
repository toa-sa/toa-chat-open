import Foundation
import SwiftData

enum Persistence {
    static let shared: ModelContainer = {
        let schema = Schema([ProviderConfig.self, ChatThread.self, ChatMessage.self, TransferSettings.self])
        let fm = FileManager.default
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? fm.temporaryDirectory
        let dir = base.appendingPathComponent("TOAChat", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        var dirValues = URLResourceValues(); dirValues.isExcludedFromBackup = true
        var dirURL = dir; try? dirURL.setResourceValues(dirValues)
        let url = dir.appendingPathComponent("TOAChat.store")
        let config = ModelConfiguration(schema: schema, url: url)
        let container: ModelContainer
        do { container = try ModelContainer(for: schema, configurations: [config]) }
        catch { fatalError("تعذّر تهيئة قاعدة البيانات المحلية: \(error)") }
        for suffix in ["", "-wal", "-shm"] {
            let file = URL(fileURLWithPath: url.path + suffix)
            var values = URLResourceValues(); values.isExcludedFromBackup = true
            var u = file; try? u.setResourceValues(values)
            try? fm.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: file.path)
        }
        try? fm.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: dir.path)
        return container
    }()
}

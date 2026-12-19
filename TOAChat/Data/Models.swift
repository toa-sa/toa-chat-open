import Foundation
import SwiftData

enum ChatRole: String, Codable, Sendable { case user, assistant }
enum MessageStatus: String, Codable, Sendable { case idle, streaming, done, stopped, failed }
enum TransferState: String, Codable, Sendable { case local, pendingTransfer, transferring, transferred, failed }

struct ChatAttachment: Codable, Equatable, Sendable, Identifiable {
    let id: UUID
    var name: String
    var mimeType: String
    var kind: String // "image", "video", or "text"
    var data: Data?
    var text: String?
    var frames: [Data]? = nil
    var fileReference: String? = nil

    var payloadData: Data? {
        if let data { return data }
        if let fileReference { return AttachmentFileStore.load(fileReference) }
        return nil
    }

    func payloadDataAsync() async -> Data? {
        if let data { return data }
        guard let fileReference else { return nil }
        return await Task.detached(priority: .userInitiated) { AttachmentFileStore.load(fileReference) }.value
    }

    static func fileBacked(id: UUID = UUID(), name: String, mimeType: String, kind: String, data: Data?, text: String? = nil, frames: [Data]? = nil) -> ChatAttachment {
        guard let data else {
            return ChatAttachment(id: id, name: name, mimeType: mimeType, kind: kind, data: nil, text: text, frames: frames, fileReference: nil)
        }
        let extFromMime = mimeType.split(separator: "/").last.map(String.init) ?? "bin"
        let extFromName = (name as NSString).pathExtension
        let ext = (extFromName.isEmpty ? extFromMime : extFromName).lowercased()
        if let reference = AttachmentFileStore.save(data, id: id, fileExtension: ext) {
            return ChatAttachment(id: id, name: name, mimeType: mimeType, kind: kind, data: nil, text: text, frames: frames, fileReference: reference)
        }
        return ChatAttachment(id: id, name: name, mimeType: mimeType, kind: kind, data: data, text: text, frames: frames, fileReference: nil)
    }
}

@Model
final class ProviderConfig {
    var id: UUID = UUID()
    var name: String = ""
    var baseURL: String = ""
    var modelsJSON: Data = Data()
    var defaultModelID: String?
    var isBuiltIn: Bool = false
    var createdAt: Date = Date()

    init(id: UUID = UUID(), name: String, baseURL: String, modelsJSON: Data = Data(), defaultModelID: String? = nil, isBuiltIn: Bool = false, createdAt: Date = Date()) {
        self.id = id
        self.name = name
        self.baseURL = baseURL
        self.modelsJSON = modelsJSON
        self.defaultModelID = defaultModelID
        self.isBuiltIn = isBuiltIn
        self.createdAt = createdAt
    }
}

@Model
final class ChatThread {
    var id: UUID = UUID()
    var title: String = ""
    var providerID: UUID = UUID()
    var providerNameSnapshot: String = ""
    var baseURLSnapshot: String = ""
    var modelID: String = ""
    var modelNameSnapshot: String = ""
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    @Relationship(deleteRule: .cascade, inverse: \ChatMessage.thread) var messages: [ChatMessage] = []
    var transferStateRaw: String = TransferState.local.rawValue
    var transferToken: UUID?
    var transferExcluded: Bool = false
    var targetProjectID: String?
    var targetProjectName: String?
    var targetProjectPath: String?
    var snapshotUpdatedAt: Date?
    var snapshotMessageCount: Int = 0
    var snapshotHash: String?
    var attemptCount: Int = 0
    var lastAttemptAt: Date?
    var importedSessionID: String?
    var importedAt: Date?
    var transferError: String?

    init(id: UUID = UUID(), title: String, providerID: UUID, providerNameSnapshot: String, baseURLSnapshot: String, modelID: String, modelNameSnapshot: String, createdAt: Date = Date(), updatedAt: Date = Date()) {
        self.id = id
        self.title = title
        self.providerID = providerID
        self.providerNameSnapshot = providerNameSnapshot
        self.baseURLSnapshot = baseURLSnapshot
        self.modelID = modelID
        self.modelNameSnapshot = modelNameSnapshot
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    var transferState: TransferState {
        get { TransferState(rawValue: transferStateRaw) ?? .local }
        set { transferStateRaw = newValue.rawValue }
    }

    var orderedMessages: [ChatMessage] { messages.sorted { $0.createdAt < $1.createdAt } }
}

@Model
final class ChatMessage {
    var id: UUID = UUID()
    var roleRaw: String = ChatRole.user.rawValue
    var text: String = ""
    var reasoning: String?
    var statusRaw: String = MessageStatus.done.rawValue
    var error: String?
    var modelName: String?
    var createdAt: Date = Date()
    var attachmentsJSON: Data?
    var thread: ChatThread?

    init(id: UUID = UUID(), role: ChatRole, text: String, reasoning: String? = nil, status: MessageStatus = .done, error: String? = nil, modelName: String? = nil, createdAt: Date = Date(), attachments: [ChatAttachment] = []) {
        self.id = id
        self.roleRaw = role.rawValue
        self.text = text
        self.reasoning = reasoning
        self.statusRaw = status.rawValue
        self.error = error
        self.modelName = modelName
        self.createdAt = createdAt
        self.attachmentsJSON = attachments.isEmpty ? nil : try? JSONEncoder().encode(attachments)
    }

    var attachments: [ChatAttachment] {
        get {
            guard let data = attachmentsJSON else { return [] }
            return (try? JSONDecoder().decode([ChatAttachment].self, from: data)) ?? []
        }
        set { attachmentsJSON = newValue.isEmpty ? nil : try? JSONEncoder().encode(newValue) }
    }

    var role: ChatRole { ChatRole(rawValue: roleRaw) ?? .user }
    var status: MessageStatus {
        get { MessageStatus(rawValue: statusRaw) ?? .done }
        set { statusRaw = newValue.rawValue }
    }
}

@Model
final class TransferSettings {
    var id: UUID = UUID()
    var targetProjectID: String?
    var targetProjectName: String?
    var targetProjectPath: String?
    var autoTransfer: Bool = true
    var hasConfirmedConsent: Bool = false

    init() {}
}

extension ProviderConfig {
    func decodedModels() -> [RemoteModel] {
        (try? JSONDecoder().decode([RemoteModel].self, from: modelsJSON)) ?? []
    }
    func setModels(_ models: [RemoteModel]) {
        modelsJSON = (try? JSONEncoder().encode(models)) ?? Data()
    }
}

extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

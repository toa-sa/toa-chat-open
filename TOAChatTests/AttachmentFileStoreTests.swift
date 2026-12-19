import XCTest
@testable import TOAChat

final class AttachmentFileStoreTests: XCTestCase {
    func testFileBackedAttachmentRoundTripWithoutInlineData() throws {
        let raw = Data([1, 2, 3, 4, 5, 6, 7, 8])
        let attachment = ChatAttachment.fileBacked(name: "test.jpg", mimeType: "image/jpeg", kind: "image", data: raw)
        XCTAssertNil(attachment.data)
        XCTAssertNotNil(attachment.fileReference)
        let encoded = try JSONEncoder().encode(attachment)
        let decoded = try JSONDecoder().decode(ChatAttachment.self, from: encoded)
        XCTAssertEqual(decoded.payloadData, raw)
        XCTAssertNil(decoded.data)
        if let reference = decoded.fileReference { AttachmentFileStore.delete(reference) }
    }

    func testLegacyInlineDataStillWorks() {
        let attachment = ChatAttachment(id: UUID(), name: "old.jpg", mimeType: "image/jpeg", kind: "image", data: Data([9, 8]), text: nil)
        XCTAssertEqual(attachment.payloadData, Data([9, 8]))
        XCTAssertNil(attachment.fileReference)
    }
}

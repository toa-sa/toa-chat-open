import XCTest
import SwiftData
@testable import TOAChat

final class ReducerAndTransferTests: XCTestCase {
    func testReducerAppendsTextIgnoresDuplicateOrdinalAndClearsPermission() {
        var state = AgentRuntimeState()
        state.reduce(.textDelta(sessionID: "s", messageID: "m", ordinal: 0, delta: "مر"))
        state.reduce(.textDelta(sessionID: "s", messageID: "m", ordinal: 0, delta: "مر"))
        state.reduce(.textDelta(sessionID: "s", messageID: "m", ordinal: 1, delta: "حبا"))
        XCTAssertEqual(state.messages["s"]?.first?.parts, [.text("مرحبا")])
        let req = AgentPermissionRequest(id: "p", sessionID: "s", action: "shell", resources: ["ls"], message: nil)
        state.reduce(.permissionAsked(req))
        XCTAssertEqual(state.permissions["s"]?.count, 1)
        state.reduce(.permissionReplied(sessionID: "s", requestID: "p", reply: "once"))
        XCTAssertEqual(state.permissions["s"]?.count, 0)
        state.reduce(.executionInterrupted(sessionID: "s"))
        XCTAssertFalse(state.running.contains("s"))
    }

    @MainActor func testTransferPayloadIsDeterministicAndKeepsThinking() throws {
        let schema = Schema([ProviderConfig.self, ChatThread.self, ChatMessage.self, TransferSettings.self])
        let ctx = ModelContext(try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)]))
        let t = ChatThread(title: "عنوان", providerID: UUID(), providerNameSnapshot: "P", baseURLSnapshot: "https://example.invalid/v1", modelID: "m", modelNameSnapshot: "M")
        ctx.insert(t)
        t.messages.append(ChatMessage(role: .user, text: "سؤال"))
        t.messages.append(ChatMessage(role: .assistant, text: "جواب", reasoning: "تفكير داخلي", status: .done))
        try ctx.save()
        let project = AgentProject(id: "prj", canonical: "/tmp/demo", name: "Demo")
        let model = AgentModelInfo(id: "model-x", modelID: "model-x", providerID: "prov", name: "Model X")
        let token = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
        let payload = TransferPayloadBuilder.build(thread: t, token: token, project: project, defaultModel: model, agentID: "build")!
        XCTAssertTrue(payload.info.id.hasPrefix("ses_import_"))
        XCTAssertEqual(payload.messages.map(\.type), ["user", "assistant"])
        XCTAssertEqual(payload.messages[1].content?.map(\.type), ["reasoning", "text"])
        XCTAssertEqual(payload.messages[1].content?.first?.text, "تفكير داخلي")
        XCTAssertEqual(payload.messages[1].content?.last?.text, "جواب")
        XCTAssertTrue(TransferPayloadBuilder.isEligible(t))
    }

    func testFormHiddenAndWhenAreExcludedFromPayload() throws {
        let json = #"{"id":"f","sessionID":"s","title":"س","fields":[{"key":"a","type":"string","required":true},{"key":"b","type":"string","when":[{"key":"a","op":"eq","value":"x"}]},{"key":"c","type":"external","url":"https://example.invalid"}]}"#
        let form = try JSONDecoder().decode(AgentFormInfo.self, from: Data(json.utf8))
        let active = FormRules.activeFields(form, answers: ["a": .string("y")]).map(\.key)
        XCTAssertEqual(active, ["a", "c"])
        let payload = FormRules.answerPayload(form, answers: ["a": .string("y"), "b": .string("z")])
        XCTAssertEqual(Array(payload.keys), ["a"])
    }
}

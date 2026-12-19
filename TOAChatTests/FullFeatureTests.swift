import XCTest
import SwiftData
@testable import TOAChat

final class FullFeatureTests: XCTestCase {
    func testFormRulesHiddenWhenAndValidation() throws {
        let json = #"{"id":"f","sessionID":"s","title":"س","fields":[{"key":"kind","type":"string","required":true,"options":[{"value":"a","label":"أ"},{"value":"b","label":"ب"}]},{"key":"detail","type":"string","required":true,"when":[{"key":"kind","op":"eq","value":"a"}]},{"key":"other","type":"string","hidden":true},{"key":"ext","type":"external","url":"https://example.invalid"},{"key":"n","type":"number","minimum":1,"maximum":10}]}"#
        let form = try JSONDecoder().decode(AgentFormInfo.self, from: Data(json.utf8))
        XCTAssertEqual(FormRules.activeFields(form, answers: ["kind": .string("b")]).map(\.key), ["kind", "ext", "n"])
        XCTAssertEqual(FormRules.activeFields(form, answers: ["kind": .string("a")]).map(\.key), ["kind", "detail", "ext", "n"])
        XCTAssertEqual(FormRules.validate(form, answers: [:]).keys.sorted(), ["kind"])
        XCTAssertEqual(FormRules.validate(form, answers: ["kind": .string("a")]).keys.sorted(), ["detail"])
        XCTAssertEqual(FormRules.validate(form, answers: ["kind": .string("b"), "n": .number(20)]).keys.sorted(), ["n"])
        let payload = FormRules.answerPayload(form, answers: ["kind": .string("b"), "detail": .string("x"), "other": .string("h"), "ext": .string("e"), "n": .number(5)])
        XCTAssertEqual(Set(payload.keys), ["kind", "n"])
    }

    func testEventParserCoversAllEventFamilies() {
        func parse(_ s: String) -> AgentStreamEvent { AgentEventParser.parse(s) }
        if case .reasoningDelta(let sid, let mid, let ord, let delta) = parse(#"{"type":"session.reasoning.delta","data":{"sessionID":"s","assistantMessageID":"m","ordinal":2,"delta":"فكر"}}"#) {
            XCTAssertEqual(sid, "s"); XCTAssertEqual(mid, "m"); XCTAssertEqual(ord, 2); XCTAssertEqual(delta, "فكر")
        } else { XCTFail("reasoning") }
        if case .toolInputStarted(_, let id, let name) = parse(#"{"type":"session.tool.input.started","data":{"sessionID":"s","id":"t","name":"shell"}}"#) { XCTAssertEqual(id, "t"); XCTAssertEqual(name, "shell") } else { XCTFail("tool start") }
        if case .toolCalled(_, let id, let input) = parse(#"{"type":"session.tool.called","data":{"sessionID":"s","id":"t","input":{"command":"ls"}}}"#) { XCTAssertEqual(id, "t"); XCTAssertTrue(input.contains("ls")) } else { XCTFail("tool called") }
        if case .toolSuccess(_, let id, let out) = parse(#"{"type":"session.tool.success","data":{"sessionID":"s","id":"t","content":[{"type":"text","text":"ok"}]}}"#) { XCTAssertEqual(id, "t"); XCTAssertEqual(out, "ok") } else { XCTFail("tool success") }
        if case .toolFailed(_, let id, let err) = parse(#"{"type":"session.tool.failed","data":{"sessionID":"s","id":"t","error":{"message":"boom"}}}"#) { XCTAssertEqual(id, "t"); XCTAssertTrue(err.contains("boom")) } else { XCTFail("tool failed") }
        if case .executionStarted(let sid) = parse(#"{"type":"session.execution.started","data":{"sessionID":"s"}}"#) { XCTAssertEqual(sid, "s") } else { XCTFail("started") }
        if case .executionInterrupted(let sid) = parse(#"{"type":"session.execution.interrupted","data":{"sessionID":"s"}}"#) { XCTAssertEqual(sid, "s") } else { XCTFail("interrupted") }
        if case .permissionReplied(let sid, let rid, let reply) = parse(#"{"type":"permission.replied","data":{"sessionID":"s","requestID":"p","reply":"once"}}"#) { XCTAssertEqual(sid, "s"); XCTAssertEqual(rid, "p"); XCTAssertEqual(reply, "once") } else { XCTFail("permission replied") }
        if case .formCancelled(let sid, let fid) = parse(#"{"type":"form.cancelled","data":{"sessionID":"s","id":"f"}}"#) { XCTAssertEqual(sid, "s"); XCTAssertEqual(fid, "f") } else { XCTFail("form cancelled") }
        if case .sessionRenamed(let sid, let title) = parse(#"{"type":"session.renamed","data":{"sessionID":"s","title":"جديد"}}"#) { XCTAssertEqual(sid, "s"); XCTAssertEqual(title, "جديد") } else { XCTFail("renamed") }
        if case .unknown = parse(#"{"type":"future.event","data":{}}"#) {} else { XCTFail("unknown") }
    }

    func testReducerToolLifecycleFormsAndOrdinalIsolation() {
        var state = AgentRuntimeState()
        state.reduce(.reasoningDelta(sessionID: "s", messageID: "m", ordinal: 0, delta: "ف"))
        state.reduce(.reasoningDelta(sessionID: "s", messageID: "m", ordinal: 1, delta: "كر"))
        state.reduce(.textDelta(sessionID: "s", messageID: "m", ordinal: 0, delta: "رد"))
        XCTAssertEqual(state.messages["s"]?.first?.parts, [.reasoning("فكر"), .text("رد")])
        state.reduce(.toolInputStarted(sessionID: "s", toolID: "t1", name: "shell"))
        state.reduce(.toolSuccess(sessionID: "s", toolID: "t1", output: "done"))
        let tool = state.messages["s"]?.flatMap(\.parts).compactMap { part -> AgentToolPart? in if case .tool(let t) = part { return t }; return nil }.first
        XCTAssertEqual(tool?.status, "completed"); XCTAssertEqual(tool?.output, "done")
        state.reduce(.executionStarted(sessionID: "s")); XCTAssertTrue(state.running.contains("s"))
        state.reduce(.executionSucceeded(sessionID: "s")); XCTAssertFalse(state.running.contains("s"))
        let formJSON = #"{"id":"f","sessionID":"s","title":"س","fields":[{"key":"q","type":"string"}]}"#
        let form = try! JSONDecoder().decode(AgentFormInfo.self, from: Data(formJSON.utf8))
        state.reduce(.formCreated(form)); XCTAssertEqual(state.forms["s"]?.count, 1)
        state.reduce(.formReplied(sessionID: "s", formID: "f")); XCTAssertEqual(state.forms["s"]?.count, 0)
    }

    @MainActor func testTransferPayloadPreservesFullConversationDeterministically() throws {
        let schema = Schema([ProviderConfig.self, ChatThread.self, ChatMessage.self, TransferSettings.self])
        let ctx = ModelContext(try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)]))
        let t = ChatThread(title: "عنوان", providerID: UUID(), providerNameSnapshot: "P", baseURLSnapshot: "https://example.invalid/v1", modelID: "m", modelNameSnapshot: "M")
        ctx.insert(t)
        t.messages.append(ChatMessage(role: .user, text: "سؤال أول"))
        t.messages.append(ChatMessage(role: .assistant, text: "جواب أول", reasoning: "سري", status: .done))
        t.messages.append(ChatMessage(role: .user, text: "سؤال ثاني"))
        t.messages.append(ChatMessage(role: .assistant, text: "جواب ثاني", status: .stopped))
        t.messages.append(ChatMessage(role: .assistant, text: "فاشل"))
        try ctx.save()
        let project = AgentProject(id: "p", canonical: "/Users/me/proj", name: "Proj")
        let model = AgentModelInfo(id: "model-x", modelID: "model-x", providerID: "prov", name: "X")
        let token = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
        let payload = TransferPayloadBuilder.build(thread: t, token: token, project: project, defaultModel: model, agentID: "build")!
        XCTAssertEqual(payload.info.id, "ses_import_22222222-2222-2222-2222-222222222222")
        XCTAssertEqual(payload.messages.first?.id, "msg_22222222-2222-2222-2222-222222222222_0")
        XCTAssertEqual(payload.messages.filter { $0.type == "assistant" }.count, 3)
        let firstAssistant = payload.messages.filter { $0.type == "assistant" }.first
        XCTAssertEqual(firstAssistant?.content?.map(\.type), ["reasoning", "text"])
        XCTAssertEqual(firstAssistant?.content?.first?.text, "سري")
        XCTAssertEqual(firstAssistant?.content?.last?.text, "جواب أول")
        XCTAssertEqual(TransferPayloadBuilder.payloadTexts(payload), ["سؤال أول", "سري", "جواب أول", "سؤال ثاني", "جواب ثاني", "فاشل"])
        let encoded = try JSONEncoder().encode(payload)
        let obj = try JSONSerialization.jsonObject(with: encoded) as! [String: Any]
        XCTAssertEqual(obj["location"] as? [String: String], ["directory": "/Users/me/proj"])
        let hash = TransferPayloadBuilder.contentHash(t)
        XCTAssertEqual(hash, TransferPayloadBuilder.contentHash(t))
        XCTAssertNotEqual(hash, "")
        XCTAssertTrue(TransferPayloadBuilder.isEligible(t))
        t.transferExcluded = true
        XCTAssertFalse(TransferPayloadBuilder.isEligible(t))
        t.transferExcluded = false
        t.messages.append(ChatMessage(role: .assistant, text: "", status: .streaming))
        XCTAssertFalse(TransferPayloadBuilder.isEligible(t))
    }

    @MainActor func testTransferPreservesAttachmentsErrorsAndReasoningLevel() throws {
        let schema = Schema([ProviderConfig.self, ChatThread.self, ChatMessage.self, TransferSettings.self])
        let ctx = ModelContext(try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)]))
        let t = ChatThread(title: "تفكير", providerID: UUID(), providerNameSnapshot: "P", baseURLSnapshot: "https://example.invalid/v1", modelID: "deepseek/deepseek-v4.1-flash", modelNameSnapshot: "M")
        ctx.insert(t)
        let attachment = ChatAttachment(id: UUID(), name: "doc.txt", mimeType: "text/plain", kind: "text", data: nil, text: "كل محتوى الملف")
        t.messages.append(ChatMessage(role: .user, text: "لخص الملف", attachments: [attachment]))
        t.messages.append(ChatMessage(role: .assistant, text: "النتيجة", reasoning: "تفكير كامل", status: .failed, error: "تنبيه"))
        try ctx.save()
        let project = AgentProject(id: "p", canonical: "/Users/me/proj", name: "Proj")
        let model = AgentModelInfo(id: "deepseek/deepseek-v4.1-flash", modelID: "deepseek/deepseek-v4.1-flash", providerID: "openrouter", name: "Flash", variants: [
            AgentModelVariant(id: "none"), AgentModelVariant(id: "low"), AgentModelVariant(id: "high"), AgentModelVariant(id: "max")
        ])
        let token = UUID()
        let payload = TransferPayloadBuilder.build(thread: t, token: token, project: project, defaultModel: model, agentID: "build", reasoningLevel: "medium")!
        XCTAssertEqual(payload.info.model?.variant, "medium")
        XCTAssertTrue(payload.messages[0].text?.contains("كل محتوى الملف") == true)
        XCTAssertTrue(payload.messages[0].text?.contains("doc.txt") == true)
        XCTAssertEqual(payload.messages[1].content?.map(\.type), ["reasoning", "text"])
        XCTAssertTrue(payload.messages[1].content?.last?.text.contains("تنبيه") == true)

        let exactModel = AgentModelInfo(id: "m2", modelID: "m2", providerID: "p", name: "M2", variants: [AgentModelVariant(id: "medium")])
        XCTAssertEqual(TransferPayloadBuilder.resolvedVariant(requested: "medium", model: exactModel), "medium")
        XCTAssertEqual(TransferPayloadBuilder.resolvedVariant(requested: "xhigh", model: model), "xhigh")
        XCTAssertEqual(TransferPayloadBuilder.resolvedVariant(requested: "auto", model: model), "default")
        XCTAssertEqual(TransferPayloadBuilder.resolvedVariant(requested: "default", model: model), "default")
    }

    @MainActor func testReasoningCatalogUsesServiceVariantsAndFallsBack() {
        let suite = "toachat.catalog.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        let catalog = ReasoningCatalog(defaults: defaults)
        XCTAssertEqual(catalog.options(for: "unknown-model"), ["default", "none", "low", "high", "max"])
        let model = AgentModelInfo(id: "m", modelID: "m", providerID: "openrouter", name: "M", variants: [
            AgentModelVariant(id: "none"), AgentModelVariant(id: "low"), AgentModelVariant(id: "high"), AgentModelVariant(id: "max")
        ])
        catalog.update(models: [model])
        XCTAssertEqual(catalog.options(for: "m"), ["default", "none", "low", "high", "max"])
        XCTAssertEqual(catalog.normalizedLevel("medium", for: "m"), "default")
        XCTAssertEqual(catalog.normalizedLevel("auto", for: "m"), "default")
        XCTAssertEqual(catalog.normalizedLevel("high", for: "m"), "high")
        let other = AgentModelInfo(id: "m2", modelID: "m2", providerID: "openrouter", name: "M2", variants: [
            AgentModelVariant(id: "low"), AgentModelVariant(id: "medium"), AgentModelVariant(id: "high"), AgentModelVariant(id: "xhigh")
        ])
        catalog.update(models: [other])
        XCTAssertEqual(catalog.options(for: "m2"), ["default", "low", "medium", "high", "xhigh"])
        XCTAssertEqual(catalog.normalizedLevel("medium", for: "m2"), "medium")
    }

    @MainActor func testChatHistoryIncludesAttachmentsAndLanguage() throws {
        let schema = Schema([ProviderConfig.self, ChatThread.self, ChatMessage.self, TransferSettings.self])
        let ctx = ModelContext(try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)]))
        let t = ChatThread(title: "t", providerID: UUID(), providerNameSnapshot: "P", baseURLSnapshot: "https://example.invalid/v1", modelID: "m", modelNameSnapshot: "M")
        ctx.insert(t)
        let att = ChatAttachment(id: UUID(), name: "doc.txt", mimeType: "text/plain", kind: "text", data: nil, text: "محتوى الملف")
        t.messages.append(ChatMessage(role: .user, text: "لخص", attachments: [att]))
        try ctx.save()
        let history = ChatStore.buildHistory(thread: t, excluding: UUID(), includeLanguageInstruction: true)
        XCTAssertEqual(history.first?.role, "system")
        XCTAssertTrue(history.last?.content.contains("محتوى الملف") == true)
        XCTAssertTrue(history.last?.content.contains("doc.txt") == true)
    }

    @MainActor func testAppSettingsDefaultsAndPersistence() {
        let suite = "toachat.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let keychain = FakeKeychainForProviders()
        let settings = AppSettings(defaults: defaults, keychain: keychain)
        XCTAssertEqual(settings.themeMode, .system)
        XCTAssertFalse(settings.appLockEnabled)
        settings.themeMode = .charcoal
        settings.appLockEnabled = true
        settings.agentServerURL = "https://agent.example.invalid"
        settings.agentPassword = "secret"
        XCTAssertNil(defaults.string(forKey: AppSettings.agentServerURLKey))
        XCTAssertEqual(settings.themeMode, .charcoal)
        XCTAssertTrue(settings.appLockEnabled)
        XCTAssertEqual(settings.agentServerURL, "https://agent.example.invalid")
        XCTAssertEqual(settings.agentPassword, "secret")
        XCTAssertTrue(AppSettings.webSearchDefault)
        XCTAssertTrue(AppSettings.arabicReplyDefault)
        defaults.removePersistentDomain(forName: suite)
    }
}

import XCTest
@testable import TOAChat

final class ChatCompletionsTests: XCTestCase {
    func testSSEParserHandlesSplitChunksAndMultiLineData() {
        var parser = SSESessionParser()
        XCTAssertEqual(parser.consume(Data("event: message\nda".utf8)), [])
        let events = parser.consume(Data("ta: {\"a\":1}\r\n\r\ndata: [DONE]\n\n".utf8))
        XCTAssertEqual(events.count, 2)
        XCTAssertEqual(events[0].event, "message")
        XCTAssertEqual(events[0].data, "{\"a\":1}")
        XCTAssertEqual(events[1].data, "[DONE]")
    }

    func testSpeechLocaleFollowsKeyboardLanguage() {
        XCTAssertEqual(SpeechRecognizerController.localeIdentifier(forKeyboardLanguage: "ar_SA"), "ar-SA")
        XCTAssertEqual(SpeechRecognizerController.localeIdentifier(forKeyboardLanguage: "ar"), "ar-SA")
        XCTAssertEqual(SpeechRecognizerController.localeIdentifier(forKeyboardLanguage: "en_US"), "en-US")
        XCTAssertEqual(SpeechRecognizerController.localeIdentifier(forKeyboardLanguage: "en-GB"), "en-US")
        XCTAssertEqual(SpeechRecognizerController.localeIdentifier(forKeyboardLanguage: "fr_FR"), "fr-FR")
    }

    func testErrorMessageExtractsProviderDetail() {
        let body = Data(#"{"error":{"message":"No endpoints found that support image input"}}"#.utf8)
        XCTAssertEqual(ChatCompletionsClient.errorMessage(from: body), "No endpoints found that support image input")
        XCTAssertNil(ChatCompletionsClient.errorMessage(from: Data("not json".utf8)))
    }

    func testDataLinePayloadExtraction() {
        XCTAssertEqual(ChatCompletionsClient.dataPayload(fromLine: #"data: {"choices":[]}"#), #"{"choices":[]}"#)
        XCTAssertEqual(ChatCompletionsClient.dataPayload(fromLine: "data: [DONE]"), "[DONE]")
        XCTAssertNil(ChatCompletionsClient.dataPayload(fromLine: ": comment"))
        XCTAssertNil(ChatCompletionsClient.dataPayload(fromLine: ""))
    }

    func testChunkDecodesTextReasoningAndFinish() {
        let text = #"{"choices":[{"delta":{"content":"مرحبا","reasoning_content":"تفكير"},"finish_reason":null}]}"#
        let events = ChatCompletionsClient.decodeChunk(text)
        XCTAssertEqual(events, [.textDelta("مرحبا"), .reasoningDelta("تفكير")])
        let done = #"{"choices":[{"delta":{},"finish_reason":"stop"}]}"#
        XCTAssertEqual(ChatCompletionsClient.decodeChunk(done), [.finished(reason: "stop")])
    }

    func testRequestBuilderUsesAuthAndStreamingBody() throws {
        let req = try ChatCompletionsClient.makeRequest(
            baseURL: URL(string: "https://example.invalid/v1")!,
            apiKey: "sk-test",
            model: "model-x",
            messages: [DirectPromptMessage(role: "user", content: "مرحبا")]
        )
        XCTAssertEqual(req.url?.absoluteString, "https://example.invalid/v1/chat/completions")
        XCTAssertEqual(req.value(forHTTPHeaderField: "Authorization"), "Bearer sk-test")
        XCTAssertEqual(req.value(forHTTPHeaderField: "Content-Type"), "application/json")
        let body = try JSONSerialization.jsonObject(with: req.httpBody!) as! [String: Any]
        XCTAssertEqual(body["model"] as? String, "model-x")
        XCTAssertEqual(body["stream"] as? Bool, true)
    }

    func testWebSearchBodyForOpenRouterAndVenice() throws {
        let msgs = [DirectPromptMessage(role: "user", content: "ابحث عن آخر الأخبار")]
        let or = try ChatCompletionsClient.makeRequest(baseURL: URL(string: "https://openrouter.ai/api/v1")!, apiKey: "k", model: "m", messages: msgs, webSearch: true)
        let orBody = try JSONSerialization.jsonObject(with: or.httpBody!) as! [String: Any]
        XCTAssertNotNil(orBody["tools"])
        let venice = try ChatCompletionsClient.makeRequest(baseURL: URL(string: "https://api.venice.ai/api/v1")!, apiKey: "k", model: "m", messages: msgs, webSearch: true)
        let vBody = try JSONSerialization.jsonObject(with: venice.httpBody!) as! [String: Any]
        XCTAssertNotNil(vBody["venice_parameters"])
        let plain = try ChatCompletionsClient.makeRequest(baseURL: URL(string: "https://openrouter.ai/api/v1")!, apiKey: "k", model: "m", messages: msgs, webSearch: false)
        let plainBody = try JSONSerialization.jsonObject(with: plain.httpBody!) as! [String: Any]
        XCTAssertNil(plainBody["tools"])
    }

    func testNeedsWebSearchDetectsArabicNewsRequest() {
        XCTAssertTrue(ChatStore.needsWebSearch("ابحث لي عن آخر الأخبار", webSearchEnabled: true))
        XCTAssertFalse(ChatStore.needsWebSearch("مرحبا كيف حالك", webSearchEnabled: true))
        XCTAssertFalse(ChatStore.needsWebSearch("ابحث لي عن آخر الأخبار", webSearchEnabled: false))
    }

    func testImageAttachmentBuildsMultimodalContentPart() throws {
        let msgs = [DirectPromptMessage(role: "user", content: "حلل الصورة", images: ["data:image/jpeg;base64,AAAA"])]
        let req = try ChatCompletionsClient.makeRequest(baseURL: URL(string: "https://openrouter.ai/api/v1")!, apiKey: "k", model: "m", messages: msgs)
        let body = try JSONSerialization.jsonObject(with: req.httpBody!) as! [String: Any]
        let arr = body["messages"] as! [[String: Any]]
        let content = arr[0]["content"] as! [[String: Any]]
        XCTAssertEqual(content.count, 2)
        XCTAssertEqual(content[1]["type"] as? String, "image_url")
    }

    func testUsageChunkDecodesTokensAndCost() {
        let json = #"{"choices":[],"usage":{"prompt_tokens":120,"completion_tokens":30,"total_tokens":150,"cost":0.00123}}"#
        XCTAssertEqual(ChatCompletionsClient.decodeChunk(json), [.usage(promptTokens: 120, completionTokens: 30, totalTokens: 150, costUSD: 0.00123)])
        let venice = #"{"choices":[],"usage":{"prompt_tokens":10,"completion_tokens":5,"total_tokens":15},"cost":{"usd":0.002}}"#
        XCTAssertEqual(ChatCompletionsClient.decodeChunk(venice), [.usage(promptTokens: 10, completionTokens: 5, totalTokens: 15, costUSD: 0.002)])
    }

    func testRequestAsksForUsageAccounting() throws {
        let msgs = [DirectPromptMessage(role: "user", content: "مرحبا")]
        let or = try ChatCompletionsClient.makeRequest(baseURL: URL(string: "https://openrouter.ai/api/v1")!, apiKey: "k", model: "m", messages: msgs)
        let body = try JSONSerialization.jsonObject(with: or.httpBody!) as! [String: Any]
        XCTAssertNotNil(body["usage"])
        XCTAssertNotNil(body["stream_options"])
    }

    func testAgentSessionSummaryDecodesCostAndTokens() throws {
        let json = #"{"id":"ses_1","projectID":"p","title":"ج","cost":0.015,"tokens":{"input":100,"output":50,"reasoning":10,"cache":{"read":0,"write":0}},"time":{"created":1000,"updated":2000}}"#
        let summary = try JSONDecoder().decode(AgentSessionSummary.self, from: Data(json.utf8))
        XCTAssertEqual(summary.cost, 0.015)
        XCTAssertEqual(summary.tokens?.total, 160)
        XCTAssertTrue(UsageFormatter.summary(tokens: 1234, costUSD: 0.0123).contains("1,234"))
        XCTAssertTrue(UsageFormatter.summary(tokens: 1234, costUSD: 0.0123).contains("$0.0123"))
    }

    func testRemoteModelListDecodesDataArray() {
        let json = #"{"data":[{"id":"a/b","name":"Model B"},{"id":"c"}]}"#
        let models = RemoteModel.list(from: Data(json.utf8))
        XCTAssertEqual(models, [RemoteModel(id: "a/b", name: "Model B"), RemoteModel(id: "c", name: nil)])
    }

    func testErrorMessagesAreArabicAndNextStep() {
        XCTAssertEqual(DirectChatError.unauthorized.errorDescription, "المفتاح غير صحيح. راجع إعدادات الخدمة.")
        XCTAssertEqual(DirectChatError.rateLimited.errorDescription, "المزوّد مضغوط الآن. أعد المحاولة بعد قليل.")
    }
}

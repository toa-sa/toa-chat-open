import XCTest
@testable import TOAChat

final class ModelPickerCatalogTests: XCTestCase {
    private func agentModel(_ id: String, provider: String, name: String, context: Int? = nil) -> AgentModelInfo {
        AgentModelInfo(id: id, modelID: id, providerID: provider, name: name, variants: nil, limit: context.map { AgentModelLimit(context: $0) })
    }

    func testAgentItemsMarkLocalAndFormatContext() {
        let items = ModelPickerCatalog.agentItems(models: [
            agentModel("qwen4", provider: "splash", name: "Qwen4 IQ3_XXS", context: 755_232),
            agentModel("flash", provider: "openrouter", name: "Flash", context: 128_000)
        ])
        XCTAssertEqual(items.count, 2)
        XCTAssertEqual(items[0].key, "splash|qwen4")
        XCTAssertTrue(items[0].isLocal)
        XCTAssertEqual(items[0].providerName, "Splash")
        XCTAssertEqual(items[0].detail, "سياق 755K")
        XCTAssertFalse(items[1].isLocal)
        XCTAssertEqual(items[1].providerName, "OpenRouter")
        XCTAssertEqual(items[1].detail, "سياق 128K")
    }

    func testDuplicateModelIDAcrossProvidersStaysDistinct() {
        let items = ModelPickerCatalog.agentItems(models: [
            agentModel("inkling-2-mini", provider: "venice", name: "Inkling 2 Mini"),
            agentModel("inkling-2-mini", provider: "splash", name: "Inkling 2 Mini")
        ])
        XCTAssertEqual(items.map(\.key), ["venice|inkling-2-mini", "splash|inkling-2-mini"])
        let selected = ModelPickerCatalog.selectedItem(in: items, key: "splash|inkling-2-mini")
        XCTAssertEqual(selected?.providerID, "splash")
    }

    func testFilterOptionsStartWithLocalAndCountProviders() {
        let items = ModelPickerCatalog.agentItems(models: [
            agentModel("a", provider: "openrouter", name: "A"),
            agentModel("q", provider: "splash", name: "Q"),
            agentModel("b", provider: "venice", name: "B"),
            agentModel("c", provider: "openrouter", name: "C")
        ])
        let options = ModelPickerCatalog.filterOptions(for: items)
        XCTAssertEqual(options.map(\.title), ["الكل", "المحلي", "OpenRouter", "Venice"])
        XCTAssertEqual(options.map(\.count), [4, 1, 2, 1])
        XCTAssertEqual(options[1].filter, .local)
    }

    func testSearchHandlesCaseAndArabicNormalization() {
        let items = ModelPickerCatalog.agentItems(models: [
            agentModel("inkling-2-mini", provider: "splash", name: "Inkling 2 Mini"),
            agentModel("deepseek", provider: "openrouter", name: "DeepSeek Flash Latest")
        ])
        XCTAssertEqual(ModelPickerCatalog.filteredGroups(items: items, query: "INKLING", filter: .all).flatMap(\.items).map(\.modelID), ["inkling-2-mini"])
        XCTAssertEqual(ModelPickerCatalog.filteredGroups(items: items, query: "مَحَلِّي", filter: .all).flatMap(\.items).map(\.modelID), ["inkling-2-mini"])
        XCTAssertEqual(ModelPickerCatalog.filteredGroups(items: items, query: "open router", filter: .all).flatMap(\.items).map(\.modelID), ["deepseek"])
        XCTAssertTrue(ModelPickerCatalog.filteredGroups(items: items, query: "لا يوجد", filter: .all).isEmpty)
    }

    func testFilteredGroupsAreFlatNewestFirstWithLocalLast() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = Date(timeIntervalSince1970: 1_797_500_000)
        let recent = AgentModelTime(released: now.addingTimeInterval(-86_400).timeIntervalSince1970 * 1000)
        let older = AgentModelTime(released: now.addingTimeInterval(-10 * 86_400).timeIntervalSince1970 * 1000)
        let models = [
            AgentModelInfo(id: "a", modelID: "a", providerID: "openrouter", name: "A", time: older),
            AgentModelInfo(id: "q", modelID: "q", providerID: "splash", name: "Q"),
            AgentModelInfo(id: "b", modelID: "b", providerID: "venice", name: "B", time: recent)
        ]
        let items = ModelPickerCatalog.agentItems(models: models)
        let allGroups = ModelPickerCatalog.filteredGroups(items: items, query: "", filter: .all)
        XCTAssertEqual(allGroups.map(\.id), ["all"])
        XCTAssertEqual(allGroups.first?.title, "الأحدث أولًا")
        XCTAssertEqual(allGroups.first?.items.map(\.modelID), ["b", "a", "q"])
        let localGroups = ModelPickerCatalog.filteredGroups(items: items, query: "", filter: .local)
        XCTAssertEqual(localGroups.first?.title, "المحلي · Splash")
        XCTAssertEqual(localGroups.flatMap(\.items).map(\.modelID), ["q"])
        let veniceGroups = ModelPickerCatalog.filteredGroups(items: items, query: "", filter: .provider("venice"))
        XCTAssertEqual(veniceGroups.flatMap(\.items).map(\.modelID), ["b"])
    }

    func testPriceSizeAndNewBadgeHelpers() {
        XCTAssertEqual(ModelPickerCatalog.parametersLabel(35), "35B")
        XCTAssertEqual(ModelPickerCatalog.parametersLabel(1000), "1T")
        XCTAssertEqual(ModelPickerCatalog.parametersLabel(1600), "1.6T")
        XCTAssertEqual(ModelPickerCatalog.priceText(0), "مجاني")
        XCTAssertEqual(ModelPickerCatalog.priceText(0.034), "$0.034")
        XCTAssertEqual(ModelPickerCatalog.priceText(0.75), "$0.75")
        XCTAssertEqual(ModelPickerCatalog.priceText(3), "$3")
        XCTAssertTrue(ModelPickerCatalog.isFree(input: 0, output: 0))
        XCTAssertFalse(ModelPickerCatalog.isFree(input: nil, output: nil))
        let now = Date(timeIntervalSince1970: 1_797_500_000)
        XCTAssertTrue(ModelPickerCatalog.isNew(releasedAt: now.addingTimeInterval(-3 * 86_400), now: now))
        XCTAssertFalse(ModelPickerCatalog.isNew(releasedAt: now.addingTimeInterval(-20 * 86_400), now: now))
        XCTAssertFalse(ModelPickerCatalog.isNew(releasedAt: nil, now: now))
    }

    func testAgentModelInfoDecodesCostAndReleasedTime() throws {
        let json = #"{"id":"m","providerID":"splash","name":"Local","limit":{"context":755232,"output":131072},"cost":[{"input":0.034,"output":0.75}],"time":{"released":1797638400000}}"#
        let model = try JSONDecoder().decode(AgentModelInfo.self, from: Data(json.utf8))
        XCTAssertEqual(model.cost?.first?.input, 0.034)
        XCTAssertEqual(model.cost?.first?.output, 0.75)
        XCTAssertEqual(model.time?.released, 1_797_638_400_000)
        XCTAssertEqual(model.limit?.output, 131_072)
    }

    func testContextLabelForMillionAndSmallContexts() {
        XCTAssertEqual(ModelPickerCatalog.contextLabel(1_048_576), "سياق 1M")
        XCTAssertEqual(ModelPickerCatalog.contextLabel(512), "سياق 512")
        XCTAssertNil(ModelPickerCatalog.contextLabel(nil))
    }

    func testAgentModelInfoDecodesLimitContext() throws {
        let json = #"{"id":"m","providerID":"splash","name":"Local","limit":{"context":755232}}"#
        let model = try JSONDecoder().decode(AgentModelInfo.self, from: Data(json.utf8))
        XCTAssertEqual(model.limit?.context, 755232)
        XCTAssertNil(model.variants)
    }
}

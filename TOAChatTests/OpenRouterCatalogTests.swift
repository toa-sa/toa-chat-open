import XCTest
@testable import TOAChat

@MainActor
final class OpenRouterCatalogTests: XCTestCase {
    func testParseComputesSizePriceDateAndContext() throws {
        let json = #"{"data":[{"id":"qwen/qwen4-35b-a3b","name":"Qwen: Qwen4 35B A3B","created":1797638400,"context_length":1048576,"pricing":{"prompt":"0.000000034","completion":"0.00000075"},"description":"Qwen4 mixture of experts with 35B total parameters"}]}"#
        let meta = try XCTUnwrap(OpenRouterCatalog.parse(data: Data(json.utf8))?["qwen/qwen4-35b-a3b"])
        XCTAssertEqual(meta.inputPerMillion ?? 0, 0.034, accuracy: 0.0001)
        XCTAssertEqual(meta.outputPerMillion ?? 0, 0.75, accuracy: 0.0001)
        XCTAssertEqual(meta.contextTokens, 1_048_576)
        XCTAssertEqual(meta.releasedAt, Date(timeIntervalSince1970: 1_797_638_400))
        XCTAssertEqual(meta.sizeBillions, 35)
    }

    func testParseTreatsZeroPriceAsFreeAndSkipsNegative() throws {
        let json = #"{"data":[{"id":"free/model","name":"Free","created":1,"pricing":{"prompt":"0","completion":"0"}},{"id":"bad/model","name":"Bad","created":1,"pricing":{"prompt":"-1","completion":"-1"}}]}"#
        let parsed = try XCTUnwrap(OpenRouterCatalog.parse(data: Data(json.utf8)))
        XCTAssertEqual(parsed["free/model"]?.inputPerMillion, 0)
        XCTAssertEqual(parsed["free/model"]?.outputPerMillion, 0)
        XCTAssertNil(parsed["bad/model"]?.inputPerMillion)
        XCTAssertNil(parsed["bad/model"]?.outputPerMillion)
    }

    func testSizeParserReadsDeclaredSizesOnly() {
        XCTAssertEqual(ModelSizeParser.sizeBillions(description: "DeepSeek V3 out of 671B total parameters", name: nil, id: "deepseek/v3"), 671)
        XCTAssertEqual(ModelSizeParser.sizeBillions(description: nil, name: "Qwen4 35B A3B", id: "qwen/qwen4-35b-a3b"), 35)
        XCTAssertEqual(ModelSizeParser.sizeBillions(description: nil, name: nil, id: "local/8x22b"), 176)
        XCTAssertEqual(ModelSizeParser.sizeBillions(description: "1T parameter frontier model", name: nil, id: "x/y"), 1000)
        XCTAssertNil(ModelSizeParser.sizeBillions(description: "A great closed model", name: "GPT Astra", id: "vendor/closed-model"))
    }

    func testLookupMatchesAliasAndVariantSuffix() throws {
        let json = #"{"data":[{"id":"vendor/model-x","name":"Model X","created":1797552000,"pricing":{"prompt":"0.0000015","completion":"0.0000075"}}]}"#
        let meta = try XCTUnwrap(OpenRouterCatalog.parse(data: Data(json.utf8)))
        XCTAssertNotNil(OpenRouterCatalog.lookup("~vendor/model-x", in: meta))
        XCTAssertNotNil(OpenRouterCatalog.lookup("vendor/model-x:free", in: meta))
        XCTAssertNil(OpenRouterCatalog.lookup("other/model", in: meta))
    }

    func testDirectItemsCarryPriceDateContextAndSize() throws {
        let provider = ProviderConfig(name: "OpenRouter", baseURL: ProviderStore.builtInOpenRouterURL, isBuiltIn: true)
        provider.setModels([
            RemoteModel(
                id: "qwen/qwen4-35b-a3b",
                name: "Qwen: Qwen4 35B A3B",
                created: 1_797_638_400,
                contextLength: 1_048_576,
                pricing: RemoteModel.Pricing(prompt: 0.000000034, completion: 0.00000075),
                description: "35B total parameters"
            )
        ])
        let items = ModelPickerCatalog.directItems(providers: [provider])
        let item = try XCTUnwrap(items.first)
        XCTAssertEqual(item.detail, "سياق 1M")
        XCTAssertEqual(item.modelSizeBillions, 35)
        XCTAssertEqual(item.priceInputPerMillion ?? 0, 0.034, accuracy: 0.0001)
        XCTAssertEqual(item.priceOutputPerMillion ?? 0, 0.75, accuracy: 0.0001)
        XCTAssertEqual(item.releasedAt, Date(timeIntervalSince1970: 1_797_638_400))
    }

    func testRemoteModelDecodesPricingStringsAndContext() throws {
        let json = #"{"data":[{"id":"m","name":"Model","created":100,"context_length":128000,"pricing":{"prompt":"0.000001","completion":"0.000002"},"description":"desc"}]}"#
        let model = try XCTUnwrap(RemoteModel.list(from: Data(json.utf8)).first)
        XCTAssertEqual(model.created, 100)
        XCTAssertEqual(model.contextLength, 128_000)
        XCTAssertEqual(model.pricing?.prompt ?? 0, 0.000001, accuracy: 0.0000001)
        XCTAssertEqual(model.pricing?.completion ?? 0, 0.000002, accuracy: 0.0000001)
        XCTAssertEqual(model.description, "desc")
    }
}

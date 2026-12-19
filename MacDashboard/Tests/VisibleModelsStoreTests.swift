import XCTest
@testable import TOAChatControl

private final class StoreURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var handler: ((URLRequest) -> (Int, Data))?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let (status, data) = Self.handler?(request) ?? (500, Data())
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

final class VisibleModelsStoreTests: XCTestCase {
    private func tempDirectory() -> String {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("visible-models-\(UUID().uuidString)").path
        try? FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
        return path
    }

    private func configFile(port: Int = 49374, password: String = "secret") throws -> String {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("service-\(UUID().uuidString).json").path
        let object: [String: Any] = ["port": port, "password": password]
        try JSONSerialization.data(withJSONObject: object).write(to: URL(fileURLWithPath: path))
        return path
    }

    func testFileStatesAndAllowlistSemantics() {
        let dir = tempDirectory()
        XCTAssertEqual(VisibleModelsStore.readFileState(configDirectory: dir), .missing)
        XCTAssertNil(VisibleModelsStore.allowlist(for: .missing))

        try? VisibleModelsStore.saveAllowlist(keys: ["splash|qwen4", "openrouter|flash"], configDirectory: dir)
        XCTAssertEqual(VisibleModelsStore.readFileState(configDirectory: dir), .valid(keys: ["splash|qwen4", "openrouter|flash"], known: nil))
        XCTAssertEqual(VisibleModelsStore.allowlist(for: .valid(keys: [], known: nil)), [])
        XCTAssertNil(VisibleModelsStore.allowlist(for: .corrupt))

        let url = VisibleModelsStore.fileURL(configDirectory: dir)
        try? Data(#"{"version":2,"models":["a|b"]}"#.utf8).write(to: url)
        XCTAssertEqual(VisibleModelsStore.readFileState(configDirectory: dir), .corrupt)
        try? Data(#"{"version":1,"models":[]}"#.utf8).write(to: url)
        XCTAssertEqual(VisibleModelsStore.readFileState(configDirectory: dir), .valid(keys: [], known: nil))
        try? Data(#"{"version":1,"models":[123,"", "bad"]}"#.utf8).write(to: url)
        XCTAssertEqual(VisibleModelsStore.readFileState(configDirectory: dir), .corrupt)
    }

    func testNewModelNotInKnownAppearsAutomatically() throws {
        let dir = tempDirectory()
        let url = VisibleModelsStore.fileURL(configDirectory: dir)
        try Data(#"{"version":1,"models":["splash|old"],"known":["splash|old","openrouter|hidden"]}"#.utf8).write(to: url)
        let state = VisibleModelsStore.readFileState(configDirectory: dir)
        XCTAssertEqual(state, .valid(keys: ["splash|old"], known: ["splash|old", "openrouter|hidden"]))
        let catalog: Set<String> = ["splash|old", "openrouter|hidden", "splash|brand-new"]
        XCTAssertEqual(VisibleModelsStore.resolvedSelection(for: state, catalogKeys: catalog), ["splash|old", "splash|brand-new"])
        try VisibleModelsStore.saveAllowlist(keys: ["splash|old", "splash|brand-new"], known: catalog, configDirectory: dir)
        let rewritten = VisibleModelsStore.readFileState(configDirectory: dir)
        XCTAssertEqual(rewritten, .valid(keys: ["splash|old", "splash|brand-new"], known: catalog))
    }

    func testUnsavedFileFileHasMode600() throws {
        let dir = tempDirectory()
        try VisibleModelsStore.saveAllowlist(keys: ["splash|qwen4"], configDirectory: dir)
        let path = VisibleModelsStore.fileURL(configDirectory: dir).path
        let attrs = try FileManager.default.attributesOfItem(atPath: path)
        let permissions = (attrs[.posixPermissions] as? NSNumber)?.intValue ?? 0
        XCTAssertEqual(permissions & 0o777, 0o600)
    }

    func testFetchCatalogMergesProjectsAndDeduplicates() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StoreURLProtocol.self]
        let session = URLSession(configuration: configuration)
        let config = try configFile()
        let qwen = #"{"id":"qwen4","providerID":"splash","name":"Qwen4","limit":{"context":755232}}"#
        let flash = #"{"id":"flash","providerID":"openrouter","name":"Flash Latest","limit":{"context":1000000}}"#
        let inkling = #"{"id":"inkling-2-mini","providerID":"venice","name":"Inkling 2 Mini"}"#
        StoreURLProtocol.handler = { request in
            let url = request.url!
            if url.path == "/api/project" {
                return (200, Data(#"[{"id":"p1","canonical":"/Users/demo/p1","name":"P1"},{"id":"p2","canonical":"/Users/demo/p2","name":"P2"}]"#.utf8))
            }
            if url.path == "/api/model" {
                let dir = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "location[directory]" })?.value
                if dir == "/Users/demo/p1" {
                    return (200, Data("{\"data\":[\(qwen),\(flash)]}".utf8))
                }
                return (200, Data("{\"data\":[\(qwen),\(inkling)]}".utf8))
            }
            return (404, Data())
        }
        let result = try await VisibleModelsStore.fetchCatalog(session: session, configPath: config)
        XCTAssertEqual(result.configDirectory, "/Users/demo/.config/\(ServiceTool.directoryName)")
        XCTAssertEqual(result.catalog.failedProjectCount, 0)
        XCTAssertEqual(result.catalog.models.map(\.key), ["splash|qwen4", "openrouter|flash", "venice|inkling-2-mini"])
        XCTAssertEqual(result.catalog.models.first?.context, 755232)
        XCTAssertTrue(result.catalog.models.first?.isLocal == true)
    }

    func testFetchCatalogHandlesPartialFailureAndUnauthorized() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StoreURLProtocol.self]
        let session = URLSession(configuration: configuration)
        let config = try configFile()
        StoreURLProtocol.handler = { request in
            let url = request.url!
            if url.path == "/api/project" {
                return (200, Data(#"[{"id":"p1","canonical":"/Users/demo/p1","name":"P1"},{"id":"p2","canonical":"/Users/demo/p2","name":"P2"}]"#.utf8))
            }
            if url.path == "/api/model" {
                let dir = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "location[directory]" })?.value
                if dir == "/Users/demo/p1" { return (200, Data(#"{"data":[{"id":"m","providerID":"venice","name":"M"}]}"#.utf8)) }
                return (500, Data())
            }
            return (404, Data())
        }
        let partial = try await VisibleModelsStore.fetchCatalog(session: session, configPath: config)
        XCTAssertEqual(partial.catalog.failedProjectCount, 1)
        XCTAssertEqual(partial.catalog.models.map(\.key), ["venice|m"])

        StoreURLProtocol.handler = { _ in (401, Data()) }
        do {
            _ = try await VisibleModelsStore.fetchCatalog(session: session, configPath: config)
            XCTFail("must throw")
        } catch let error as VisibleModelsStoreError {
            XCTAssertEqual(error, .unauthorized)
        }
    }

    func testSearchMatchesCaseAndArabicNormalization() {
        let model = VisibleModelInfo(providerID: "splash", modelID: "inkling-2-mini", name: "Inkling 2 Mini", context: 164689, isLocal: true)
        XCTAssertTrue(VisibleModelsStore.matches(query: "INKLING", model: model))
        XCTAssertTrue(VisibleModelsStore.matches(query: "مَحَلِّي", model: model))
        XCTAssertFalse(VisibleModelsStore.matches(query: "flash", model: model))
        XCTAssertEqual(VisibleModelsStore.contextLabel(164689), "سياق 164K")
    }
}

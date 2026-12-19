import XCTest
@testable import TOAChat

final class AgentFileReferenceTests: XCTestCase {
    func testParsesFileLinksAndPlainPathsWithoutDuplicates() {
        let text = """
        تم التحديث ✅
        /Users/demo/Projects/demo-project/المخرجات/16-12-2026/عرض إدارة مبيعات المشاريع 16122026.pptx
        /Users/demo/Projects/demo-project/المخرجات/16-12-2026/عرض إدارة مبيعات المشاريع 16122026.pdf

        ملف الـ PDF جاهز هنا: [عرض إدارة مبيعات المشاريع 16122026.pdf](file:///Users/demo/Projects/demo-project/%D8%A7%D9%84%D9%85%D8%AE%D8%B1%D8%AC%D8%A7%D8%AA/16-12-2026/%D8%B9%D8%B1%D8%B6%20%D8%A5%D8%AF%D8%A7%D8%B1%D8%A9%20%D9%85%D8%A8%D9%8A%D8%B9%D8%A7%D8%AA%20%D8%A7%D9%84%D9%85%D8%B4%D8%A7%D8%B1%D9%8A%D8%B9%2016122026.pdf)
        """
        let refs = AgentFileReferenceParser.references(in: text)
        XCTAssertEqual(refs.count, 2)
        XCTAssertEqual(Set(refs.map(\.name)), [
            "عرض إدارة مبيعات المشاريع 16122026.pptx",
            "عرض إدارة مبيعات المشاريع 16122026.pdf"
        ])
        let pdf = try! XCTUnwrap(refs.first(where: { $0.ext == "pdf" }))
        XCTAssertEqual(pdf.typeLabel, "PDF")
        XCTAssertEqual(pdf.iconName, "doc.richtext")
        let target = try! XCTUnwrap(pdf.requestTarget(sessionDirectory: "/Users/demo/Projects/demo-project"))
        XCTAssertEqual(target.directory, "/Users/demo/Projects/demo-project")
        XCTAssertEqual(target.relativePath, "المخرجات/16-12-2026/عرض إدارة مبيعات المشاريع 16122026.pdf")
        let pptx = try! XCTUnwrap(refs.first(where: { $0.ext == "pptx" }))
        XCTAssertEqual(pptx.typeLabel, "PowerPoint")
    }

    func testParsesImagePathInBackticks() {
        let refs = AgentFileReferenceParser.references(in: "الصورة: `/Users/demo/Projects/demo-project/out/شعار.png`")
        XCTAssertEqual(refs.count, 1)
        XCTAssertEqual(refs.first?.name, "شعار.png")
        XCTAssertEqual(refs.first?.typeLabel, "صورة")
        XCTAssertEqual(refs.first?.iconName, "photo")
    }

    func testParsesAnyOtherFileExtension() {
        let refs = AgentFileReferenceParser.references(in: "/Users/demo/Projects/demo-project/out/تصميم.sketch")
        XCTAssertEqual(refs.map(\.name), ["تصميم.sketch"])
        XCTAssertEqual(refs.first?.typeLabel, "SKETCH")
        XCTAssertEqual(refs.first?.iconName, "doc")
    }

    func testDecodesPercentEncodedFileLinkWithoutDuplicateCards() {
        let text = "ملف PDF هنا: [التقرير](file:///Users/demo/Projects/demo-project/%D8%A7%D9%84%D9%85%D8%AE%D8%B1%D8%AC%D8%A7%D8%AA/%D8%B9%D8%B1%D8%B6%20%D8%A5%D8%AF%D8%A7%D8%B1%D8%A9%20%D9%85%D8%A8%D9%8A%D8%B9%D8%A7%D8%AA%20%D8%A7%D9%84%D9%85%D8%B4%D8%A7%D8%B1%D9%8A%D8%B9%2016122026.pdf)"
        let refs = AgentFileReferenceParser.references(in: text)
        XCTAssertEqual(refs.count, 1)
        XCTAssertEqual(refs.first?.name, "عرض إدارة مبيعات المشاريع 16122026.pdf")
        XCTAssertFalse(refs.contains { $0.name.contains("%") })
    }

    func testRelativePathFallsBackToParentForFileOutsideProject() {
        let ref = try! XCTUnwrap(AgentFileReference(rawPath: "/tmp/reports/التقرير.pdf"))
        let target = try! XCTUnwrap(ref.requestTarget(sessionDirectory: "/Users/demo/Projects/other"))
        XCTAssertEqual(target.directory, "/tmp/reports")
        XCTAssertEqual(target.relativePath, "التقرير.pdf")
    }
}

private final class ReadFileURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var request: URLRequest?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.request = request
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "application/pdf"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data("PDFDATA".utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

final class AgentFileDownloadTests: XCTestCase {
    func testReadFileRequestsEncodedRelativePathAndDirectory() async throws {
        ReadFileURLProtocol.request = nil
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ReadFileURLProtocol.self]
        let client = try AgentServerClient(baseURL: URL(string: "https://agent.example.invalid")!, password: "secret", session: URLSession(configuration: configuration))
        let data = try await client.readFile(
            relativePath: "المخرجات/16-12-2026/عرض إدارة مبيعات المشاريع 16122026.pdf",
            directory: "/Users/demo/Projects/demo-project"
        )
        XCTAssertEqual(String(data: data, encoding: .utf8), "PDFDATA")
        let request = try XCTUnwrap(ReadFileURLProtocol.request)
        let components = try XCTUnwrap(URLComponents(url: try XCTUnwrap(request.url), resolvingAgainstBaseURL: false))
        XCTAssertEqual(components.queryItems?.first(where: { $0.name == "location[directory]" })?.value, "/Users/demo/Projects/demo-project")
        XCTAssertTrue(components.percentEncodedPath.contains("16-12-2026"))
        XCTAssertEqual(request.value(forHTTPHeaderField: "Accept"), "*/*")
    }

    func testReadFileRejectsTraversal() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ReadFileURLProtocol.self]
        let client = try AgentServerClient(baseURL: URL(string: "https://agent.example.invalid")!, password: "secret", session: URLSession(configuration: configuration))
        do {
            _ = try await client.readFile(relativePath: "../secret.pdf", directory: "/tmp")
            XCTFail("must throw")
        } catch let error as AgentClientError {
            XCTAssertEqual(error, .notFound)
        }
    }
}

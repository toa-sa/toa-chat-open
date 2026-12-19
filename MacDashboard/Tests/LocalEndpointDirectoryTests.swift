import XCTest
@testable import TOAChatControl

final class LocalEndpointDirectoryTests: XCTestCase {
    private func makeDefaults() -> UserDefaults {
        let suite = "endpoint-directory-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    func testDefaultsStartEmpty() {
        XCTAssertTrue(LocalEndpointDirectory.load(defaults: makeDefaults()).isEmpty)
    }

    func testRecordAddsNetworksAndPersists() {
        let defaults = makeDefaults()
        let home = LocalEndpointDirectory.record(ip: "192.168.1.50", defaults: defaults)
        XCTAssertEqual(home.count, 1)
        XCTAssertEqual(home[0].name, "شبكة 192.168.1.x")
        XCTAssertEqual(home[0].url(port: 49374), "http://192.168.1.50:49374")
        let two = LocalEndpointDirectory.record(ip: "10.10.0.50", defaults: defaults)
        XCTAssertEqual(two.count, 2)
        XCTAssertEqual(LocalEndpointDirectory.load(defaults: defaults), two)
    }

    func testRecordUpdatesMatchingSubnet() {
        let defaults = makeDefaults()
        _ = LocalEndpointDirectory.record(ip: "192.168.1.50", defaults: defaults)
        let entries = LocalEndpointDirectory.record(ip: "192.168.1.77", defaults: defaults)
        XCTAssertEqual(entries.count, 1)
        XCTAssertEqual(entries[0].ip, "192.168.1.77")
    }

    func testRecordIgnoresInvalidIP() {
        XCTAssertTrue(LocalEndpointDirectory.record(ip: "bad", defaults: makeDefaults()).isEmpty)
    }

    func testSubnetPrefixValidation() {
        XCTAssertEqual(LocalEndpointDirectory.subnetPrefix(of: "192.168.1.50"), "192.168.1")
        XCTAssertNil(LocalEndpointDirectory.subnetPrefix(of: "TOA.local"))
    }
}

import XCTest
@testable import TOAChat

final class LocalEndpointsTests: XCTestCase {
    private func endpoint(_ name: String, _ url: String) -> LocalEndpoint {
        LocalEndpoint(name: name, url: url)
    }

    func testResolvesHomeAndTravelNetworksBySubnet() {
        let endpoints = [
            endpoint("البيت", "http://192.168.1.50:49374"),
            endpoint("المتنقل", "http://10.10.0.50:49374")
        ]
        XCTAssertEqual(LocalEndpointSelection.resolved(endpoints, currentIPv4: "192.168.1.20")?.name, "البيت")
        XCTAssertEqual(LocalEndpointSelection.resolved(endpoints, currentIPv4: "10.10.0.44")?.name, "المتنقل")
        XCTAssertEqual(LocalEndpointSelection.resolved(endpoints, currentIPv4: "10.0.0.5")?.name, "البيت")
    }

    func testCandidatesPutMatchedEndpointFirst() {
        let endpoints = [
            endpoint("البيت", "http://192.168.1.50:49374"),
            endpoint("المتنقل", "http://10.10.0.50:49374")
        ]
        XCTAssertEqual(LocalEndpointSelection.candidates(endpoints, currentIPv4: "10.10.0.9").map(\.name), ["المتنقل", "البيت"])
        XCTAssertEqual(LocalEndpointSelection.candidates(endpoints, currentIPv4: "192.168.1.9").map(\.name), ["البيت", "المتنقل"])
    }

    func testLastWorkingEndpointTriedBeforeSubnetMatch() {
        let home = endpoint("البيت", "http://192.168.1.50:49374")
        let travel = endpoint("المتنقل", "http://10.10.0.50:49374")
        let endpoints = [home, travel]
        XCTAssertEqual(
            LocalEndpointSelection.candidates(endpoints, currentIPv4: "192.168.1.20", lastWorkingURL: travel.url).map(\.name),
            ["المتنقل", "البيت"]
        )
        XCTAssertEqual(
            LocalEndpointSelection.resolved(endpoints, currentIPv4: "192.168.1.20", lastWorkingURL: travel.url)?.name,
            "المتنقل"
        )
        XCTAssertEqual(
            LocalEndpointSelection.resolved(endpoints, currentIPv4: "192.168.1.20", lastWorkingURL: "http://192.168.2.9:49374")?.name,
            "البيت"
        )
    }

    func testStoreRemembersLastWorkingAndBuildsCandidates() throws {
        let suite = "toachat.local.remembers.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let keychain = FakeKeychainForProviders()
        let home = endpoint("البيت", "http://192.168.1.50:49374")
        let travel = endpoint("المتنقل", "http://10.10.0.50:49374")
        try AgentEndpointStore.saveLocalEndpoints([home, travel], keychain: keychain)
        AgentEndpointStore.setActiveMode(.local, defaults: defaults)
        AgentEndpointStore.rememberWorkingLocalURL(travel.url, defaults: defaults)
        XCTAssertEqual(AgentEndpointStore.lastWorkingLocalURL(defaults: defaults), travel.url)
        XCTAssertEqual(
            AgentEndpointStore.connectionCandidateURLs(currentIPv4: "192.168.1.20", keychain: keychain, defaults: defaults),
            [travel.url, home.url]
        )
        XCTAssertEqual(
            AgentEndpointStore.resolvedLocalEndpoint(currentIPv4: nil, keychain: keychain, defaults: defaults)?.url,
            travel.url
        )
        AgentEndpointStore.clear(keychain: keychain, defaults: defaults)
        XCTAssertNil(AgentEndpointStore.lastWorkingLocalURL(defaults: defaults))
        defaults.removePersistentDomain(forName: suite)
    }

    func testLegacySingleLocalURLMigratesToList() {
        let keychain = FakeKeychainForProviders()
        try? keychain.setString("http://192.168.1.50:49374", for: KeychainKey.agentServerURLLocal)
        let endpoints = AgentEndpointStore.localEndpoints(keychain: keychain)
        XCTAssertEqual(endpoints.count, 1)
        XCTAssertEqual(endpoints.first?.url, "http://192.168.1.50:49374")
        XCTAssertEqual(AgentEndpointStore.load(mode: .local, keychain: keychain), "http://192.168.1.50:49374")
    }

    func testMultipleLocalEndpointsPersistAndClear() throws {
        let keychain = FakeKeychainForProviders()
        let endpoints = [
            LocalEndpoint(name: "البيت", url: "http://192.168.1.50:49374"),
            LocalEndpoint(name: "المتنقل", url: "http://10.10.0.50:49374")
        ]
        try AgentEndpointStore.saveLocalEndpoints(endpoints, keychain: keychain)
        XCTAssertEqual(AgentEndpointStore.localEndpoints(keychain: keychain), endpoints)
        XCTAssertEqual(AgentEndpointStore.resolvedLocalEndpoint(currentIPv4: "10.10.0.5", keychain: keychain)?.name, "المتنقل")
        XCTAssertEqual(AgentEndpointStore.localEndpointCandidates(currentIPv4: "192.168.1.5", keychain: keychain).map(\.name), ["البيت", "المتنقل"])
        AgentEndpointStore.clear(keychain: keychain)
        XCTAssertTrue(AgentEndpointStore.localEndpoints(keychain: keychain).isEmpty)
        XCTAssertEqual(AgentEndpointStore.load(mode: .local, keychain: keychain), "")
    }

    func testLocalAddressRulesAndNetworkInfo() {
        XCTAssertEqual(LocalNetworkInfo.pickIPv4(from: ["127.0.0.1", "10.10.0.200"]), "10.10.0.200")
        XCTAssertEqual(LocalNetworkInfo.subnetPrefix(of: "192.168.1.20"), "192.168.1")
        XCTAssertNil(LocalNetworkInfo.subnetPrefix(of: "mac.local"))
        XCTAssertEqual(LocalEndpoint(name: "x", url: "http://192.168.1.50:49374").networkLabel, "192.168.1.x")
    }
}

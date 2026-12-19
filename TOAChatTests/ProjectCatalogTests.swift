import XCTest
@testable import TOAChat

final class ProjectCatalogTests: XCTestCase {
    private func project(_ id: String, _ path: String, name: String? = nil) -> AgentProject {
        AgentProject(id: id, canonical: path, name: name)
    }

    func testSeedsFavoritesFromLegacyFile() {
        let defaults = UserDefaults(suiteName: "ProjectCatalogTests.\(UUID().uuidString)")!
        let all = [
            project("a", "/Users/me/Projects/alpha", name: "Alpha"),
            project("b", "/Users/me/Projects/hidden"),
            project("c", "/Users/me/Documents/Default Project")
        ]
        let visible = ProjectCatalog.visibleProjects(all: all, legacyIDs: ["c", "a"], defaults: defaults)
        XCTAssertEqual(visible.map(\.id), ["c", "a"])
        XCTAssertEqual(ProjectCatalog.favorites(defaults: defaults), ["c", "a"])
    }

    func testSavedFavoritesWinOverLegacy() {
        let defaults = UserDefaults(suiteName: "ProjectCatalogTests.\(UUID().uuidString)")!
        let all = [
            project("a", "/Users/me/Projects/a"),
            project("b", "/Users/me/Projects/b")
        ]
        ProjectCatalog.saveFavorites(["b"], defaults: defaults)
        let visible = ProjectCatalog.visibleProjects(all: all, legacyIDs: ["a"], defaults: defaults)
        XCTAssertEqual(visible.map(\.id), ["b"])
    }

    func testFallbackIncludesPrimaryAndDefault() {
        let defaults = UserDefaults(suiteName: "ProjectCatalogTests.\(UUID().uuidString)")!
        let all = [
            project("tmp", "/private/tmp/foo"),
            project("project", "/Users/me/Projects/project"),
            project("default", "/Users/me/Documents/Default Project")
        ]
        let visible = ProjectCatalog.visibleProjects(all: all, legacyIDs: nil, defaults: defaults)
        XCTAssertEqual(Set(visible.map(\.id)), ["project", "default"])
    }

    func testToggleVisibilityAddsAndRemovesButKeepsOne() {
        let defaults = UserDefaults(suiteName: "ProjectCatalogTests.\(UUID().uuidString)")!
        let all = [
            project("a", "/Users/me/Projects/a"),
            project("b", "/Users/me/Projects/b"),
            project("c", "/Users/me/Projects/c")
        ]
        ProjectCatalog.saveFavorites(["a"], defaults: defaults)
        let added = ProjectCatalog.updatedFavorites(all: all, currentVisible: [all[0]], toggle: "b", defaults: defaults)
        XCTAssertEqual(added.map(\.id), ["a", "b"])
        let removed = ProjectCatalog.updatedFavorites(all: all, currentVisible: added, toggle: "b", defaults: defaults)
        XCTAssertEqual(removed.map(\.id), ["a"])
        let kept = ProjectCatalog.updatedFavorites(all: all, currentVisible: removed, toggle: "a", defaults: defaults)
        XCTAssertEqual(kept.map(\.id), ["a"])
    }
}

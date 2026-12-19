import Foundation

enum ProjectCatalog {
    static let favoritesKey = "agent.visibleProjectIDs"

    static func legacyFileIDs(from data: Data) -> [String]? {
        struct FileShape: Decodable { let projects: [Ref] }
        struct Ref: Decodable { let id: String }
        guard let file = try? JSONDecoder().decode(FileShape.self, from: data) else { return nil }
        return file.projects.map(\.id)
    }

    static func visibleProjects(all: [AgentProject], legacyIDs: [String]?, defaults: UserDefaults = .standard) -> [AgentProject] {
        let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
        if let saved = defaults.stringArray(forKey: favoritesKey) {
            let ordered = saved.compactMap { byID[$0] }
            if !ordered.isEmpty { return ordered }
        }
        if let legacyIDs {
            let seeded = legacyIDs.compactMap { byID[$0] }
            if !seeded.isEmpty {
                saveFavorites(seeded.map(\.id), defaults: defaults)
                return seeded
            }
        }
        let fallback = all.filter { project in
            project.isPrimaryTransferTarget || project.canonical.hasSuffix("/Default Project") || (project.name ?? "") == "Default Project"
        }
        let result = fallback.isEmpty ? all : fallback
        if !result.isEmpty { saveFavorites(result.map(\.id), defaults: defaults) }
        return result
    }

    static func saveFavorites(_ ids: [String], defaults: UserDefaults = .standard) {
        defaults.set(ids, forKey: favoritesKey)
    }

    static func favorites(defaults: UserDefaults = .standard) -> [String] {
        defaults.stringArray(forKey: favoritesKey) ?? []
    }

    static func updatedFavorites(all: [AgentProject], currentVisible: [AgentProject], toggle projectID: String, defaults: UserDefaults = .standard) -> [AgentProject] {
        var ids = favorites(defaults: defaults)
        if ids.isEmpty { ids = currentVisible.map(\.id) }
        if let index = ids.firstIndex(of: projectID) {
            if ids.count > 1 { ids.remove(at: index) }
        } else if all.contains(where: { $0.id == projectID }) {
            ids.append(projectID)
        }
        let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
        let ordered = ids.compactMap { byID[$0] }
        let final = ordered.isEmpty ? currentVisible : ordered
        saveFavorites(final.map(\.id), defaults: defaults)
        return final
    }
}

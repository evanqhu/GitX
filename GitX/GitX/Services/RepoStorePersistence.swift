import Foundation

struct PersistedRepoCatalog: Codable, Sendable {
    var groups: [RepositoryGroup]
    var repositories: [SavedRepository]
    var openTabRepoIds: [UUID]? = nil
    var pinnedTabRepoIds: [UUID]? = nil
}

final class RepoStorePersistence: Sendable {
    static let shared = RepoStorePersistence()

    let baseDirectory: URL
    private var catalogURL: URL { baseDirectory.appendingPathComponent("repositories.json") }
    private var settingsURL: URL { baseDirectory.appendingPathComponent("settings.json") }

    init(baseDirectory: URL? = nil) {
        if let baseDirectory {
            self.baseDirectory = baseDirectory
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
            self.baseDirectory = appSupport.appendingPathComponent("GitX", isDirectory: true)
        }
    }

    private func ensureDirectory() throws {
        if !FileManager.default.fileExists(atPath: baseDirectory.path) {
            try FileManager.default.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
        }
    }

    func loadCatalog() -> PersistedRepoCatalog {
        guard let data = try? Data(contentsOf: catalogURL) else {
            return PersistedRepoCatalog(groups: [], repositories: [])
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode(PersistedRepoCatalog.self, from: data))
            ?? PersistedRepoCatalog(groups: [], repositories: [])
    }

    func saveCatalog(_ catalog: PersistedRepoCatalog) {
        do {
            try ensureDirectory()
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(catalog)
            try data.write(to: catalogURL, options: .atomic)
        } catch {
            NSLog("GitX RepoStorePersistence saveCatalog error: \(error.localizedDescription)")
        }
    }

    func loadSettings() -> AppSettings {
        guard let data = try? Data(contentsOf: settingsURL) else {
            return AppSettings()
        }
        return (try? JSONDecoder().decode(AppSettings.self, from: data)) ?? AppSettings()
    }

    func saveSettings(_ settings: AppSettings) {
        do {
            try ensureDirectory()
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(settings)
            try data.write(to: settingsURL, options: .atomic)
            try? FileManager.default.setAttributes(
                [.posixPermissions: 0o600],
                ofItemAtPath: settingsURL.path
            )
        } catch {
            NSLog("GitX RepoStorePersistence saveSettings error: \(error.localizedDescription)")
        }
    }
}

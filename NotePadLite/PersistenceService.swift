import Foundation

protocol PersistenceServiceProtocol: Sendable {
    func saveSession(documents: [Document], recentFiles: [RecentFile], selectedIndex: Int) throws
    func loadSession() throws -> (documents: [Document], recentFiles: [RecentFile], selectedIndex: Int)
}

final class PersistenceService: PersistenceServiceProtocol {
    private struct Session: Codable {
        var documents: [Document]
        var recentFiles: [RecentFile]
        var selectedIndex: Int
    }

    nonisolated static let shared = PersistenceService()

    // file / directory names
    private let directoryName = "NotePadLite"
    private let fileName = "session.json"
    private let userDefaultsKey = "NotePadLite.session" // for migration

    private var sessionFileURL: URL {
        let fm = FileManager.default
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = base.appendingPathComponent(directoryName, isDirectory: true)

        // create directory if missing
        if !fm.fileExists(atPath: dir.path) {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir.appendingPathComponent(fileName)
    }

    func saveSession(documents: [Document], recentFiles: [RecentFile], selectedIndex: Int) throws {
        let session = Session(documents: documents, recentFiles: recentFiles, selectedIndex: selectedIndex)
        let data = try JSONEncoder().encode(session)
        var url = sessionFileURL

        // ensure directory exists
        let fm = FileManager.default
        let dir = url.deletingLastPathComponent()
        if !fm.fileExists(atPath: dir.path) {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }

        // atomic write: safe against crashes / partial writes
        try data.write(to: url, options: [.atomic])

        // optional: exclude from iCloud / Time Machine backups (safe for session data)
        var resourceValues = URLResourceValues()
        resourceValues.isExcludedFromBackup = true
        try? url.setResourceValues(resourceValues)

        // if we migrated from UserDefaults previously, remove it
        UserDefaults.standard.removeObject(forKey: userDefaultsKey)
    }

    func loadSession() throws -> (documents: [Document], recentFiles: [RecentFile], selectedIndex: Int) {
        let url = sessionFileURL
        guard FileManager.default.fileExists(atPath: url.path) else {
            return ([], [], 0)
        }

        let data = try Data(contentsOf: url)

        // decode new Session format
        if let session = try? JSONDecoder().decode(Session.self, from: data) {
            return (session.documents, session.recentFiles, session.selectedIndex)
        } else {
            // fallback for very old sessions (before recents existed)
            let docs = try JSONDecoder().decode([Document].self, from: data)
            return (docs, [], 0)
        }
    }
}
// ~/Library/Containers/kanishka.NotePadLite/Data/Library/Application Support/NotePadLite/session.json

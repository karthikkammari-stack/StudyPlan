import Foundation

/// Deletes only the explicitly named account's managed files, never a guest or another account.
enum StudyAccountStorage {
    static func eraseFiles(for id: String, directory: URL) throws {
        let safe = id.filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
        guard !safe.isEmpty else { throw CocoaError(.fileNoSuchFile) }
        let file = directory.appending(path: "studyplan-account-" + safe + ".json")
        let recovery = file.deletingPathExtension().appendingPathExtension("recovery.json")
        for url in [file, recovery] where FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
    }
}

import CryptoKit
import Foundation

enum Resources {
    static let root: URL = {
        let folder = Bundle.main.bundleURL.resolvingSymlinksInPath()
        #if DEBUG
        if !FileManager.default.fileExists(atPath: folder.appendingPathComponent("Assets").path) {
            return URL(fileURLWithPath: #filePath).deletingLastPathComponent()
                .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        }
        #endif
        return folder
    }()

    static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// Input can only select an entry from the installed catalog, never a path.
    static func asset(named name: String, field: String) throws -> URL {
        guard name.wholeMatch(of: /[a-z][a-z0-9-]*\.(?:jpg|mov)/) != nil else {
            throw Problem(field, "expected a built-in media name, not a path or URL")
        }
        let assets = root.appendingPathComponent("Assets")
        let catalog = try JSON.read([String: String].self, at: assets.appendingPathComponent("Manifest.json"))
        guard let expected = catalog[name] else { throw Problem(field, "unknown built-in media '\(name)'") }
        let file = assets.appendingPathComponent("Media").appendingPathComponent(name)
        guard let metadata = try? file.resourceValues(forKeys: [.isSymbolicLinkKey, .isRegularFileKey]),
              metadata.isSymbolicLink == false, metadata.isRegularFile == true,
              let data = try? Data(contentsOf: file, options: .mappedIfSafe),
              digest(data) == expected else {
            throw Problem(field, "missing or damaged built-in media '\(name)'. Reinstall Somebody.")
        }
        return file
    }
}

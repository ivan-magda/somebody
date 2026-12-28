import CryptoKit
import Foundation

enum Resources {
  // Resolve the executable itself before taking its parent. A link from
  // ~/.local/bin should not redirect resource lookups to that directory.
  static let root = (Bundle.main.executableURL ?? URL(filePath: CommandLine.arguments[0]))
    .resolvingSymlinksInPath().deletingLastPathComponent()

  /// A standalone installation ships Assets next to the executable. A SwiftPM
  /// product carries the catalog in its generated resources bundle instead.
  private static var assets: URL {
    let installedAssets = root.appendingPathComponent("Assets")
    if FileManager.default.fileExists(atPath: installedAssets.path) {
      return installedAssets
    }
    #if SWIFT_PACKAGE
      return packageResources?.appendingPathComponent("Assets") ?? installedAssets
    #else
      return installedAssets
    #endif
  }

  #if SWIFT_PACKAGE
    private static var packageResources: URL? {
      let bundle = Bundle(url: root.appendingPathComponent("Somebody_somebody.bundle"))
      if let resources = bundle?.resourceURL {
        return resources
      }

      // Bundle.module stops the process if it finds nothing. Only tests rely on it.
      let isCommandLineTool = Bundle.main.executableURL?.lastPathComponent == "somebody"
      return isCommandLineTool ? nil : Bundle.module.resourceURL
    }
  #endif

  static func digest(_ data: Data) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
  }

  /// Input can only select an entry from the installed catalog, never a path.
  static func asset(named name: String, field: String) throws -> URL {
    guard name.wholeMatch(of: /[a-z][a-z0-9-]*\.(?:jpg|mov)/) != nil else {
      throw Problem(field, "expected a built-in media name, not a path or URL")
    }
    let catalog = try JSON.read(
      [String: String].self,
      at: assets.appendingPathComponent("Manifest.json")
    )
    guard let expected = catalog[name] else {
      throw Problem(field, "unknown built-in media '\(name)'")
    }
    let file = assets.appendingPathComponent("Media").appendingPathComponent(name)
    guard
      let metadata = try? file.resourceValues(forKeys: [.isSymbolicLinkKey, .isRegularFileKey]),
      metadata.isSymbolicLink == false, metadata.isRegularFile == true,
      let data = try? Data(contentsOf: file, options: .mappedIfSafe),
      digest(data) == expected
    else {
      throw Problem(field, "missing or damaged built-in media '\(name)'. Reinstall Somebody.")
    }
    return file
  }
}

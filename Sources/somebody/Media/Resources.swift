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

  private static let hexDigits = Array("0123456789abcdef")

  static func digest(_ data: Data) -> String {
    let hash = SHA256.hash(data: data)
    var text = ""
    text.reserveCapacity(SHA256.Digest.byteCount * 2)
    for byte in hash {
      text.append(hexDigits[Int(byte >> 4)])
      text.append(hexDigits[Int(byte & 0x0F)])
    }
    return text
  }
}

// MARK: - Bundled media

extension Resources {
  /// Each planning or staging pass reads its own manifest. Still check the
  /// contents of every original, even if it was verified during planning.
  struct Catalog {
    private var manifest: [String: String]?
    private lazy var filenamePattern = /[a-z][a-z0-9-]*\.(?:jpg|mov)/

    /// Input can only select an entry from the installed catalog, never a path.
    mutating func asset(named name: String, field: String) throws -> URL {
      guard name.wholeMatch(of: filenamePattern) != nil else {
        throw Problem(field, "expected a built-in media name, not a path or URL")
      }

      if manifest == nil {
        manifest = try JSON.read(
          [String: String].self,
          at: assets.appendingPathComponent("Manifest.json")
        )
      }
      guard let expected = manifest?[name] else {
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
}

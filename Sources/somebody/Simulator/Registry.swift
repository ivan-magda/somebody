import Foundation

struct Installation: Codable {
  let binding: InstallationBinding
  var device: Device
  var initialized = false
}

/// Remembers on the Mac which iPhone belongs to which profile.
///
/// Host identity is content-based. Apple IDs remain in the helper's container.
/// Independent copies never change either the primary or Vanya's dated profile.
struct Registry {
  private let folder: URL
  private let files = FileManager.default

  static var home: URL {
    if let path = ProcessInfo.processInfo.environment["SOMEBODY_HOME"], path.hasPrefix("/") {
      return URL(filePath: path, directoryHint: .isDirectory)
    }
    return URL.applicationSupportDirectory.appendingPathComponent("Somebody")
  }

  init(home: URL) throws {
    folder = home
    try files.createDirectory(
      at: home,
      withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o700]
    )
  }

  func lock(_ digest: String) throws -> FileLock {
    try FileLock(at: file("\(digest).lock"))
  }

  func primary(_ digest: String) throws -> Installation? {
    let url = file("\(digest).json")
    guard files.fileExists(atPath: url.path) else { return nil }

    let installation = try JSON.read(Installation.self, at: url)
    guard installation.binding.digest == digest,
      installation.device.udid == installation.binding.udid
    else {
      throw Problem("Invalid installation binding. Use --new for a separate iPhone.")
    }
    return installation
  }

  func save(_ installation: Installation, new: Bool) throws {
    let name = new ? "copy-\(installation.device.id)" : installation.binding.digest
    try JSON.write(installation, to: file("\(name).json"))
  }

  private func file(_ name: String) -> URL {
    folder.appendingPathComponent(name)
  }
}

// MARK: - Vanya

extension Registry {
  /// Points to the profile that the primary Vanya was first installed from.
  private struct PrimaryVanya: Codable {
    let file: UUID
    let digest: String
  }

  /// Keep the primary's dates forever. Only a copy gets a profile for today.
  func vanya(new: Bool, now: Date) throws -> URL {
    let lock = try FileLock(at: file("vanya.lock"))
    defer { withExtendedLifetime(lock) {} }

    let pointer = file("vanya-primary.json")
    if !new && files.fileExists(atPath: pointer.path) {
      return try savedVanya(JSON.read(PrimaryVanya.self, at: pointer))
    }

    let data = try JSON.encode(Vanya.profile(on: now), pretty: true)
    let vanya = PrimaryVanya(file: UUID(), digest: Resources.digest(data))
    let url = vanyaProfile(vanya.file)
    try data.write(to: url, options: .withoutOverwriting)
    if !new { try JSON.write(vanya, to: pointer) }
    return url
  }

  private func savedVanya(_ primary: PrimaryVanya) throws -> URL {
    let url = vanyaProfile(primary.file)
    guard let (_, data) = try? Profile.read(from: url),
      Resources.digest(data) == primary.digest
    else {
      throw Problem(
        "The saved Vanya profile at \(url.path) is missing or changed. Use install vanya --new."
      )
    }
    return url
  }

  private func vanyaProfile(_ id: UUID) -> URL {
    file("vanya-\(id.uuidString).json")
  }
}

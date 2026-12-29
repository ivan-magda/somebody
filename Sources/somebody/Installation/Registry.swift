import Foundation

struct Installation: Codable {
  let binding: InstallationBinding
  var device: Device
  var initialized = false
  var templateUDID: UUID?
}

/// Remembers on the Mac which iPhone belongs to which profile.
///
/// Host identity is content-based. Apple IDs remain in the helper's container.
/// Copies never change either the primary or the saved profile.
struct Registry {
  let folder: URL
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

  /// Called with the profile lock held after confirming absence in CoreSimulator.
  func forgetPrimary(_ binding: InstallationBinding) throws {
    guard try primary(binding.digest)?.binding == binding else {
      throw Problem("The primary installation changed. Check the current device.")
    }
    try files.removeItem(at: file("\(binding.digest).json"))
  }

  private func file(_ name: String) -> URL {
    folder.appendingPathComponent(name)
  }
}

// MARK: - Profile lookup

extension Registry {
  /// Lookup never creates a profile, even when no primary has been installed.
  func existingProfile(for source: ProfileSource) throws -> ProfileFile? {
    switch source {
    case .file(let url):
      return try ProfileFile(url)
    case .builtIn(let profile):
      return try savedProfile(profile)
    }
  }

  func profileForInstall(
    _ source: ProfileSource,
    mode: InstallMode,
    now: Date
  ) throws -> ProfileFile {
    switch source {
    case .file(let url):
      return try ProfileFile(url)
    case .builtIn(let profile):
      return try prepare(profile, mode: mode, now: now)
    }
  }
}

// MARK: - Built-in profiles

extension Registry {
  /// Keep these keys and filenames compatible with existing installations.
  private struct PrimaryProfile: Codable {
    let file: UUID
    let digest: String
  }

  private func prepare(
    _ profile: BuiltInProfile,
    mode: InstallMode,
    now: Date
  ) throws -> ProfileFile {
    let lock = try FileLock(at: file("\(profile.rawValue).lock"))
    defer { lock.unlock() }

    if !mode.isCopy, let saved = try savedProfile(profile) {
      return saved
    }

    let data = try JSON.encode(profile.generate(on: now), pretty: true)
    let primary = PrimaryProfile(file: UUID(), digest: Resources.digest(data))
    let url = profileURL(profile, id: primary.file)
    try data.write(to: url, options: .withoutOverwriting)

    if !mode.isCopy {
      try JSON.write(primary, to: pointer(for: profile))
    }
    return try ProfileFile(url)
  }

  private func savedProfile(_ profile: BuiltInProfile) throws -> ProfileFile? {
    let pointer = pointer(for: profile)
    guard files.fileExists(atPath: pointer.path) else {
      return nil
    }

    let primary = try JSON.read(PrimaryProfile.self, at: pointer)
    let url = profileURL(profile, id: primary.file)
    guard let saved = try? ProfileFile(url), saved.digest == primary.digest else {
      throw Problem(
        """
        The saved profile at \(url.path) is missing or changed. Restore the original file. \
        For a separate iPhone, run somebody install \(profile.rawValue) --new.
        """
      )
    }
    return saved
  }

  private func pointer(for profile: BuiltInProfile) -> URL {
    file("\(profile.rawValue)-primary.json")
  }

  private func profileURL(_ profile: BuiltInProfile, id: UUID) -> URL {
    file("\(profile.rawValue)-\(id.uuidString).json")
  }
}

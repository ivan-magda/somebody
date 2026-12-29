import Foundation

enum InstallationTarget: Equatable {
  case profile(ProfileSource)
  case device(UUID)

  var profilePath: String? {
    guard case .profile(let source) = self else { return nil }
    return source.fileURL?.path
  }
}

/// The filename distinguishes a primary from a fresh copy with the same profile.
struct RegistryEntry {
  let installation: Installation
  let isCopy: Bool

  var filename: String {
    isCopy ? "copy-\(installation.device.id).json" : "\(installation.binding.digest).json"
  }

  var kind: String {
    if !isCopy {
      return "primary"
    }
    return installation.templateUDID == nil ? "copy" : "clone"
  }
}

extension Registry {
  /// During a first install the profile is locked before the registration exists.
  func lockedEntry(for target: InstallationTarget) throws -> (RegistryEntry, FileLock)? {
    switch target {
    case .profile(let source):
      guard let profile = try existingProfile(for: source) else { return nil }

      let profileLock = try lock(profile.digest)
      guard let installation = try primary(profile.digest) else { return nil }
      return (RegistryEntry(installation: installation, isCopy: false), profileLock)

    case .device(let udid):
      let candidate = try entry(for: udid)
      let profileLock = try lock(candidate.installation.binding.digest)
      return (try current(candidate), profileLock)
    }
  }

  func entry(for udid: UUID) throws -> RegistryEntry {
    let matches = try entries().filter { $0.installation.device.udid == udid }
    guard let match = matches.first else {
      throw Problem(
        "Unknown iPhone \(udid) in \(folder.path). Check SOMEBODY_HOME and Device Hub."
      )
    }
    guard matches.count == 1 else {
      throw Problem("Multiple registrations for \(udid). Check \(folder.path).")
    }
    return match
  }

  /// Recheck the exact registration under the profile lock, even for a copy.
  func current(_ entry: RegistryEntry) throws -> RegistryEntry {
    guard let found = try readEntry(entry.filename),
      found.installation.binding == entry.installation.binding
    else {
      throw Problem("The installation changed. Check the current iPhone.")
    }
    return found
  }

  func forget(_ entry: RegistryEntry) throws {
    let verified = try current(entry)
    try FileManager.default.removeItem(at: folder.appendingPathComponent(verified.filename))
  }

  func entries() throws -> [RegistryEntry] {
    let names: [String]
    do {
      names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
    } catch CocoaError.fileReadNoSuchFile {
      return []
    }

    return try names.sorted().compactMap(readEntry)
  }
}

// MARK: - Registration files

extension Registry {
  private func readEntry(_ filename: String) throws -> RegistryEntry? {
    guard filename.hasSuffix(".json") else { return nil }

    let stem = String(filename.dropLast(5))
    let isCopy = stem.hasPrefix("copy-") && UUID(uuidString: String(stem.dropFirst(5))) != nil
    guard isCopy || isDigest(stem) else { return nil }

    let url = folder.appendingPathComponent(filename)
    let installation = try JSON.read(Installation.self, at: url)
    let entry = RegistryEntry(installation: installation, isCopy: isCopy)

    guard entry.filename == filename,
      isDigest(installation.binding.digest),
      installation.device.udid == installation.binding.udid
    else {
      throw Problem("Invalid installation binding in \(url.path). Check Device Hub.")
    }
    return entry
  }

  private func isDigest(_ text: String) -> Bool {
    text.utf8.count == 64 && text.allSatisfy(\.isHexDigit)
  }
}

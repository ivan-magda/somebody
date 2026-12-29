import Foundation

/// A read-only inventory check. The device receipt is only checked during actual deletion.
struct DeletionPreview: Encodable {
  let status = "preview"
  let device: Device
  let removal: Removal
  let ownershipVerified = false
  let message: String

  init(entry: RegistryEntry, current: Device, home: URL) throws {
    try entry.installation.checkDeletionTarget(current)
    device = current
    removal = Removal(entry: entry, home: home)
    message = """
      Preview only · \(entry.kind) · \(current.label) · iOS \(current.iOS)
      Registry: \(home.path)
      Deletion would permanently remove this iPhone and ALL its apps and data.
      The saved profile and other iPhones would be kept.
      Ownership is checked on the iPhone only during deletion. Nothing was deleted.
      """
  }
}

extension Registry {
  func previewDeletion(for target: InstallationTarget) async throws -> DeletionPreview {
    let entry: RegistryEntry
    switch target {
    case .profile(let source):
      guard let profile = try existingProfile(for: source),
        let installation = try primary(profile.digest)
      else {
        throw Problem("No primary iPhone registered for this profile in \(folder.path).")
      }
      entry = RegistryEntry(installation: installation, isCopy: false)

    case .device(let udid):
      entry = try self.entry(for: udid)
    }

    let simulator = try await Simulator.preflight()
    let registered = entry.installation.device
    guard let device = try await simulator.existing(registered) else {
      throw Problem("\(registered.label) is no longer in Simulator. No registration was removed.")
    }
    return try DeletionPreview(entry: entry, current: device, home: folder)
  }
}

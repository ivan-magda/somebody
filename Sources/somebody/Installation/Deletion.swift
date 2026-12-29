import Foundation

struct DeletionResult: Encodable {
  enum Status: String, Encodable {
    case deleted
    case absent
  }

  let status: Status
  let device: Device?
  let message: String

  static let absent = DeletionResult(
    status: .absent,
    device: nil,
    message: "No primary iPhone to delete for this profile."
  )
}

extension Registry {
  func delete(
    for target: InstallationTarget,
    confirm: (RegistryEntry) throws -> Void
  ) async throws -> DeletionResult {
    guard let candidate = try entry(for: target) else {
      return .absent
    }

    let profileLock = try lock(candidate.installation.binding.digest)
    defer { profileLock.unlock() }

    let entry = try current(candidate)
    let installation = entry.installation
    let simulator = try await Simulator.preflight()
    guard let device = try await simulator.existing(installation.device) else {
      try forget(entry)
      return DeletionResult(
        status: .absent,
        device: installation.device,
        message: "\(installation.device.label) is no longer in Simulator."
      )
    }

    try installation.checkDeletionTarget(device)
    try confirm(entry)
    // Install signal handlers only after the interactive prompt has returned.
    let preparation = Task { try await simulator.prepareDeletion(installation) }
    do {
      try await preparation.interruptibleResult().get()
    } catch is CancellationError {
      throw Problem("Deletion cancelled. The iPhone was kept.")
    }

    // Once deletion starts, retain the lock until we know its outcome.
    Console.updateStatus("Deleting the iPhone…")
    try await simulator.deleteVerifiedDevice(device)
    try forget(entry)

    return DeletionResult(
      status: .deleted,
      device: device,
      message: "Deleted \(device.label). The profile and other iPhones were kept."
    )
  }
}

extension Installation {
  func checkDeletionTarget(_ current: Device) throws {
    let suffix = " · " + binding.token.uuidString.prefix(6)
    guard initialized, current == device, current.udid == binding.udid,
      current.name.hasPrefix("Somebody · "), current.name.hasSuffix(suffix)
    else {
      throw Problem("Cannot verify this iPhone for deletion. Inspect it in Device Hub.")
    }
  }
}

import Foundation

extension Installer {
  /// Find the profile's own iPhone or create a new one, as the mode asks.
  func findOrCreateInstallation(
    on simulator: Simulator,
    report: inout Report,
    recovery: inout InstallMode
  ) async throws -> (Installation, isNew: Bool) {
    if !mode.isCopy, let primary = try registry.primary(input.digest) {
      report.device = primary.device
      if let existing = try await existingInstallation(primary, on: simulator) {
        report.device = existing.device
        if existing.initialized {
          report.status = .partial
        }
        return (existing, isNew: false)
      }

      guard mode.replacesMissingPrimary(for: source) else {
        recovery = .recreate
        throw Problem("\(primary.device.label) is no longer in the Simulator inventory.")
      }

      report.device = nil
      if mode == .primary {
        Console.log("The previous iPhone was removed. Restoring the saved profile…")
        report.warnings.append("The previous primary iPhone was removed.")
      } else {
        recovery = .recreate
      }
    } else if mode == .recreate {
      throw Problem("No previous primary for this file. Omit --recreate.")
    }

    let installation = try await createInstallation(on: simulator, report: &report)
    if mode == .recreate {
      recovery = .primary
    }
    return (installation, isNew: true)
  }
}

// MARK: - Device selection

extension Installer {
  private func existingInstallation(
    _ installation: Installation,
    on simulator: Simulator
  ) async throws -> Installation? {
    guard let device = try await simulator.existing(installation.device) else { return nil }
    guard mode != .recreate else {
      throw Problem("Primary iPhone still exists. Omit --recreate to recheck it.")
    }

    var current = installation
    current.device = device
    return current
  }

  private func createInstallation(
    on simulator: Simulator,
    report: inout Report
  ) async throws -> Installation {
    let token = UUID()
    let name = "Somebody · \(input.plan.name) · \(token.uuidString.prefix(6))"

    let device: Device
    let templateUDID: UUID?
    if mode.usesClone {
      let cache = TemplateCache(home: registry.folder)
      let copy = try await cache.clone(named: name, on: simulator)
      device = copy.device
      templateUDID = copy.templateUDID
    } else {
      Console.updateStatus("Creating a dedicated iPhone…")
      device = try await simulator.create(named: name)
      templateUDID = nil
    }

    report.device = device
    report.templateUDID = templateUDID

    let binding = InstallationBinding(udid: device.udid, token: token, digest: input.digest)
    let installation = Installation(
      binding: binding,
      device: device,
      templateUDID: templateUDID
    )

    try registry.save(installation, new: mode.isCopy)
    return installation
  }
}

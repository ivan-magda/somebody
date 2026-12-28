import Foundation

enum InstallMode {
  /// Create the profile's own iPhone, or recheck it if it exists.
  case primary
  /// Create one more iPhone and leave the primary alone.
  case copy
  /// Replace a primary that no longer exists.
  case recreate
}

struct Installer {
  let registry: Registry
  let input: Input
  let mode: InstallMode

  private let files = FileManager.default
  private let environment = ProcessInfo.processInfo.environment

  func run() async -> Report {
    let start = ContinuousClock.now
    var report = Report(input)
    // The mode to suggest if this run fails. It changes as the run progresses.
    var recovery: InstallMode = mode == .copy ? .copy : .primary

    do {
      let lock = try registry.lock(input.digest)
      defer { withExtendedLifetime(lock) {} }
      CLI.progress(input.summary.overview)

      let simulator = try await Simulator.preflight()
      let installation = try await findOrCreateInstallation(
        on: simulator,
        report: &report,
        recovery: &recovery
      )
      let (handoff, receipt) = try await prepareHelper(for: installation, on: simulator)
      report.observe(Snapshot(plan: input.plan, receipt: receipt))

      try handoff.prepareFolder()
      defer { try? files.removeItem(at: handoff.folder) }
      let request = try await stageRequest(
        in: handoff,
        receipt: receipt,
        device: installation.device,
        report: &report
      )
      try await runHelper(
        request,
        handoff: handoff,
        on: (simulator, installation.device),
        report: &report
      )
    } catch {
      report.errors.append(error.localizedDescription)
    }

    report.finish(since: start, recovery: recovery)
    return report
  }
}

// MARK: - iPhone

extension Installer {
  private func findOrCreateInstallation(
    on simulator: Simulator,
    report: inout Report,
    recovery: inout InstallMode
  ) async throws -> Installation {
    if mode != .copy {
      if let primary = try registry.primary(input.digest) {
        report.device = primary.device
        if let existing = try await existingInstallation(primary, on: simulator) {
          report.device = existing.device
          if existing.initialized { report.status = .partial }
          return existing
        }

        recovery = .recreate
        guard mode == .recreate else {
          throw Problem("\(primary.device.label) is no longer in the Simulator inventory.")
        }
      } else if mode == .recreate {
        throw Problem("No previous primary for this file. Omit --recreate.")
      }
    }

    let installation = try await createInstallation(on: simulator, report: &report)
    if mode == .recreate { recovery = .primary }
    return installation
  }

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
    CLI.progress("\(name) · creating dedicated iPhone")
    let device = try await simulator.create(named: name)
    report.device = device

    let binding = InstallationBinding(udid: device.udid, token: token, digest: input.digest)
    let installation = Installation(binding: binding, device: device)
    try registry.save(installation, new: mode == .copy)
    return installation
  }
}

// MARK: - Helper setup

extension Installer {
  private func prepareHelper(
    for installation: Installation,
    on simulator: Simulator
  ) async throws -> (Handoff, Receipt) {
    let device = installation.device
    CLI.progress("\(device.label) · waiting for iOS \(device.iOS)")
    try await simulator.open(device)
    if installation.initialized {
      // An earlier CLI may have died with its helper still writing.
      // Verify ownership before stopping or updating the app.
      try await checkOwnership(of: installation, on: simulator)
      await simulator.stopHelper(on: device)
    }
    try await simulator.installHelper(on: device)

    // Reinstallation can move the data container. Always resolve it again.
    let handoff = Handoff(documents: try await simulator.documents(on: device), run: UUID())
    if !installation.initialized && !files.fileExists(atPath: handoff.receipt.path) {
      let emptyReceipt = Receipt(binding: installation.binding)
      try JSON.encode(emptyReceipt).write(to: handoff.receipt, options: .withoutOverwriting)
    }
    let receipt = try JSON.read(Receipt.self, at: handoff.receipt).checked(installation.binding)

    if !installation.initialized {
      try await initialize(installation, on: simulator)
    }
    return (handoff, receipt)
  }

  private func initialize(_ installation: Installation, on simulator: Simulator) async throws {
    // Once launched, losing app data must never look like a blank installation.
    var initialized = installation
    initialized.initialized = true
    try registry.save(initialized, new: mode == .copy)

    if environment["SOMEBODY_PERMISSIONS"] != "prompt" {
      await simulator.grantInitialAccess(input.plan.stores, on: installation.device)
    }
  }

  private func checkOwnership(
    of installation: Installation,
    on simulator: Simulator
  ) async throws {
    do {
      let documents = try await simulator.documents(on: installation.device)
      let receipt = Handoff(documents: documents, run: UUID()).receipt
      _ = try JSON.read(Receipt.self, at: receipt).checked(installation.binding)
    } catch {
      throw Problem(
        "Cannot verify this iPhone’s receipt. No records were added. Use --new. "
          + error.localizedDescription
      )
    }
  }
}

// MARK: - Import

extension Installer {
  private func stageRequest(
    in handoff: Handoff,
    receipt: Receipt,
    device: Device,
    report: inout Report
  ) async throws -> Request {
    if receipt.saved[.photos] == nil {
      report.stagedMediaBytes = try await stageMedia(in: handoff.folder, device: device)
    }

    let request = Request(
      binding: receipt.binding,
      plan: input.plan,
      permissionTimeout: environment["SOMEBODY_PERMISSION_TIMEOUT"]
    )
    try JSON.write(request, to: handoff.request)
    return request
  }

  /// Return the total size of the media files.
  private func stageMedia(in folder: URL, device: Device) async throws -> Int {
    let media = input.plan.media
    var totalBytes = 0
    for (index, item) in media.enumerated() {
      if index.isMultiple(of: 25) || item.isVideo {
        CLI.progress("\(device.name) · preparing media \(index + 1)/\(media.count)")
      }

      let url = folder.appendingPathComponent(item.filename)
      if let asset = item.asset {
        let original = try Resources.asset(named: asset, field: item.id + ".asset")
        try files.copyItem(at: original, to: url)
      } else {
        try await MediaRenderer.render(item, in: input.plan, to: url)
      }

      guard let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > 0 else {
        throw Problem(item.id, "missing or empty media file")
      }
      totalBytes += size
      guard totalBytes <= Planner.maxMediaBytes else {
        throw Problem(item.id, "rendered media exceeds 512 MiB")
      }
    }
    return totalBytes
  }

  private func runHelper(
    _ request: Request,
    handoff: Handoff,
    on target: (simulator: Simulator, device: Device),
    report: inout Report
  ) async throws {
    let (simulator, device) = target
    CLI.progress("\(device.label) · starting verification helper")

    do {
      try await simulator.startHelper(run: handoff.run, on: device)
      var monitor = ProgressMonitor(
        handoff: handoff,
        device: device,
        permissionLimit: request.permissionSeconds
      )
      defer { report.permissionSeconds = monitor.permissionSeconds }
      report.observe(try await monitor.waitForCompletion())
    } catch {
      await simulator.stopHelper(on: device)
      observeInterruptedImport(handoff, report: &report)
      throw error
    }
  }

  private func observeInterruptedImport(_ handoff: Handoff, report: inout Report) {
    if let snapshot = try? JSON.read(Snapshot.self, at: handoff.progress) {
      report.observe(snapshot)
    }

    let receipt = try? JSON.read(Receipt.self, at: handoff.receipt)
    let nothingWasWritten = receipt?.saved.isEmpty == true
    report.status = nothingWasWritten ? .failed : .partial
  }
}

extension Handoff {
  /// Normal completion uses defer. On a hard kill the next run reclaims
  /// abandoned inputs only in this verified helper container.
  func prepareFolder() throws {
    let helperLock = try FileLock(at: lock)
    defer { withExtendedLifetime(helperLock) {} }

    let files = FileManager.default
    for name in try files.contentsOfDirectory(atPath: documents.path) where isRunFolder(name) {
      try files.removeItem(at: documents.appendingPathComponent(name))
    }
    try files.createDirectory(at: folder, withIntermediateDirectories: false)
  }

  private func isRunFolder(_ name: String) -> Bool {
    name.hasPrefix(Self.folderPrefix)
      && UUID(uuidString: String(name.dropFirst(Self.folderPrefix.count))) != nil
  }
}

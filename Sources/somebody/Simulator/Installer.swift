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
      Console.log(introduction)

      let simulator = try await Simulator.preflight()
      let (installation, isNew) = try await findOrCreateInstallation(
        on: simulator,
        report: &report,
        recovery: &recovery
      )
      try await importRecords(
        to: installation,
        isNew: isNew,
        on: simulator,
        report: &report
      )
      await show(installation.device, on: simulator, report: &report)
    } catch is CancellationError {
      report.errors.append("Installation cancelled.")
    } catch {
      report.errors.append(error.localizedDescription)
    }

    report.finish(since: start, recovery: recovery)
    return report
  }

  private var introduction: String {
    let recordCount = input.summary.counts.values.reduce(0, +)
    let records = "\(recordCount) \(recordCount == 1 ? "record" : "records")"
    guard !input.plan.media.isEmpty else {
      return "Preparing \(input.plan.name) · \(records)"
    }

    let size = ByteCountFormatter.string(
      fromByteCount: Int64(input.plan.estimatedMediaBytes),
      countStyle: .file
    )
    return "Preparing \(input.plan.name) · \(records) · about \(size) of media"
  }

  private func show(_ device: Device, on simulator: Simulator, report: inout Report) async {
    do {
      try await simulator.show(device)
    } catch {
      report.warnings.append(
        "Could not open the Simulator window: \(error.localizedDescription)"
      )
    }
  }
}

// MARK: - iPhone

extension Installer {
  private func findOrCreateInstallation(
    on simulator: Simulator,
    report: inout Report,
    recovery: inout InstallMode
  ) async throws -> (Installation, isNew: Bool) {
    if mode != .copy {
      if let primary = try registry.primary(input.digest) {
        report.device = primary.device
        if let existing = try await existingInstallation(primary, on: simulator) {
          report.device = existing.device
          if existing.initialized { report.status = .partial }
          return (existing, isNew: false)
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
    return (installation, isNew: true)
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
    Console.updateStatus("Creating a dedicated iPhone…")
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
    on simulator: Simulator,
    grantsAccess: Bool
  ) async throws -> (Handoff, Receipt) {
    let device = installation.device
    if Console.isInteractive {
      Console.log("iPhone: \(device.name) · iOS \(device.iOS)")
      Console.updateStatus("Starting iOS…")
    } else {
      Console.log("\(device.label) · waiting for iOS \(device.iOS)")
    }

    try await simulator.boot(device)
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
      // Once launched, losing app data must never look like a blank installation.
      var initializedInstallation = installation
      initializedInstallation.initialized = true
      try registry.save(initializedInstallation, new: mode == .copy)
    }
    if grantsAccess {
      await simulator.grantInitialAccess(input.plan.stores, on: device)
    }
    return (handoff, receipt)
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
  private func importRecords(
    to installation: Installation,
    isNew: Bool,
    on simulator: Simulator,
    report: inout Report
  ) async throws {
    let isAutomatic =
      !installation.initialized && environment["SOMEBODY_PERMISSIONS"] != "prompt"

    // On a fresh phone, rendering is independent of iOS migration.
    // Repeats first consult the receipt so they never re-encode saved media.
    let staging = isNew && !input.plan.media.isEmpty ? try makeStagingFolder() : nil
    defer {
      if let staging { try? files.removeItem(at: staging) }
    }
    let plan = input.plan
    async let stagedMediaBytes = Self.stageMedia(of: plan, in: staging)
    let (handoff, receipt) = try await prepareHelper(
      for: installation,
      on: simulator,
      grantsAccess: isAutomatic
    )
    report.stagedMediaBytes = try await stagedMediaBytes
    report.observe(Snapshot(plan: input.plan, receipt: receipt))

    try handoff.prepareFolder(movingFrom: staging)
    defer { try? files.removeItem(at: handoff.folder) }
    if staging == nil && receipt.saved[.photos] == nil {
      report.stagedMediaBytes = try await Self.stageMedia(of: input.plan, in: handoff.folder)
    }

    let assistant = PermissionAssistant(
      simulator: simulator,
      device: installation.device,
      handoff: handoff,
      isAutomatic: isAutomatic
    )
    try await launchHelper(receipt: receipt, assistant: assistant, report: &report)
  }

  private func makeStagingFolder() throws -> URL {
    let folder = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try files.createDirectory(
      at: folder,
      withIntermediateDirectories: false,
      attributes: [.posixPermissions: 0o700]
    )
    return folder
  }

  private static func stageMedia(of plan: Plan, in folder: URL?) async throws -> Int {
    guard let folder else { return 0 }
    return try await MediaRenderer.stage(plan, in: folder)
  }

  private func launchHelper(
    receipt: Receipt,
    assistant: PermissionAssistant,
    report: inout Report
  ) async throws {
    let (simulator, device, handoff) = (assistant.simulator, assistant.device, assistant.handoff)
    let request = Request(
      binding: receipt.binding,
      plan: input.plan,
      permissionTimeout: environment["SOMEBODY_PERMISSION_TIMEOUT"]
    )
    try JSON.write(request, to: handoff.request)
    // The helper writes only while this process holds the lock.
    let requestLock = try FileLock(at: handoff.request)
    defer { withExtendedLifetime(requestLock) {} }

    Console.updateStatus("Installing and verifying data on \(device.name)…")
    var monitor = ProgressMonitor(
      handoff: handoff,
      device: device,
      permissionLimit: request.permissionSeconds
    )
    defer { report.permissionSeconds = monitor.permissionSeconds }
    do {
      let snapshot = try await runHelper(assistant: assistant, monitor: &monitor)
      report.observe(snapshot)
      if report.status == .ready { await simulator.stopHelper(on: device) }
    } catch {
      // A cancelled task cannot run simctl. A new one still stops the helper.
      await Task { await simulator.stopHelper(on: device) }.value
      observeInterruptedImport(handoff, report: &report)
      throw error
    }
  }

  /// Answer permission prompts in the background while the helper works.
  private func runHelper(
    assistant: PermissionAssistant,
    monitor: inout ProgressMonitor
  ) async throws -> Snapshot {
    let handoff = assistant.handoff
    let timeLimit = monitor.permissionLimit

    return try await withTaskCancellationHandler {
      try Task.checkCancellation()
      try await assistant.simulator.startHelper(run: handoff.run, on: assistant.device)
      return try await withThrowingTaskGroup(of: Void.self) { group in
        defer { group.cancelAll() }
        return try await monitor.waitForCompletion { isForPhotos in
          group.addTask {
            await assistant.respondToPrompt(isForPhotos: isForPhotos, timeLimit: timeLimit)
          }
        }
      }
    } onCancel: {
      // Invalidate the request before waiting for XCTest to exit.
      try? FileManager.default.removeItem(at: handoff.request)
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
  func prepareFolder(movingFrom staging: URL? = nil) throws {
    let helperLock = try FileLock(at: lock)
    defer { withExtendedLifetime(helperLock) {} }

    let files = FileManager.default
    for name in try files.contentsOfDirectory(atPath: documents.path) where isRunFolder(name) {
      try files.removeItem(at: documents.appendingPathComponent(name))
    }

    if let staging {
      try files.moveItem(at: staging, to: folder)
    } else {
      try files.createDirectory(at: folder, withIntermediateDirectories: false)
    }
  }

  private func isRunFolder(_ name: String) -> Bool {
    name.hasPrefix(Self.folderPrefix)
      && UUID(uuidString: String(name.dropFirst(Self.folderPrefix.count))) != nil
  }
}

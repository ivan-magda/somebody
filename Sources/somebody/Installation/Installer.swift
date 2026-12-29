import Foundation

/// Runs one install command from the first check to the final report.
struct Installer {
  let registry: Registry
  let input: Input
  let source: ProfileSource
  let mode: InstallMode

  let progress = InstallProgress()
  let files = FileManager.default
  let environment = ProcessInfo.processInfo.environment

  func run() async -> Report {
    let start = ContinuousClock.now
    var report = Report(input, home: registry.folder)
    var recovery: InstallMode = mode.isCopy ? mode : .primary

    if mode.usesClone {
      Console.log(Self.cloneWarning)
      report.warnings.append(Self.cloneWarning)
    }

    do {
      let lock = try registry.lock(input.digest)
      defer { lock.unlock() }
      Console.log(introduction)

      let reporter = progress
      async let _: Void = reporter.refresh()
      if !mode.usesClone {
        progress.show("Checking Simulator…")
      }
      let simulator = try await Simulator.preflight()
      let (installation, isNew) = try await findOrCreateInstallation(
        on: simulator,
        report: &report,
        recovery: &recovery
      )

      try Task.checkCancellation()
      try await importRecords(
        to: installation,
        isNew: isNew,
        on: simulator,
        report: &report
      )
      progress.show("Opening Simulator…")
      await show(installation.device, on: simulator, report: &report)
    } catch is CancellationError {
      report.errors.append("Installation cancelled.")
    } catch {
      report.errors.append(error.localizedDescription)
    }

    report.finish(since: start, recovery: recovery, builtIn: source.builtIn)
    return report
  }
}

// MARK: - Console and Simulator window

extension Installer {
  private static let cloneWarning = """
    Experimental --clone: Clones may share Safari data. \
    Calendar widgets may show another clone’s events. \
    Use --new for a fresh iPhone.
    """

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

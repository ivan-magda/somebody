import Foundation

/// Follows the helper's progress file until the import finishes, fails or stalls.
struct ProgressMonitor {
  private static let pollInterval = Duration.milliseconds(150)
  private static let permissionPollInterval = Duration.milliseconds(400)
  private static let stepLimit = 180

  let handoff: Handoff
  let device: Device
  let progress: InstallProgress
  let permissionLimit: Int

  /// The total time spent on permission prompts so far.
  private(set) var permissionSeconds = 0.0

  private var message = ""
  private var isWaitingForPermission = false
  private var stepStart = ContinuousClock.now

  init(handoff: Handoff, device: Device, progress: InstallProgress, permissionLimit: Int) {
    self.handoff = handoff
    self.device = device
    self.progress = progress
    self.permissionLimit = permissionLimit
  }

  mutating func waitForCompletion(
    onPrompt: (Snapshot) -> Void
  ) async throws -> Snapshot {
    stepStart = .now
    defer { finishStep() }

    while true {
      try checkFailure()
      if let snapshot = try readSnapshot() {
        if snapshot.message != message {
          startStep(snapshot)
          if isWaitingForPermission {
            onPrompt(snapshot)
          }
        }
        if snapshot.done { return snapshot }
      }

      try checkTimeLimit()
      try await Task.sleep(
        for: isWaitingForPermission ? Self.permissionPollInterval : Self.pollInterval
      )
    }
  }
}

// MARK: - Files

extension ProgressMonitor {
  private func checkFailure() throws {
    if FileManager.default.fileExists(atPath: handoff.failure.path) {
      throw Problem(try JSON.read(String.self, at: handoff.failure))
    }
  }

  private func readSnapshot() throws -> Snapshot? {
    guard FileManager.default.fileExists(atPath: handoff.progress.path) else { return nil }
    return try JSON.read(Snapshot.self, at: handoff.progress)
  }
}

// MARK: - Steps

extension ProgressMonitor {
  /// Every new message from the helper starts a step with its own time limit.
  private mutating func startStep(_ snapshot: Snapshot) {
    finishStep()
    message = snapshot.message
    isWaitingForPermission = snapshot.isWaitingForPermission
    stepStart = .now
    progress.observe(snapshot)
  }

  private mutating func finishStep() {
    if isWaitingForPermission {
      permissionSeconds += stepStart.duration(to: .now).seconds
    }
  }

  private func checkTimeLimit() throws {
    // On a freshly migrated iOS 26.5 phone the Photos request can take
    // several minutes just to display. The deadline must include that wait.
    let limit = isWaitingForPermission ? permissionLimit : Self.stepLimit
    guard stepStart.duration(to: .now) >= .seconds(limit) else { return }

    let step = message.isEmpty ? "waiting for helper launch" : message
    throw Problem(
      """
      Timed out on \(device.label) after \(limit)s. Last step: \(step) \
      Check permissions or restart this iPhone and retry.
      """
    )
  }
}

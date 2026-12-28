import Foundation

/// Runs Xcode's command-line tools without a shell.
enum Tool {
  private static let quickPollInterval = Duration.milliseconds(20)
  private static let pollInterval = Duration.milliseconds(200)
  private static let terminationGrace = Duration.milliseconds(300)
  private static let maxErrorLength = 1500

  /// Return the trimmed standard output, or throw what the tool wrote to stderr.
  @discardableResult
  static func run(
    _ executable: String,
    _ arguments: [String],
    timeout: Int = 120,
    activity: String? = nil
  ) async throws -> String {
    let output = try CapturedOutput()
    defer { output.remove() }

    let process = Process()
    process.executableURL = URL(filePath: executable)
    process.arguments = arguments
    process.standardInput = FileHandle.nullDevice
    process.standardOutput = output.standardOutput
    process.standardError = output.standardError
    try Task.checkCancellation()
    try process.run()

    let label = arguments.prefix(2).joined(separator: " ")
    do {
      try await waitForExit(of: process, label: label, timeout: timeout, activity: activity)
    } catch {
      await stop(process)
      throw error
    }

    guard process.terminationStatus == 0 else {
      let message = try CapturedOutput.text(of: output.standardError)
      throw Problem(
        label,
        message.isEmpty
          ? "exit \(process.terminationStatus)"
          : String(message.prefix(maxErrorLength))
      )
    }
    return try CapturedOutput.text(of: output.standardOutput)
  }

  @discardableResult
  static func simctl(
    _ arguments: [String],
    timeout: Int = 120,
    activity: String? = nil
  ) async throws -> String {
    try await run("/usr/bin/xcrun", ["simctl"] + arguments, timeout: timeout, activity: activity)
  }
}

// MARK: - Process

extension Tool {
  private static func waitForExit(
    of process: Process,
    label: String,
    timeout: Int,
    activity: String?
  ) async throws {
    let start = ContinuousClock.now
    let deadline = start + .seconds(timeout)
    var nextUpdate = start + Console.updateInterval

    while process.isRunning {
      guard ContinuousClock.now < deadline else {
        throw Problem("\(label) timed out after \(timeout)s")
      }

      if let activity, ContinuousClock.now >= nextUpdate {
        Console.updateStatus("\(Int(start.duration(to: .now).seconds))s · \(activity)")
        nextUpdate = .now + Console.updateInterval
      }
      // Most commands finish at once. Only the long ones deserve a slower pace.
      let isJustStarted = start.duration(to: .now) < .seconds(1)
      try await Task.sleep(for: isJustStarted ? quickPollInterval : pollInterval)
    }
  }

  private static func stop(_ process: Process) async {
    guard process.isRunning else { return }

    process.terminate()
    // A cancelled task cannot sleep. A new one still gives the process its time.
    await Task { try? await Task.sleep(for: terminationGrace) }.value
    if process.isRunning {
      kill(process.processIdentifier, SIGKILL)
    }
  }
}

extension Duration {
  var seconds: Double {
    Double(components.seconds) + Double(components.attoseconds) / 1e18
  }
}

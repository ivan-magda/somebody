import Foundation

/// Runs Xcode's command-line tools without a shell.
enum Tool {
  private static let terminationGrace = Duration.milliseconds(300)
  private static let maxErrorLength = 1500

  /// Return the trimmed standard output, or throw what the tool wrote to stderr.
  @discardableResult
  static func run(
    _ executable: String,
    _ arguments: [String],
    captureOutput: Bool = true,
    timeout: Int = 120,
    activity: String? = nil
  ) async throws -> String {
    let output = captureOutput ? try CapturedOutput() : nil
    let diagnostics = try CapturedOutput()

    let process = Process()
    process.executableURL = URL(filePath: executable)
    process.arguments = arguments
    process.standardInput = FileHandle.nullDevice
    process.standardOutput = output?.writer ?? FileHandle.nullDevice
    process.standardError = diagnostics.writer

    // Register before launch so even a tool that exits immediately wakes us.
    let (exit, signal) = AsyncStream.makeStream(of: Void.self)
    process.terminationHandler = { _ in signal.finish() }

    try Task.checkCancellation()
    try process.run()

    let label = arguments.prefix(2).joined(separator: " ")
    do {
      try await waitForExit(
        of: process,
        completion: exit,
        label: label,
        timeout: timeout,
        activity: activity
      )
    } catch {
      await stop(process)
      throw error
    }

    guard process.terminationStatus == 0 else {
      let message = try diagnostics.text()
      throw Problem(
        label,
        message.isEmpty
          ? "exit \(process.terminationStatus)"
          : String(message.prefix(maxErrorLength))
      )
    }
    return try output?.text() ?? ""
  }

  static func simctlOutput(_ arguments: [String], timeout: Int = 120) async throws -> String {
    try await run("/usr/bin/xcrun", ["simctl"] + arguments, timeout: timeout)
  }

  static func simctl(
    _ arguments: [String],
    timeout: Int = 120,
    activity: String? = nil
  ) async throws {
    try await run(
      "/usr/bin/xcrun",
      ["simctl"] + arguments,
      captureOutput: false,
      timeout: timeout,
      activity: activity
    )
  }
}

// MARK: - Process

extension Tool {
  private static func waitForExit(
    of process: Process,
    completion: AsyncStream<Void>,
    label: String,
    timeout: Int,
    activity: String?
  ) async throws {
    let start = ContinuousClock.now
    let deadline = start + .seconds(timeout)

    try await withThrowingTaskGroup(of: Void.self) { group in
      defer { group.cancelAll() }

      group.addTask {
        var iterator = completion.makeAsyncIterator()
        _ = await iterator.next()
      }

      group.addTask {
        if let activity {
          var nextUpdate = start + Console.updateInterval
          while nextUpdate < deadline {
            try await Task.sleep(until: nextUpdate)
            guard process.isRunning else { return }

            let elapsed = Int(start.duration(to: .now).seconds)
            Console.updateStatus("\(elapsed)s · \(activity)")
            nextUpdate = .now + Console.updateInterval
          }
        }

        try await Task.sleep(until: deadline)
        if process.isRunning {
          throw Problem("\(label) timed out after \(timeout)s")
        }
      }

      try await group.next()
      try Task.checkCancellation()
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

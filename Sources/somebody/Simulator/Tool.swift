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
    let files = FileManager.default
    let folder = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try files.createDirectory(
      at: folder,
      withIntermediateDirectories: false,
      attributes: [.posixPermissions: 0o700]
    )
    defer { try? files.removeItem(at: folder) }

    // Files keep a verbose bootstatus or a large device inventory
    // from blocking on the capacity of a pipe.
    let output = try makeFile(named: "stdout", in: folder)
    defer { try? output.close() }
    let errors = try makeFile(named: "stderr", in: folder)
    defer { try? errors.close() }

    let process = Process()
    process.executableURL = URL(filePath: executable)
    process.arguments = arguments
    process.standardInput = FileHandle.nullDevice
    process.standardOutput = output
    process.standardError = errors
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
      let message = try readText(from: errors)
      throw Problem(
        label,
        message.isEmpty
          ? "exit \(process.terminationStatus)"
          : String(message.prefix(maxErrorLength))
      )
    }
    return try readText(from: output)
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

// MARK: - Files

extension Tool {
  private static func makeFile(named name: String, in folder: URL) throws -> FileHandle {
    let url = folder.appendingPathComponent(name)
    try Data().write(to: url)
    return try FileHandle(forUpdating: url)
  }

  private static func readText(from file: FileHandle) throws -> String {
    try file.seek(toOffset: 0)
    let data = try file.readToEnd() ?? Data()
    // Diagnostics can contain broken UTF-8. Replace those bytes and keep the rest.
    // swiftlint:disable:next optional_data_string_conversion
    return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
  }
}

extension Duration {
  var seconds: Double {
    Double(components.seconds) + Double(components.attoseconds) / 1e18
  }
}

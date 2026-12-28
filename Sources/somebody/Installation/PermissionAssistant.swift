import Foundation

/// Helps with the permission prompts that iOS shows for the helper.
struct PermissionAssistant: Sendable {
  private static let testRunnerID = "com.ivanmagda.Somebody.PhotoAccess.xctrunner"

  let simulator: Simulator
  let device: Device
  let handoff: Handoff

  /// Only a dedicated phone before its first helper launch is eligible for first-run UI setup.
  let isAutomatic: Bool

  /// Try to answer a Photos prompt. If a prompt remains, ask the person at the Mac.
  func respondToPrompt(isForPhotos: Bool, timeLimit: Int) async {
    if isAutomatic && isForPhotos && timeLimit >= 60 {
      Console.log(
        "Setting up Photos automatically on \(device.name). This can take a few minutes."
      )
      await runPhotoAccessTest(timeout: min(400, timeLimit - 15))
    }

    guard !Task.isCancelled,
      let snapshot = try? JSON.read(Snapshot.self, at: handoff.progress),
      snapshot.isWaitingForPermission
    else {
      return
    }

    let instruction =
      snapshot.isWaitingForPhotosPermission
      ? "Choose Allow Full Access in the Photos prompt on this Simulator."
      : snapshot.message
    Console.log("\(device.name) · \(instruction)")
    try? await simulator.show(device)
  }
}

// MARK: - Photos UI test

extension PermissionAssistant {
  private func runPhotoAccessTest(timeout: Int) async {
    let files = FileManager.default
    let testRun = Resources.root.appendingPathComponent("SimulatorAccess/PhotoAccess.xctestrun")
    guard files.fileExists(atPath: testRun.path) else { return }

    let results = files.temporaryDirectory.appendingPathComponent("\(UUID()).xcresult")
    defer { try? files.removeItem(at: results) }

    // PhotoKit in the helper remains the authority, even if XCTest reports success.
    _ = try? await Tool.run(
      "/usr/bin/xcodebuild",
      [
        "test-without-building", "-quiet",
        "-xctestrun", testRun.path,
        "-destination", "platform=iOS Simulator,id=\(device.id)",
        "-parallel-testing-enabled", "NO",
        "-resultBundlePath", results.path,
      ],
      captureOutput: false,
      timeout: timeout
    )
    // The monitoring group is cancelled when verification finishes. Let
    // cleanup finish even if the XCTest process was still winding down.
    await Task {
      _ = try? await Tool.simctl(["uninstall", device.id, Self.testRunnerID], timeout: 15)
    }.value
  }
}

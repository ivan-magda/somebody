import Foundation

/// Only a dedicated phone before its first helper launch is eligible for first-run UI setup.
struct InstallAccess: Sendable {
    let simulator: Simulator
    let device: Device
    let handoff: Handoff
    let automatic: Bool

    func respond(toPhotos photo: Bool, limit: Int) async {
        if automatic && photo && limit >= 60 {
            CLI.progress("Setting up Photos automatically on \(device.name). This can take a few minutes.")
            await runPhotoTest(timeout: min(400, limit - 15))
        }
        guard !Task.isCancelled, let state = try? JSON.read(Snapshot.self, at: handoff.progress),
              state.stores.values.contains(where: { $0.status == .permission }) else { return }
        let message = state.stores["photos"]?.status == .permission
            ? "Choose Allow Full Access in the Photos prompt on this Simulator."
            : state.message
        CLI.progress("\(device.name) · \(message)")
        try? await simulator.show(device)
    }

    private func runPhotoTest(timeout: Int) async {
        let suite = Resources.root.appendingPathComponent("SimulatorAccess/PhotoAccess.xctestrun")
        guard FileManager.default.fileExists(atPath: suite.path) else { return }
        let result = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).xcresult")
        defer { try? FileManager.default.removeItem(at: result) }
        // PhotoKit in the helper remains the authority, even if XCTest reports success.
        _ = try? await Tool.run("/usr/bin/xcodebuild", [
            "test-without-building", "-quiet", "-xctestrun", suite.path,
            "-destination", "platform=iOS Simulator,id=\(device.id)",
            "-parallel-testing-enabled", "NO", "-resultBundlePath", result.path
        ], timeout: timeout)
        // The monitoring group is cancelled when verification finishes. Let
        // cleanup finish even if the XCTest process was still winding down.
        await Task {
            _ = try? await Tool.simctl(
                ["uninstall", device.id, "com.ivanmagda.Somebody.PhotoAccess.xctrunner"], timeout: 15
            )
        }.value
    }
}

import Foundation

/// The selected Xcode's simulators and the helper app that Somebody installs there.
struct Simulator {
  let helper: URL
  let bundleID: String
  let developer: URL

  /// Supported runtimes, newest first.
  let runtimes: [Runtime]
  let initialInventory: Data

  static func preflight() async throws -> Simulator {
    let helper = Resources.root.appendingPathComponent("SomebodyHelper.app")
    guard let bundle = Bundle(url: helper),
      let bundleID = bundle.bundleIdentifier,
      let executable = bundle.executableURL,
      FileManager.default.isExecutableFile(atPath: executable.path)
    else {
      throw Problem("Missing Simulator helper. Install the complete package with make install.")
    }

    // Drop usr/bin/simctl from the path.
    let simctl = try await Tool.run("/usr/bin/xcrun", ["--find", "simctl"], timeout: 30)
    let developer = URL(filePath: simctl)
      .deletingLastPathComponent()
      .deletingLastPathComponent()
      .deletingLastPathComponent()

    let (inventory, listing) = try await initialListing()
    let runtimes = listing.runtimes
      .filter(\.isSupported)
      .sorted { $0.version.compare($1.version, options: .numeric) == .orderedDescending }

    guard !runtimes.isEmpty else {
      throw Problem(
        """
        No available arm64 iPhone runtime (iOS 26 or later). \
        Install one in Xcode Settings → Components.
        """
      )
    }
    return Simulator(
      helper: helper,
      bundleID: bundleID,
      developer: developer,
      runtimes: runtimes,
      initialInventory: inventory
    )
  }
}

// MARK: - Inventory

extension Simulator {
  private struct RuntimeListing: Decodable {
    let runtimes: [Runtime]
  }

  struct DeviceListing: Decodable {
    let devices: [String: [ListedDevice]]
  }

  struct ListedDevice: Decodable {
    let name: String
    let udid: UUID
    let isAvailable: Bool
    let state: String?
    let deviceTypeIdentifier: String?
    let dataPath: String?
    let lastUsedAt: String?
  }

  /// Some versions of simctl return both sections in one call. A fallback
  /// shares the preflight time limit with that first attempt.
  private static func initialListing() async throws -> (Data, RuntimeListing) {
    let start = ContinuousClock.now
    let timeout = 45
    let arguments = ["list", "runtimes", "devices", "--json"]
    do {
      let output = try await Tool.simctlOutput(arguments, timeout: timeout)
      let data = Data(output.utf8)
      let listing = try JSON.decode(RuntimeListing.self, from: data)
      if !listing.runtimes.isEmpty {
        return (data, listing)
      }
    } catch {
      try Task.checkCancellation()
      if start.duration(to: .now) >= .seconds(timeout) {
        throw error
      }
    }

    let remaining = max(1, timeout - Int(start.duration(to: .now).seconds))
    let output = try await Tool.simctlOutput(["list", "runtimes", "--json"], timeout: remaining)
    let data = Data(output.utf8)
    return (data, try JSON.decode(RuntimeListing.self, from: data))
  }

  /// Only reuse a positive match. A missing device needs a fresh, unfiltered
  /// listing before a primary can be replaced or forgotten.
  func existing(_ device: Device) async throws -> Device? {
    if let match = try? Self.resolve(device, listing: initialInventory, runtimes: runtimes) {
      return match
    }
    return try await currentDevice(device)
  }

  private func currentDevice(_ device: Device) async throws -> Device? {
    let listing = try await Tool.simctlOutput(["list", "devices", "--json"])
    return try Self.resolve(device, listing: Data(listing.utf8), runtimes: runtimes)
  }

  /// Return nil only if the iPhone is certainly gone. One that cannot be
  /// checked right now is an error, so that nobody replaces it by mistake.
  static func resolve(_ device: Device, listing: Data, runtimes: [Runtime]) throws -> Device? {
    let devicesByRuntime = try JSON.decode(DeviceListing.self, from: listing).devices
    let allDevices = devicesByRuntime.values.joined()
    guard let current = allDevices.first(where: { $0.udid == device.udid }) else {
      return nil
    }

    guard runtimes.contains(where: { $0.identifier == device.runtime }) else {
      throw Problem("Restore the iOS \(device.iOS) runtime to check \(device.label).")
    }
    let runtimeDevices = devicesByRuntime[device.runtime] ?? []
    guard current.isAvailable, runtimeDevices.contains(where: { $0.udid == device.udid }) else {
      throw Problem("\(device.label) is unavailable. Check iOS \(device.iOS) in Xcode.")
    }

    var renamedDevice = device
    renamedDevice.name = current.name
    return renamedDevice
  }
}

// MARK: - Device

extension Simulator {
  func create(named name: String) async throws -> Device {
    guard let runtime = runtimes.first, let iPhone = runtime.iPhone else {
      throw Problem("No compatible iPhone device type")
    }

    let output = try await Tool.simctlOutput([
      "create", name, iPhone.identifier, runtime.identifier,
    ])
    guard let udid = UUID(uuidString: output) else {
      throw Problem("simctl create did not return a UDID")
    }
    return Device(udid: udid, name: name, runtime: runtime.identifier, iOS: runtime.version)
  }

  func clone(_ template: Device, named name: String) async throws -> Device {
    do {
      let output = try await Tool.simctlOutput(["clone", template.id, name])
      guard let udid = UUID(uuidString: output), udid != template.udid else {
        throw Problem("simctl clone did not return a new UDID")
      }

      return Device(udid: udid, name: name, runtime: template.runtime, iOS: template.iOS)
    } catch {
      throw Problem(
        """
        Could not confirm the copy of template \(template.id). \
        Check Device Hub for “\(name)” before retrying. \(error.localizedDescription)
        """
      )
    }
  }

  func boot(_ device: Device, reportActivity: Bool = true) async throws {
    // A fresh guest Mac can spend more than five minutes on migration.
    let activity =
      Console.isInteractive
      ? "Starting iOS…"
      : "\(device.name) · waiting for iOS to finish starting"
    try await Tool.simctl(
      ["bootstatus", device.id, "-b"],
      timeout: 600,
      activity: reportActivity ? activity : nil
    )
  }

  /// Bring the iPhone's window to the front.
  func show(_ device: Device) async throws {
    let deviceHub = developer.deletingLastPathComponent()
      .appendingPathComponent("Applications/DeviceHub.app")
    if FileManager.default.fileExists(atPath: deviceHub.path) {
      try await Tool.run(
        "/usr/bin/open",
        ["-a", deviceHub.path, "devices://device/open?id=\(device.id)"],
        captureOutput: false
      )
    } else {
      let simulator = developer.appendingPathComponent("Applications/Simulator.app")
      try await Tool.run(
        "/usr/bin/open",
        ["-a", simulator.path, "--args", "-CurrentDeviceUDID", device.id],
        captureOutput: false
      )
    }
  }
}

// MARK: - Helper

private struct AppInfo: Decodable {
  let identifier: String
  let path: String
  let dataContainer: String

  enum CodingKeys: String, CodingKey {
    case identifier = "CFBundleIdentifier"
    case path = "Path"
    case dataContainer = "DataContainer"
  }
}

extension Simulator {
  /// Only reuse an identical bundle in the container we already verified.
  /// If simctl cannot prove both, use the normal installation path.
  func hasCurrentHelper(on device: Device, documents: URL) async -> Bool {
    let arguments = ["appinfo", device.id, bundleID]
    guard let listing = try? await Tool.simctlOutput(arguments, timeout: 15) else {
      return false
    }
    return matchesHelper(in: Data(listing.utf8), documents: documents)
  }

  func matchesHelper(in listing: Data, documents: URL) -> Bool {
    guard let app = try? PropertyListDecoder().decode(AppInfo.self, from: listing),
      app.identifier == bundleID,
      let container = URL(string: app.dataContainer), container.isFileURL,
      container.appendingPathComponent("Documents").path == documents.path
    else {
      return false
    }

    let files = FileManager.default
    guard app.path.hasPrefix("/"), let executable = Bundle(url: helper)?.executableURL else {
      return false
    }

    let installed = URL(filePath: app.path).appendingPathComponent(executable.lastPathComponent)
    return files.isExecutableFile(atPath: installed.path)
      && files.contentsEqual(atPath: helper.path, andPath: app.path)
  }

  func installHelper(on device: Device) async throws {
    try await Tool.simctl(["install", device.id, helper.path])
  }

  func documents(on device: Device) async throws -> URL {
    let path = try await Tool.simctlOutput(["get_app_container", device.id, bundleID, "data"])
    guard path.hasPrefix("/"), FileManager.default.fileExists(atPath: path) else {
      throw Problem("Cannot locate the helper container")
    }
    return URL(filePath: path).appendingPathComponent("Documents")
  }

  /// Never override a permission decision on an existing installation.
  func grantInitialAccess(_ stores: [Store], on device: Device) async {
    // The helper checks the effective access even after a successful grant.
    for store in stores {
      do {
        try await Tool.simctl(
          ["privacy", device.id, "grant", store.rawValue, bundleID],
          timeout: 20
        )
      } catch {
        Console.log(
          "\(device.name) · Check the \(store.rawValue) prompt. \(error.localizedDescription)"
        )
      }
    }
  }

  func startHelper(run: UUID, on device: Device) async throws {
    try await Tool.simctl([
      "launch", "--terminate-running-process", device.id, bundleID, run.uuidString,
    ])
  }

  func stopHelper(on device: Device) async {
    _ = try? await Tool.simctl(["terminate", device.id, bundleID], timeout: 15)
  }
}

// MARK: - Deletion

extension Simulator {
  func prepareDeletion(_ installation: Installation) async throws {
    let device = installation.device
    let needsBoot = try await isShutDown(installation)
    if needsBoot {
      Console.log("Starting the iPhone to verify ownership before deletion…")
    }

    do {
      if needsBoot {
        try await boot(device)
      }
      try await verifyDeletion(installation)
      Console.updateStatus("Shutting down the iPhone…")
      try await Tool.simctl(["shutdown", device.id])
      guard try await isShutDown(installation) else {
        throw Problem("The iPhone restarted during deletion. Check Device Hub.")
      }
      try Task.checkCancellation()
    } catch {
      if needsBoot {
        await Task { _ = try? await Tool.simctl(["shutdown", device.id]) }.value
      }
      throw error
    }
  }

  func deleteVerifiedDevice(_ device: Device) async throws {
    try await Tool.simctl(["delete", device.id])
    guard try await currentDevice(device) == nil else {
      throw Problem("The iPhone is still listed. Check Device Hub before retrying.")
    }
  }

  private func isShutDown(_ installation: Installation) async throws -> Bool {
    let listing = try await Tool.simctlOutput(["list", "devices", "--json"])
    let data = Data(listing.utf8)
    guard let current = try Self.resolve(installation.device, listing: data, runtimes: runtimes)
    else {
      throw Problem("The iPhone disappeared during deletion. Retry to check its status.")
    }
    try installation.checkDeletionTarget(current)

    let inventory = try JSON.decode(DeviceListing.self, from: data)
    let device = inventory.devices[current.runtime]?.first { $0.udid == current.udid }
    switch device?.state {
    case "Shutdown":
      return true
    case "Booted":
      return false
    default:
      throw Problem("Wait for the iPhone to finish starting or shutting down, then retry.")
    }
  }

  private func verifyDeletion(_ installation: Installation) async throws {
    // An erased iPhone can retain both the UDID and the display name.
    let folder = try await documents(on: installation.device)
    let handoff = Handoff(documents: folder, run: UUID())
    let lock = try FileLock(at: handoff.lock)
    defer { lock.unlock() }

    guard let receipt = try? JSON.read(Receipt.self, at: handoff.receipt),
      receipt.binding == installation.binding
    else {
      throw Problem("The iPhone’s receipt is missing or mismatched. Inspect it in Device Hub.")
    }
  }
}

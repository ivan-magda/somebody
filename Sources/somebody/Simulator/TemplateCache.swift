import Foundation

/// Serializes template preparation and cloning across profiles in the same registry.
/// Simulator apps can still write into a shut-down template. Never delete one automatically.
struct TemplateCache {
  private let folder: URL

  init(home: URL) {
    folder = home.appending(path: "templates")
  }

  func clone(
    named name: String,
    on simulator: Simulator
  ) async throws -> (device: Device, templateUDID: UUID) {
    guard let runtime = simulator.runtimes.first else {
      throw Problem("No compatible iPhone runtime")
    }

    let key = try SimulatorTemplate.Key(runtime: runtime)

    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let lock = try FileLock(
      at: folder.appending(path: "templates.lock"),
      busyMessage: "Another installation is using the template cache. Retry when it finishes."
    )
    defer { lock.unlock() }

    let source = try await preparedTemplate(for: key, iOS: runtime.version, on: simulator)
    Console.updateStatus("Cloning \(source.label)…")

    let copy = try await Self.createDevice {
      try await simulator.clone(source, named: name)
    }

    return (device: copy, templateUDID: source.udid)
  }

  /// Interrupting simctl can leave a device in CoreSimulator without returning its UDID.
  /// Wait for the bounded command so the caller can save the identity before cancelling.
  static func createDevice(
    _ operation: @escaping @Sendable () async throws -> Device
  ) async throws -> Device {
    try Task.checkCancellation()
    return try await Task(operation: operation).value
  }
}

// MARK: - Template preparation

extension TemplateCache {
  private func preparedTemplate(
    for key: SimulatorTemplate.Key,
    iOS: String,
    on simulator: Simulator
  ) async throws -> Device {
    let listing = try await inventory()

    var manifest = try readManifest()
    let slot = try manifest.reserveSlot(for: key, in: listing)
    let reservation = manifest.templates[slot]

    let source: Device
    if let udid = reservation.udid {
      source = Device(
        udid: udid,
        name: reservation.name,
        runtime: key.runtime,
        iOS: iOS
      )
    } else {
      // Persist the reservation first so an interrupted create cannot lose its slot.
      try JSON.write(manifest, to: manifestURL)
      Console.log("Preparing a new Simulator template. The first --clone can take several minutes.")

      source = try await Self.createDevice {
        try await simulator.create(named: reservation.name)
      }

      manifest.templates[slot].udid = source.udid
      try JSON.write(manifest, to: manifestURL)
    }

    if !reservation.ready {
      let warmed = try await warmUp(manifest.templates[slot], source: source, on: simulator)
      manifest.templates[slot].lastUsedAt = warmed.lastUsedAt
      manifest.templates[slot].ready = true
      try JSON.write(manifest, to: manifestURL)
    }

    let current = try await inventory()
    _ = try manifest.templates[slot].checkedDevice(in: current, state: "Shutdown")
    return source
  }

  private func inventory() async throws -> Simulator.DeviceListing {
    let output = try await Tool.simctlOutput(["list", "devices", "--json"])
    return try JSON.decode(Simulator.DeviceListing.self, from: Data(output.utf8))
  }

  private func warmUp(
    _ template: SimulatorTemplate,
    source: Device,
    on simulator: Simulator
  ) async throws -> Simulator.ListedDevice {
    let beforeBoot = try await inventory()
    _ = try template.checkedDevice(in: beforeBoot, state: "Shutdown")

    do {
      try await simulator.boot(source)
      let booted = try await inventory()
      let current = try template.checkedDevice(in: booted, state: "Booted")

      guard let path = current.dataPath, path.hasPrefix("/") else {
        throw Problem("Cannot locate the Simulator template data directory.")
      }

      try await TemplateWarmup.wait(dataPath: path)
      try await Tool.simctl(["shutdown", source.id])
    } catch {
      // A cancelled parent cannot launch simctl itself.
      await Task {
        _ = try? await Tool.simctl(["shutdown", source.id])
      }.value
      throw error
    }

    let afterShutdown = try await inventory()
    return try template.checkedDevice(in: afterShutdown, state: "Shutdown")
  }
}

// MARK: - Manifest

extension TemplateCache {
  private var manifestURL: URL { folder.appending(path: "manifest.json") }

  private func readManifest() throws -> Manifest {
    do {
      return try JSON.read(Manifest.self, at: manifestURL)
    } catch CocoaError.fileReadNoSuchFile {
      return Manifest()
    }
  }

  struct Manifest: Codable {
    var templates: [SimulatorTemplate] = []

    mutating func reserveSlot(
      for key: SimulatorTemplate.Key,
      in listing: Simulator.DeviceListing
    ) throws -> Int {
      removeMissingTemplates(from: listing)

      if let index = templates.firstIndex(where: { $0.key == key }) {
        let template = templates[index]

        guard template.udid != nil else {
          throw Problem("Interrupted creation of \(template.name). Inspect it in Device Hub.")
        }

        return index
      }

      guard templates.count < 2 else {
        throw Problem(
          """
          Both template slots are in use. Use --new or remove an unused template \
          in Device Hub after deleting its clones.
          """
        )
      }

      templates.append(SimulatorTemplate(key: key, token: UUID()))
      return templates.count - 1
    }
  }
}

extension TemplateCache.Manifest {
  private mutating func removeMissingTemplates(from listing: Simulator.DeviceListing) {
    let devices = listing.devices.values.joined()

    // A name match after an interrupted create is not proof of ownership.
    // Retain the slot without adopting or deleting the unknown device.
    templates.removeAll { template in
      if let udid = template.udid {
        return !devices.contains { $0.udid == udid }
      }
      return !devices.contains { $0.name == template.name }
    }
  }
}

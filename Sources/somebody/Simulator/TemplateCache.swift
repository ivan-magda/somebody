import Foundation

/// Serializes template preparation and cloning across profiles in the same registry.
/// Simulator apps can still write into a shut-down template. Never delete one automatically.
struct TemplateCache {
  let folder: URL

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

    let listing = try await inventory()
    var manifest = try readManifest()
    let index = try manifest.reserve(key, in: listing)
    var template = manifest.templates[index]

    if template.udid == nil {
      try JSON.write(manifest, to: manifestURL)
      Console.log("Preparing a new Simulator template. The first --clone can take several minutes.")
      let templateName = template.name
      let created = try await Self.createDevice {
        try await simulator.create(named: templateName)
      }
      template.udid = created.udid
      manifest.templates[index] = template
      try JSON.write(manifest, to: manifestURL)
    }

    guard let udid = template.udid else {
      throw Problem("The Simulator template has no UDID.")
    }
    let source = Device(
      udid: udid,
      name: template.name,
      runtime: key.runtime,
      iOS: runtime.version
    )

    if !template.ready {
      try await prepare(template, source: source, on: simulator)
      let current = try template.checkedDevice(in: await inventory(), state: "Shutdown")
      template.lastUsedAt = current.lastUsedAt
      template.ready = true
      manifest.templates[index] = template
      try JSON.write(manifest, to: manifestURL)
    }

    _ = try template.checkedDevice(in: await inventory(), state: "Shutdown")
    Console.updateStatus("Cloning \(source.label)…")
    let device = try await Self.createDevice {
      try await simulator.clone(source, named: name)
    }
    return (device, udid)
  }
}

// MARK: - Preparation

extension TemplateCache {
  /// Interrupting simctl can leave a device in CoreSimulator without returning its UDID.
  /// Wait for the bounded command so the caller can save the identity before cancelling.
  static func createDevice(
    _ operation: @escaping @Sendable () async throws -> Device
  ) async throws -> Device {
    try Task.checkCancellation()
    return try await Task(operation: operation).value
  }

  private func inventory() async throws -> Simulator.DeviceListing {
    let output = try await Tool.simctlOutput(["list", "devices", "--json"])
    return try JSON.decode(Simulator.DeviceListing.self, from: Data(output.utf8))
  }

  private func prepare(
    _ template: SimulatorTemplate,
    source: Device,
    on simulator: Simulator
  ) async throws {
    _ = try template.checkedDevice(in: await inventory(), state: "Shutdown")

    do {
      try await simulator.boot(source)
      let current = try template.checkedDevice(in: await inventory(), state: "Booted")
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

    mutating func reserve(
      _ key: SimulatorTemplate.Key,
      in listing: Simulator.DeviceListing
    ) throws -> Int {
      let devices = listing.devices.values.joined()
      // A name match after an interrupted create is not proof of ownership.
      // Retain the slot without adopting or deleting the unknown device.
      templates.removeAll { template in
        if let udid = template.udid {
          return !devices.contains { $0.udid == udid }
        }
        return !devices.contains { $0.name == template.name }
      }

      if let index = templates.firstIndex(where: { $0.key == key }) {
        let template = templates[index]
        guard template.udid != nil else {
          throw Problem("Interrupted creation of \(template.name). Inspect it in Device Hub.")
        }
        return index
      }

      guard templates.count < 2 else {
        throw Problem(
          "Both template slots are in use. Use --new or remove an unused template "
            + "in Device Hub after deleting its clones."
        )
      }

      templates.append(SimulatorTemplate(key: key, token: UUID()))
      return templates.count - 1
    }
  }
}

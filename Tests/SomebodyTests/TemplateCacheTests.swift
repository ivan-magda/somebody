import Foundation
import Testing

@testable import somebody

struct TemplateCacheTests {
  @Test func cancellationDuringCreationPreservesTheReturnedDevice() async throws {
    // given
    let copy = Device(udid: UUID(), name: "Copy", runtime: "iOS", iOS: "27.3")
    let started = AsyncStream.makeStream(of: Void.self)
    let release = AsyncStream.makeStream(of: Void.self)
    let command = Task {
      try await TemplateCache.createDevice {
        started.continuation.finish()
        var gate = release.stream.makeAsyncIterator()
        _ = await gate.next()
        try Task.checkCancellation()
        return copy
      }
    }

    // when
    var launch = started.stream.makeAsyncIterator()
    _ = await launch.next()
    command.cancel()
    release.continuation.finish()

    // then
    let result = try await command.value
    #expect(result == copy)
  }

  @Test func templateSelectionUsesTheExactModelAndRuntimeBuild() throws {
    // given
    let first = try template(build: "24C64")
    let second = try template(build: "24C65")
    let otherModel = try template(model: "iPhone-18")
    let inventory = listing([try device(first), try device(second, available: false)])
    var manifest = TemplateCache.Manifest(templates: [first, second])

    // when
    let selected = try manifest.reserve(first.key, in: inventory)

    // then
    #expect(manifest.templates[selected].udid == first.udid)
    #expect(throws: Problem.self) {
      try manifest.reserve(otherModel.key, in: inventory)
    }
    #expect(manifest.templates.count == 2)

    // when
    let remaining = listing([try device(second, available: false)])
    let replacement = try manifest.reserve(otherModel.key, in: remaining)

    // then
    #expect(manifest.templates.count == 2)
    #expect(manifest.templates.first?.udid == second.udid)
    #expect(manifest.templates[replacement].key == otherModel.key)
    #expect(manifest.templates[replacement].udid == nil)
  }

  @Test func interruptedPreparationNeverAdoptsADeviceByName() throws {
    // given
    let original = try template()
    let inventory = listing([try device(original)])
    var reservation = original
    reservation.udid = nil
    var manifest = TemplateCache.Manifest(templates: [reservation])

    // when
    let failure = #expect(throws: Problem.self) {
      try manifest.reserve(original.key, in: inventory)
    }

    // then
    #expect(failure?.message.contains(original.name) == true)
    #expect(manifest.templates.first?.udid == nil)
  }

  @Test func interruptedWarmupKeepsTheReservedDeviceForRetry() throws {
    // given
    let source = try template()
    let inventory = listing([try device(source)])
    let saved = try JSON.encode(TemplateCache.Manifest(templates: [source]))

    // when
    var manifest = try JSON.decode(TemplateCache.Manifest.self, from: saved)
    let index = try manifest.reserve(source.key, in: inventory)
    let resumed = manifest.templates[index]

    // then
    #expect(resumed.udid == source.udid)
    #expect(!resumed.ready)
    #expect(try resumed.checkedDevice(in: inventory, state: "Shutdown").name == source.name)
  }

  @Test func onlyAnUnchangedPoweredOffTemplateCanBeCloned() throws {
    // given
    var source = try template()
    source.ready = true
    source.lastUsedAt = "first boot"
    let invalid = [
      try device(source, state: "Booted"),
      try device(source, available: false),
      try device(source, name: "My iPhone"),
      try device(source, lastUsedAt: "second boot"),
      try device(source, model: "another model"),
    ]

    // when
    let current = try source.checkedDevice(in: listing([device(source)]), state: "Shutdown")

    // then
    #expect(current.udid == source.udid)
    for changed in invalid {
      #expect(throws: Problem.self) {
        try source.checkedDevice(in: listing([changed]), state: "Shutdown")
      }
    }
  }
}

// MARK: - Fixtures

extension TemplateCacheTests {
  private func template(
    model: String = "iPhone-17",
    build: String = "24C64"
  ) throws -> SimulatorTemplate {
    let runtime = Runtime(
      identifier: "iOS",
      version: "27.3",
      buildversion: build,
      isAvailable: true,
      supportedDeviceTypes: [.init(productFamily: "iPhone", identifier: model)],
      supportedArchitectures: ["arm64"]
    )

    return try SimulatorTemplate(key: .init(runtime: runtime), token: UUID(), udid: UUID())
  }

  private func device(
    _ source: SimulatorTemplate,
    state: String = "Shutdown",
    available: Bool = true,
    name: String? = nil,
    lastUsedAt: String? = nil,
    model: String? = nil
  ) throws -> Simulator.ListedDevice {
    Simulator.ListedDevice(
      name: name ?? source.name,
      udid: try #require(source.udid),
      isAvailable: available,
      state: state,
      deviceTypeIdentifier: model ?? source.key.deviceType,
      dataPath: nil,
      lastUsedAt: lastUsedAt ?? source.lastUsedAt
    )
  }

  private func listing(_ devices: [Simulator.ListedDevice]) -> Simulator.DeviceListing {
    Simulator.DeviceListing(devices: ["iOS": devices])
  }
}

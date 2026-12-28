import Foundation
import Testing

@testable import somebody

struct RegistryTests {
  @Test func datedVanyaKeepsPrimaryAndRespectsCopies() throws {
    // given
    let home = temporaryURL()
    defer { try? FileManager.default.removeItem(at: home) }
    let registry = try Registry(home: home)
    let now = try instant("2026-12-26T14:01:00Z")
    let tomorrow = now.addingTimeInterval(86_400)

    // when
    let file = try registry.vanya(new: false, now: now)
    let first = try Input(file)
    let again = try Input(registry.vanya(new: false, now: tomorrow))
    let copy = try Input(registry.vanya(new: true, now: tomorrow))

    // then
    #expect(first.url == again.url)
    #expect(first.digest == again.digest)
    #expect(first.plan == again.plan)
    #expect(first.summary.anchor == "2026-12-27")
    #expect(copy.summary.anchor == "2026-12-28")
    #expect(copy.url != first.url)
    #expect(try registry.vanya(new: false, now: tomorrow) == file)

    // when
    let edited = try Data(contentsOf: file) + Data([10])
    try edited.write(to: file)

    // then
    #expect(try Input(file).digest != first.digest)
    #expect(throws: Problem.self) { try registry.vanya(new: false, now: tomorrow) }
    #expect(try Data(contentsOf: file) == edited)
  }

  @Test func copiesNeverReplacePrimary() throws {
    // given
    let home = temporaryURL()
    defer { try? FileManager.default.removeItem(at: home) }
    let registry = try Registry(home: home)
    let digest = "example"
    let primary = makeInstallation(digest: digest)
    let copy = makeInstallation(digest: digest)

    // when
    try registry.save(primary, new: false)
    try registry.save(copy, new: true)

    // then
    #expect(try registry.primary(digest)?.binding == primary.binding)
    #expect(try registry.primary("other") == nil)
  }

  @Test func selectsOnlyAvailableArmIPhones() {
    #expect(makeRuntime(version: "26.5").isSupported)
    #expect(!makeRuntime(version: "18.5").isSupported)
    #expect(!makeRuntime(version: "26.5", family: "iPad").isSupported)
    #expect(!makeRuntime(version: "26.5", isAvailable: false).isSupported)
    #expect(!makeRuntime(version: "26.5", architecture: "x86_64").isSupported)
  }
}

// MARK: - Installation

extension RegistryTests {
  @Test func cleanupIsScopedToAbandonedStagingDirectories() throws {
    // given
    let files = FileManager.default
    let home = temporaryURL()
    try files.createDirectory(at: home, withIntermediateDirectories: false)
    defer { try? files.removeItem(at: home) }
    let first = Handoff(documents: home, run: UUID())
    let second = Handoff(documents: home, run: UUID())
    let unrelated = home.appendingPathComponent(UUID().uuidString)
    try Data("untouched".utf8).write(to: unrelated)
    try Data("receipt".utf8).write(to: first.receipt)

    // when
    try first.prepareFolder()
    try Data("movie".utf8).write(to: first.folder.appendingPathComponent("left.mov"))
    try second.prepareFolder()

    // then
    #expect(!files.fileExists(atPath: first.folder.path))
    #expect(files.fileExists(atPath: second.folder.path))
    #expect(try Data(contentsOf: first.receipt) == Data("receipt".utf8))
    #expect(try Data(contentsOf: unrelated) == Data("untouched".utf8))
  }

  @Test func retryDoesNotRedirectFailedCopiesToPrimary() throws {
    // given
    var report = try Report(Input(referenceProfile("dataset")))

    // when
    report.finish(since: .now, recovery: .copy)

    // then
    #expect(report.nextStep.hasSuffix(" --new"))

    // when
    report.status = .partial
    report.finish(since: .now, recovery: .copy)

    // then
    #expect(report.nextStep.hasSuffix(" --new"))

    // when
    report.status = .failed
    report.finish(since: .now, recovery: .recreate)

    // then
    #expect(report.nextStep.hasSuffix(" --recreate"))
  }

  @Test func missingRuntimeDoesNotDecideWhetherAnIPhoneExists() throws {
    // given
    let device = Device(udid: UUID(), name: "Somebody", runtime: "old", iOS: "26.5")
    let unavailable = Data(
      """
      {"devices":{"old":[{"udid":"\(device.id)","name":"Somebody","isAvailable":false}]}}
      """.utf8
    )
    let removed = Data(#"{"devices":{"new":[]}}"#.utf8)

    // then
    #expect(throws: Problem.self) {
      try Simulator.resolve(device, listing: unavailable, runtimes: [])
    }
    #expect(try Simulator.resolve(device, listing: removed, runtimes: []) == nil)
    #expect(throws: DecodingError.self) {
      try Simulator.resolve(device, listing: Data("{}".utf8), runtimes: [])
    }
  }

  @Test func restoredAccessCanOnlyBeRetriedOnPrimary() throws {
    // given
    var report = try Report(Input(referenceProfile("dataset")))
    report.status = .partial
    report.stores["photos"]?.status = .denied
    report.stores["photos"]?.attempted = true

    // when
    report.finish(since: .now, recovery: .primary)

    // then
    #expect(report.nextStep.contains("Settings"))
    #expect(report.nextStep.contains("Photos"))

    // when
    report.finish(since: .now, recovery: .copy)

    // then
    #expect(report.nextStep.hasSuffix(" --new"))
    #expect(!report.nextStep.contains("Settings"))
  }

  @Test func stagedMediaMovesIntoOnlyTheNewRequest() throws {
    // given
    let files = FileManager.default
    let home = temporaryURL()
    let staging = home.appending(path: "prepared")
    try files.createDirectory(at: staging, withIntermediateDirectories: true)
    defer { try? files.removeItem(at: home) }
    let photo = Data("fixture".utf8)
    try photo.write(to: staging.appending(path: "photo.jpg"))
    let handoff = Handoff(documents: home, run: UUID())

    // when
    try handoff.prepareFolder(movingFrom: staging)

    // then
    #expect(!files.fileExists(atPath: staging.path))
    #expect(try Data(contentsOf: handoff.folder.appending(path: "photo.jpg")) == photo)
  }

  @Test func readySummaryNamesTheNextActionAndExplainsFirstImportOnly() throws {
    // given
    var report = try Report(Input(referenceProfile("dataset")))
    report.device = Device(udid: UUID(), name: "Example", runtime: "test", iOS: "26.5")
    report.stores["photos"]?.confirmed = 2
    report.status = .ready

    // when
    report.finish(since: .now, recovery: .primary)

    // then
    #expect(report.description.contains("2 verified"))
    #expect(report.description.contains("Test clips: 1"))
    #expect(!report.description.contains("Bundled media"))
    #expect(report.description.contains("Select Example in Xcode"))
    #expect(!report.description.contains("CPU"))

    // when
    report.stagedMediaBytes = 100

    // then
    #expect(report.description.contains("CPU"))
  }
}

// MARK: - Fixtures

extension RegistryTests {
  private func makeInstallation(digest: String) -> Installation {
    let binding = InstallationBinding(udid: UUID(), token: UUID(), digest: digest)
    let device = Device(udid: binding.udid, name: "Name", runtime: "test", iOS: "26.5")
    return Installation(binding: binding, device: device)
  }

  private func makeRuntime(
    version: String,
    family: String = "iPhone",
    isAvailable: Bool = true,
    architecture: String = "arm64"
  ) -> Runtime {
    Runtime(
      identifier: "com.apple.CoreSimulator.SimRuntime.iOS-\(version)",
      version: version,
      isAvailable: isAvailable,
      supportedDeviceTypes: [.init(productFamily: family, identifier: "sample")],
      supportedArchitectures: [architecture]
    )
  }
}

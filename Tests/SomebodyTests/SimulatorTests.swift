import Foundation
import Testing

@testable import somebody

struct SimulatorTests {
  @Test func selectsOnlyAvailableArmIPhones() {
    #expect(makeRuntime(version: "26.5").isSupported)
    #expect(!makeRuntime(version: "18.5").isSupported)
    #expect(!makeRuntime(version: "26.5", family: "iPad").isSupported)
    #expect(!makeRuntime(version: "26.5", isAvailable: false).isSupported)
    #expect(!makeRuntime(version: "26.5", architecture: "x86_64").isSupported)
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
}

// MARK: - Fixtures

extension SimulatorTests {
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

extension SimulatorTests {
  @Test func onlyBuiltInsAutomaticallyReplaceAMissingPrimary() throws {
    // given
    let bundled = ProfileSource("vanya")
    let file = ProfileSource("vanya.json")

    // when
    let automatic = InstallMode.primary.replacesMissingPrimary(for: bundled)
    let byPath = InstallMode.primary.replacesMissingPrimary(for: file)
    let copy = InstallMode.copy(.fresh).replacesMissingPrimary(for: bundled)
    let clone = InstallMode.copy(.clone).replacesMissingPrimary(for: bundled)
    let explicit = InstallMode.recreate.replacesMissingPrimary(for: file)

    // then
    #expect(automatic)
    #expect(!byPath)
    #expect(!copy)
    #expect(!clone)
    #expect(explicit)
  }
}

extension SimulatorTests {
  @Test func helperReuseRequiresMatchingContentsAndContainer() throws {
    // given
    let root = temporaryURL()
    let files = FileManager.default
    defer { try? files.removeItem(at: root) }

    let original = root.appendingPathComponent("Original.app")
    let installed = root.appendingPathComponent("Installed.app")
    let documents = root.appendingPathComponent("Documents")
    try files.createDirectory(at: original, withIntermediateDirectories: true)

    let executable = original.appendingPathComponent("Helper")
    try Data("executable".utf8).write(to: executable)
    try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)
    let info = "{ CFBundleExecutable = Helper; CFBundleIdentifier = test; }"
    try Data(info.utf8).write(to: original.appendingPathComponent("Info.plist"))
    try files.copyItem(at: original, to: installed)

    let simulator = Simulator(
      helper: original,
      bundleID: "test",
      developer: root,
      runtimes: [],
      initialInventory: Data()
    )
    let listing = Data(
      """
      {
        CFBundleIdentifier = test;
        Path = "\(installed.path)";
        DataContainer = "\(root.absoluteString)";
      }
      """.utf8
    )

    // when
    let identical = simulator.matchesHelper(in: listing, documents: documents)
    let moved = simulator.matchesHelper(in: listing, documents: temporaryURL())
    let unknown = simulator.matchesHelper(in: Data(), documents: documents)

    let binary = installed.appendingPathComponent("Helper")
    try files.setAttributes([.posixPermissions: 0o644], ofItemAtPath: binary.path)
    let unlaunchable = simulator.matchesHelper(in: listing, documents: documents)

    try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: binary.path)
    try Data("Executable".utf8).write(to: binary)
    let changed = simulator.matchesHelper(in: listing, documents: documents)

    // then
    #expect(identical)
    #expect(!moved)
    #expect(!unknown)
    #expect(!unlaunchable)
    #expect(!changed)
  }
}

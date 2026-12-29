import Foundation
import Testing

@testable import somebody

extension ProcessTests.RegistryTests {
  @Test(arguments: [DeviceSource.fresh, .clone])
  func datedVanyaKeepsPrimaryAndRespectsCopies(source: DeviceSource) throws {
    // given
    let home = temporaryURL()
    defer { try? FileManager.default.removeItem(at: home) }
    let registry = try Registry(home: home)
    let vanya = ProfileSource.builtIn(.vanya)
    let now = try instant("2026-12-26T14:01:00Z")
    let tomorrow = now.addingTimeInterval(86_400)

    // when
    let file = try registry.profileForInstall(vanya, mode: .primary, now: now)
    let first = try Input(file)
    let again = try Input(registry.profileForInstall(vanya, mode: .primary, now: tomorrow))
    let copyFile = try registry.profileForInstall(vanya, mode: .copy(source), now: tomorrow)
    let copy = try Input(copyFile)
    let primaryAfterCopy = try registry.profileForInstall(vanya, mode: .primary, now: tomorrow)

    // then
    #expect(first.digest == file.digest)
    #expect(first.url == again.url)
    #expect(first.digest == again.digest)
    #expect(first.plan == again.plan)
    #expect(first.summary.anchor == "2026-12-27")
    #expect(copy.summary.anchor == "2026-12-28")
    #expect(copy.url != first.url)
    #expect(primaryAfterCopy.url == file.url)

    // when
    let edited = try Data(contentsOf: file.url) + Data([10])
    try edited.write(to: file.url)

    // then
    #expect(try ProfileFile(file.url).digest != first.digest)
    let error = try #require(throws: Problem.self) {
      try registry.profileForInstall(vanya, mode: .primary, now: tomorrow)
    }
    #expect(error.message.contains("somebody install vanya --new"))
    #expect(try Data(contentsOf: file.url) == edited)
  }

  @Test func copiesNeverReplacePrimary() throws {
    // given
    let home = temporaryURL()
    defer { try? FileManager.default.removeItem(at: home) }
    let registry = try Registry(home: home)
    let digest = "example"
    let primary = makeInstallation(digest: digest)
    let template = UUID()
    var copy = makeInstallation(digest: digest)
    copy.templateUDID = template

    // when
    try registry.save(primary, new: false)
    try registry.save(copy, new: true)
    let savedCopy = try JSON.read(
      Installation.self,
      at: home.appending(path: "copy-\(copy.device.id).json")
    )

    // then
    #expect(try registry.primary(digest)?.binding == primary.binding)
    #expect(try registry.primary("other") == nil)
    #expect(savedCopy.templateUDID == template)
  }
}

// MARK: - Fixtures

extension ProcessTests.RegistryTests {
  private func makeInstallation(digest: String) -> Installation {
    let binding = InstallationBinding(udid: UUID(), token: UUID(), digest: digest)
    let device = Device(udid: binding.udid, name: "Name", runtime: "test", iOS: "26.5")
    return Installation(binding: binding, device: device)
  }
}

extension ProcessTests.RegistryTests {
  @Test func readsLegacyPrimaryWithoutRegeneratingIt() throws {
    // given
    let home = temporaryURL()
    defer { try? FileManager.default.removeItem(at: home) }
    let registry = try Registry(home: home)
    let id = UUID()
    let file = home.appending(path: "vanya-\(id.uuidString).json")
    let data = try Data(contentsOf: referenceProfile("persona"))
    let digest = Resources.digest(data)
    let pointer = home.appending(path: "vanya-primary.json")
    let saved = Data(#"{"file":"\#(id.uuidString)","digest":"\#(digest)"}"#.utf8)
    try data.write(to: file)
    try saved.write(to: pointer)

    // when
    let source = ProfileSource("vanya")
    let existing = try registry.existingProfile(for: source)
    let install = try registry.profileForInstall(source, mode: .primary, now: Date())

    // then
    #expect(existing?.url == file)
    #expect(install.url == file)
    #expect(install.digest == digest)
    #expect(try Data(contentsOf: pointer) == saved)
    #expect(try Data(contentsOf: file) == data)
  }

  @Test func explicitPathsAndValidationStayFileBased() throws {
    // given
    let path = URL(fileURLWithPath: "./vanya").standardizedFileURL

    // when
    let validation = try Command(["validate", "vanya"])
    let deletion = try Command(["delete", "./vanya"])
    let installation = try Command(["install", "./vanya"])

    // then
    #expect(validation == .validate(path))
    #expect(deletion == .delete(.profile(.file(path)), skipConfirmation: false))
    #expect(installation == .install(.file(path), .primary))
  }

  @Test func newAndCloneSelectDifferentCopySources() throws {
    // given
    let source = ProfileSource.builtIn(.vanya)

    // when
    let fresh = try Command(["install", "vanya", "--new"])
    let clone = try Command(["install", "vanya", "--clone", "--json"])

    // then
    #expect(fresh == .install(source, .copy(.fresh)))
    #expect(clone == .install(source, .copy(.clone)))
  }

  @Test(arguments: [
    ["install", "vanya", "--new"],
    ["install", "vanya", "--recreate"],
    ["validate", "vanya"],
    ["delete", "vanya"],
  ])
  func rejectsCloneOnIncompatibleCommands(_ command: [String]) {
    // given
    let arguments = command + ["--clone"]

    // when
    let failure = #expect(throws: Problem.self) {
      try Command(arguments)
    }

    // then
    #expect(failure?.message == CLI.help)
  }
}

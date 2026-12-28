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
}

// MARK: - Fixtures

extension RegistryTests {
  private func makeInstallation(digest: String) -> Installation {
    let binding = InstallationBinding(udid: UUID(), token: UUID(), digest: digest)
    let device = Device(udid: binding.udid, name: "Name", runtime: "test", iOS: "26.5")
    return Installation(binding: binding, device: device)
  }
}

import Foundation
import Testing

@testable import somebody

struct DeletionTests {
  @Test func confirmationIsExplicitAndSpecificToDelete() throws {
    // given
    let arguments = ["delete", "vanya"]

    // when
    let interactive = try Command(arguments)
    let confirmed = try Command(arguments + ["--yes", "--json"])

    // then
    #expect(interactive == .delete(.builtIn(.vanya), skipConfirmation: false))
    #expect(confirmed == .delete(.builtIn(.vanya), skipConfirmation: true))
    #expect(throws: Problem.self) { try Command(["install", "vanya", "--yes"]) }
    #expect(throws: Problem.self) { try Command(arguments + ["--new"]) }
    #expect(throws: Problem.self) { try Command(arguments + ["--recreate"]) }
    #expect(throws: Problem.self) { try Command(arguments + ["--yes", "--yes"]) }
  }

  @Test func missingPrimaryDoesNotCreateVanyaOrAskForConfirmation() async throws {
    // given
    let home = temporaryURL()
    defer { try? FileManager.default.removeItem(at: home) }
    let registry = try Registry(home: home)

    // when
    let file = try registry.existingProfile(for: .builtIn(.vanya))
    let result = try await registry.deletePrimary(for: .builtIn(.vanya)) { _ in
      Issue.record("An absent device needs no confirmation")
    }

    // then
    #expect(file == nil)
    #expect(result.status == .absent)
    #expect(result.device == nil)
    #expect(
      !FileManager.default.fileExists(atPath: home.appending(path: "vanya-primary.json").path)
    )
  }

  @Test func deletionRejectsAnUnrelatedOrRenamedPhone() throws {
    // given
    let binding = InstallationBinding(udid: UUID(), token: UUID(), digest: "abc")
    let name = "Somebody · Test · " + binding.token.uuidString.prefix(6)
    let device = Device(udid: binding.udid, name: name, runtime: "test", iOS: "26.5")
    let installation = Installation(binding: binding, device: device, initialized: true)

    // when
    var renamed = device
    renamed.name = "Personal phone"
    let other = Device(udid: UUID(), name: name, runtime: "test", iOS: "26.5")

    // then
    #expect(throws: Never.self) { try installation.checkDeletionTarget(device) }
    #expect(throws: Problem.self) { try installation.checkDeletionTarget(renamed) }
    #expect(throws: Problem.self) { try installation.checkDeletionTarget(other) }
  }
}

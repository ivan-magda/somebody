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
    #expect(interactive == .delete(.profile(.builtIn(.vanya)), skipConfirmation: false))
    #expect(confirmed == .delete(.profile(.builtIn(.vanya)), skipConfirmation: true))
    #expect(throws: Problem.self) { try Command(["install", "vanya", "--yes"]) }
    #expect(throws: Problem.self) { try Command(arguments + ["--new"]) }
    #expect(throws: Problem.self) { try Command(arguments + ["--recreate"]) }
    #expect(throws: Problem.self) { try Command(arguments + ["--yes", "--yes"]) }
  }

  @Test func exactDeletionRequiresAnExplicitUDIDAndConfirmation() throws {
    // given
    let id = UUID()
    let arguments = ["delete", "--udid", id.uuidString]

    // when
    let interactive = try Command(arguments)
    let confirmed = try Command(arguments + ["--yes", "--json"])

    // then
    #expect(interactive == .delete(.device(id), skipConfirmation: false))
    #expect(confirmed == .delete(.device(id), skipConfirmation: true))
    #expect(throws: Problem.self) { try Command(["delete", "--udid", "vanya"]) }
    #expect(throws: Problem.self) { try Command(["delete", id.uuidString, "--udid"]) }
    #expect(throws: Problem.self) { try Command(arguments + ["--yes", "--yes"]) }
  }

  @Test func previewNeverAuthorizesDeletion() throws {
    // given
    let id = UUID()
    let args = ["delete", "--udid", id.uuidString, "--dry-run", "--json"]

    // when
    let exact = try Command(args)
    let primary = try Command(["delete", "vanya", "--dry-run"])

    // then
    #expect(exact == .previewDeletion(.device(id)))
    #expect(primary == .previewDeletion(.profile(.builtIn(.vanya))))
    #expect(throws: Problem.self) { try Command(args + ["--yes"]) }
    #expect(throws: Problem.self) { try Command(args + ["--dry-run"]) }
    #expect(throws: Problem.self) { try Command(["delete", "vanya", "--yes", "--dry-run"]) }
  }

  @Test func previewOfCopyRequiresMatchingInventoryAndDefersReceiptCheck() throws {
    // given
    let copy = makeInstallation()
    let entry = RegistryEntry(installation: copy, isCopy: true)
    var renamed = copy.device
    renamed.name = "Other"
    let home = temporaryURL()

    // when
    let result = try DeletionPreview(entry: entry, current: copy.device, home: home)

    // then
    #expect(result.removal.kind == "copy")
    #expect(result.removal.udid == copy.device.udid)
    #expect(!result.ownershipVerified)
    #expect(throws: Problem.self) {
      try DeletionPreview(entry: entry, current: renamed, home: home)
    }
  }

  @Test func missingPrimaryDoesNotCreateVanyaOrAskForConfirmation() async throws {
    // given
    let home = temporaryURL()
    defer { try? FileManager.default.removeItem(at: home) }
    let registry = try Registry(home: home)

    // when
    let file = try registry.existingProfile(for: .builtIn(.vanya))
    let result = try await registry.delete(for: .profile(.builtIn(.vanya))) { _ in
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

  @Test func deletingDuringFirstInstallCannotReportAnAbsentPrimary() async throws {
    // given
    let home = temporaryURL()
    defer { try? FileManager.default.removeItem(at: home) }
    let registry = try Registry(home: home)
    let file = try ProfileFile(referenceProfile("dataset"))
    let lock = try registry.lock(file.digest)
    defer { lock.unlock() }

    // when
    let failure = await #expect(throws: Problem.self) {
      try await registry.delete(for: .profile(.file(file.url))) { _ in
        Issue.record("A busy profile must not reach confirmation")
      }
    }

    // then
    #expect(failure?.message.contains("already running") == true)
  }

  @Test func forgettingACopyKeepsThePrimaryForTheSameProfile() throws {
    // given
    let home = temporaryURL()
    defer { try? FileManager.default.removeItem(at: home) }
    let registry = try Registry(home: home)
    let primary = makeInstallation()
    let copy = makeInstallation()
    try registry.save(primary, new: false)
    try registry.save(copy, new: true)

    // when
    let entry = try registry.entry(for: copy.device.udid)
    try registry.forget(entry)

    // then
    #expect(entry.isCopy)
    #expect(entry.installation.binding == copy.binding)
    #expect(try registry.primary(primary.binding.digest)?.binding == primary.binding)
    #expect(throws: Problem.self) {
      try registry.entry(for: copy.device.udid)
    }
  }

  @Test func listingSeparatesClonesAndUnfinishedPhonesWithoutExposingTheTemplate() throws {
    // given
    let home = temporaryURL()
    defer { try? FileManager.default.removeItem(at: home) }
    let registry = try Registry(home: home)
    let primary = makeInstallation()
    var clone = makeInstallation()
    clone.templateUDID = UUID()
    var incomplete = makeInstallation()
    incomplete.initialized = false
    try registry.save(primary, new: false)
    try registry.save(clone, new: true)
    try registry.save(incomplete, new: true)
    try JSON.write("other data", to: home.appending(path: "vanya-primary.json"))

    // when
    let listing = try DeviceList(home: home)

    // then
    #expect(listing.devices.count == 3)
    let registered = listing.devices.first { $0.kind == "primary" }
    let copy = listing.devices.first { $0.kind == "clone" }
    let pending = listing.devices.first { $0.kind == "copy" }
    #expect(registered?.removal?.udid == primary.device.udid)
    #expect(copy?.removal?.udid == clone.device.udid)
    #expect(pending?.device.udid == incomplete.device.udid)
    #expect(pending?.removal == nil)
  }

  @Test func staleDeletionCannotForgetAReplacementPrimary() throws {
    // given
    let home = temporaryURL()
    defer { try? FileManager.default.removeItem(at: home) }
    let registry = try Registry(home: home)
    let original = makeInstallation()
    let replacement = makeInstallation()
    try registry.save(original, new: false)
    let entry = try registry.entry(for: original.device.udid)

    // when
    try registry.save(replacement, new: false)

    // then
    #expect(!entry.isCopy)
    #expect(throws: Problem.self) { try registry.forget(entry) }
    #expect(throws: Problem.self) {
      try registry.entry(for: original.device.udid)
    }
    #expect(try registry.primary(original.binding.digest)?.binding == replacement.binding)
  }

  @Test func deletionRejectsAnUnrelatedOrRenamedPhone() throws {
    // given
    let installation = makeInstallation()
    let device = installation.device

    // when
    var renamed = device
    renamed.name = "Personal phone"
    let other = Device(udid: UUID(), name: device.name, runtime: "test", iOS: "26.5")

    // then
    #expect(throws: Never.self) { try installation.checkDeletionTarget(device) }
    #expect(throws: Problem.self) { try installation.checkDeletionTarget(renamed) }
    #expect(throws: Problem.self) { try installation.checkDeletionTarget(other) }
  }
}

// MARK: - Fixtures

extension DeletionTests {
  private func makeInstallation() -> Installation {
    let digest = String(repeating: "abcd", count: 16)
    let binding = InstallationBinding(udid: UUID(), token: UUID(), digest: digest)
    let name = "Somebody · Test · " + binding.token.uuidString.prefix(6)
    let device = Device(udid: binding.udid, name: name, runtime: "test", iOS: "26.5")
    return Installation(binding: binding, device: device, initialized: true)
  }
}

import Foundation
import Testing

@testable import somebody

struct ReportTests {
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

  @Test(arguments: [
    (Outcome.failed, InstallMode.copy, "--new"),
    (.partial, .copy, "--new"),
    (.failed, .recreate, "--recreate"),
  ])
  func fileRetryPreservesInstallMode(status: Outcome, mode: InstallMode, flag: String) throws {
    // given
    let saved = try savedProfile("dataset")
    defer { try? FileManager.default.removeItem(at: saved.url) }
    var report = try Report(Input(saved.url))
    report.status = status

    // when
    report.finish(since: .now, recovery: mode)

    // then
    #expect(report.nextStep.hasSuffix("\(saved.command) \(flag)"))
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

  @Test func failedVanyaReplacementCanRetryTheSameCommand() throws {
    // given
    let saved = try savedProfile("persona")
    defer { try? FileManager.default.removeItem(at: saved.url) }
    var report = try Report(Input(saved.url))

    // when
    report.finish(since: .now, recovery: .primary, builtIn: .vanya)

    // then
    #expect(report.nextStep.hasSuffix("somebody install vanya"))

    // when
    report.finish(since: .now, recovery: .copy, builtIn: .vanya)

    // then
    #expect(report.nextStep.hasSuffix("\(saved.command) --new"))
  }
}

// MARK: - Fixtures

extension ReportTests {
  private func savedProfile(_ example: String) throws -> (url: URL, command: String) {
    let prefix = temporaryURL().path(percentEncoded: false)
    let url = URL(filePath: prefix + " Ivan's profile.json")
    try FileManager.default.copyItem(at: referenceProfile(example), to: url)

    let command = #"somebody install '\#(prefix) Ivan'\''s profile.json'"#
    return (url, command)
  }
}

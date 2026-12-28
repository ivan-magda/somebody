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
}

extension ReportTests {
  @Test func failedVanyaReplacementCanRetryTheSameCommand() throws {
    // given
    let home = temporaryURL()
    defer { try? FileManager.default.removeItem(at: home) }
    let registry = try Registry(home: home)
    let file = try registry.profileForInstall(
      .builtIn(.vanya),
      mode: .primary,
      now: instant("2026-09-20T12:00:00Z")
    )
    var report = try Report(Input(file))

    // when
    report.finish(since: .now, recovery: .primary, builtIn: .vanya)

    // then
    #expect(report.nextStep.hasSuffix("somebody install vanya"))

    // when
    report.finish(since: .now, recovery: .copy, builtIn: .vanya)

    // then
    #expect(report.nextStep.contains(file.url.path))
    #expect(report.nextStep.hasSuffix(" --new"))
  }
}

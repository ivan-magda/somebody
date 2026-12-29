import Foundation
import Testing

@testable import somebody

struct LastRunTests {
  @Test func unfinishedCheckReplacesPriorSuccessWithoutChangingTheReceipt() throws {
    // given
    let home = temporaryURL()
    try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: home) }

    let file = LastRun.file(in: home)
    let previous = Handoff(documents: home, run: UUID())
    let current = Handoff(documents: home, run: UUID())
    try Data("original".utf8).write(to: previous.receipt)
    var report = try Report(Input(referenceProfile("dataset")))
    report.status = .ready
    report.saveCheck(previous, isCopy: false, finished: true)
    try #require(try JSON.read(LastRun.self, at: file).outcome == .ready)

    // when
    report.saveCheck(current, isCopy: false, finished: false)
    let attempt = try JSON.read(LastRun.self, at: file)

    // then
    #expect(attempt.runID == current.run)
    #expect(attempt.outcome == nil)
    #expect(attempt.stores.isEmpty)
    #expect(try Data(contentsOf: current.receipt) == Data("original".utf8))
  }

  @Test func savedResultOmitsUnrequestedStoresAndDiagnosticDetails() throws {
    // given
    var snapshot = Snapshot(plan: singleContactPlan)
    snapshot.stores["contacts"]?.status = .denied
    snapshot.stores["contacts"]?.errors = ["Private path on Mac"]

    // when
    let result = LastRun(
      runID: UUID(),
      profileName: "Amy",
      isCopy: true,
      outcome: snapshot.outcome,
      reports: snapshot.stores
    )
    let data = try JSON.encode(result)

    // then
    #expect(result.stores.count == 1)
    #expect(result.stores["contacts"]?.status == .denied)
    let contents = try #require(String(data: data, encoding: .utf8))
    #expect(!contents.contains("Private path on Mac"))
  }

  @Test func displayFailureDoesNotInvalidateVerifiedRecords() throws {
    // given
    let handoff = Handoff(documents: temporaryURL(), run: UUID())
    var report = try Report(Input(referenceProfile("dataset")))
    report.status = .ready

    // when
    report.saveCheck(handoff, isCopy: false, finished: false)
    report.saveCheck(handoff, isCopy: false, finished: true)

    // then
    #expect(report.status == .ready)
    #expect(report.warnings.count == 1)
  }
}

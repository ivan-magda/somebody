import Foundation
import Testing

@testable import somebody

struct ReceiptTests {
  private let plan = Plan(
    id: "one",
    name: "One",
    kind: .dataset,
    anchor: "2026-09-08",
    timeZone: "UTC",
    locale: "en",
    seed: 1,
    contacts: [Person(id: "lou", givenName: "Lou")],
    events: [],
    reminders: [],
    media: []
  )

  @Test func onlyFullyCheckedInstallSucceeds() {
    // given
    var snapshot = Snapshot(plan: plan)
    snapshot.done = true

    // when
    snapshot.stores["contacts"]?.status = .denied
    // then
    #expect(snapshot.outcome == .failed)

    // when
    snapshot.stores["contacts"]?.attempted = true
    // then
    #expect(snapshot.outcome == .partial)

    // when
    snapshot.stores["contacts"]?.status = .verified
    // then
    #expect(snapshot.outcome == .partial)

    // when
    snapshot.stores["contacts"]?.confirmed = 1
    // then
    #expect(snapshot.outcome == .ready)

    // when
    snapshot.done = false
    // then
    #expect(snapshot.outcome == .partial)
  }

  @Test func missingAndExtraAreNotSuccess() {
    // given
    var report = StoreReport(expected: 1, status: .verifying, attempted: true)

    // when
    report.check(
      expectedIDs: ["lou"],
      saved: SavedRecords(ids: ["extra": "123"]),
      differences: [:],
      pending: true
    )

    // then
    #expect(report.status == .uncertain)
    #expect(report.errors.contains { $0.hasPrefix("extra:") })
    #expect(report.confirmed == 0)
  }

  @Test func twoRecordsMustReferToDistinctSystemObjects() {
    // given
    var report = StoreReport(expected: 2, status: .verifying, attempted: true)

    // when
    report.check(
      expectedIDs: ["a", "b"],
      saved: SavedRecords(ids: ["a": "1", "b": "1"]),
      differences: [:],
      pending: false
    )

    // then
    #expect(report.status == .changed)
    #expect(report.confirmed == 0)
  }

  @Test func changedFieldsReduceVerifiedCount() {
    // given
    var report = StoreReport(expected: 2, status: .verifying, attempted: true)

    // when
    report.check(
      expectedIDs: ["a", "b"],
      saved: SavedRecords(ids: ["a": "1", "b": "2"]),
      differences: ["a": ["favorite changed"]],
      pending: false
    )

    // then
    #expect(report.status == .changed)
    #expect(report.confirmed == 1)
    #expect(report.errors == ["a: favorite changed"])
  }

  @Test func mismatchedReceiptCannotAuthorizeWrites() {
    // given
    let current = InstallationBinding(udid: UUID(), token: UUID(), digest: "abc")
    let clone = InstallationBinding(udid: UUID(), token: current.token, digest: current.digest)
    let receipt = Receipt(binding: current)

    // then
    #expect(throws: Problem.self) { try receipt.checked(clone) }
  }

  @Test(arguments: [(nil, 480), ("bad", 480), ("0", 1), ("71", 71), ("3601", 3600)])
  func permissionLimitTravelsWithTheRequest(setting: String?, expectedSeconds: Int) throws {
    // given
    let binding = InstallationBinding(udid: UUID(), token: UUID(), digest: "abc")
    let request = Request(binding: binding, plan: plan, permissionTimeout: setting)

    // when
    let decoded = try JSON.decode(Request.self, from: JSON.encode(request))

    // then
    #expect(decoded.permissionSeconds == expectedSeconds)
  }

  @Test func accessMustReturnDuringTheCurrentRequest() throws {
    // given
    let files = FileManager.default
    let handoff = Handoff(documents: files.temporaryDirectory, run: UUID())
    try files.createDirectory(at: handoff.folder, withIntermediateDirectories: false)
    defer { try? files.removeItem(at: handoff.folder) }
    try Data().write(to: handoff.request)

    // then
    #expect(throws: Problem.self) { try handoff.requireActive(before: nil, store: .photos) }

    // when
    let requestLock = try FileLock(at: handoff.request)
    defer { withExtendedLifetime(requestLock) {} }

    // then
    #expect(throws: Never.self) { try handoff.requireActive(before: nil, store: .photos) }
    #expect(throws: Never.self) {
      try handoff.requireActive(before: .now + .seconds(10), store: .contacts)
    }
    #expect(throws: Problem.self) { try handoff.requireActive(before: .now, store: .reminders) }

    // when
    try files.removeItem(at: handoff.request)

    // then
    #expect(throws: Problem.self) { try handoff.requireActive(before: nil, store: .photos) }
  }

  @Test func lockCannotBeTakenUntilReleased() throws {
    // given
    let url = temporaryURL()
    defer { try? FileManager.default.removeItem(at: url) }
    var lock: FileLock? = try FileLock(at: url)

    // then
    withExtendedLifetime(lock) {
      _ = #expect(throws: Problem.self) { try FileLock(at: url) }
    }

    // when
    lock = nil

    // then
    #expect(throws: Never.self) { try FileLock(at: url) }
  }
}

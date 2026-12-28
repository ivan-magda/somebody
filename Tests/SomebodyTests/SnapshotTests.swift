import Foundation
import Testing

@testable import somebody

struct SnapshotTests {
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
}

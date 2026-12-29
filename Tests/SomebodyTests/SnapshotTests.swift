import Foundation
import Testing

@testable import somebody

struct SnapshotTests {
  @Test func onlyFullyCheckedInstallSucceeds() {
    // given
    var snapshot = Snapshot(plan: singleContactPlan)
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

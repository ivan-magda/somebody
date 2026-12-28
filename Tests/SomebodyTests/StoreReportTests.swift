import Foundation
import Testing

@testable import somebody

struct StoreReportTests {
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
}

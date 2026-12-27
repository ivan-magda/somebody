import Foundation
import Testing
@testable import somebody

struct ReceiptTests {
    private let plan = Plan(
        id: "one", name: "One", kind: .dataset, anchor: "2026-09-08", timeZone: "UTC", locale: "en", seed: 1,
        contacts: [Person(id: "lou", givenName: "Lou")], events: [], reminders: [], media: []
    )

    @Test func onlyFullyCheckedInstallSucceeds() {
        var snapshot = Snapshot(plan: plan)
        snapshot.stores["contacts"]?.status = .denied
        snapshot.done = true
        #expect(snapshot.outcome == .failed)
        snapshot.stores["contacts"]?.attempted = true
        #expect(snapshot.outcome == .partial)
        snapshot.stores["contacts"]?.status = .verified
        #expect(snapshot.outcome == .partial)
        snapshot.stores["contacts"]?.confirmed = 1
        #expect(snapshot.outcome == .ready)
        snapshot.done = false
        #expect(snapshot.outcome == .partial)
    }

    @Test func missingAndExtraAreNotSuccess() {
        var report = StoreReport(expected: 1, status: .verifying, attempted: true)
        report.check(expectedIDs: ["lou"], saved: Saved(ids: ["extra": "123"]), differences: [:], pending: true)
        #expect(report.status == .uncertain)
        #expect(report.errors.contains { $0.hasPrefix("extra:") })
        #expect(report.confirmed == 0)
    }

    @Test func twoRecordsMustReferToDistinctSystemObjects() {
        var report = StoreReport(expected: 2, status: .verifying, attempted: true)
        report.check(expectedIDs: ["a", "b"], saved: Saved(ids: ["a": "1", "b": "1"]), differences: [:], pending: false)
        #expect(report.status == .changed)
        #expect(report.confirmed == 0)
    }

    @Test func changedFieldsReduceVerifiedCount() {
        var report = StoreReport(expected: 2, status: .verifying, attempted: true)
        report.check(expectedIDs: ["a", "b"], saved: Saved(ids: ["a": "1", "b": "2"]),
                     differences: ["a": ["favorite changed"]], pending: false)
        #expect(report.status == .changed)
        #expect(report.confirmed == 1)
        #expect(report.errors == ["a: favorite changed"])
    }

    @Test func mismatchedReceiptCannotAuthorizeWrites() {
        let current = Binding(udid: UUID(), token: UUID(), digest: "abc")
        let clone = Binding(udid: UUID(), token: current.token, digest: current.digest)
        let receipt = Receipt(binding: current)
        #expect(throws: Problem.self) { try receipt.checked(clone) }
    }

    @Test func lockCannotBeTakenUntilReleased() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        do {
            let lock = try FileLock(at: url)
            _ = withExtendedLifetime(lock) {
                #expect(throws: Problem.self) { try FileLock(at: url) }
            }
        }
        _ = try FileLock(at: url)
    }
}

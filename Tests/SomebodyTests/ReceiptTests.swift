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

    @Test func permissionLimitTravelsWithTheRequest() throws {
        let binding = Binding(udid: UUID(), token: UUID(), digest: "abc")
        let cases: [(String?, Int)] = [(nil, 480), ("bad", 480), ("0", 1), ("71", 71), ("3601", 3600)]
        for (setting, expected) in cases {
            let request = Request(binding: binding, plan: plan, permissionTimeout: setting)
            let decoded = try JSON.decode(Request.self, from: JSON.encode(request))
            #expect(decoded.permissionSeconds == expected)
        }
    }

    @Test func accessMustReturnDuringTheCurrentRequest() throws {
        let files = FileManager.default
        let handoff = Handoff(documents: files.temporaryDirectory, run: UUID())
        try files.createDirectory(at: handoff.folder, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: handoff.folder) }
        try Data().write(to: handoff.request)
        #expect(throws: Problem.self) { try handoff.requireActive(before: nil, store: .photos) }
        let host = try FileLock(at: handoff.request)
        defer { withExtendedLifetime(host) {} }
        try handoff.requireActive(before: nil, store: .photos)
        try handoff.requireActive(before: .now + .seconds(10), store: .contacts)
        #expect(throws: Problem.self) { try handoff.requireActive(before: .now, store: .reminders) }
        try files.removeItem(at: handoff.request)
        #expect(throws: Problem.self) { try handoff.requireActive(before: nil, store: .photos) }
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

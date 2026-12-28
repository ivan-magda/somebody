import Foundation
import Testing
@testable import somebody

struct RegistryTests {
    @Test func datedVanyaKeepsPrimaryAndRespectsCopies() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: home) }
        let registry = try Registry(home: home)
        let now = try Date("2026-12-26T14:01:00Z", strategy: .iso8601)
        let tomorrow = now.addingTimeInterval(86_400)
        let file = try registry.vanya(new: false, now: now)
        let first = try Input(file)
        let again = try Input(registry.vanya(new: false, now: tomorrow))
        let copy = try Input(registry.vanya(new: true, now: tomorrow))
        #expect(first.url == again.url)
        #expect(first.digest == again.digest)
        #expect(first.plan == again.plan)
        #expect(first.summary.anchor == "2026-12-27")
        #expect(copy.summary.anchor == "2026-12-28")
        #expect(copy.url != first.url)
        #expect(try registry.vanya(new: false, now: tomorrow) == file)

        let edited = try Data(contentsOf: file) + Data([10])
        try edited.write(to: file)
        #expect(try Input(file).digest != first.digest)
        #expect(throws: Problem.self) { try registry.vanya(new: false, now: tomorrow) }
        #expect(try Data(contentsOf: file) == edited)
    }

    @Test func copiesNeverReplacePrimary() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: home) }
        let registry = try Registry(home: home)
        let digest = "example"
        func next() -> Installation {
            let binding = Binding(udid: UUID(), token: UUID(), digest: digest)
            let device = Device(udid: binding.udid, name: "Name", runtime: "test", iOS: "26.5")
            return Installation(binding: binding, device: device)
        }
        let primary = next()
        try registry.save(primary, new: false)
        try registry.save(next(), new: true)
        #expect(try registry.primary(digest)?.binding == primary.binding)
        #expect(try registry.primary("other") == nil)
    }

    @Test func selectsOnlyAvailableArmIPhones() {
        func supported(_ version: String, _ family: String, _ available: Bool = true, _ arch: String = "arm64") -> Bool {
            Runtime(
                identifier: "com.apple.CoreSimulator.SimRuntime.iOS-\(version)", version: version,
                isAvailable: available, supportedDeviceTypes: [.init(productFamily: family, identifier: "sample")],
                supportedArchitectures: [arch]
            ).supported
        }
        #expect(supported("26.5", "iPhone"))
        #expect(!supported("18.5", "iPhone"))
        #expect(!supported("26.5", "iPad"))
        #expect(!supported("26.5", "iPhone", false))
        #expect(!supported("26.5", "iPhone", true, "x86_64"))
    }
}

extension RegistryTests {
    @Test func cleanupIsScopedToAbandonedStagingDirectories() throws {
        let files = FileManager.default
        let home = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try files.createDirectory(at: home, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: home) }
        let first = Handoff(documents: home, run: UUID())
        let second = Handoff(documents: home, run: UUID())
        let unrelated = home.appendingPathComponent(UUID().uuidString)
        try Data("untouched".utf8).write(to: unrelated)
        try Data("receipt".utf8).write(to: first.receipt)
        try first.prepare()
        try Data("movie".utf8).write(to: first.folder.appendingPathComponent("left.mov"))
        try second.prepare()
        #expect(!files.fileExists(atPath: first.folder.path))
        #expect(files.fileExists(atPath: second.folder.path))
        #expect(try Data(contentsOf: first.receipt) == Data("receipt".utf8))
        #expect(try Data(contentsOf: unrelated) == Data("untouched".utf8))
    }

    @Test func retryDoesNotRedirectFailedCopiesToPrimary() throws {
        let source = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appending(path: "skills/somebody/references/dataset.json")
        var report = try Report(Input(source))
        report.finish(since: .now, recovery: .copy)
        #expect(report.nextStep.hasSuffix(" --new"))
        report.status = .partial
        report.finish(since: .now, recovery: .copy)
        #expect(report.nextStep.hasSuffix(" --new"))
        report.status = .failed
        report.finish(since: .now, recovery: .recreate)
        #expect(report.nextStep.hasSuffix(" --recreate"))
    }
}

extension RegistryTests {
    @Test func missingRuntimeDoesNotDecideWhetherAnIPhoneExists() throws {
        let device = Device(udid: UUID(), name: "Somebody", runtime: "old", iOS: "26.5")
        let unavailable = Data("""
            {"devices":{"old":[{"udid":"\(device.id)","name":"Somebody","isAvailable":false}]}}
            """.utf8)
        let removed = Data(#"{"devices":{"new":[]}}"#.utf8)
        #expect(throws: Problem.self) {
            try Simulator.resolve(device, listing: unavailable, runtimes: [])
        }
        #expect(try Simulator.resolve(device, listing: removed, runtimes: []) == nil)
        #expect(throws: DecodingError.self) {
            try Simulator.resolve(device, listing: Data("{}".utf8), runtimes: [])
        }
    }
}

extension RegistryTests {
    @Test func restoredAccessCanOnlyBeRetriedOnPrimary() throws {
        let source = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appending(path: "skills/somebody/references/dataset.json")
        var report = try Report(Input(source))
        report.status = .partial
        report.stores["photos"]?.status = .denied
        report.stores["photos"]?.attempted = true
        report.finish(since: .now, recovery: .primary)
        #expect(report.nextStep.contains("Settings"))
        #expect(report.nextStep.contains("Photos"))
        report.finish(since: .now, recovery: .copy)
        #expect(report.nextStep.hasSuffix(" --new"))
        #expect(!report.nextStep.contains("Settings"))
    }
}

extension RegistryTests {
    @Test func stagedMediaMovesIntoOnlyTheNewRequest() throws {
        let files = FileManager.default
        let home = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let prepared = home.appendingPathComponent("prepared")
        try files.createDirectory(at: prepared, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: home) }
        let job = Handoff(documents: home, run: UUID())
        let original = Data("fixture".utf8)
        try original.write(to: prepared.appendingPathComponent("photo.jpg"))
        try job.prepare(staging: prepared)
        #expect(!files.fileExists(atPath: prepared.path))
        #expect(try Data(contentsOf: job.folder.appendingPathComponent("photo.jpg")) == original)
    }

    @Test func readySummaryNamesTheNextActionAndExplainsFirstImportOnly() throws {
        let source = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appending(path: "skills/somebody/references/dataset.json")
        var report = try Report(Input(source))
        report.device = Device(udid: UUID(), name: "Example", runtime: "test", iOS: "26.5")
        report.stores["photos"]?.confirmed = 2
        report.status = .ready
        report.finish(since: .now, recovery: .primary)
        #expect(report.description.contains("2 verified"))
        #expect(report.description.contains("Test clips: 1"))
        #expect(!report.description.contains("Bundled media"))
        #expect(report.description.contains("Select Example in Xcode"))
        #expect(!report.description.contains("CPU"))
        report.stagedMediaBytes = 100
        #expect(report.description.contains("CPU"))
    }
}

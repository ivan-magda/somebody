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

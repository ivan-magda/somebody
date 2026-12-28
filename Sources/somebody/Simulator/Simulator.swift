import Foundation

struct Runtime: Decodable {
    struct DeviceType: Decodable {
        let productFamily: String?
        let identifier: String
    }

    let identifier: String
    let version: String
    let isAvailable: Bool
    let supportedDeviceTypes: [DeviceType]?
    let supportedArchitectures: [String]?

    var iPhone: DeviceType? {
        supportedDeviceTypes?.first { $0.identifier.hasSuffix(".iPhone-17") }
            ?? supportedDeviceTypes?.first { $0.productFamily == "iPhone" }
    }

    var supported: Bool {
        identifier.hasPrefix("com.apple.CoreSimulator.SimRuntime.iOS-") &&
            isAvailable && version.compare("26.0", options: .numeric) != .orderedAscending &&
            supportedArchitectures?.contains("arm64") != false && iPhone != nil
    }
}

struct Device: Codable, Equatable {
    let udid: UUID
    var name: String
    let runtime: String
    let iOS: String

    var id: String { udid.uuidString }
    var label: String { "\(name) (\(id))" }
}

struct Simulator {
    private struct Runtimes: Decodable { let runtimes: [Runtime] }
    private struct Inventory: Decodable {
        struct Entry: Decodable {
            let name: String
            let udid: UUID
            let isAvailable: Bool
        }
        let devices: [String: [Entry]]
    }

    let helper: URL
    let bundleID: String
    let developer: URL
    let runtimes: [Runtime]

    static func preflight() async throws -> Simulator {
        let helper = Resources.root.appendingPathComponent("SomebodyHelper.app")
        guard let bundle = Bundle(url: helper), let id = bundle.bundleIdentifier,
              let executable = bundle.executableURL, FileManager.default.isExecutableFile(atPath: executable.path) else {
            throw Problem("Missing Simulator helper. Install the complete package with make install.")
        }
        let simctl = try await Tool.run("/usr/bin/xcrun", ["--find", "simctl"], timeout: 30)
        let developer = URL(filePath: simctl).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let listing = try await Tool.simctl(["list", "runtimes", "--json"], timeout: 45)
        let runtimes = try JSON.decode(Runtimes.self, from: Data(listing.utf8)).runtimes
            .filter(\.supported).sorted { $0.version.compare($1.version, options: .numeric) == .orderedDescending }
        guard !runtimes.isEmpty else {
            throw Problem("No available arm64 iPhone runtime (iOS 26 or later). Install one in Xcode Settings → Components.")
        }
        return Simulator(helper: helper, bundleID: id, developer: developer, runtimes: runtimes)
    }

    func create(named name: String) async throws -> Device {
        guard let runtime = runtimes.first, let phone = runtime.iPhone else {
            throw Problem("No compatible iPhone device type")
        }
        let value = try await Tool.simctl(["create", name, phone.identifier, runtime.identifier])
        guard let udid = UUID(uuidString: value) else { throw Problem("simctl create did not return a UDID") }
        return Device(udid: udid, name: name, runtime: runtime.identifier, iOS: runtime.version)
    }

    func existing(_ device: Device) async throws -> Device? {
        let listing = try await Tool.simctl(["list", "devices", "--json"])
        return try Self.resolve(device, listing: Data(listing.utf8), runtimes: runtimes)
    }

    static func resolve(_ device: Device, listing: Data, runtimes: [Runtime]) throws -> Device? {
        let inventory = try JSON.decode(Inventory.self, from: listing)
        guard let current = inventory.devices.values.joined().first(where: { $0.udid == device.udid }) else {
            return nil
        }
        guard runtimes.contains(where: { $0.identifier == device.runtime }) else {
            throw Problem("Restore the iOS \(device.iOS) runtime to check \(device.label).")
        }
        guard current.isAvailable, inventory.devices[device.runtime]?.contains(where: { $0.udid == device.udid }) == true else {
            throw Problem("\(device.label) is unavailable. Check iOS \(device.iOS) in Xcode.")
        }
        var result = device
        result.name = current.name
        return result
    }

    func boot(_ device: Device) async throws {
        // A fresh guest Mac can spend more than five minutes on migration.
        try await Tool.simctl(
            ["bootstatus", device.id, "-b"], timeout: 600,
            activity: CLI.interactive ? "Starting iOS…" : "\(device.name) · waiting for iOS to finish starting"
        )
    }

    func show(_ device: Device) async throws {
        let hub = developer.deletingLastPathComponent().appendingPathComponent("Applications/DeviceHub.app")
        if FileManager.default.fileExists(atPath: hub.path) {
            try await Tool.run("/usr/bin/open", ["-a", hub.path, "devices://device/open?id=\(device.id)"])
        } else {
            let simulator = developer.appendingPathComponent("Applications/Simulator.app")
            try await Tool.run("/usr/bin/open", ["-a", simulator.path, "--args", "-CurrentDeviceUDID", device.id])
        }
    }

    func installHelper(on device: Device) async throws {
        try await Tool.simctl(["install", device.id, helper.path])
    }

    func documents(on device: Device) async throws -> URL {
        let path = try await Tool.simctl(["get_app_container", device.id, bundleID, "data"])
        guard path.hasPrefix("/"), FileManager.default.fileExists(atPath: path) else {
            throw Problem("Cannot locate the helper container")
        }
        return URL(filePath: path).appendingPathComponent("Documents")
    }

    func grantInitialAccess(_ stores: [Store], on device: Device) async {
        // The helper checks the effective access even after a successful grant.
        // Never override a permission decision on an existing installation.
        for store in stores {
            do {
                try await Tool.simctl(["privacy", device.id, "grant", store.rawValue, bundleID], timeout: 20)
            } catch {
                CLI.progress("\(device.name) · Check the \(store.rawValue) prompt. \(error.localizedDescription)")
            }
        }
    }

    func start(_ run: UUID, on device: Device) async throws {
        try await Tool.simctl(["launch", "--terminate-running-process", device.id, bundleID, run.uuidString])
    }

    func stop(on device: Device) async {
        _ = try? await Tool.simctl(["terminate", device.id, bundleID], timeout: 15)
    }
}

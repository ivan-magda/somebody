import Foundation

struct Installation: Codable {
    let binding: Binding
    var device: Device
    var initialized = false
}

struct Input {
    let url: URL
    let digest: String
    let plan: Plan
    let summary: Summary

    init(_ url: URL) throws {
        let (profile, data) = try Profile.read(from: url)
        self.url = url
        digest = Resources.digest(data)
        plan = try Planner.expand(profile)
        summary = try Summary(plan, profile: profile)
    }
}

/// Host identity is content-based. Apple IDs remain in the helper's container.
/// Independent copies never change either the primary or Vanya's dated profile.
struct Registry {
    private let folder: URL
    private let files = FileManager.default

    init(home: URL) throws {
        folder = home
        try files.createDirectory(at: home, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }

    static var home: URL {
        if let directory = ProcessInfo.processInfo.environment["SOMEBODY_HOME"], directory.hasPrefix("/") {
            return URL(filePath: directory, directoryHint: .isDirectory)
        }
        return URL.applicationSupportDirectory.appendingPathComponent("Somebody")
    }

    func vanya(new: Bool, now: Date) throws -> URL {
        struct Primary: Codable {
            let file: UUID
            let digest: String
        }
        let lock = try FileLock(at: folder.appendingPathComponent("vanya.lock"))
        defer { withExtendedLifetime(lock) {} }
        let pointer = folder.appendingPathComponent("vanya-primary.json")
        func profileURL(_ id: UUID) -> URL {
            folder.appendingPathComponent("vanya-\(id.uuidString).json")
        }
        if !new && files.fileExists(atPath: pointer.path) {
            let previous = try JSON.read(Primary.self, at: pointer)
            let file = profileURL(previous.file)
            guard let input = try? Profile.read(from: file), Resources.digest(input.1) == previous.digest else {
                throw Problem("The saved Vanya profile at \(file.path) is missing or changed. Use install vanya --new.")
            }
            return file
        }

        let profile = try Vanya.profile(on: now)
        let data = try JSON.encode(profile, pretty: true)
        let entry = Primary(file: UUID(), digest: Resources.digest(data))
        let url = profileURL(entry.file)
        try data.write(to: url, options: .withoutOverwriting)
        if !new { try JSON.write(entry, to: pointer) }
        return url
    }

    func lock(_ digest: String) throws -> FileLock {
        try FileLock(at: folder.appendingPathComponent("\(digest).lock"))
    }

    func primary(_ digest: String) throws -> Installation? {
        let path = folder.appendingPathComponent("\(digest).json")
        guard files.fileExists(atPath: path.path) else { return nil }
        let record = try JSON.read(Installation.self, at: path)
        guard record.binding.digest == digest, record.device.udid == record.binding.udid else {
            throw Problem("Invalid installation binding. Use --new for a separate iPhone.")
        }
        return record
    }

    func save(_ installation: Installation, new: Bool) throws {
        let name = new ? "copy-\(installation.device.id)" : installation.binding.digest
        try JSON.write(installation, to: folder.appendingPathComponent("\(name).json"))
    }
}

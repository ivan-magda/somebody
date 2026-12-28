import Foundation

/// Invoke Xcode without a shell. Files keep a verbose bootstatus or a large
/// device inventory from blocking on the capacity of a pipe.
enum Tool {
    @discardableResult
    static func run(
        _ executable: String, _ arguments: [String], timeout: Int = 120, activity: String? = nil
    ) async throws -> String {
        let files = FileManager.default
        let folder = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try files.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? files.removeItem(at: folder) }
        func file(_ name: String) throws -> FileHandle {
            let url = folder.appendingPathComponent(name)
            try Data().write(to: url)
            return try FileHandle(forUpdating: url)
        }
        let output = try file("stdout")
        let errors = try file("stderr")
        defer { try? output.close(); try? errors.close() }
        let process = Process()
        process.executableURL = URL(filePath: executable)
        process.arguments = arguments
        process.standardOutput = output
        process.standardError = errors
        process.standardInput = FileHandle.nullDevice
        let label = arguments.prefix(2).joined(separator: " ")
        try Task.checkCancellation()
        try process.run()
        let start = ContinuousClock.now
        let deadline = start + .seconds(timeout)
        let interval = Duration.seconds(CLI.interactive ? 1 : 60)
        var nextUpdate = start + interval
        do {
            while process.isRunning {
                guard ContinuousClock.now < deadline else { throw Problem("\(label) timed out after \(timeout)s") }
                if let activity, ContinuousClock.now >= nextUpdate {
                    CLI.statusLine("\(Int(start.duration(to: .now).seconds))s · \(activity)")
                    nextUpdate = .now + interval
                }
                let delay = start.duration(to: .now) < .seconds(1) ? 20 : 200
                try await Task.sleep(for: .milliseconds(delay))
            }
        } catch {
            if process.isRunning {
                process.terminate()
                await Task { try? await Task.sleep(for: .milliseconds(300)) }.value
                if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            }
            throw error
        }

        func read(_ file: FileHandle) throws -> String {
            try file.seek(toOffset: 0)
            return String(decoding: try file.readToEnd() ?? Data(), as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard process.terminationStatus == 0 else {
            let detail = try read(errors)
            throw Problem(label, detail.isEmpty ? "exit \(process.terminationStatus)" : String(detail.prefix(1500)))
        }
        return try read(output)
    }

    @discardableResult
    static func simctl(
        _ arguments: [String], timeout: Int = 120, activity: String? = nil
    ) async throws -> String {
        try await run("/usr/bin/xcrun", ["simctl"] + arguments, timeout: timeout, activity: activity)
    }
}

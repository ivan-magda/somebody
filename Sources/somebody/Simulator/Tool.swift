import Foundation

/// Invoke Xcode without a shell. Files keep a verbose bootstatus or a large
/// device inventory from blocking on the capacity of a pipe.
enum Tool {
    @discardableResult
    static func run(_ executable: String, _ arguments: [String], timeout: Int = 120) async throws -> String {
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
        try process.run()
        let deadline = ContinuousClock.now + .seconds(timeout)
        do {
            while process.isRunning {
                guard ContinuousClock.now < deadline else { throw Problem("\(label) timed out after \(timeout)s") }
                try await Task.sleep(for: .milliseconds(40))
            }
        } catch {
            if process.isRunning {
                process.terminate()
                try? await Task.sleep(for: .milliseconds(300))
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
    static func simctl(_ arguments: [String], timeout: Int = 120) async throws -> String {
        try await run("/usr/bin/xcrun", ["simctl"] + arguments, timeout: timeout)
    }
}

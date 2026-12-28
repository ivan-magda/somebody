import Foundation

enum InstallMode {
    case primary, copy, recreate
}

struct Installer {
    let registry: Registry
    let input: Input
    let mode: InstallMode
    private let files = FileManager.default
    private let environment = ProcessInfo.processInfo.environment

    func run() async -> Report {
        let start = ContinuousClock.now
        var report = Report(input)
        var recovery: InstallMode = mode == .copy ? .copy : .primary
        do {
            let lock = try registry.lock(input.digest)
            defer { withExtendedLifetime(lock) {} }
            let total = input.summary.counts.values.reduce(0, +)
            let size = ByteCountFormatter.string(fromByteCount: Int64(input.plan.estimatedMediaBytes), countStyle: .file)
            let estimate = input.plan.media.isEmpty ? "" : " · about \(size) of media"
            CLI.progress("Preparing \(input.plan.name) · \(total) \(total == 1 ? "record" : "records")\(estimate)")
            let simulator = try await Simulator.preflight()
            let (target, created) = try await resolve(simulator, report: &report, recovery: &recovery)
            let automatic = !target.initialized && environment["SOMEBODY_PERMISSIONS"] != "prompt"
            // On a fresh phone, rendering is independent of iOS migration.
            // Repeats first consult the receipt so they never re-encode saved media.
            let staging = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let prewarm = created && !input.plan.media.isEmpty
            if prewarm {
                try files.createDirectory(at: staging, withIntermediateDirectories: false,
                                          attributes: [.posixPermissions: 0o700])
            }
            defer { if prewarm { try? files.removeItem(at: staging) } }
            let plan = input.plan
            async let rendered = prewarm ? MediaRenderer.stage(plan, in: staging) : 0
            let (handoff, receipt) = try await prepare(target, on: simulator, automatic: automatic)
            report.stagedMediaBytes = try await rendered
            report.observe(Snapshot(plan: input.plan, receipt: receipt))
            let access = InstallAccess(
                simulator: simulator, device: target.device, handoff: handoff,
                automatic: automatic
            )
            try await launch(access, receipt: receipt, staging: prewarm ? staging : nil, report: &report)
            do {
                try await simulator.show(target.device)
            } catch {
                report.warnings.append("Could not open the Simulator window: \(error.localizedDescription)")
            }
        } catch {
            report.errors.append(error is CancellationError ? "Installation cancelled." : error.localizedDescription)
        }
        report.finish(since: start, recovery: recovery)
        return report
    }

    private func resolve(
        _ simulator: Simulator, report: inout Report, recovery: inout InstallMode
    ) async throws -> (Installation, Bool) {
        if mode != .copy, var record = try registry.primary(input.digest) {
            report.device = record.device
            if let current = try await simulator.existing(record.device) {
                guard mode != .recreate else {
                    throw Problem("Primary iPhone still exists. Omit --recreate to recheck it.")
                }
                record.device = current
                report.device = current
                if record.initialized { report.status = .partial }
                return (record, false)
            }
            recovery = .recreate
            guard mode == .recreate else {
                throw Problem("\(record.device.label) is no longer in the Simulator inventory.")
            }
        } else if mode == .recreate {
            throw Problem("No previous primary for this file. Omit --recreate.")
        }

        let token = UUID()
        let name = "Somebody · \(input.plan.name) · \(token.uuidString.prefix(6))"
        CLI.statusLine("Creating a dedicated iPhone…")
        let device = try await simulator.create(named: name)
        report.device = device
        let binding = Binding(udid: device.udid, token: token, digest: input.digest)
        let installation = Installation(binding: binding, device: device)
        try registry.save(installation, new: mode == .copy)
        if mode == .recreate { recovery = .primary }
        return (installation, true)
    }

    private func prepare(_ target: Installation, on simulator: Simulator, automatic: Bool) async throws -> (Handoff, Receipt) {
        let device = target.device
        if CLI.interactive {
            CLI.progress("iPhone: \(device.name) · iOS \(device.iOS)")
            CLI.statusLine("Starting iOS…")
        } else {
            CLI.progress("\(device.label) · waiting for iOS \(device.iOS)")
        }
        try await simulator.boot(device)
        if target.initialized {
            // An earlier CLI may have died with its helper still writing.
            // Verify ownership before stopping or updating the app.
            try await checkOwnership(target, on: simulator)
            await simulator.stop(on: device)
        }
        try await simulator.installHelper(on: device)

        // Reinstallation can move the data container. Always resolve it again.
        let handoff = Handoff(documents: try await simulator.documents(on: device), run: UUID())
        if !target.initialized && !files.fileExists(atPath: handoff.receipt.path) {
            try JSON.encode(Receipt(binding: target.binding))
                .write(to: handoff.receipt, options: .withoutOverwriting)
        }
        let receipt = try JSON.read(Receipt.self, at: handoff.receipt).checked(target.binding)
        if !target.initialized {
            // Once launched, losing app data must never look like a blank installation.
            var initialized = target
            initialized.initialized = true
            try registry.save(initialized, new: mode == .copy)
            if automatic {
                await simulator.grantInitialAccess(input.plan.stores, on: device)
            }
        }
        return (handoff, receipt)
    }

    private func launch(
        _ access: InstallAccess, receipt: Receipt, staging: URL?, report: inout Report
    ) async throws {
        let (handoff, device, simulator) = (access.handoff, access.device, access.simulator)
        try handoff.prepare(staging: staging)
        defer { try? files.removeItem(at: handoff.folder) }
        if staging == nil && receipt.saved[Store.photos.rawValue] == nil {
            report.stagedMediaBytes = try await MediaRenderer.stage(input.plan, in: handoff.folder)
        }
        let request = Request(
            binding: receipt.binding, plan: input.plan, permissionTimeout: environment["SOMEBODY_PERMISSION_TIMEOUT"]
        )
        try JSON.write(request, to: handoff.request)
        let host = try FileLock(at: handoff.request)
        defer { withExtendedLifetime(host) {} }
        CLI.statusLine("Installing and verifying data on \(device.name)…")
        do {
            try await withTaskCancellationHandler {
                try Task.checkCancellation()
                try await simulator.start(handoff.run, on: device)
                try await withThrowingTaskGroup(of: Void.self) { group in
                    defer { group.cancelAll() }
                    try await wait(
                        handoff, on: device, permissionLimit: request.permissionSeconds, report: &report
                    ) { photo in
                        group.addTask { await access.respond(toPhotos: photo, limit: request.permissionSeconds) }
                    }
                }
            } onCancel: {
                // Invalidate the request before waiting for XCTest to exit.
                try? FileManager.default.removeItem(at: handoff.request)
            }
            if report.status == .ready { await simulator.stop(on: device) }
        } catch {
            await Task { await simulator.stop(on: device) }.value
            if let last = try? JSON.read(Snapshot.self, at: handoff.progress) {
                report.observe(last)
            }
            if let final = try? JSON.read(Receipt.self, at: handoff.receipt), final.saved.isEmpty {
                report.status = .failed
            } else {
                report.status = .partial
            }
            throw error
        }
    }

    private func checkOwnership(_ installation: Installation, on simulator: Simulator) async throws {
        do {
            let folder = try await simulator.documents(on: installation.device)
            let file = folder.appendingPathComponent("Somebody.json")
            _ = try JSON.read(Receipt.self, at: file).checked(installation.binding)
        } catch {
            throw Problem("Cannot verify this iPhone’s receipt. No records were added. Use --new. \(error.localizedDescription)")
        }
    }

    private func wait(
        _ handoff: Handoff, on device: Device, permissionLimit: Int, report: inout Report,
        onPrompt: (Bool) -> Void
    ) async throws {
        // On a freshly migrated iOS 26.5 phone the Photos request can take
        // several minutes just to display. The deadline must include that wait.
        var last = ContinuousClock.now
        var message = ""
        var waitingForPermission = false
        let interval = Duration.seconds(CLI.interactive ? 1 : 60)
        var nextUpdate = last + interval
        defer { if waitingForPermission { report.permissionSeconds += last.duration(to: .now).seconds } }
        while true {
            let failure = handoff.folder.appendingPathComponent("error.json")
            if files.fileExists(atPath: failure.path) {
                throw Problem(try JSON.read(String.self, at: failure))
            }
            if files.fileExists(atPath: handoff.progress.path) {
                let snapshot = try JSON.read(Snapshot.self, at: handoff.progress)
                if snapshot.message != message {
                    if waitingForPermission { report.permissionSeconds += last.duration(to: .now).seconds }
                    waitingForPermission = snapshot.stores.values.contains { $0.status == .permission }
                    last = .now
                    nextUpdate = last + interval
                    message = snapshot.message
                    if waitingForPermission {
                        onPrompt(snapshot.stores["photos"]?.status == .permission)
                    } else if snapshot.stores.values.contains(where: { $0.status == .writing }) {
                        CLI.statusLine(message)
                    }
                }
                if snapshot.done {
                    report.observe(snapshot)
                    return
                }
            }
            let limit = waitingForPermission ? permissionLimit : 180
            if last.duration(to: .now) >= .seconds(limit) {
                let step = message.isEmpty ? "waiting for helper launch" : message
                throw Problem("Timed out on \(device.label) after \(limit)s. Last step: \(step) Check permissions or restart this iPhone and retry.")
            }
            if waitingForPermission, ContinuousClock.now >= nextUpdate {
                CLI.statusLine("Waiting for iOS access · \(Int(last.duration(to: .now).seconds))s · \(device.name)")
                nextUpdate = .now + interval
            }
            try await Task.sleep(for: .milliseconds(waitingForPermission ? 400 : 150))
        }
    }
}

extension Handoff {
    /// Normal completion uses defer. On a hard kill the next run reclaims
    /// abandoned inputs only in this verified helper container.
    func prepare(staging: URL? = nil) throws {
        let guardFile = try FileLock(at: lock)
        defer { withExtendedLifetime(guardFile) {} }
        let files = FileManager.default
        for name in try files.contentsOfDirectory(atPath: documents.path) where name.hasPrefix(Self.prefix) {
            guard UUID(uuidString: String(name.dropFirst(Self.prefix.count))) != nil else { continue }
            try files.removeItem(at: documents.appendingPathComponent(name))
        }
        if let staging {
            try files.moveItem(at: staging, to: folder)
        } else {
            try files.createDirectory(at: folder, withIntermediateDirectories: false)
        }
    }
}

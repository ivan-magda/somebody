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
            CLI.progress(input.summary.overview)
            let simulator = try await Simulator.preflight()
            let target = try await resolve(simulator, report: &report, recovery: &recovery)
            let (handoff, receipt) = try await prepare(target, on: simulator)
            report.observe(Snapshot(plan: input.plan, receipt: receipt))
            try await launch(handoff, receipt: receipt, device: target.device, simulator: simulator, report: &report)
        } catch {
            report.errors.append(error.localizedDescription)
        }
        report.finish(since: start, recovery: recovery)
        return report
    }

    private func resolve(
        _ simulator: Simulator, report: inout Report, recovery: inout InstallMode
    ) async throws -> Installation {
        if mode != .copy, var record = try registry.primary(input.digest) {
            report.device = record.device
            if let current = try await simulator.existing(record.device) {
                guard mode != .recreate else {
                    throw Problem("Primary iPhone still exists. Omit --recreate to recheck it.")
                }
                record.device = current
                report.device = current
                if record.initialized { report.status = .partial }
                return record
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
        CLI.progress("\(name) · creating dedicated iPhone")
        let device = try await simulator.create(named: name)
        report.device = device
        let binding = Binding(udid: device.udid, token: token, digest: input.digest)
        let installation = Installation(binding: binding, device: device)
        try registry.save(installation, new: mode == .copy)
        if mode == .recreate { recovery = .primary }
        return installation
    }

    private func prepare(_ target: Installation, on simulator: Simulator) async throws -> (Handoff, Receipt) {
        let device = target.device
        CLI.progress("\(device.label) · waiting for iOS \(device.iOS)")
        try await simulator.open(device)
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
            if environment["SOMEBODY_PERMISSIONS"] != "prompt" {
                await simulator.grantInitialAccess(input.plan.stores, on: device)
            }
        }
        return (handoff, receipt)
    }

    private func launch(
        _ handoff: Handoff, receipt: Receipt, device: Device, simulator: Simulator, report: inout Report
    ) async throws {
        try handoff.prepare()
        defer { try? files.removeItem(at: handoff.folder) }
        if receipt.saved[Store.photos.rawValue] == nil {
            report.stagedMediaBytes = try await stageMedia(in: handoff.folder, device: device)
        }
        let request = Request(
            binding: receipt.binding, plan: input.plan, permissionTimeout: environment["SOMEBODY_PERMISSION_TIMEOUT"]
        )
        try JSON.write(request, to: handoff.request)
        CLI.progress("\(device.label) · starting verification helper")
        do {
            try await simulator.start(handoff.run, on: device)
            try await wait(handoff, on: device, permissionLimit: request.permissionSeconds, report: &report)
        } catch {
            await simulator.stop(on: device)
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

    private func stageMedia(in folder: URL, device: Device) async throws -> Int {
        var bytes = 0
        for (index, item) in input.plan.media.enumerated() {
            if index % 25 == 0 || item.isVideo {
                CLI.progress("\(device.name) · preparing media \(index + 1)/\(input.plan.media.count)")
            }
            let url = folder.appendingPathComponent(item.filename)
            if let name = item.asset {
                let source = try Resources.asset(named: name, field: item.id + ".asset")
                try files.copyItem(at: source, to: url)
            } else {
                try await MediaRenderer.render(item, in: input.plan, to: url)
            }
            guard let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > 0 else {
                throw Problem(item.id, "missing or empty media file")
            }
            bytes += size
            guard bytes <= Planner.maxBytes else { throw Problem(item.id, "rendered media exceeds 512 MiB") }
        }
        return bytes
    }

    private func wait(_ handoff: Handoff, on device: Device, permissionLimit: Int, report: inout Report) async throws {
        // On a freshly migrated iOS 26.5 phone the Photos request can take
        // several minutes just to display. The deadline must include that wait.
        var last = ContinuousClock.now
        var message = ""
        var waitingForPermission = false
        var nextUpdate = last + .seconds(60)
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
                    nextUpdate = last + .seconds(60)
                    message = snapshot.message
                    CLI.progress("\(device.name) · \(message)")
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
                CLI.progress("\(device.name) · still waiting after \(Int(last.duration(to: .now).seconds))s. \(message)")
                nextUpdate = .now + .seconds(60)
            }
            try await Task.sleep(for: .milliseconds(150))
        }
    }
}

extension Handoff {
    /// Normal completion uses defer. On a hard kill the next run reclaims
    /// abandoned inputs only in this verified helper container.
    func prepare() throws {
        let guardFile = try FileLock(at: lock)
        defer { withExtendedLifetime(guardFile) {} }
        let files = FileManager.default
        for name in try files.contentsOfDirectory(atPath: documents.path) where name.hasPrefix(Self.prefix) {
            guard UUID(uuidString: String(name.dropFirst(Self.prefix.count))) != nil else { continue }
            try files.removeItem(at: documents.appendingPathComponent(name))
        }
        try files.createDirectory(at: folder, withIntermediateDirectories: false)
    }
}

import Foundation

struct Report: Encodable {
    var status: Outcome = .failed
    let profilePath: String
    let digest: String
    let version = CLI.version
    let summary: Summary
    var device: Device?
    var deviceTimeZone: String?
    var stores: [String: StoreReport]
    var errors: [String] = []
    var warnings: [String] = []
    var elapsedSeconds: Double = 0
    var permissionSeconds: Double = 0
    var stagedMediaBytes: Int = 0
    var nextStep = ""

    init(_ input: Input) {
        profilePath = input.url.path
        digest = input.digest
        summary = input.summary
        stores = Snapshot(plan: input.plan).stores
    }

    mutating func observe(_ snapshot: Snapshot) {
        status = snapshot.outcome
        stores = snapshot.stores
        deviceTimeZone = snapshot.timeZone
        errors = snapshot.errors
        for store in Store.allCases {
            if let item = stores[store.rawValue] {
                errors += item.errors.map { "\(store.rawValue): \($0)" }
            }
        }
    }

    mutating func finish(since start: ContinuousClock.Instant, recovery: InstallMode) {
        elapsedSeconds = start.duration(to: .now).seconds
        if let zone = deviceTimeZone, zone != summary.timeZone {
            warnings.append("Profile time zone: \(summary.timeZone). iPhone: \(zone). Apps may show times in the iPhone’s zone.")
        }
        let escaped = profilePath.replacingOccurrences(of: "'", with: "'\\''")
        let retry = "somebody install '\(escaped)'"
        if status != .ready && recovery == .copy {
            nextStep = "This copy is separate. The primary is unchanged. Start another copy with \(retry) --new"
            return
        }
        if status != .ready && recovery == .recreate {
            nextStep = "To create a replacement primary from these dates, run \(retry) --recreate"
            return
        }
        let denied = Store.allCases.filter { stores[$0.rawValue]?.status == .denied }
        if !denied.isEmpty {
            let names = denied.map { $0.rawValue.capitalized }.joined(separator: ", ")
            nextStep = "Give Somebody full access to \(names) in Settings → Apps → Somebody on this iPhone. Retry with \(retry)"
            return
        }
        switch status {
        case .ready:
            nextStep = "Select \(device?.name ?? summary.name) in Xcode and run your app. It will request its own permissions."
        case .partial:
            nextStep = "Existing records are preserved. Recheck with \(retry). For a clean copy use \(retry) --new"
        case .failed:
            nextStep = "Check the error and retry with \(retry)"
        }
    }

    var description: String {
        if status == .ready, let device {
            let count = stores.values.reduce(0) { $0 + $1.confirmed }
            let totals = summary.stores.map { store in
                "\(store.rawValue.capitalized) \(stores[store.rawValue]?.confirmed ?? 0)"
            }.joined(separator: " · ")
            var lines = [
                "\nReady · \(count) verified in \(Int(elapsedSeconds))s · Somebody \(version)", totals, nextStep,
                "iOS \(device.iOS) · UDID \(device.id)", "Profile: \(profilePath)"
            ]
            if let media = summary.mediaDescription { lines.append(media) }
            if stagedMediaBytes > 0 {
                lines.append("iOS may use extra CPU for a few minutes while Photos analyzes new media.")
            }
            return (lines + warnings).joined(separator: "\n")
        }
        var lines = ["\(status.rawValue) · Somebody \(version)", "Profile: \(profilePath)"]
        if let device { lines.append("\(device.label) · iOS \(device.iOS)") }
        for store in Store.allCases {
            guard let item = stores[store.rawValue] else { continue }
            lines.append("\(store.rawValue): \(item.confirmed)/\(item.expected) confirmed (\(item.status.rawValue))")
        }
        if let media = summary.mediaDescription { lines.append("Planned " + media.lowercased()) }
        lines += warnings + errors
        lines.append(nextStep)
        return lines.joined(separator: "\n")
    }
}

extension Duration {
    var seconds: Double {
        Double(components.seconds) + Double(components.attoseconds) / 1e18
    }
}

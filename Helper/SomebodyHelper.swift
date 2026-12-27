#if !targetEnvironment(simulator)
#error("Somebody only supports iOS Simulator.")
#endif

import SwiftUI

@main
struct SomebodyHelper: App {
    @State private var snapshot: Snapshot?
    @State private var name = ""
    @State private var detail = ""
    @State private var error: String?
    @State private var started = false

    var body: some Scene {
        WindowGroup {
            NavigationStack {
                if let error {
                    ContentUnavailableView(
                        "Installation stopped", systemImage: "exclamationmark.triangle",
                        description: Text(error)
                    )
                } else if let snapshot {
                    ImportStatus(name: name, detail: detail, snapshot: snapshot)
                } else if runID != nil {
                    ProgressView("Starting Somebody")
                } else {
                    ContentUnavailableView(
                        "Start on your Mac", systemImage: "macbook.and.iphone",
                        description: Text("Run somebody install in Terminal with a profile to check this iPhone.")
                    )
                }
            }
            .task { await start() }
        }
    }

    private var runID: UUID? {
        CommandLine.arguments.last.flatMap(UUID.init(uuidString:))
    }

    private func start() async {
        guard !started, let runID else { return }
        started = true
        let handoff = Handoff(documents: .documentsDirectory, run: runID)
        do {
            let lock = try FileLock(at: handoff.lock)
            defer { withExtendedLifetime(lock) {} }
            var job = try Import(handoff: handoff) { snapshot = $0 }
            name = job.plan.name
            detail = "\(job.plan.anchor)  ·  \(job.plan.timeZone)"
            try await job.run()
        } catch {
            self.error = error.localizedDescription
            try? JSON.write(error.localizedDescription, to: handoff.folder.appendingPathComponent("error.json"))
        }
    }
}

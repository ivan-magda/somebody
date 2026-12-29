import SwiftUI

#if !targetEnvironment(simulator)
  #error("Somebody only supports iOS Simulator.")
#endif

@main
struct SomebodyHelper: App {
  @Environment(\.scenePhase) private var scenePhase
  @State private var lastRun: LastRun?
  @State private var snapshot: Snapshot?
  @State private var name = ""
  @State private var detail = ""
  @State private var error: String?
  @State private var hasStarted = false

  var body: some Scene {
    WindowGroup {
      NavigationStack {
        content
      }
      .task { await start() }
      .onChange(of: scenePhase) { _, phase in
        if phase == .active {
          loadLastRun()
        }
      }
    }
  }

  @ViewBuilder private var content: some View {
    if let lastRun {
      LastRunView(record: lastRun)
    } else if let error {
      ContentUnavailableView(
        "Installation stopped",
        systemImage: "exclamationmark.triangle",
        description: Text(error)
      )
    } else if let snapshot {
      ImportStatus(name: name, detail: detail, snapshot: snapshot)
    } else if runID != nil {
      ProgressView("Starting Somebody")
    } else {
      ContentUnavailableView(
        "About Somebody",
        systemImage: "macbook.and.iphone",
        description: Text(
          "Somebody adds and checks test records on this iPhone. No result is saved here. Check the report on your Mac."
        )
      )
    }
  }

  /// The Mac passes the run's ID as the last launch argument.
  private var runID: UUID? {
    CommandLine.arguments.last.flatMap(UUID.init(uuidString:))
  }

  private func loadLastRun() {
    let record = try? JSON.read(LastRun.self, at: LastRun.file(in: .documentsDirectory))
    if let runID {
      guard record?.runID == runID, record?.outcome != nil else { return }
    }
    lastRun = record
  }

  private func start() async {
    guard let runID else {
      loadLastRun()
      return
    }
    guard !hasStarted else { return }
    hasStarted = true

    let handoff = Handoff(documents: .documentsDirectory, run: runID)
    do {
      let lock = try FileLock(at: handoff.lock)
      defer { lock.unlock() }

      var job = try Import(handoff: handoff) { snapshot = $0 }
      name = job.plan.name
      detail = "\(job.plan.anchor)  ·  \(job.plan.timeZone)"
      try await job.run()
    } catch {
      self.error = error.localizedDescription
      try? JSON.write(error.localizedDescription, to: handoff.failure)
    }
  }
}

#if !targetEnvironment(simulator)
#error("Somebody only supports iOS Simulator.")
#endif

import SwiftUI

@main
struct SomebodyHelper: App {
    @State private var snapshot: Snapshot?
    @State private var error: String?
    @State private var started = false

    var body: some Scene {
        WindowGroup {
            NavigationStack {
                List {
                    if let snapshot {
                        Section {
                            ForEach(Store.allCases, id: \.rawValue) { store in
                                if let result = snapshot.stores[store.rawValue], result.status != .skipped {
                                    HStack {
                                        Label(store.rawValue.capitalized, systemImage: store.icon)
                                        Spacer()
                                        if [.checking, .permission, .writing, .verifying].contains(result.status) {
                                            ProgressView()
                                        }
                                        Text("\(result.confirmed) / \(result.expected)")
                                            .monospacedDigit().foregroundStyle(.secondary)
                                        if result.status == .verified {
                                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                                        }
                                    }
                                }
                            }
                        } header: {
                            Text(snapshot.message)
                        } footer: {
                            if snapshot.outcome == .ready {
                                Text("Open the system apps or run your build on this iPhone in Xcode.")
                            }
                        }
                    } else {
                        Text("Start an installation from Somebody on your Mac.")
                    }
                    if let error { Text(error).foregroundStyle(.red) }
                }
                .navigationTitle("Somebody")
            }.task {
                guard !started else { return }
                started = true
                guard let run = CommandLine.arguments.last.flatMap(UUID.init(uuidString:)) else { return }
                do {
                    let handoff = Handoff(documents: .documentsDirectory, run: run)
                    let lock = try FileLock(at: handoff.lock)
                    defer { withExtendedLifetime(lock) {} }
                    var job = try Import(handoff: handoff) { snapshot = $0 }
                    try await job.run()
                } catch {
                    self.error = error.localizedDescription
                    let folder = URL.documentsDirectory.appendingPathComponent(run.uuidString)
                    try? JSON.write(error.localizedDescription, to: folder.appendingPathComponent("error.json"))
                }
            }
        }
    }
}

extension Store {
    var icon: String {
        switch self {
        case .photos: "photo.stack"
        case .contacts: "person.crop.circle"
        case .calendar: "calendar"
        case .reminders: "checklist"
        }
    }
}

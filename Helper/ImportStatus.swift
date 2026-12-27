import SwiftUI

struct ImportStatus: View {
    let name: String
    let detail: String
    let snapshot: Snapshot

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(name).font(.title2.bold())
                    Text(detail).font(.subheadline).foregroundStyle(.secondary)
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 10, leading: 6, bottom: 12, trailing: 6))
            }
            Section {
                ForEach(Store.allCases, id: \.rawValue) { store in
                    if let report = snapshot.stores[store.rawValue], report.status != .skipped {
                        row(store, report)
                    }
                }
            } footer: {
                if !snapshot.done {
                    Text(snapshot.message).font(.callout).padding(.top, 4)
                }
            }
            if snapshot.done {
                Section {
                    if snapshot.outcome == .ready {
                        Label {
                            Text("All records verified").font(.headline)
                        } icon: {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                        }
                        Text("Open a system app or select this iPhone in Xcode to try your own build.")
                    } else {
                        Label {
                            Text("Verification incomplete").font(.headline)
                        } icon: {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        }
                        Text("See the report on your Mac for affected records and next steps.")
                        if snapshot.stores.values.contains(where: { $0.status == .denied }),
                           let url = URL(string: UIApplication.openSettingsURLString) {
                            VStack(alignment: .leading, spacing: 6) {
                                Link("Review access in Settings", destination: url)
                                Text("If Settings opens on the main screen, choose Apps → Somebody.")
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Somebody")
    }

    private func row(_ store: Store, _ report: StoreReport) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label {
                    Text(store.rawValue.capitalized)
                } icon: {
                    Image(systemName: store.icon).foregroundStyle(store.tint.gradient)
                }
                Spacer()
                if [.checking, .permission, .writing, .verifying].contains(report.status) {
                    ProgressView().controlSize(.small)
                }
                Text("\(report.confirmed) / \(report.expected)")
                    .monospacedDigit().foregroundStyle(.secondary)
                    .accessibilityLabel("\(report.confirmed) of \(report.expected) verified")
            }
            if let problem = report.errors.first {
                Text(problem).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 5)
    }
}

private extension Store {
    var icon: String {
        switch self {
        case .photos: "photo.stack"
        case .contacts: "person.crop.circle"
        case .calendar: "calendar"
        case .reminders: "checklist"
        }
    }

    var tint: Color {
        switch self {
        case .photos: .blue
        case .contacts: .teal
        case .calendar: .red
        case .reminders: .indigo
        }
    }
}

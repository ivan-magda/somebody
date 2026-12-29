import SwiftUI

struct ImportStatus: View {
  let name: String
  let detail: String
  let snapshot: Snapshot

  var body: some View {
    List {
      Section {
        header
      }

      Section {
        ForEach(Store.allCases, id: \.rawValue) { store in
          if let report = snapshot.stores[store], report.status != .skipped {
            StoreRow(store: store, report: report, isLive: true)
          }
        }
      } footer: {
        if !snapshot.done {
          Text(snapshot.message)
            .font(.callout)
            .padding(.top, 4)
        }
      }

      if snapshot.done {
        Section {
          if snapshot.outcome == .ready {
            verifiedResult
          } else {
            incompleteResult
          }
        }
      }
    }
    .navigationTitle("Somebody")
  }

  private var header: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(name)
        .font(.title2.bold())
      Text(detail)
        .font(.subheadline)
        .foregroundStyle(.secondary)
    }
    .listRowBackground(Color.clear)
    .listRowInsets(EdgeInsets(top: 10, leading: 6, bottom: 12, trailing: 6))
  }

  @ViewBuilder private var verifiedResult: some View {
    Label {
      Text("All records verified")
        .font(.headline)
    } icon: {
      Image(systemName: "checkmark.circle.fill")
        .foregroundStyle(.green)
    }
    Text("Open a system app or select this iPhone in Xcode to try your own build.")
  }

  @ViewBuilder private var incompleteResult: some View {
    Label {
      Text("Verification incomplete")
        .font(.headline)
    } icon: {
      Image(systemName: "exclamationmark.triangle.fill")
        .foregroundStyle(.orange)
    }
    Text("See the report on your Mac for affected records and next steps.")

    if isAccessDenied {
      AccessSettingsLink()
    }
  }

  private var isAccessDenied: Bool {
    snapshot.stores.values.contains { $0.status == .denied }
  }
}

// MARK: - Permission recovery

struct AccessSettingsLink: View {
  var body: some View {
    if let settings = URL(string: UIApplication.openSettingsURLString) {
      VStack(alignment: .leading, spacing: 6) {
        Link("Review access in Settings", destination: settings)
        Text("If Settings opens on the main screen, choose Apps → Somebody.")
          .font(.footnote)
          .foregroundStyle(.secondary)
      }
    }
  }
}

// MARK: - Store

struct StoreRow: View {
  let store: Store
  let report: StoreReport
  let isLive: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Label {
          Text(store.rawValue.capitalized)
        } icon: {
          Image(systemName: store.icon)
            .foregroundStyle(store.tint.gradient)
        }

        Spacer()

        if isLive && isInProgress {
          ProgressView()
            .controlSize(.small)
        }
        Text("\(report.confirmed) / \(report.expected)")
          .monospacedDigit()
          .foregroundStyle(.secondary)
          .accessibilityLabel("\(report.confirmed) of \(report.expected) verified")
      }

      if let problem = isLive ? report.errors.first : statusDetail {
        Text(problem)
          .font(.footnote)
          .foregroundStyle(.secondary)
      }
    }
    .padding(.vertical, 5)
  }

  private var statusDetail: String? {
    switch report.status {
    case .verified, .skipped: nil
    case .changed: "Records changed or missing"
    case .denied: "Access denied"
    case .permission: "Access not confirmed"
    case .uncertain: "Could not verify these records"
    default: "Not fully checked"
    }
  }

  private var isInProgress: Bool {
    [.checking, .permission, .writing, .verifying].contains(report.status)
  }
}

extension Store {
  fileprivate var icon: String {
    switch self {
    case .photos: "photo.stack"
    case .contacts: "person.crop.circle"
    case .calendar: "calendar"
    case .reminders: "checklist"
    }
  }

  fileprivate var tint: Color {
    switch self {
    case .photos: .blue
    case .contacts: .teal
    case .calendar: .red
    case .reminders: .indigo
    }
  }
}

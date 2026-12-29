import SwiftUI

struct LastRunView: View {
  let record: LastRun

  var body: some View {
    List {
      Section {
        VStack(alignment: .leading, spacing: 6) {
          Text(record.profileName)
            .font(.title2.bold())
          Text(timestamp)
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        .listRowBackground(Color.clear)
      }

      Section {
        Label {
          Text(title)
            .font(.headline)
        } icon: {
          if record.outcome == .ready {
            Image(systemName: "checkmark.circle.fill")
              .foregroundStyle(.green)
          } else {
            Image(systemName: "exclamationmark.triangle.fill")
              .foregroundStyle(.orange)
          }
        }
        Text(nextStep)

        if denied, let settings = URL(string: UIApplication.openSettingsURLString) {
          Link("Review access in Settings", destination: settings)
        }
      }

      Section {
        ForEach(Store.allCases, id: \.rawValue) { store in
          if let counts = record.stores[store.rawValue] {
            StoreRow(
              store: store,
              report: StoreReport(
                expected: counts.expected,
                confirmed: counts.confirmed,
                status: counts.status
              ),
              isLive: false
            )
          }
        }
      } footer: {
        Text(
          "Somebody adds test records. Keep it installed to recheck or remove this iPhone from your Mac."
        )
      }
    }
    .navigationTitle("Somebody")
  }
}

// MARK: - Last recorded check

extension LastRunView {
  private var timestamp: String {
    let date = record.date.formatted(date: .abbreviated, time: .shortened)
    return record.outcome == nil ? "Started \(date)" : "Last check · \(date)"
  }

  private var title: String {
    switch record.outcome {
    case .ready: "Setup complete"
    case .partial: "Verification incomplete"
    case .failed: "Setup stopped"
    case nil: "No final result"
    }
  }

  private var denied: Bool {
    record.stores.values.contains { $0.status == .denied }
  }

  private var nextStep: String {
    if record.outcome == .ready {
      return "Select this iPhone in Xcode and run your app. No need to repeat setup."
    }
    if record.outcome == nil {
      return "Check the installation on your Mac before starting another one."
    }
    if record.isCopy {
      return "Check the report on your Mac for this copy. A normal retry checks the primary iPhone."
    }
    if denied {
      return "Allow access in Settings, then repeat the check on your Mac."
    }
    if record.stores.values.contains(where: { $0.status == .changed }) {
      return "Your changes were kept. Review the affected records in the report on your Mac."
    }
    return "Check the report on your Mac for the cause and recovery instructions."
  }
}

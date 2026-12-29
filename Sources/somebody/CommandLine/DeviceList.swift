import Foundation

/// A snapshot of the registry. Only deletion checks current Simulator ownership.
struct DeviceList: Encodable, CustomStringConvertible {
  struct Item: Encodable {
    let device: Device
    let kind: String
    let removal: Removal?
  }

  let status = "listed"
  let stateDirectory: String
  let devices: [Item]

  init(home: URL) throws {
    stateDirectory = home.path
    let entries = try Registry(reading: home).entries()
    devices = entries.map { entry in
      let installation = entry.installation
      let eligible = (try? installation.checkDeletionTarget(installation.device)) != nil
      return Item(
        device: installation.device,
        kind: entry.kind,
        removal: eligible ? Removal(entry: entry, home: home) : nil
      )
    }
  }

  var description: String {
    var lines = ["Registry: \(stateDirectory)"]
    if devices.isEmpty {
      lines.append("No iPhones registered here. Check SOMEBODY_HOME if you used another directory.")
    } else {
      lines.append("Registered iPhones · Simulator availability not checked")
    }

    for item in devices {
      lines.append("")
      lines.append("\(item.device.label) · \(item.kind) · iOS \(item.device.iOS)")
      if let removal = item.removal {
        lines.append("Remove this iPhone and all its data after confirmation:")
        lines.append(removal.command)
      } else {
        lines.append("Removal command unavailable. Check this UDID in Device Hub.")
      }
    }
    return lines.joined(separator: "\n")
  }
}

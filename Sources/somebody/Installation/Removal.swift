import Foundation

struct Removal: Encodable {
  let udid: UUID
  let kind: String
  let stateDirectory: String
  let command: String

  init(entry: RegistryEntry, home: URL) {
    udid = entry.installation.device.udid
    kind = entry.kind
    stateDirectory = home.path
    command = "SOMEBODY_HOME=\(shellQuoted(home.path)) somebody delete --udid \(udid)"
  }
}

func shellQuoted(_ value: String) -> String {
  "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
}

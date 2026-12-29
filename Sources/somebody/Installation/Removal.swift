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
    command = localCommand("delete --udid \(udid)", in: stateDirectory)
  }
}

func localCommand(_ arguments: String, in directory: String) -> String {
  "SOMEBODY_HOME=\(shellQuoted(directory)) somebody \(arguments)"
}

func shellQuoted(_ value: String) -> String {
  "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
}

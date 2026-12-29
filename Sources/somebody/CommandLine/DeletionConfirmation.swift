import Foundation

struct DeletionConfirmation {
  let skip: Bool
  let json: Bool

  func confirm(_ entry: RegistryEntry, home: URL) throws {
    if skip {
      return
    }

    let device = entry.installation.device
    let hasTerminal = isatty(STDIN_FILENO) == 1 && isatty(STDERR_FILENO) == 1
    guard hasTerminal && !json else {
      throw Problem("Deleting \(device.label) requires confirmation. Pass --yes to confirm.")
    }

    Console.log("Registered \(entry.kind) in \(home.path)")
    Console.log("Permanently delete \(device.label) and ALL apps and data on this iPhone?")
    Console.log("The saved profile and other iPhones will be kept.")
    FileHandle.standardError.write(Data("Delete this iPhone? [y/N] ".utf8))

    let answer = readLine()?.trimmingCharacters(in: .whitespaces).lowercased()
    guard answer == "y" || answer == "yes" else {
      throw Problem("Deletion cancelled. The iPhone was kept.")
    }
  }
}

import Foundation

enum Command: Equatable {
  case validate(URL)
  case install(ProfileSource, InstallMode)
  case list
  case previewDeletion(InstallationTarget)
  case delete(InstallationTarget, skipConfirmation: Bool)

  init(_ arguments: [String]) throws {
    let flags = arguments.filter { $0.hasPrefix("-") && $0 != "--json" }
    let words = arguments.filter { !$0.hasPrefix("-") }
    if words == ["list"], flags.isEmpty {
      self = .list
      return
    }

    guard words.count == 2 else {
      throw Problem(CLI.help)
    }

    let argument = words[1]
    switch (words[0], flags) {
    case ("validate", []):
      self = .validate(URL(fileURLWithPath: argument).standardizedFileURL)
    case ("install", []):
      self = .install(ProfileSource(argument), .primary)
    case ("install", ["--new"]):
      self = .install(ProfileSource(argument), .copy(.fresh))
    case ("install", ["--clone"]):
      self = .install(ProfileSource(argument), .copy(.clone))
    case ("install", ["--recreate"]):
      self = .install(ProfileSource(argument), .recreate)
    case ("delete", _):
      self = try Self.deletion(arguments, flags: flags, target: argument)
    default:
      throw Problem(CLI.help)
    }
  }

  static func asksForHelp(_ arguments: [String]) -> Bool {
    guard arguments.count <= 2 else {
      return false
    }

    let commands = ["install", "validate", "list", "delete"]
    let options = Array(arguments.drop { commands.contains($0) })
    return options == ["--help"] || options == ["-h"]
  }
}

// MARK: - Deletion

extension Command {
  private static func deletion(
    _ arguments: [String],
    flags: [String],
    target: String
  ) throws -> Command {
    let selection: InstallationTarget
    let options = flags.filter { $0 != "--udid" }
    switch options {
    case [], ["--yes"], ["--dry-run"]:
      break
    default:
      throw Problem(CLI.help)
    }

    if let index = arguments.firstIndex(of: "--udid") {
      guard flags.count == options.count + 1,
        arguments.dropFirst(index + 1).first == target,
        let udid = UUID(uuidString: target)
      else {
        throw Problem("Pass the full device identifier after --udid.")
      }
      selection = .device(udid)
    } else {
      selection = .profile(ProfileSource(target))
    }

    if options == ["--dry-run"] {
      return .previewDeletion(selection)
    }
    return .delete(selection, skipConfirmation: options == ["--yes"])
  }
}

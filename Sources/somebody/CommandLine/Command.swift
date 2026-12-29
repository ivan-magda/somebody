import Foundation

enum Command: Equatable {
  case validate(URL)
  case install(ProfileSource, InstallMode)
  case list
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
    let skip = flags.contains("--yes")
    switch flags {
    case [], ["--yes"]:
      return .delete(.profile(ProfileSource(target)), skipConfirmation: skip)

    case ["--udid"], ["--udid", "--yes"], ["--yes", "--udid"]:
      guard let index = arguments.firstIndex(of: "--udid"),
        arguments.dropFirst(index + 1).first == target,
        let udid = UUID(uuidString: target)
      else {
        throw Problem("Pass the full device identifier after --udid.")
      }
      return .delete(.device(udid), skipConfirmation: skip)

    default:
      throw Problem(CLI.help)
    }
  }
}

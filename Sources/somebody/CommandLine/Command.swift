import Foundation

enum Command: Equatable {
  case validate(URL)
  case install(ProfileSource, InstallMode)
  case delete(ProfileSource, skipConfirmation: Bool)

  init(_ arguments: [String]) throws {
    let flags = arguments.filter { $0.hasPrefix("-") && $0 != "--json" }
    let words = arguments.filter { !$0.hasPrefix("-") }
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
    case ("delete", []):
      self = .delete(ProfileSource(argument), skipConfirmation: false)
    case ("delete", ["--yes"]):
      self = .delete(ProfileSource(argument), skipConfirmation: true)
    default:
      throw Problem(CLI.help)
    }
  }

  static func asksForHelp(_ arguments: [String]) -> Bool {
    guard arguments.count <= 2 else {
      return false
    }

    let options = Array(arguments.drop { $0 == "install" || $0 == "validate" || $0 == "delete" })
    return options == ["--help"] || options == ["-h"]
  }
}

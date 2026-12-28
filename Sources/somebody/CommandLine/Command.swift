import Foundation

/// The words of a validate or install command, without the shared options.
struct Command {
  let name: String
  let source: String
  let mode: InstallMode

  var isBundledVanya: Bool { name == "install" && source == "vanya" }
  var file: URL { URL(fileURLWithPath: source).standardizedFileURL }

  init(_ arguments: [String]) throws {
    let modes = arguments.filter { $0 == "--new" || $0 == "--recreate" }
    let words = arguments.filter { $0 != "--json" && !modes.contains($0) }
    guard words.count == 2, !words[1].hasPrefix("-"),
      modes.isEmpty || (modes.count == 1 && words[0] == "install")
    else {
      throw Problem(CLI.help)
    }

    name = words[0]
    source = words[1]
    mode =
      switch modes.first {
      case "--new": .copy
      case "--recreate": .recreate
      default: .primary
      }
  }

  static func asksForHelp(_ arguments: [String]) -> Bool {
    guard arguments.count <= 2 else { return false }

    let options = Array(arguments.drop { $0 == "install" || $0 == "validate" })
    return options == ["--help"] || options == ["-h"]
  }
}

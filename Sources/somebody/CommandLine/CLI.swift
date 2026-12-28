import Foundation

@main
enum CLI {
  static let version = "1.0.0"

  static let help = """
    Somebody \(version) — an iOS Simulator somebody has already lived in.

    somebody validate PROFILE.json [--json]
    somebody install vanya|PROFILE.json [--new | --recreate] [--json]
    somebody --version

    validate   Expand the profile locally without contacting Simulator.
    install    Open a dedicated iPhone and verify its records.
    --new      Create a separate copy, keeping the primary iPhone intact.
    --recreate Replace a missing primary only after verifying its absence.
    --json     Write one JSON result to stdout and progress to stderr.

    Install exit codes: 0 ready, 1 failed, 2 partial.
    Use Settings → Apps → Somebody on that iPhone to review permissions.
    """

  static func main() async {
    let arguments = Array(CommandLine.arguments.dropFirst())
    if arguments == ["--version"] {
      print(version)
      return
    }
    if Command.asksForHelp(arguments) {
      print(help)
      return
    }

    let json = arguments.contains("--json")
    var profilePath: String?
    do {
      let command = try Command(arguments)
      profilePath = command.isBundledVanya ? nil : command.file.path

      switch command.name {
      case "validate":
        try validate(command.file, json: json)
      case "install":
        let outcome = try await install(command, json: json, profilePath: &profilePath)
        exit(outcome.exitCode)
      default:
        throw Problem(help)
      }
    } catch {
      report(error, profilePath: profilePath, json: json)
      exit(1)
    }
  }

  static func progress(_ message: String) {
    FileHandle.standardError.write(Data((message + "\n").utf8))
  }
}

// MARK: - Commands

extension CLI {
  private static func validate(_ file: URL, json: Bool) throws {
    let input = try Input(file)
    if json {
      try printJSON(
        Validation(profilePath: file.path, summary: input.summary, plan: input.plan)
      )
    } else {
      print("Valid · \(file.path)\n\(input.summary.overview)")
    }
  }

  private static func install(
    _ command: Command,
    json: Bool,
    profilePath: inout String?
  ) async throws -> Outcome {
    let registry = try Registry(home: Registry.home)
    let file =
      command.isBundledVanya
      ? try registry.vanya(new: command.mode == .copy, now: Date())
      : command.file
    profilePath = file.path

    let input = try Input(file)
    let report = await Installer(registry: registry, input: input, mode: command.mode).run()
    if json {
      try printJSON(report)
    } else {
      print(report)
    }
    return report.status
  }
}

// MARK: - Output

extension CLI {
  private static func printJSON(_ value: some Encodable) throws {
    let data = try JSON.encode(value) + Data("\n".utf8)
    FileHandle.standardOutput.write(data)
  }

  private static func report(_ error: any Error, profilePath: String?, json: Bool) {
    let message = error.localizedDescription
    guard json else {
      progress(message)
      return
    }

    let failure = Failure(
      profilePath: profilePath,
      errors: [message],
      nextStep: "Check the input and retry."
    )
    try? printJSON(failure)
  }
}

import Foundation

@main
enum CLI {
  static let version = "1.0.0"

  private static let names = BuiltInProfile.allCases.map(\.rawValue).joined(separator: "|")
  static let help = """
    Somebody \(version) — an iOS Simulator somebody has already lived in.

    somebody validate PROFILE.json [--json]
    somebody install \(names)|PROFILE.json [--new | --clone | --recreate] [--json]
    somebody delete \(names)|PROFILE.json [--dry-run | --yes] [--json]
    somebody list [--json]
    somebody delete --udid UUID [--dry-run | --yes] [--json]
    somebody --version

    validate   Expand the profile locally without contacting Simulator.
    install    Open a dedicated iPhone and verify its records.
               Built-in profiles automatically replace a deleted iPhone.
    list       Show registered iPhones and removal commands in the current SOMEBODY_HOME.
    delete     Delete the primary iPhone for a profile, including all apps and data.
    --udid     Select one registered iPhone by full UDID, including a copy.
    --dry-run  Preview the target without starting or deleting the iPhone.
    --yes      Confirm deletion without prompting. Required to delete with --json.
    --new      Create a separate copy, keeping the primary iPhone intact.
    --clone    Experimental. Create a copy from a shared Simulator template.
               Safari data may be shared. Calendar widgets may show another clone’s events.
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
      switch try Command(arguments) {
      case .validate(let file):
        profilePath = file.path
        try validate(file, json: json)
      case .list:
        try list(json: json)
      case .previewDeletion(let target):
        try await previewDeletion(target, json: json)
      case .delete(let target, let skipConfirmation):
        if case .profile(let source) = target {
          profilePath = source.fileURL?.path
        }
        let confirmation = DeletionConfirmation(skip: skipConfirmation, json: json)
        try await delete(target, confirmation: confirmation, json: json)
      case .install(let source, let mode):
        profilePath = source.fileURL?.path
        let registry = try Registry(home: Registry.home)
        let file = try registry.profileForInstall(source, mode: mode, now: Date())
        profilePath = file.url.path

        let installer = try Installer(
          registry: registry,
          input: Input(file),
          source: source,
          mode: mode
        )
        let outcome = try await install(installer, json: json)
        exit(outcome.exitCode)
      }
    } catch {
      report(error, profilePath: profilePath, json: json)
      exit(1)
    }
  }
}

// MARK: - Commands

extension CLI {
  private static func list(json: Bool) throws {
    let listing = try DeviceList(home: Registry.home)
    if json {
      try printJSON(listing)
    } else {
      print(listing)
    }
  }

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

  private static func install(_ installer: sending Installer, json: Bool) async throws -> Outcome {
    let installation = Task { await installer.run() }
    let report = await installation.interruptibleResult().get()
    Console.clearStatus()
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
    var data = try JSON.encode(value)
    data.append(contentsOf: "\n".utf8)
    FileHandle.standardOutput.write(data)
  }

  private static func report(_ error: any Error, profilePath: String?, json: Bool) {
    let message = error.localizedDescription
    guard json else {
      Console.log(message)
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

// MARK: - Deletion

extension CLI {
  private static func previewDeletion(_ target: InstallationTarget, json: Bool) async throws {
    let registry = Registry(reading: Registry.home)
    let preview = try await registry.previewDeletion(for: target)
    if json {
      try printJSON(preview)
    } else {
      print(preview.message)
    }
  }

  private static func delete(
    _ target: InstallationTarget,
    confirmation: DeletionConfirmation,
    json: Bool
  ) async throws {
    let registry = try Registry(home: Registry.home)
    let result = try await registry.delete(for: target) { entry in
      try confirmation.confirm(entry, home: registry.folder)
    }

    Console.clearStatus()
    if json {
      try printJSON(result)
    } else {
      print(result.message)
    }
  }
}

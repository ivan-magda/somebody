import Foundation

struct Validation: Encodable {
    let status = "valid"
    let version = CLI.version
    let profilePath: String
    let summary: Summary
    let plan: Plan
}

struct Failure: Encodable {
    let status = "failed"
    let version = CLI.version
    let profilePath: String?
    let errors: [String]
    let nextStep: String
}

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
        let args = Array(CommandLine.arguments.dropFirst())
        let json = args.contains("--json")
        var path: String?
        do {
            if args == ["--version"] { print(version); return }
            let helpArgs = args.drop { $0 == "install" || $0 == "validate" }
            if helpArgs.count == 1, args.count <= 2, let flag = helpArgs.first, ["--help", "-h"].contains(flag) {
                print(help)
                return
            }
            let options = ["--json", "--new", "--recreate"]
            let positional = args.filter { !options.contains($0) }
            let modes = args.filter { $0 == "--new" || $0 == "--recreate" }
            guard positional.count == 2, !positional[1].hasPrefix("-"),
                  modes.isEmpty || (modes.count == 1 && positional[0] == "install") else { throw Problem(help) }
            let source = positional[1]
            let url = URL(fileURLWithPath: source).standardizedFileURL
            path = source == "vanya" ? nil : url.path
            switch positional[0] {
            case "validate":
                let (profile, _) = try Profile.read(from: url)
                let plan = try Planner.expand(profile)
                let summary = try Summary(plan, profile: profile)
                if json { try output(Validation(profilePath: url.path, summary: summary, plan: plan)) }
                else { print("Valid · \(url.path)\n\(summary.overview)") }
            case "install":
                let mode: InstallMode = modes.first == "--new" ? .copy : (modes.isEmpty ? .primary : .recreate)
                let registry = try Registry(home: Registry.home)
                let file = source == "vanya" ? try registry.vanya(new: mode == .copy, now: Date()) : url
                path = file.path
                let input = try Input(file)
                let report = await Installer(registry: registry, input: input, mode: mode).run()
                if json { try output(report) } else { print(report.description) }
                exit(report.status.exitCode)
            default: throw Problem(help)
            }
        } catch {
            let failure = Failure(profilePath: path, errors: [error.localizedDescription], nextStep: "Check the input and retry.")
            if json { try? output(failure) } else { progress(error.localizedDescription) }
            exit(1)
        }
    }

    static func output(_ value: some Encodable) throws {
        var data = try JSON.encode(value)
        data.append(0x0a)
        FileHandle.standardOutput.write(data)
    }

    static func progress(_ message: String) {
        FileHandle.standardError.write(Data((message + "\n").utf8))
    }
}

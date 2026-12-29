<h1 align="center">Somebody</h1>

<p align="center">
  <strong>A command-line tool for adding test data to the iOS Simulator.</strong><br>
  Run your app on a virtual iPhone that feels like someone’s been using it for a year.
</p>

<p align="center">
  <a href="https://swiftpackageindex.com/ivan-magda/somebody"><img src="https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fivan-magda%2Fsomebody%2Fbadge%3Ftype%3Dswift-versions" alt="Swift versions"></a>
  <a href="https://swiftpackageindex.com/ivan-magda/somebody"><img src="https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fivan-magda%2Fsomebody%2Fbadge%3Ftype%3Dplatforms" alt="Platforms"></a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce) and (prefers-color-scheme: dark)" srcset=".github/demos/minji-dark.jpg">
    <source media="(prefers-reduced-motion: reduce)" srcset=".github/demos/minji-light.jpg">
    <source media="(prefers-color-scheme: dark)" type="image/avif" srcset=".github/demos/minji-dark.avif">
    <source type="image/avif" srcset=".github/demos/minji-light.avif">
    <img src=".github/demos/minji-light.jpg" width="100%" alt="Minji’s two timetables in Photos, her 20:10 flight in Calendar and a reminder to send Joon the time.">
  </picture>
</p>

## Background

When testing an iOS app, you often have to add data to the Simulator by hand or write a script to do it. **Somebody** generates that data for you.

I designed Somebody to work with AI coding agents from the start. You can ask your agent to look at your app, create profiles for a few typical users and set up a simulator for each one. Somebody works best for apps that use data stored on the iPhone, such as photos, contacts, calendar events and reminders.

## Installation

Somebody requires an Apple Silicon Mac running macOS 26 or later. To create a simulator, select full Xcode as your active developer directory and install an iPhone runtime for iOS 26 or later in **Xcode → Settings → Components**.

### Set up with a coding agent

Paste this into Codex or Claude Code.

```text
Install https://github.com/ivan-magda/somebody and its skill for this agent.
Verify both without creating a simulator or changing my project.
```

### Homebrew

```sh
brew install ivan-magda/tap/somebody
```

### Install the skill with npx

Install the [Somebody skill](skills/somebody/SKILL.md) for your user account with [npx skills](https://github.com/vercel-labs/skills). This requires Node.js.

```sh
npx skills add ivan-magda/somebody -g --skill somebody -a codex -a claude-code
```

Omit either `-a` option if you only use one client. Start a [new agent session](#use-a-coding-agent). On first use, the agent offers to install the CLI through Homebrew if it’s missing.

<details>
<summary>Build from source</summary>

The CLI package requires Swift 6.2 or later. Building the Simulator helper requires the iOS 27.3 SDK (Xcode 27.3 or later). The compiled helper runs on iOS 26 or later.

```sh
git clone https://github.com/ivan-magda/somebody.git
cd somebody
make install
export PATH="$HOME/.local/bin:$PATH"
```

`make install` installs the CLI, the signed Simulator helper, the media and the agent skill under `~/.local`. Add the `export` line to your shell profile if needed.

</details>

## Quick start

The built-in profile covers a year of Vanya’s life in Vladivostok. His records are in Russian.

If you installed the skill, ask your agent to `install Vanya with Somebody`. With the CLI, run the command below.

On the first run, Somebody creates a dedicated iPhone Simulator. A helper app on that iPhone requests full Photos access to import Vanya’s media. To handle the prompts yourself, prefix the command with `SOMEBODY_PERMISSIONS=prompt`.

```sh
somebody install vanya
```

1. Wait for `Ready` in Terminal. The first launch can take a few minutes. Watch the elapsed time and current step. Only respond when Somebody says **Action needed**. The helper closes automatically after a successful check.
2. In Xcode, select the `Somebody · Vanya` iPhone with the suffix shown in Terminal.
3. Press **⌘R** to run your app. It requests its own permissions.

**Why is Somebody on the iPhone?** Open it to see the last recorded check and its date. Opening it manually does not import anything or request access. Keep it installed so Somebody can recheck your records and verify this iPhone before deletion.

To put the icon away, touch and hold Somebody, then choose **Remove App → Remove from Home Screen** if available. You can still open it in the App Library. Avoid **Delete App**, which removes the local record identifiers. Tested on iOS Simulator 27.3.

<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce) and (prefers-color-scheme: dark)" srcset=".github/demos/vanya-dark.jpg">
    <source media="(prefers-reduced-motion: reduce)" srcset=".github/demos/vanya-light.jpg">
    <source media="(prefers-color-scheme: dark)" type="image/avif" srcset=".github/demos/vanya-dark.avif">
    <source type="image/avif" srcset=".github/demos/vanya-light.avif">
    <img src=".github/demos/vanya-light.jpg" width="600" alt="A tour of Vanya’s year in Photos, Calendar, Contacts and Reminders after running somebody install vanya.">
  </picture>
</p>

Vanya’s train to Ussuriysk moved from 18:40 to 20:10. He kept both timetables in Photos. You’ll find the new departure in Calendar, his friend Lyosha (Лёша) in Contacts and a task to send him the tickets in Reminders. Look for the calendar and list named **Somebody**.

## Usage

### Install a JSON profile

A profile is a JSON file you can share with a tester reproducing a bug or a designer preparing a demo. It can describe a person like Minji or just the [six videos](examples/six-clips.json) you need to test a picker.

Homebrew includes both example profiles. Run the examples below from this directory.

```sh
cd "$(brew --prefix somebody)/share/somebody"
```

If you built from source, use the repository root instead. To try the opening demo, preview [Minji’s profile](examples/minji.json) and install it. Her flight is on December 28, 2026, at 20:10 Istanbul time.

```sh
somebody validate examples/minji.json
somebody install examples/minji.json
```

`validate` works offline without Xcode and never creates a device. The install command prints the path to the profile. To reproduce the data on another Mac, use the same file and version of Somebody.

Run the same install command again to check the original iPhone. Somebody preserves edits and unrelated records. It identifies a profile by its contents, so even reformatting the JSON creates a separate iPhone.

### Use a coding agent

Start a new session in your app’s directory. In Codex, use `$somebody`. In Claude Code, use `/somebody`. The agent writes the profile outside your project and runs Somebody on your Mac.

<details>
<summary>Link the bundled skill without Node.js</summary>

For Homebrew, set the skill path in your shell.

```sh
skill="$(brew --prefix somebody)/libexec/skills/somebody"
```

For a source install, use the path printed by `make install`. The default is `skill="$HOME/.local/libexec/somebody/skills/somebody"`.

**Codex**

```sh
mkdir -p "$HOME/.agents/skills"
ln -s "$skill" "$HOME/.agents/skills/somebody"
```

**Claude Code**

```sh
mkdir -p "$HOME/.claude/skills"
ln -s "$skill" "$HOME/.claude/skills/somebody"
```

</details>

> $somebody Read my app’s README and look at how the app uses iOS data. Imagine someone who would use it regularly. Set up their simulator with a year of data that reflects their habits. Leave my project unchanged.

If you already have a scenario in mind, describe it directly.

> $somebody Set up Minji’s iPhone for my travel app. She’s a photographer from Seoul. Give her a year of travel photos. Her flight home moved from 18:40 to 20:10. She saved both timetables, updated her calendar and needs to send Joon the new time.

Ask for **a file only** to review the profile before creating a simulator. The agent may need a network connection. Once installed, Somebody can create Vanya’s iPhone or install a saved profile offline.

## Demos

### Test a video picker

> $somebody Add six videos to a new simulator. Put one in January, May and September of both 2025 and 2026. Favorite two. Give five a location and leave one without GPS.

<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce) and (prefers-color-scheme: dark)" srcset=".github/demos/six-dark.jpg">
    <source media="(prefers-reduced-motion: reduce)" srcset=".github/demos/six-light.jpg">
    <source media="(prefers-color-scheme: dark)" type="image/avif" srcset=".github/demos/six-dark.avif">
    <source type="image/avif" srcset=".github/demos/six-light.avif">
    <img src=".github/demos/six-light.jpg" width="600" alt="Six dated videos in Photos, two marked as favorites. The last plays without a location label.">
  </picture>
</p>

Each video shows its date in the frame. The September 2026 clip is a favorite with no location. The stills in the grid came with iOS. To reproduce this example without an agent, install the [six-video profile](examples/six-clips.json) from the [same directory as Minji’s example](#install-a-json-profile).

```sh
somebody install examples/six-clips.json
```

### Open Vanya’s video in another app

VideoCompress reads a video from Vanya’s safari park trip through Photos. In this run it saved a copy that was 35% smaller and verified that the date and location matched the original.

<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce) and (prefers-color-scheme: dark)" srcset=".github/demos/export-dark.jpg">
    <source media="(prefers-reduced-motion: reduce)" srcset=".github/demos/export-light.jpg">
    <source media="(prefers-color-scheme: dark)" type="image/avif" srcset=".github/demos/export-dark.avif">
    <source type="image/avif" srcset=".github/demos/export-light.avif">
    <img src=".github/demos/export-light.jpg" width="600" alt="VideoCompress opens the wild cat video and verifies a smaller copy with the original date and location.">
  </picture>
</p>

<sub>These demos combine Simulator recordings with animated commands and prompts. Setup and compression times are shortened.</sub>

## Managing simulators

| Task | Command |
| --- | --- |
| Check Vanya’s iPhone or restore it after deletion | `somebody install vanya` |
| Start a separate copy of Minji’s iPhone | `somebody install examples/minji.json --new` |
| Replace Minji’s iPhone after deleting it in Device Hub | `somebody install examples/minji.json --recreate` |

`--new` leaves the original iPhone intact. With the built-in `vanya` argument, it starts the story today in Vladivostok. To keep the original dates, use `--new` with the JSON file at the path printed after installation.

### Experimental cloning

```sh
somebody install vanya --clone
```

**Clones can share data.** On iOS 27.3, Safari shared cookies and site storage between clones. The Calendar widget briefly showed another clone’s event and reminder. Use `--new` when you need isolation, and keep sensitive data out of clones.

Like `--new`, each `--clone` creates a separate iPhone and leaves the primary untouched. It uses a shared Simulator template matching the model and iOS runtime build. The first run prepares the template and can take several minutes. Later runs may start faster and download less. Somebody installs the profile only on the copy. If downloads do not settle within five minutes after boot, retry `--clone` to continue preparing the same template. The CLI never switches to `--new` automatically.

Somebody keeps at most two templates per registry. Leave them shut down. To free a slot in Device Hub, remove all copies that depend on a template before removing the template itself. Deleting it first can lose app data on those copies. Find the template UDID in the install output or the `templateUDID` field of the JSON result. The registry also records it in `copy-<UDID>.json` for each clone. Somebody never deletes templates automatically.

### Find a registered iPhone

Run `somebody list` for names, full UDIDs, primary or copy status and removal commands. Use `somebody list --json` for `stateDirectory` and `devices` with each `device`, `kind` and optional `removal`.

This reads the current registry without starting Simulator or checking whether the iPhones still exist. If you set `SOMEBODY_HOME` during installation, use the same directory. Templates are excluded.

### Delete an iPhone

**Deletion removes the entire selected iPhone, including apps and data you added.** Check the device name and UDID before confirming.

Save the removal command printed by `install`. It includes the registry directory and full device ID, so you can use it from another terminal even if the profile file changes. It asks before deleting. For example:

```sh
SOMEBODY_HOME='/Users/me/QA State' somebody delete --udid 12345678-1234-4ABC-8234-1234567890AB
```

Append `--dry-run` to the removal command to preview the name, UDID, registry and consequences. This checks the Simulator inventory without booting the iPhone, deleting data or clearing registrations. It also works with a profile argument. `--dry-run --json` returns `status: "preview"` and `ownershipVerified: false` for a matching target. A missing or mismatched target fails. Use the UDID from the preview for the actual deletion, which rechecks the device and its receipt. Preview and `--yes` cannot be combined.

Use the iPhone's UDID, never the template's. A profile argument selects the **current primary**, even if you last installed a copy:

```sh
somebody delete vanya
```

For a custom profile, pass the original file path, for example `somebody delete examples/minji.json`. If you set `SOMEBODY_HOME` during installation, use the same directory here.

The JSON file and other iPhones stay intact. Use `--udid` to remove a specific `--new` or `--clone` copy. An unknown UDID is an error in the selected registry. If setup stopped before ownership could be verified, inspect the exact UDID in **Xcode → Open Developer Tool → Device Hub**.

## Documentation

- [Profile format](skills/somebody/references/profile.md) and [JSON Schema](skills/somebody/references/profile.schema.json)
- [Minimal dataset](skills/somebody/references/dataset.json) and [recurring events](skills/somebody/references/persona.json)
- [Camera originals and credits](Assets/CREDITS.md)

<details>
<summary>Supported data and media</summary>

Somebody works with dedicated iPhone Simulators. It can’t populate physical devices, iCloud, an app’s private storage or a backend account. Messages, HealthKit, Files and push history are outside its scope.

Somebody generates cards, receipts, posters, timetables and silent three-second H.264 clips at 1080p and 24 fps. Use the bundled camera footage to judge compression quality. Somebody doesn’t download media or import arbitrary files, codecs or Live Photos.

</details>

<details>
<summary>Profile limits and verification</summary>

One UTF-8 JSON file can hold up to 2 MiB. After expansion the limits are 500 contacts, 1,500 events, 500 reminders, 600 stills, 48 videos and 512 MiB of media. Rules can span 36 months. Supported years run from 1900 to 2099.

The helper checks iOS library properties. EXIF and QuickTime tags can differ. iOS controls automatic albums and Memories. Contact references don’t send invitations.

</details>

<details>
<summary>Permissions, dates and troubleshooting</summary>

- If Xcode’s Photos grant has no effect, a UI test taps **Allow Full Access** only on the recognized English Somebody prompt. Follow Terminal if a prompt needs your input. The default timeout is eight minutes.
- If you denied access, open **Settings → Apps → Somebody** on the named iPhone, grant the missing permission and repeat the original install command. With limited Photos access, keep all imported items visible to the helper.
- Sort Photos by date captured. Photos may use extra CPU for a few minutes after import. Calendar displays events in the iPhone’s time zone. Vanya’s 20:10 train in Vladivostok appears at 13:10 in Moscow.
- If the first install was interrupted, repeat the original command. Somebody checks for records it may already have written. It never replaces an unavailable iPhone.
- If a `--new` or `--clone` copy failed, you can’t resume it. Use the reported profile with `--new` for a fresh iPhone or `--clone` for another experimental copy.

</details>

<details>
<summary>JSON output and exit codes</summary>

With `--json`, progress goes to stderr and stdout contains one result. During installation, slow steps repeat every 30 seconds. The report separates total `elapsedSeconds` from `bootSeconds` (when startup completed) and `permissionSeconds`. Media preparation can overlap startup. For validation, `summary` lists counts, groups and estimated payload. The expanded `plan` uses UTC instants.

| Install status | Exit | Meaning |
| --- | ---: | --- |
| `ready` | 0 | The helper read back and verified every requested record. |
| `partial` | 2 | Some records changed, disappeared or could not be verified. Check the reported fields before retrying. |
| `failed` | 1 | Installation did not start or no records were written. |

Retry commands in the install report include the same registry directory, even if setup failed before an iPhone was created. Keep the original profile unchanged when rechecking it.

After installation, `removal` in the JSON report contains `udid`, `kind`, `stateDirectory` and the interactive `command` when available. Keep the command local to the Mac where you installed the iPhone.

For scripts, `somebody delete vanya --yes --json` skips confirmation. Actual deletion requires `--yes` with `--json` or without a terminal. The command exits 0 for `deleted` or `absent` and 1 for `failed`.

</details>

<details>
<summary>Uninstalling Somebody</summary>

Remove any unwanted iPhones before uninstalling the CLI. The CLI may briefly start an iPhone to verify ownership. It refuses to delete a renamed, unavailable or unverified device.

- For Homebrew, run `brew uninstall somebody`.
- For a source install with the default prefix, remove `~/.local/bin/somebody` and `~/.local/libexec/somebody`.
- To remove the skill, run `npx skills remove somebody -g` if you installed it with `npx`. If you linked it manually, remove only the links you created.

Agent profiles and the bindings in `~/Library/Application Support/Somebody` are separate. Keep the bindings to recheck existing installations.

</details>

## Development

On pull requests and pushes to `main`, [CI](https://github.com/ivan-magda/somebody/actions/workflows/ci.yml) runs two checks in parallel on Apple Silicon. Neither creates or boots an iPhone.

- `swift test` checks the CLI package on macOS 26 with Swift 6.2.
- `make check package` checks the full build and archive with Xcode 27.3 and SwiftLint 0.65.1.

Install SwiftLint with `brew install swiftlint`. Run `make format` to format Swift code and `make check` to run strict lint, Swift tests, the signed helper build and CLI checks.

`make package` creates `.build/somebody-macos-arm64.tar.gz`, checks the unpacked installation and prints its SHA-256. To install from that archive, run `./install.sh` in the unpacked `Somebody` directory.

<details>
<summary>Publishing a release</summary>

Update the CLI version in `Sources/somebody/CommandLine/CLI.swift` and `CFBundleShortVersionString` in `Helper/Info.plist`. Push the matching tag in the form `v1.2.3`. The [release workflow](https://github.com/ivan-magda/somebody/actions/workflows/release.yml) runs checks, builds the archive, publishes it with `SHA256SUMS` and updates the [Homebrew formula](https://github.com/ivan-magda/homebrew-tap/blob/main/Formula/somebody.rb).

The tap job uses the `RELEASE_TOKEN` repository secret with **Contents: Read and write** on `ivan-magda/homebrew-tap`. If only that job fails, rerun failed jobs. To sync the latest release later, go to **Actions → Release → Run workflow** on `main` and uncheck the dry run option.

</details>

## License

The [MIT License](LICENSE) covers Somebody’s code, documentation, and original fictional content in the Vanya profile.

The bundled photographs and videos retain their original terms under CC0 1.0 or CC BY-SA 3.0. Before publishing screenshots or recordings that include them, check the [media credits](Assets/CREDITS.md) for each file’s author, source, license, and modifications.

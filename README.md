# Somebody

*An iOS Simulator somebody has already lived in.*

Open your regular iOS build on an iPhone that already has photos, videos, contacts, appointments and reminders. Start with a year in Vanya’s life, ask your agent to invent someone, or specify the exact records an app needs. Each installation has a portable JSON profile.

```sh
somebody install vanya
```

Today Vanya and his friend Lyosha are taking the train from Vladivostok to Ussuriysk. Photos still has both timetables. Calendar shows only the new departure at 20:10. Reminders says to send Lyosha the new tickets. Look for the favorite video from an earlier trip to the safari park.

<p>
  <img src=".github/images/vanya-library.png" width="230" alt="Vanya’s camera roll with a favorite wildcat video, receipts and both timetables">
  <img src=".github/images/vanya-appointment.png" width="230" alt="Calendar showing 20:10 in Vladivostok and 13:10 on the test iPhone">
  <img src=".github/images/vanya-reminders.png" width="230" alt="Reminders to send the updated tickets and the forgotten video">
</p>

## Install on a Mac

Use an Apple Silicon Mac with full Xcode selected and an iPhone runtime installed in **Xcode → Settings → Components**. We tested with macOS 27.3.1, Xcode 27.3 and iOS 26.5. Open Xcode once to finish installing its components.

```sh
git clone https://github.com/ivan-magda/somebody.git
cd somebody
make install
export PATH="$HOME/.local/bin:$PATH"
somebody --version
somebody install vanya
```

Add that `export` line to your shell startup file if needed. If you built a local archive with `make package`, unpack it and run `./install.sh` from its `Somebody` directory instead of building from source. Both routes install the CLI, ad hoc signed Simulator helper, media and skill together. No SDK goes into your app.

1. Wait for `Ready`. On a newly created iPhone, Somebody sets up access for its helper and verifies the imported records. The first launch can take several minutes.
2. Select the named iPhone in Xcode and run your app. It requests its own permissions.
3. In Photos, sort by date captured. In Calendar and Reminders, look for the calendar and list named **Somebody**.

The helper uses iOS APIs inside that Simulator. It closes after a successful import and stays installed to verify future runs. iOS may use several CPU cores for a few minutes while Photos analyzes new media, even after the helper has closed.

For media imports on a new iPhone, Somebody grants its helper full Photos access on that Simulator. If the Xcode grant has no effect, a bundled UI test taps **Allow Full Access** only on the recognized English Somebody prompt. If automatic setup is unavailable, follow the terminal prompt. With limited access, verification requires all imported assets to remain visible. To handle all permission prompts yourself, run `SOMEBODY_PERMISSIONS=prompt somebody install vanya` on first installation.

The profile determines the time zone. Your Mac and Simulator keep their settings. For instance, 20:10 in Vladivostok appears as 13:10 in Moscow. Both refer to the same event.

## Ask an agent

Link the installed skill once for the client you use. Start a fresh session from your normal app directory. The agent needs permission to write a profile outside the project and run the CLI with local CoreSimulator access.

**Codex CLI**

```sh
mkdir -p "$HOME/.agents/skills"
ln -s "$HOME/.local/libexec/somebody/skills/somebody" "$HOME/.agents/skills/somebody"
```

> $somebody Prepare a simulator with six short videos, one in January, May and September of both 2025 and 2026. Favorite two. Give five a location and leave one without GPS.

<p>
  <img src=".github/images/six-clips.png" width="245" alt="Photos with six dated clips and two favorites">
  <img src=".github/images/export.png" width="245" alt="VideoCompress checking a smaller copy of the January video">
</p>

> $somebody Create Maya, a bike courier in Kazan, and set up her simulator. Give her six months of Tuesday-to-Saturday shifts. Yesterday Pasha replaced a wheel for 1,750 rubles. She saved the receipt and his number. Tomorrow she wants to check the spokes.

**Claude Code**

```sh
mkdir -p "$HOME/.claude/skills"
ln -s "$HOME/.local/libexec/somebody/skills/somebody" "$HOME/.claude/skills/somebody"
```

Use `/somebody` in place of `$somebody`. We tested the persona and six-video requests with Claude Code 2.1.358. The primary client was Codex CLI 0.180.0.

Ask for **a file only** to stop after validation. Ask to **prepare a simulator** to install it. A dataset adds just what you request. A persona can have routines, shared events and a history of 1–36 months. Explicit constraints take precedence in both cases. Once the tools are installed, Vanya, validation and installation work offline. Your agent may need its own connection.

## Share a profile

Try the [dataset](skills/somebody/references/dataset.json) or [persona](skills/somebody/references/persona.json) from the checkout.

```sh
profile=skills/somebody/references/dataset.json
somebody validate "$profile" --json
somebody install "$profile"
somebody install "$profile" --new
```

`validate` expands a finite plan without calling Simulator. In JSON, `summary` lists counts, groups and an estimated payload. The concrete records in `plan` use UTC instants. [Profile v1](skills/somebody/references/profile.md) and its [JSON Schema](skills/somebody/references/profile.schema.json) describe the input, including local dates, repeat exceptions and built-in asset names.

- Save the reported profile file in Git or send it to a colleague with the same version of Somebody. It contains the anchor day, time zone, seed, generator version and records or rules. It needs no chat history or extra files.
- A normal repeat checks the original device by saved system identifiers. User changes and unrelated records stay in place. A different file content digest gets a separate iPhone.
- `--new` always makes another copy and leaves the primary unchanged. `somebody install vanya --new` anchors a new story today in Vladivostok. Pass a saved Vanya JSON file with `--new` to reuse the earlier dates.
- If you delete Vanya’s iPhone in Device Hub, run `somebody install vanya` again. Somebody creates a replacement using the saved dates. Changes made only on the deleted phone cannot be recovered. An unavailable iPhone is never replaced.
- For a profile passed by file path, use `--recreate` to replace a deleted primary. This flag refuses to replace a device that still exists.

## Understand the result

| Installation status | Exit | Meaning |
| --- | ---: | --- |
| `ready` | 0 | Every requested record passed read-back. Other stores were skipped. |
| `partial` | 2 | Some records were confirmed, changed, lost or could not be verified. Review the field errors. |
| `failed` | 1 | Installation did not start or no records were written. Check the reported step. |

With `--json`, progress goes to stderr and stdout contains one result. Photos can take minutes to present the initial permission sheet on a newly created Simulator. The default permission timeout is eight minutes. For a denied permission on a primary installation, open **Settings → Apps → Somebody** on the named iPhone, grant the missing access and rerun the original command. When a write’s outcome is uncertain Somebody checks it again without duplicating it. Use a fresh copy to restore the original plan. You cannot resume a failed `--new` copy. Keep it for inspection or remove it. Use the reported file with `--new` to start a separate copy with the original dates.

## Scope and limits

- One UTF-8 JSON file up to 2 MiB, 500 contacts, 1,500 events, 500 reminders, 600 stills, 48 videos and 512 MiB of media after expansion. Rules span at most 36 months. Dates use years 1900–2099.
- Synthetic video is a silent three-second moving H.264 clip at 1080p and 24 fps. Generated cards, posters, timetables and receipts use local data. The [35 camera originals](Assets/CREDITS.md) include three silent videos from Primorye. A generated clip tests selection, sorting, metadata and export. Use camera footage to judge compression quality.
- The helper checks iOS library properties. Import time, system IDs and encoded bytes can differ. No promise of identical EXIF or QuickTime tags, automatic albums or Memories. Names and references do not send invitations.
- Only dedicated iPhone Simulators are supported. No physical phone, iCloud, private app data, Messages, HealthKit, Files, push history, Live Photos, arbitrary codecs, external file paths or media downloads.

## Remove an installation

Run `somebody delete vanya` or `somebody delete ./profile.json`. Check the iPhone name and UDID before confirming. **This permanently deletes the entire primary iPhone, including any apps and data you added.** The profile file and separate `--new` copies stay intact. A later `somebody install vanya` uses the saved dates.

The CLI may briefly boot a powered-off iPhone to verify its receipt. It refuses to delete a renamed, unavailable or unverified device. For separate copies or manual removal, use **Xcode → Open Developer Tool → Device Hub** and match the exact UDID.

For scripts, `somebody delete vanya --yes --json` skips the prompt. It reports `deleted` or `absent` with exit 0, or `failed` with exit 1. Without a terminal, deletion requires `--yes`.

The default prefix is `~/.local`. To uninstall, remove only the `somebody` links you created in your skills directories, `~/.local/bin/somebody` and the installed `~/.local/libexec/somebody` directory. Profiles prepared by an agent and the local bindings and Vanya files in `~/Library/Application Support/Somebody` are separate. Keep the bindings to recheck existing installations.

## Develop

`make check` runs the strict linters (`brew install swiftlint`) and `make test`, which runs Swift Testing and builds the helper. `make format` applies the code style. `make package` creates `.build/somebody-macos-arm64.tar.gz`, checks the unpacked installation and prints its SHA-256.

## License

The [MIT License](LICENSE) covers Somebody’s code, documentation, and original fictional content in the Vanya profile.

The bundled photographs and videos retain their original terms under CC0 1.0 or CC BY-SA 3.0. Before publishing screenshots or recordings that include them, check the [media credits](Assets/CREDITS.md) for each file’s author, source, license, and modifications.

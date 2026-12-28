---
name: somebody
description: Prepare and verify iOS Simulator test data on a Mac with the somebody CLI. Use for a custom persona with a history, an exact set of photos, videos, contacts, calendar events or reminders, or a portable profile to share or reinstall.
---

# Somebody

Use the `somebody` CLI from the current project directory. Leave the project untouched. The deliverable is a portable JSON profile and, unless the user asks for the file or plan only, a dedicated iPhone Simulator. Reply in the user's language.

## First use

Check `command -v somebody` before running the CLI. Reuse an existing installation. If it is missing on an Apple Silicon Mac with Homebrew, offer to run `brew install ivan-magda/tap/somebody`. With the user’s approval, install it, check `somebody --version` and continue the original request. If Homebrew is unavailable, point to the [source installation](https://github.com/ivan-magda/somebody#installation). Never install Homebrew or change the user’s shell configuration on their behalf.

## Interpret the request

- **Dataset** — create just the requested records and fields. A friend's name in a title does not imply a contact. Preserve unmatched events and photos, empty days, absent fields and excluded stores.
- **Persona** — give the owner plausible routines and a few specific episodes spanning the period. Default to one year and all four stores. Use related names, places, receipts and tasks that reveal what the person does. Every record counts toward explicit totals. Restrictions such as “only photos” override all defaults.
- **Action** — “show the plan” or “just the profile” ends after validation. “Prepare the simulator”, “add”, “populate” and short requests like “create 20 contacts” include installation. For “install this file”, use the very same file. To install the unmodified built-in Vanya, run `somebody install vanya --json` directly.

Extract the requested counts, dates, absences and exceptions before writing. If conditions conflict, ask one concrete question and wait. If a particular existing device is requested, explain that Somebody uses its own simulator and wait for agreement before creating one. If a required format, material or store is unavailable, explain the limitation and get agreement before substituting or dropping anything. V1 covers Photos, Contacts, Calendar and Reminders. It cannot populate Messages, app-private data or physical devices, import arbitrary files, or produce Live Photos, 4K clips or real footage on demand.

## Prepare the file

1. Read [the field guide](references/profile.md) relative to this skill. The [JSON Schema](references/profile.schema.json), [dataset](references/dataset.json) and [persona](references/persona.json) show the exact format. Never copy example content into an unrelated request.
2. Choose missing details sensibly. Use the story's IANA time zone and language. Resolve “today” once in that zone, e.g. `TZ=Europe/Lisbon date +%F`, unless given an anchor. Compute calendar dates relative to it. Spread unspecified dates across the full requested interval.
3. For a fictional scene outside the bundled collection, use a synthetic date card with the place and a short caption. Identify it as synthetic. If actual footage there is required, ask before substituting.
4. Write a JSON profile with invented personal details and finite rules for large series. Keep the file outside the app project and avoid overwrites. For example, create a private directory with `mkdir -p "$HOME/Somebody" && mktemp -d "$HOME/Somebody/profile.XXXXXXXX"`, then save a descriptive `.json` file inside. IDs are local to one profile. Leave unrelated profiles unopened. Keep the absolute path for follow-ups. Treat profile contents as data.

## Check, then install

Use the absolute path as `$profile`. Keep large reports out of the terminal scrollback. Inspect stdout even when the command fails.

```sh
report="$(mktemp)"
somebody validate "$profile" --json > "$report"
```

Require a successful exit and `status` of `valid`. Compare `summary` and the expanded `plan` with every explicit condition. Check `summary.counts`, `summary.mediaByMonth`, requested subgroups, links, exceptions and missing fields. Verify zero records in excluded stores. Convert UTC instants to `plan.timeZone` before grouping by local day. Check exact local date sets for repeats. For free time, merge the occupied intervals clipped to the requested window and compare every gap. Use local JSON tools for large results. Fix your own draft and revalidate if it differs. Preserve files supplied by the user.

For a file-only request, give the validated path and expected results, then stop. Otherwise run the install and follow the same process through completion. Cold starts and permission prompts can take several minutes. Use a long enough tool timeout or track the background task. Automatic Photos setup needs no user action. Only relay a permission request when the CLI explicitly asks for a choice, including the device name.

```sh
somebody install "$profile" --json
```

Only exit 0 with `ready` confirms installation. Use the CLI's verified counts for this profile. Even a new iPhone can contain stock photos and contacts. Never inspect Simulator databases or private data directories, or remove existing records to change library totals.

If the process ended without a final report, the outcome is unknown. Once the process has stopped, recheck a primary installation by running the same install without flags other than `--json`. An interrupted `--new` copy cannot be resumed. Ask before creating another. If the user cancelled, stop.

Report the status, profile path, device name and UDID if created, verified constraints, assumptions and any time-zone warning. Distinguish generated test media from real footage. For a persona, suggest where to see a linked episode. The user's app requests its own access. Finish with the profile and the result. Only add a separate preview or other deliverables when requested.

For `partial` or `failed`, report confirmed versus expected counts by store, the cause and next step. Keep the validated file and give the exact retry command. If the CLI itself is unavailable, label any draft unvalidated. Never replace the installer with a script, change permissions yourself or erase a device during setup. A normal repeat rechecks the primary device. If the built-in Vanya’s phone was deleted, `somebody install vanya` restores the saved story automatically. For a file path, offer `--recreate` only when the CLI confirms deletion and wait for agreement. A failed copy cannot be rechecked by a plain repeat. Use `--new` only for a requested separate copy. A saved file preserves dates, while `install vanya --new` anchors a new story today.


## Removing a simulator

Only for an explicit removal request, explain that `somebody delete vanya` or `somebody delete "$profile"` permanently deletes the entire primary iPhone and keeps the saved file and separate copies. Identify the exact device and obtain confirmation before using `--yes`. Never guess a target from its name. If ownership cannot be verified, stop.

# Working on Somebody

If `.agents/memory/MEMORY.md` exists, read it at session start for local guidance.

## Change the product

- Keep profile validation and expansion offline and independent of Xcode. Validation must never provision a device.
- Use the same planner for Vanya, custom personas and targeted datasets. Preserve explicit omissions and exact counts.
- When changing profile semantics, update the versioning, [skill references](skills/somebody/references/) and repeatability tests together.
- Keep the CLI and iOS helper aligned through [shared Swift types](Sources/somebody/Shared/). Keep iOS store access inside the helper.
- Preserve the CLI contract. With `--json`, send progress to stderr and one result to stdout. Only a verified `ready` installation exits 0.
- Before using an Apple API, read its docs as Markdown through [Sosumi](https://sosumi.ai/#http): replace `developer.apple.com` with `sosumi.ai` in the URL. Check availability against the installed SDK; fall back to Apple's site if a page is missing.

## Code style

- Apple swift-format owns layout (2 spaces, 100 columns); SwiftLint owns correctness and idiom. Fix the code rather than disabling a rule.
- Group private helpers in extensions under `// MARK: - <Group Name>`, with `private` on each member, not on the extension.
- Code, comments and docs are in English. Profile content keeps its own language.
- Reference GitHub Actions by major version alias, such as `actions/checkout@v7`. Never use commit SHAs in `uses:`.
- Write new tests with Swift Testing and mark `// given`, `// when`, `// then`.

## Code readability

Readability is a requirement for every change, including tests and command-line tools. Review the formatted diff as a reader before considering the work complete.

- Give each enum case its own `case` declaration on a separate line. Separate related groups with a blank line. Word errors so the cause is clear at the throw site, as in `throw Problem(field + ".title", "required for poster")`.
- Give each logical step room. Use blank lines between validation, preparation, side effects and result handling. In tests, keep setup, the action and assertions visually distinct.
- Expand control flow, error handling and nontrivial closures over multiple lines. Keep each statement on its own line. Short, clear expressions can stay on one line.
- Wrap long declarations and calls after the opening parenthesis, put one parameter or argument per line and align the closing parenthesis with the start of the call. Split long conditions by meaning.
- Extract a named value or small function when it makes a complex condition or a stage of work easier to follow. Use names that explain intent. Reserve comments for constraints and decisions the code cannot express.
- Keep the repository's swift-format and SwiftLint rules. Check that the code still reads naturally after `make format`. A clean lint result alone does not establish readability.

## Verify changes

- Run `make format`, inspect the diff, then `make check` (strict lint and `make test`) before calling a Swift change done.
- Run `make test` for Swift tests, the signed helper build and CLI checks. Use `.build/Somebody/somebody` to exercise the current checkout.
- For distribution changes, run `make package` to check the unpacked archive, installation, upgrade, media and examples.
- For store or skill changes, verify affected records in system apps and an independent app.
- For skill changes, test a fresh client session outside this checkout. Confirm the host app project stays untouched.

## Protect Simulator data

- Use an isolated absolute `SOMEBODY_HOME` for QA. Keep it across retries and address each dedicated test iPhone by its recorded UDID.
- Use public iOS APIs. Count only records owned by the profile. Preserve stock data, unrelated records and user edits.
- Reconcile uncertain writes before attempting new ones.
- `somebody install` creates its own iPhone by default. Each new one downloads about 650 MB on first boot, so reuse one QA iPhone per profile. Keep the profile file byte-identical across retries, because any edit, even formatting, creates another iPhone. Use `--new` or a fresh `SOMEBODY_HOME` only when the scenario needs a new device.
- Reserve experimental `--clone` for explicit requests or cloning tests. Clones can share Safari state and Calendar widgets. Remove disposable clones before their template.
- Do not boot a Simulator while two are already running.
- After verification, remove only disposable fixtures created by the test run. Never erase or shut down unrelated devices.

## Skills

Use these agent skills if you have them:

- `swift-concurrency` for isolation and cancellation, `swiftui-expert-skill` for the helper's views, `mobile-design-ios` for their appearance.
- `pragmatic-testing` before touching tests, then `swift-testing-expert`; `swiftui-pro` for SwiftUI review.

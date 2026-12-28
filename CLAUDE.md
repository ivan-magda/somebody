# Working on Somebody

If `.agents/memory/MEMORY.md` exists, read it at session start for local guidance.

## Change the product

- Keep profile validation and expansion offline and independent of Xcode. Validation must never provision a device.
- Use the same planner for Vanya, custom personas and targeted datasets. Preserve explicit omissions and exact counts.
- When changing profile semantics, update the versioning, [skill references](skills/somebody/references/) and repeatability tests together.
- Keep the CLI and iOS helper aligned through [shared Swift types](Sources/somebody/Shared/). Keep iOS store access inside the helper.
- Preserve the CLI contract. With `--json`, send progress to stderr and one result to stdout. Only a verified `ready` installation exits 0.

## Verify changes

- Run `make test` for Swift tests, the signed helper build and CLI checks. Use `.build/Somebody/somebody` to exercise the current checkout.
- For distribution changes, run `make package` to check the unpacked archive, installation, upgrade, media and examples.
- For store or skill changes, verify affected records in system apps and an independent app.
- For skill changes, test a fresh client session outside this checkout. Confirm the host app project stays untouched.

## Protect Simulator data

- Use an isolated absolute `SOMEBODY_HOME` for QA. Keep it across retries and address each dedicated test iPhone by its recorded UDID.
- Use public iOS APIs. Count only records owned by the profile. Preserve stock data, unrelated records and user edits.
- Reconcile uncertain writes before attempting new ones.
- After verification, remove only disposable fixtures created by the test run. Never erase or shut down unrelated devices.

# Profile v1

Use one UTF-8 JSON object. `somebody validate` checks the schema, real calendar dates, links, installed assets and expanded limits. Omit unused keys. Unknown keys, nulls, blank text and control characters are invalid.

```json
{
  "version": 1, "generator": 1, "kind": "dataset",
  "id": "weekday", "locale": "en_GB", "timeZone": "Europe/London",
  "anchor": "2026-05-08", "seed": 7,
  "reminders": [{"id": "batteries", "title": "Buy batteries"}]
}
```

- Keep all header fields above. `name` optionally labels the device (up to 48 characters). `locale` takes a two-letter language, optionally with region (e.g. `fr_CA`). `seed` is an integer 0–2147483647.
- Use a named IANA region that both systems recognize, such as `Asia/Kolkata` or `America/New_York`. `UTC` and `GMT` also work. Avoid abbreviations such as `PST` and numeric offsets such as `GMT+05:30`.
- For `"kind": "persona"` add a short `owner` string and `historyMonths` (1–36, default 12). **Write the actual history** in the arrays below. Only explicit records and rules produce data. Omit both fields for datasets.
- Every record and rule needs a unique `id` like `market-stall`, lowercase ASCII letter first, then lowercase letters, digits or hyphens, up to 48 characters. Use IDs in references. Put names in visible titles or notes as iOS does not turn these links into invitations.
- Calendar dates use `YYYY-MM-DD`. Times use `YYYY-MM-DDTHH:mm` with optional `:ss`, no offset. Use years 1900–2099 and unambiguous local times in the chosen IANA zone. A `place` is an object with a required `name` and optional numeric `latitude` and `longitude` together. Omit coordinates for missing GPS. Zero is a coordinate.

## Records

Use any combination of the following top-level arrays.

**contacts** — Give at least one of `givenName`, `familyName`, `nickname`, `organization`, `phones`, `emails`. The last two are arrays of up to five strings each. `avatar` is a boolean. For exact name collisions, write separate cards with distinct IDs.

**contactGroups** — Generate bulk contacts with `count`, optional `phonesPerContact` (0–3, default 1), `email` and `avatar` booleans, and optional `organization`. Generated names are Russian for `ru`, Japanese for `ja`, otherwise English. Subtract explicit cards from the total before splitting the remainder into groups. Check the expanded names and phone counts.

**events** — Give `title`, local `start` and duration `minutes` (1–10080). Optional `place`, `notes`, `contactIDs` array of distinct IDs and `recurrence`. The recurrence object needs an inclusive end date `through` within 36 months and a `weekdays` array (Monday 1 through Sunday 7). Optional `ordinal` 1–5 selects that occurrence of the weekday per month. To move an occurrence, remove the original with `except` and add the replacement with `include`. Both take distinct dates within the interval. A date cannot be both removed and added. The date in `start` sets the inclusive lower bound and its time applies to every occurrence.

**reminders** — Give `title`. Omit `due` for an undated task or supply a date or local date-time. Omit `completedAt` for an open task or supply a local date-time to mark when finished. Optional `notes`, `contactID`, `eventID`, `mediaID` link to individual records. For a recurring event or its linked media, use the expanded ID `<id>.YYYY-MM-DD` from the plan, using the new date after a move. For generated contacts and monthly series, copy the specific expanded IDs from the plan too.

**media** — Give a `template` and exactly one timing method.

- `capturedAt` supplies an explicit local date-time. Optionally link a nonrecurring event with `eventID`. Set `place` separately.
- `eventID` with `offsetMinutes` (−10080 to 10080) produces one asset per occurrence relative to its start, following schedule changes and inheriting its place by default. For an image during an event, choose an offset from zero to strictly less than its duration.

Optional `favorite` defaults to false. Set `place` and `contactID` as needed. Keep `title` within 48 characters. Only posters, receipts and timetables accept `detail` (72 characters) and `value` (32). Prefer short, legible text.

| `template` | What appears in Photos |
| --- | --- |
| `date` | A synthetic image with local date and month color. Optional title. |
| `clip` | Three-second moving test video with local date (silent H.264 MOV, 1080p, 24 fps). Optional title. |
| `poster` | Poster with required title. Set `displayDate` and `value` to show an event's date and time instead of the capture time. |
| `receipt` | Receipt with title for the item or service and value for the full amount including currency. |
| `timetable` | Route as title, `HH:mm` as value. Use `displayDate` for the travel date if different from capture. |
| `bundled` | Real camera media. Supply `asset` from the list below and omit artwork fields including title. |

**monthly** — Generate regular series with `from` (first `YYYY-MM`), `months` (1–36) and `perMonth` (1–100). Optional `skipMonths` is an array of `YYYY-MM` within the interval. Optional `template` is `date` (default) or `clip`. Optional `place`, `favorite`, `title` apply to all. Rules fill whole months, even after the anchor. For past history, end at the last full month and add explicit records for partial months.

## Bundled media

These are specific scenes in and around Vladivostok. Use filenames alone. Do not pass a path or URL or imply that a date card is a real photograph.

- Silent videos — `cat.mov` (wild cat), `bears.mov`, `train.mov`.
- Safari park and ponds — `raccoon.jpg`, `wildcat.jpg`, `park.jpg`, `lotuses.jpg`, `ponds.jpg`.
- City and harbour — `locomotive.jpg`, `fountain.jpg`, `shore.jpg`, `yard.jpg`, `ship.jpg`, `quay.jpg`, `terminal.jpg`, `ferry.jpg`, `aquarium.jpg`, `dome.jpg`, `boardwalk.jpg`, `bridge.jpg`, `city.jpg`, `wires.jpg`, `night.jpg`, `lights.jpg`, `treetops.jpg`, `bay.jpg`.
- Coast — `cape.jpg`, `rocks.jpg`, `cliffs.jpg`, `ice.jpg`, `lighthouse.jpg`, `beacon.jpg`, `moon.jpg`, `starfish.jpg`, `pebbles.jpg`.

## Limits

After expansion, at most 500 contacts, 1500 events, 500 reminders, 600 stills and 48 videos. Maximum input 2 MiB, media 512 MiB. Text fields allow up to 200 Unicode code points unless otherwise specified, notes up to 1000.

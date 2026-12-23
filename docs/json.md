# JSON report

`waxen MyApp.dmg --json` prints the full report. [`diagnosis-v1.json`](diagnosis-v1.json) is its schema, with every field and every value a field can have.

```sh
waxen MyApp.dmg --json | jq -r .verdict.kind
```

## What to rely on

- `verdict.kind`: `trusted`, `cautious`, `unsigned`, `tampered`, `broken` or `unknown`.
- `verdict.findingID` and `findings[].id`, such as `signature.invalid`. Sentences can be reworded; IDs stay.
- `launchStatus`: `clean`, `blocked` or `inconclusive`. `blocked` exits with `1`.
- `installer`: the package itself, for a `.pkg`. `bundle` is the app, also when it was found inside a disk image or installer.

A field without a value is left out.

## The download date

`quarantine.downloadedAt` is the date to use: ISO 8601 in UTC, such as `2026-11-03T09:12:00Z`.

`quarantine.timestamp` is the same moment in seconds since 1 January 2001 UTC, not 1970. Read as Unix time it is 31 years off. Add `978307200` to convert it. It stays as it is for scripts that already do.

## Versions

`schemaVersion` changes apart from the waxen version. Version 1.x only adds fields and never changes what one means. A removed or changed field would be 2.0.

- **1.1** (waxen 0.4.0) adds `verdict`, `installer`, `container.quarantine` and `quarantine.downloadedAt`, and lists the values of fields that were free text.
- **1.0** (waxen 0.1.0) is the first version. Its reports still pass the current schema.

The schema refuses fields it doesn't know, so check a report against the schema from the same waxen or a newer one. The `$id` inside the file is a name, not an address, and keeps its old path.

## Before sharing a report

It holds full paths and signing names. `--share` prints a short version with file names only.

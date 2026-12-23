# Testing

```sh
swift test
swift build -c release
bash scripts/test-action.sh
bash scripts/test-schema.sh /tmp/waxen-schema
bash scripts/integration-macos.sh /tmp/waxen-integration
/bin/bash scripts/test-completions.sh
```

None of it needs a Developer ID or administrator rights, and none of it touches an installed app. The scripts empty the folder you give them.

## What runs where

- **`swift test`** covers the parsers, the rules and the wording. Most tests feed in text that Apple's tools really printed. The installer tests build real packages with `pkgbuild`, and check one of Apple's own from Xcode when it is there.
- **`integration-macos.sh`** builds real apps, signs them ad hoc, changes one after signing, leaves a helper unsigned in another, and wraps one in a disk image and an installer.
- **`test-schema.sh`** checks a real report against [`diagnosis-v1.json`](diagnosis-v1.json) and that an unknown field is refused. `validate-report.py` knows only the parts of JSON Schema that file uses.
- **`make-fixtures.sh`** writes small broken and unsigned samples to try by hand. They are not runnable apps.

Test finding IDs, status, severity and exit codes, not only sentences.

## By hand

Without a Developer ID, no test can cover a real notarized download. Before a release, check one on a Mac that has never seen it. Work on copies, and compare waxen with `codesign`, `pkgutil`, `spctl` and `stapler`.

## Speed

```sh
bash scripts/benchmark.sh /tmp/waxen-benchmark MyApp.app
```

It times made-up apps five times and each app you name once. The time goes into Apple's tools, mostly one `codesign` per signed part inside the app. Say which Mac, macOS and app a number comes from.

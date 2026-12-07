# Contributing

## What you need

1. macOS 13 or newer
2. Apple Silicon recommended
3. Swift 5.9 or newer
4. Xcode Command Line Tools, for tests that call Apple’s signing tools

You can compile parser tests on Linux. Those builds cannot collect real signing, Gatekeeper, notarization, or quarantine evidence.

## Before a pull request

```bash
swift test
swift build -c release
python3 -m json.tool Schemas/diagnosis-v1.json >/dev/null
ruby -c Formula/waxen.rb
mandoc -T lint man/waxen.1
bash Scripts/test-action.sh
```

Generated fixtures (unsigned on purpose):

```bash
sh Scripts/make-fixtures.sh /tmp/waxen-fixtures
.build/release/waxen diagnose /tmp/waxen-fixtures/Valid.app --json
.build/release/waxen diagnose /tmp/waxen-fixtures/Valid.dmg --json
.build/release/waxen diagnose /tmp/waxen-fixtures/Valid.pkg --json
```

If you change how macOS security evidence is collected, also run Apple’s own tools on *copies* of real apps: `codesign`, `spctl`, `xcrun stapler`, and `xattr`. Do not modify an installed original.

## Tests

Prefer stable fixtures and fake command runners. Add a real-app test only when the fixture is safe to generate and the result is stable on supported macOS versions.

Keep these apart in reports and assertions:

1. Confirmed facts
2. Inferences
3. Warnings
4. Evidence that could not be collected
5. Inconclusive evidence

A missing tool, a timeout, or a permission error is not proof the app is malicious or unsigned.

## Docs

GitHub Flavored Markdown. Direct sentences. No emoji. No em dash. Say when behavior depends on the macOS version, and say what this release does not cover.

The documentation index is [Documentation/README.md](Documentation/README.md). Keep it in step when you add or rename a document.

## Repository layout

1. `Sources/WaxenCore` is the engine and `Sources/waxen` is the executable entry point.
2. `Tests/WaxenCoreTests` covers parsing, inspection, diagnosis, verdicts, and rendering.
3. `Formula/waxen.rb` is the Homebrew formula. It installs the tagged release source archive, so update its URL and `sha256` when a release is published.
4. `action.yml` and `action/` wrap the CLI for GitHub Actions.
5. `Schemas`, `Scripts`, `Documentation`, `completions`, and `man` hold the supporting files.

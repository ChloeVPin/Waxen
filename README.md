<img src="assets/waxen.svg" alt="Waxen" width="64">

# Waxen

Find out why macOS won't open an app, disk image, or installer. Reads signatures, notarization, Gatekeeper, quarantine, and app structure, and changes nothing.

## Install

```sh
brew tap ChloeVPin/waxen https://github.com/ChloeVPin/waxen
brew install waxen
```

Or build from source:

```sh
swift build -c release
.build/release/waxen ~/Downloads/MyApp.dmg
```

Requires macOS 13 or newer and the Xcode Command Line Tools. The formula builds from source; no prebuilt notarized binary is published yet. If Homebrew asks you to trust the tap, run `brew trust ChloeVPin/waxen`.

## Usage

```sh
waxen ~/Downloads/MyApp.dmg
```

```
● Nobody signed this app.

  MyApp.app has no signature at all, so macOS can't tell who made it or
  check that nothing changed. macOS calls unsigned downloads "damaged".
  Open-source and hobby apps are often unsigned. A missing signature says
  nothing about whether the app is safe.

  Made by           Nobody (unsigned)
  Checked by Apple  No
  Downloaded        Safari · 3 Nov 2026

  → Only open it if you trust where you got it. Try opening it once, then go
    to System Settings → Privacy & Security and click Open Anyway.
```

More detail:

```sh
waxen MyApp.app --details   # every check, finding, and piece of evidence
waxen MyApp.app --share     # Markdown to paste into a bug report
waxen MyApp.app --json      # stable machine-readable report
waxen finder install        # right-click apps in Finder
```

## Documentation

[Docs](Documentation/README.md) · [JSON schema](Schemas/diagnosis-v1.json) · [GitHub Action](action/README.md) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md)

## License

MIT

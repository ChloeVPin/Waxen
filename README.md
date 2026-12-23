<img src="assets/waxen.svg" alt="Waxen" width="64">

# Waxen

Find out why macOS won't open an app, disk image or installer.

```
$ waxen "Moss Notes.dmg"
● Nobody signed this app.

  Moss Notes.app has a placeholder signature with no developer name on it,
  so macOS can't tell who made it. macOS may call a download like this
  "damaged". Open-source and hobby apps are often unsigned. A missing
  signature says nothing about whether the app is safe.

  Made by           Nobody (placeholder signature)
  Checked by Apple  No
  Downloaded        Safari · Nov 3, 2026

  → Only open it if you trust where you got it. Try opening it once, then go
    to System Settings → Privacy & Security and click Open Anyway.

  If you made this app: Sign with Developer ID. Sign the completed app with
  a Developer ID Application identity before notarization.

  More: waxen 'Moss Notes.dmg' --details
```

It only reads. It never changes or runs what it checks.

## Install

With [Homebrew](https://brew.sh), on macOS 13 or newer:

```sh
brew tap ChloeVPin/waxen https://github.com/ChloeVPin/Waxen
brew install waxen
```

If Homebrew asks you to trust the tap, run `brew trust ChloeVPin/waxen`. It builds Waxen on your Mac, because there is no notarized download yet.

Or build it yourself with the Xcode Command Line Tools:

```sh
git clone https://github.com/ChloeVPin/Waxen.git
cd Waxen
swift build -c release
.build/release/waxen ~/Downloads/MyApp.dmg
```

## Use

```sh
waxen MyApp.dmg             # one plain answer
waxen MyApp.dmg --details   # the answer, then every check behind it
waxen MyApp.dmg --share     # Markdown for a bug report
waxen MyApp.dmg --json      # the full report, for scripts
waxen finder install        # right-click a file in Finder instead
```

## Docs

[JSON report](docs/json.md) · [GitHub Action](docs/action.md) · [How it works](docs/architecture.md) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md)

## License

[MIT](LICENSE)

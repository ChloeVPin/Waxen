# Contributing

You need macOS 13 or newer, Swift 5.9 or newer, and the Xcode Command Line Tools.

## Before a pull request

```sh
swift test
swift build -c release
bash scripts/test-action.sh
/bin/bash scripts/test-completions.sh
mandoc -T lint share/man/waxen.1
```

[Testing](docs/testing.md) has the rest. If you change how waxen reads macOS security, compare it with Apple's own tools on a copy of a real app, never on the installed one.

## What to keep

- waxen only reads. The one exception is `waxen finder install` and `uninstall`.
- A missing tool, a timeout or a permission error is not proof that something is wrong with the app.
- Say facts as facts and guesses as guesses.
- If you change an option, change the help, the man page and the three completions in `share/` too.
- The [JSON report](docs/json.md) only grows.

Write short, plain sentences. No emoji and no em dashes. Say so when something depends on the macOS version.

## Where things are

`Sources/WaxenCore` is the engine, `Sources/waxen` the program, and [How it works](docs/architecture.md) explains both. `action.yml` and `scripts/action.sh` are the GitHub Action. `Formula/waxen.rb` is the Homebrew formula and points at a published release, so it changes [after a release](docs/releasing.md).

## What changed

## Why

## Checks

- [ ] `swift test`
- [ ] `swift build -c release`
- [ ] `bash scripts/test-action.sh` (if the action changed)
- [ ] `python3 -m json.tool docs/diagnosis-v1.json >/dev/null` (if the schema changed)
- [ ] README, `share/` (man page and completions) and CHANGELOG updated where behavior changed
- [ ] waxen still only reads the target (the one exception is `waxen finder install` / `uninstall`)

## Related issues

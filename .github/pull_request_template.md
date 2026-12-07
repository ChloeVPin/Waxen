## What changed

## Why

## Checks

- [ ] `swift test`
- [ ] `swift build -c release`
- [ ] `bash Scripts/test-action.sh` (if the action changed)
- [ ] `python3 -m json.tool Schemas/diagnosis-v1.json >/dev/null` (if the schema changed)
- [ ] README, man page, completions, and CHANGELOG updated where behavior changed
- [ ] waxen still only reads the target (the one exception is `waxen finder install` / `uninstall`)

## Related issues

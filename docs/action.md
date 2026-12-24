# GitHub Action

Fail a macOS job when the app, disk image or installer you built wouldn't open. The file is only read.

```yaml
- uses: ChloeVPin/Waxen@v0.4.0
  with:
    path: dist/MyApp.dmg
```

It needs a `macos-*` runner. The answer goes into the job summary. If `waxen` isn't installed, the action builds it from its own source.

## Inputs

| Name | Default | Meaning |
| --- | --- | --- |
| `path` | required | The `.app`, `.dmg` or `.pkg` to check |
| `binary` | empty | A `waxen` to use instead of the installed or built one |
| `json` | `true` | Write a [JSON report](json.md). `false` writes the `--details` text |
| `report-path` | `waxen-report.json` | Where the report goes |
| `fail-on-blocker` | `true` | Fail when something confirmed stops the file from opening |
| `fail-on-error` | `true` | Fail when waxen couldn't check |

## Outputs

| Name | Meaning |
| --- | --- |
| `verdict` | `trusted`, `cautious`, `unsigned`, `tampered`, `broken` or `unknown` |
| `launch-status` | `clean`, `blocked` or `inconclusive`, with a JSON report |
| `exit-code` | The exit code of waxen |
| `report-path` | Where the report is |

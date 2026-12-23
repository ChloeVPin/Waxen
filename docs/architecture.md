# How waxen works

waxen collects facts, decides what they mean, then says it. The three steps stay apart, so rewording a sentence can't change a diagnosis.

1. **Collect.** `BundleInspector` reads the target. `ContainerInspector` mounts a `.dmg` read-only or unpacks a `.pkg` into a temporary folder, and looks for an app inside. `InstallerInspector` judges the package itself. `MachOInspector` parses the program's header without running it.
2. **Decide.** `DiagnosisComposer` turns findings into a launch status. `VerdictBuilder` turns the finished report into one of six verdicts. Neither changes the findings.
3. **Say.** `ReportRenderer` prints the verdict, `--details`, `--share` or `--json`. `Page` holds the layout: one indent, one label column, at most 76 columns of prose.

## Whose word it takes

Apple's own tools answer, with fixed paths and time limits. Their output is kept word for word as evidence.

| Question | Tool |
| --- | --- |
| Is the app signed, by whom, and unchanged? | Security.framework, `codesign` |
| Is the installer signed, by whom, and unchanged? | `pkgutil --check-signature` |
| Would macOS open it? | `spctl --assess`, as `execute` for apps and `install` for installers |
| Is Apple's notarization ticket attached and valid? | `stapler validate` |
| Was it downloaded, when, and by what? | the `com.apple.quarantine` mark |

`stapler` and `spctl` may contact Apple. The file is never uploaded.

## Rules

- **A blocker needs proof.** Only a failed finding with `blocker` severity makes a file `blocked`. A missing tool, a timeout or no connection means "couldn't check", never "bad".
- **The download mark is a trigger, not the cause.** It makes the warning appear. Something else is wrong.
- **A strict signature failure wins** over a second source that says yes. One exception: Finder labels and custom icons fail `codesign --strict` without changing anything, so if the ordinary check passes, waxen reports the label and not tampering.
- **"Changed after signing" needs a signature.** A file that was never signed and can't be read is broken, not tampered with.
- **An installer stands on its own signature.** No app inside is normal. Its own checksum beats Gatekeeper, which can accept a signed package that was cut short.
- **An Intel-only app is a warning.** waxen doesn't check whether Rosetta is installed.

## Verdicts

The first rule that fits decides. For an app:

1. Revoked certificate, or signed contents that no longer match: `tampered`
2. A missing or malformed part: `broken`
3. No signature, or an ad hoc one: `unsigned`
4. Parts inside that are unsigned or signed by another team: `broken`
5. Rejected by Gatekeeper although notarized: `unknown`
6. Signed, not notarized, and rejected or marked as downloaded: `cautious`
7. Everything passed: `trusted`
8. Anything else: `unknown`

An installer is judged first, on its signature: damaged is `broken`, changed or revoked is `tampered`, unsigned or signed by an unknown certificate is `unsigned`, not notarized or expired is `cautious`. If the installer is fine and the app inside isn't, the app's verdict is shown.

Advice only names steps Apple supports, such as Open Anyway. It never suggests removing the download mark or turning Gatekeeper off.

## Not covered

System logs, privacy permissions (TCC), the sandbox, App Translocation, ZIP archives, iPhone and iPad apps, and why Apple refused to notarize something.

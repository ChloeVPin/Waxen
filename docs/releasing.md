# Releasing

The formula installs from a published archive, so its checksum can only be filled in after the release exists. The order matters.

1. Set the version in `Sources/WaxenCore/Version.swift` and `share/man/waxen.1`, and write it up in `CHANGELOG.md`. `swift test` fails if the first two differ.
2. Run everything in [testing](testing.md), then merge to `main` and wait for its checks.
3. Tag that commit and push the tag:

   ```sh
   git tag v0.4.0
   git push origin v0.4.0
   ```

   The Release workflow tests again and publishes `waxen-0.4.0-source.tar.gz` with `SHA256SUMS`.
4. Get the checksum, and make sure the archive matches it:

   ```sh
   gh release download v0.4.0 --dir /tmp/waxen-release
   (cd /tmp/waxen-release && shasum -a 256 -c SHA256SUMS && cat SHA256SUMS)
   ```

5. Put the new address and checksum in `Formula/waxen.rb`, and the new tag in [action.md](action.md). Check with `brew style Formula/waxen.rb` and push to `main`.
6. Check that `brew update && brew upgrade waxen`, `brew install --HEAD waxen` and the Action at the new tag all work.

Until step 5, `brew install waxen` gives the version before. Nothing is broken in between.

If the tag's workflow fails, fix it on `main` and release the next patch version. Don't move a published tag.

## Signed and notarized builds

Not set up. The workflow only publishes source and says so. To turn it on, a Developer ID Application certificate and an App Store Connect API key are needed:

- Secrets: `APPLE_CERTIFICATE_P12_BASE64`, `APPLE_CERTIFICATE_PASSWORD`, `APPLE_API_KEY_ID`, `APPLE_API_ISSUER_ID`, `APPLE_API_KEY_CONTENT` (the `.p8` file in base64), `KEYCHAIN_PASSWORD`
- Variables: `DEVELOPER_ID_APPLICATION`, such as `Developer ID Application: Example Company (TEAMID)`, and `RELEASE_CREDENTIALS_CONFIGURED=true`

`scripts/release-signed.sh` then builds with Hardened Runtime, notarizes and staples a disk image, and stops with code `78` if anything is missing. The formula still needs the source archive, which the signed job doesn't publish.

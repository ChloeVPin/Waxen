import Foundation

/// Judges an installer package itself, before anything inside it.
///
/// Two of Apple's own answers decide: `pkgutil --check-signature` says who
/// signed the package and whether it still matches, and Gatekeeper says
/// whether macOS would open it. Neither one installs or changes anything.
struct InstallerInspector {
    private let runner: CommandRunning

    init(runner: CommandRunning = ReadOnlyCommandRunner()) {
        self.runner = runner
    }

    func inspect(path: String) -> (InstallerInspection, [Evidence], [Finding]) {
        let result = runner.run("/usr/sbin/pkgutil", arguments: ["--check-signature", path], timeout: 60)
        let output = [result.stdout, result.stderr].filter { !$0.isEmpty }.joined(separator: "\n")
        let gatekeeper = GatekeeperInspector(runner: runner).inspect(path: path, subject: .installer)

        let status = Self.status(in: output)
        let signature = result.launchError != nil
            ? InstallerSignature.unavailable
            : Self.signature(status: status, output: output, gatekeeperDetail: gatekeeper.0.detail ?? "")
        let identity = Self.signer(in: output)
        let inspection = InstallerInspection(
            signature: signature,
            status: status,
            identity: identity,
            teamID: identity.flatMap(Self.teamID),
            notarized: Self.notarized(signature: signature, output: output, gatekeeper: gatekeeper.0),
            gatekeeper: gatekeeper.0
        )
        let evidence = Evidence(
            id: "installer.signature",
            kind: .security,
            source: path,
            detail: output.isEmpty ? "pkgutil returned no details." : output
        )
        return (inspection, [evidence] + gatekeeper.1, [Self.finding(signature)] + gatekeeper.2)
    }

    // MARK: - Reading pkgutil

    /// `   Status: signed Apple Software` → `signed Apple Software`.
    static func status(in output: String) -> String? {
        for line in output.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("Status: ") {
                return String(trimmed.dropFirst("Status: ".count))
            }
        }
        return nil
    }

    /// The first certificate in the chain is the one that signed the package.
    static func signer(in output: String) -> String? {
        for line in output.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("1. ") {
                return String(trimmed.dropFirst("1. ".count))
            }
        }
        return nil
    }

    /// `Developer ID Installer: Jane Doe (ABCDE12345)` → `ABCDE12345`.
    static func teamID(_ identity: String) -> String? {
        guard identity.hasSuffix(")"), let open = identity.lastIndex(of: "(") else { return nil }
        let candidate = identity[identity.index(after: open)...].dropLast()
        let isTeamID = candidate.count == 10 && candidate.allSatisfy { $0.isASCII && ($0.isUppercase || $0.isNumber) }
        return isTeamID ? String(candidate) : nil
    }

    static func signature(status: String?, output: String, gatekeeperDetail: String) -> InstallerSignature {
        guard let status = status?.lowercased() else {
            return output.localizedCaseInsensitiveContains("could not open package") ? .damaged : .unavailable
        }
        if status == "no signature" { return .unsigned }
        if status.contains("revoked") { return .revoked }
        if status.contains("invalid") {
            // pkgutil says "invalid" for any package whose contents don't add
            // up, signed or not. Only a signed one can have been changed after
            // signing, and Gatekeeper knows which it is.
            let neverSigned = gatekeeperDetail.isEmpty ||
                gatekeeperDetail.localizedCaseInsensitiveContains("no usable signature")
            return neverSigned ? .damaged : .changed
        }
        if status.contains("untrusted") { return .untrusted }
        if status.contains("expired") { return .expired }
        return status.hasPrefix("signed") ? .trusted : .unavailable
    }

    static func notarized(signature: InstallerSignature, output: String, gatekeeper: GatekeeperInspection) -> Bool? {
        let detail = gatekeeper.detail ?? ""
        if output.localizedCaseInsensitiveContains("trusted by the Apple notary service") ||
            detail.localizedCaseInsensitiveContains("source=Notarized") {
            return true
        }
        switch signature {
        case .unsigned, .untrusted, .damaged:
            return false
        case .trusted, .expired, .revoked, .changed:
            return detail.localizedCaseInsensitiveContains("source=Unnotarized") ? false : nil
        case .unavailable:
            return nil
        }
    }

    // MARK: - Finding

    private static func finding(_ signature: InstallerSignature) -> Finding {
        func make(
            _ id: String,
            _ status: FindingStatus,
            _ severity: Severity,
            _ title: String,
            _ explanation: String,
            fix: SuggestedAction? = nil
        ) -> Finding {
            Finding(
                id: id,
                status: status,
                severity: severity,
                confidence: status == .unavailable ? .low : .confirmed,
                title: title,
                explanation: explanation,
                evidenceReferences: ["installer.signature"],
                suggestedActions: fix.map { [$0] } ?? []
            )
        }
        let sign = SuggestedAction(
            id: "installer.sign",
            title: "Sign the installer",
            detail: "Use a Developer ID Installer certificate with productsign, then notarize the package and staple the ticket."
        )
        let rebuild = SuggestedAction(
            id: "installer.rebuild",
            title: "Build the installer again",
            detail: "Sign the finished package last, and compare the upload with the file you built."
        )
        switch signature {
        case .trusted:
            return make("installer.signed", .passed, .information, "Installer signature is valid",
                        "The package is signed and nothing in it changed since.")
        case .unsigned:
            return make("installer.unsigned", .failed, .blocker, "Installer is unsigned",
                        "The package has no signature, so macOS can't tell who made it.", fix: sign)
        case .untrusted:
            return make("installer.untrusted", .failed, .blocker, "Installer is signed by someone macOS doesn't know",
                        "The certificate wasn't issued by Apple, so the name on it proves nothing.", fix: sign)
        case .expired:
            return make("installer.expired", .warning, .warning, "Installer certificate has expired",
                        "The package was signed with a certificate that is no longer valid.",
                        fix: SuggestedAction(
                            id: "installer.sign-again",
                            title: "Sign the installer again",
                            detail: "Use a current certificate and a trusted timestamp, so the signature outlives the certificate."
                        ))
        case .revoked:
            return make("installer.revoked", .failed, .blocker, "Installer certificate was revoked",
                        "Apple withdrew the certificate this package was signed with.", fix: sign)
        case .changed:
            return make("installer.changed", .failed, .blocker, "Installer changed after it was signed",
                        "The contents no longer match the signature. The file may be cut short, damaged or altered.", fix: rebuild)
        case .damaged:
            return make("installer.damaged", .failed, .blocker, "Installer is damaged",
                        "macOS can't read this file as a complete installer package.", fix: rebuild)
        case .unavailable:
            return make("installer.unavailable", .unavailable, .error, "Installer signature could not be checked",
                        "pkgutil didn't give an answer waxen understands.")
        }
    }
}

import Foundation

/// The facts behind an answer, in words, for `--details` and `evidence`.
struct DetailSections {
    struct Section {
        let title: String
        let facts: [(label: String, value: String)]
    }

    let report: DiagnosticReport
    let builder: VerdictBuilder

    func all(verdict: Verdict?) -> [Section] {
        var sections = [file]
        let mobile = report.findings.contains { $0.id == "target.mobile-app" }
        if let bundle = report.bundle, !mobile {
            sections.append(Section(title: report.container == nil ? "App" : "App inside", facts: app(bundle)))
        }
        sections.append(Section(title: "This check", facts: check(verdict)))
        return sections
    }

    private var file: Section {
        var facts = [(label: "Path", value: report.target.inputPath), (label: "Kind", value: Self.kind(report.target.kind))]
        if let installer = report.installer {
            facts.append(("Signature", Self.sentence(installer.status ?? installer.signature.rawValue)))
            if let identity = installer.identity { facts.append(("Certificate", identity)) }
            facts.append(("Gatekeeper", Self.gatekeeper(installer.gatekeeper)))
        }
        if let quarantine = report.container?.quarantine {
            facts.append(("Download mark", mark(quarantine)))
        }
        if let container = report.container, report.bundle == nil {
            facts.append(("App inside", container.available ? "None" : "Couldn't look inside"))
        }
        return Section(title: "File", facts: facts)
    }

    private func app(_ bundle: BundleInspection) -> [(label: String, value: String)] {
        var facts: [(label: String, value: String)] = []
        if report.container != nil {
            facts.append(("Path", AppleOutput.withoutTemporaryPaths(bundle.bundlePath, in: report)))
        }
        facts.append(("Info.plist", bundle.infoPlistValid ? "Fine" : bundle.infoPlistReadable ? "Damaged" : "Missing or unreadable"))
        facts.append(("Identifier", bundle.bundleIdentifier ?? "None"))
        facts.append(("Program", bundle.executableName.map { $0 + (bundle.executableExists ? "" : " (missing)") } ?? "None"))
        if let macho = bundle.macho {
            facts.append(("Built for", macho.architectures.isEmpty ? (report.findings.contains { $0.id == "macho.script" } ? "Any Mac (it's a script)" : "Not a Mac program") : macho.architectures.map(Self.architecture).joined(separator: ", ")))
            if let minimum = macho.minimumOSVersion { facts.append(("Needs", "macOS \(Self.version(minimum)) or newer")) }
        }
        guard let security = bundle.security else { return facts }
        let signature = security.signature
        facts.append(("Signature", Self.signature(signature.state)))
        if let identity = signature.identity { facts.append(("Certificate", identity)) }
        if !signature.nested.pathsChecked.isEmpty { facts.append(("Parts inside", Self.parts(signature.nested))) }
        if let hardened = signature.hardenedRuntime { facts.append(("Hardened Runtime", hardened ? "On" : "Off")) }
        facts.append(("Apple's ticket", Self.ticket(security.notarization.staple)))
        facts.append(("Gatekeeper", Self.gatekeeper(security.gatekeeper)))
        if report.container == nil { facts.append(("Download mark", mark(security.quarantine))) }
        return facts
    }

    private func check(_ verdict: Verdict?) -> [(label: String, value: String)] {
        var facts: [(label: String, value: String)] = []
        if let verdict {
            facts.append(("Verdict", verdict.kind.rawValue + (verdict.findingID.map { " (\($0))" } ?? "")))
        }
        facts.append(("Exit code", String(report.exitCode.rawValue)))
        facts.append(("waxen", report.toolVersion))
        let system = report.environment.operatingSystem
            .replacingOccurrences(of: "Version ", with: "")
            .replacingOccurrences(of: "(Build ", with: "(")
        facts.append(("macOS", "\(system), \(report.environment.appleSilicon ? "Apple silicon" : "Intel")"))
        return facts
    }

    // MARK: - Words

    static func kind(_ kind: ArtifactKind) -> String {
        switch kind {
        case .applicationBundle: return "App"
        case .diskImage: return "Disk image"
        case .installerPackage: return "Installer"
        case .directory: return "Folder"
        case .file: return "File"
        case .missing: return "Nothing there"
        case .unknown: return "Unknown"
        }
    }

    static func signature(_ state: SignatureState) -> String {
        switch state {
        case .valid: return "Fine, and unchanged since signing"
        case .invalid: return "Doesn't match the contents"
        case .unsigned: return "None"
        case .adHoc: return "Placeholder with no name (ad hoc)"
        case .unavailable, .inconclusive: return "Couldn't tell"
        }
    }

    static func ticket(_ staple: StapleStatus) -> String {
        switch staple {
        case .valid: return "Attached and valid"
        case .absent: return "None attached"
        case .invalid: return "Attached but not valid"
        case .unavailable, .inconclusive: return "Couldn't check"
        }
    }

    static func gatekeeper(_ gatekeeper: GatekeeperInspection) -> String {
        let reason = GatekeeperInspector.source(in: gatekeeper.detail ?? "").map { " (\($0))" } ?? ""
        switch gatekeeper.result {
        case .accepted: return "Accepted" + reason
        case .rejected: return "Rejected" + reason
        case .unavailable, .inconclusive: return "No clear answer"
        }
    }

    static func parts(_ nested: NestedCodeInspection) -> String {
        let problems = [
            (nested.invalidPaths.count, "changed since signing"),
            (nested.unsignedPaths.count, "unsigned"),
            (nested.mismatchedTeamIDPaths.count, "signed by someone else"),
            (nested.unavailablePaths.count, "couldn't be checked")
        ].filter { $0.0 > 0 }.map { "\($0.0) \($0.1)" }
        return (["\(nested.pathsChecked.count) checked"] + (problems.isEmpty ? ["all fine"] : problems)).joined(separator: ", ")
    }

    static func architecture(_ name: String) -> String {
        switch name {
        case "arm64", "arm64e": return "Apple silicon (\(name))"
        case "x86_64": return "Intel (x86_64)"
        default: return name
        }
    }

    /// `13.0.0` → `13.0`.
    static func version(_ version: String) -> String {
        let parts = version.split(separator: ".")
        return parts.count == 3 && parts[2] == "0" ? parts.prefix(2).joined(separator: ".") : version
    }

    static func sentence(_ words: String) -> String {
        words.prefix(1).uppercased() + words.dropFirst()
    }

    private func mark(_ quarantine: QuarantineInspection) -> String {
        builder.downloaded(quarantine) ?? "None"
    }
}

/// What Apple's tools printed, kept word for word.
struct AppleOutput {
    let source: String
    let output: String

    static func all(in report: DiagnosticReport) -> [AppleOutput] {
        let nested = report.bundle?.security?.signature.nested
        let troubled = Set((nested?.invalidPaths ?? []) + (nested?.unsignedPaths ?? []) + (nested?.unavailablePaths ?? []))
        return report.evidence.compactMap { item in
            guard let tool = tool(item, troubled: troubled, kind: report.container?.kind),
                  !item.detail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            else { return nil }
            return AppleOutput(source: tool, output: withoutTemporaryPaths(item.detail, in: report))
        }
    }

    private static func tool(_ evidence: Evidence, troubled: Set<String>, kind: ArtifactKind?) -> String? {
        switch evidence.id {
        case "installer.signature": return "pkgutil --check-signature"
        case "installer.gatekeeper": return "spctl --assess --type install"
        case "container.unavailable": return kind == .diskImage ? "hdiutil attach" : "pkgutil --expand"
        case "signature.security-framework": return "Security.framework"
        case "signature.verification": return "codesign --verify --strict"
        case "signature.metadata": return "codesign --display"
        case "notarization.staple": return "stapler validate"
        case "gatekeeper.assessment": return "spctl --assess --type execute"
        case "quarantine.present", "container.quarantine": return "xattr"
        default:
            // An app can hold hundreds of signed parts. Only the ones with a problem are worth reading.
            guard evidence.id.hasPrefix("nested."), troubled.contains(evidence.source) else { return nil }
            return "codesign --verify --strict, \(URL(fileURLWithPath: evidence.source).lastPathComponent)"
        }
    }

    /// waxen unpacks into a temporary folder that is gone again by the time
    /// anyone reads this, so paths start at the disk image or installer.
    static func withoutTemporaryPaths(_ text: String, in report: DiagnosticReport) -> String {
        guard report.container != nil else { return text }
        let paths = [report.container?.nestedApplicationPath].compactMap { $0 } + report.evidence.map(\.source)
        let name = URL(fileURLWithPath: report.target.inputPath).lastPathComponent
        for path in paths {
            guard let work = path.range(of: "/waxen-(dmg|pkg)-[0-9A-F-]{36}/(volume|expanded)", options: .regularExpression) else { continue }
            let root = String(path[..<work.upperBound])
            let short = root.hasPrefix("/private/") ? String(root.dropFirst("/private".count)) : root
            return text
                .replacingOccurrences(of: "/private" + short, with: name)
                .replacingOccurrences(of: short, with: name)
        }
        return text
    }
}

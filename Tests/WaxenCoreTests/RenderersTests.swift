import XCTest
@testable import WaxenCore

final class RenderersTests: XCTestCase {
    private let renderer = ReportRenderer(builder: VerdictBuilder(locale: Locale(identifier: "en_GB"), timeZone: TimeZone(identifier: "UTC")!))
    private let plain = CLIOptions(command: .diagnose, path: "Moss Notes.pkg")
    private let details = CLIOptions(command: .diagnose, path: "Moss Notes.pkg", details: true)

    // MARK: - Snapshots

    func testDetailsAt60Columns() throws {
        XCTAssertEqual(try renderer.render(makeReport(), options: details, columns: 60), """
        ● Nobody signed this installer.

          Moss Notes.pkg has no signature at all, so macOS can't
          tell who made it or check that nothing changed.
          Open-source and hobby projects often ship this way. A
          missing signature says nothing about whether it's safe.

          Made by           Nobody (unsigned)
          Checked by Apple  No
          Downloaded        Safari · 3 Nov 2026

          → Only open it if you trust where you got it: try opening
            it once, then go to System Settings → Privacy & Security
            and click Open Anyway.

          If you made this installer: Sign it. Use a certificate.

        Checks

          ✗ Installer is unsigned
            The package has no signature.
            installer.unsigned

          ● No proof
            Nobody asked Apple.
            To fix: Ask Apple. It takes a minute.
            installer.proof, high confidence

          ✓ Installer unpacks

        File

          Path              Moss Notes.pkg
          Kind              Installer
          Signature         No signature
          Gatekeeper        Rejected (no usable signature)
          Download mark     Safari · 3 Nov 2026
          App inside        None

        This check

          Verdict           unsigned (installer.unsigned)
          Exit code         1
          waxen             9.9.9
          macOS             27.0 (26A1), Apple silicon

        Limits

          The installer was unpacked into a temporary folder.

        What Apple's tools said

          pkgutil --check-signature
            Package "Moss Notes.pkg":
               Status: no signature

          spctl --assess --type install
            /Users/someone/Downloads/a-rather-long-folder-name-for-o
            ne-download/Moss Notes.pkg: rejected
            source=no usable signature

        """)
    }

    func testVerdictAt100ColumnsStopsAt76() throws {
        XCTAssertEqual(try renderer.render(makeReport(), options: plain, columns: 100), """
        ● Nobody signed this installer.

          Moss Notes.pkg has no signature at all, so macOS can't tell who made it or
          check that nothing changed. Open-source and hobby projects often ship this
          way. A missing signature says nothing about whether it's safe.

          Made by           Nobody (unsigned)
          Checked by Apple  No
          Downloaded        Safari · 3 Nov 2026

          → Only open it if you trust where you got it: try opening it once, then go
            to System Settings → Privacy & Security and click Open Anyway.

          If you made this installer: Sign it. Use a certificate.

          More: waxen 'Moss Notes.pkg' --details

        """)
    }

    // MARK: - Every width, with and without colour

    func testNothingIsWiderThanTheTerminal() throws {
        for columns in [40, 60, 80, 100] {
            for options in [plain, details] {
                for path in ["Moss Notes.pkg", String(repeating: "Very-Long-Name-", count: 12) + ".pkg", "苔の手帳と長い名前のインストーラー苔の手帳と長い名前のインストーラー.pkg"] {
                    let output = try renderer.render(makeReport(path: path), options: options, columns: columns)
                    for line in output.split(separator: "\n") {
                        XCTAssertLessThanOrEqual(displayWidth(String(line)), columns, String(line))
                    }
                }
            }
        }
    }

    func testColourChangesNothingButColour() throws {
        for options in [plain, details] {
            let without = try renderer.render(makeReport(), options: options, columns: 60)
            let with = try renderer.render(makeReport(), options: options, color: true, columns: 60)
            XCTAssertFalse(without.contains("\u{1B}"))
            XCTAssertTrue(with.contains("\u{1B}[33m●\u{1B}[0m"))
            XCTAssertEqual(with.replacingOccurrences(of: "\u{1B}\\[[0-9]+m", with: "", options: .regularExpression), without)
        }
    }

    func testNoColorOptionWins() throws {
        let options = CLIOptions(command: .diagnose, path: "Moss Notes.pkg", noColor: true, details: true)
        XCTAssertFalse(try renderer.render(makeReport(), options: options, color: true).contains("\u{1B}"))
    }

    func testRawOutputKeepsItsLinesWhenPiped() throws {
        let output = try renderer.render(makeReport(), options: details)
        XCTAssertTrue(output.contains("\n    /Users/someone/Downloads/a-rather-long-folder-name-for-one-download/Moss Notes.pkg: rejected\n"))
    }

    // MARK: - Awkward input

    func testNamesCannotSendTerminalCodes() throws {
        let output = try renderer.render(makeReport(path: "Moss\u{1B}[2J\n\u{202E}gkp.pkg"), options: plain)
        XCTAssertFalse(output.contains("\u{1B}"))
        XCTAssertFalse(output.contains("\u{202E}"))
        XCTAssertTrue(output.contains("Moss\u{FFFD}[2J\u{FFFD}\u{FFFD}gkp.pkg"))
    }

    func testCheckingLineFitsAndErasesItself() {
        for columns in [20, 60, 100] {
            let line = CheckingLine(path: "/tmp/" + String(repeating: "Moss Notes ", count: 20) + ".app", columns: columns)
            XCTAssertLessThan(displayWidth(line.text), columns)
            XCTAssertEqual(line.erase.count, displayWidth(line.text) + 2)
        }
        XCTAssertEqual(CheckingLine(path: "/tmp/Moss Notes.app", columns: 80).text, "Checking Moss Notes.app…")
    }

    func testTemporaryPathsStartAtTheInstaller() {
        let folder = "/private/var/folders/aa/bb/T/waxen-pkg-D1CEF4DC-E713-4F17-BDC4-01EDD02BA20C/expanded"
        let report = makeReport(nested: folder + "/Payload/Moss Notes.app")
        XCTAssertEqual(
            AppleOutput.withoutTemporaryPaths("\(folder.dropFirst("/private".count))/Payload/Moss Notes.app: rejected", in: report),
            "Moss Notes.pkg/Payload/Moss Notes.app: rejected"
        )
    }

    func testWrapKeepsIndentAndWidth() {
        let lines = wrap(String(repeating: "word ", count: 40), width: 30, indent: "  ", firstPrefix: "→ ")
        XCTAssertGreaterThan(lines.count, 1)
        XCTAssertTrue(lines[0].hasPrefix("  → "))
        XCTAssertTrue(lines.dropFirst().allSatisfy { $0.hasPrefix("    ") })
        XCTAssertTrue(lines.allSatisfy { $0.count <= 30 })
    }

    func testShellQuoting() {
        XCTAssertEqual(shellQuoted("/Applications/Foo.app"), "/Applications/Foo.app")
        XCTAssertEqual(shellQuoted("/Applications/My App.app"), "'/Applications/My App.app'")
        XCTAssertEqual(shellQuoted("it's.app"), "'it'\\''s.app'")
    }

    func testJSONRendererProducesStableTopLevelFields() throws {
        let output = try renderer.render(makeReport(), options: CLIOptions(command: .diagnose, path: "Moss Notes.pkg", json: true))
        XCTAssertTrue(output.contains("\"schemaVersion\" : \"1.1\""))
        XCTAssertTrue(output.contains("\"launchStatus\" : \"blocked\""))
        XCTAssertTrue(output.hasSuffix("\n"))
    }

    // MARK: - What the man page and completions promise

    func testManPageAndCompletionsMatchTheProgram() throws {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<3 { root.deleteLastPathComponent() }
        try XCTSkipUnless(FileManager.default.fileExists(atPath: root.appendingPathComponent("Package.swift").path), "needs the repository")
        func read(_ path: String) throws -> String {
            try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
        }
        let man = try read("share/man/waxen.1")
        XCTAssertTrue(man.contains("\"waxen \(WaxenVersion.current)\""), "the man page names this version")
        XCTAssertTrue(man.contains(".SH NETWORK"), "Apple's tools use the network, and the man page says so")
        XCTAssertFalse(man.contains("or use the network"))
        let tagline = "ind out why macOS won't open an app, disk image or installer"
        XCTAssertTrue(CLIParser.usage.contains(tagline))
        XCTAssertTrue(man.contains(tagline))
        XCTAssertTrue(try read("README.md").contains(tagline))
        XCTAssertTrue(try read("Formula/waxen.rb").contains(tagline))
        let completions = try ["_waxen", "waxen.bash", "waxen.fish"].map { try read("share/completions/\($0)") }
        for option in ["details", "share", "json", "no-color", "version", "help"] {
            XCTAssertTrue(CLIParser.usage.contains("--\(option) "), option)
            XCTAssertTrue(man.contains("\\-\\-\(option)"), option)
            for text in completions {
                XCTAssertTrue(text.contains("--\(option)") || text.contains("-l \(option)"), option)
            }
        }
    }

    // MARK: - Helpers

    private func makeReport(path: String = "Moss Notes.pkg", nested: String? = nil) -> DiagnosticReport {
        let gatekeeper = "/Users/someone/Downloads/a-rather-long-folder-name-for-one-download/\(path): rejected\nsource=no usable signature\n"
        let findings = [
            Finding(
                id: "installer.unsigned", status: .failed, severity: .blocker, confidence: .confirmed,
                title: "Installer is unsigned", explanation: "The package has no signature.",
                suggestedActions: [SuggestedAction(id: "sign", title: "Sign it", detail: "Use a certificate.")]
            ),
            Finding(id: "container.expanded", status: .passed, severity: .information, confidence: .confirmed, title: "Installer unpacks", explanation: "Hidden."),
            Finding(
                id: "installer.proof", status: .warning, severity: .warning, confidence: .high,
                title: "No proof", explanation: "Nobody asked Apple.",
                suggestedActions: [SuggestedAction(id: "ask", title: "Ask Apple", detail: "It takes a minute.")]
            )
        ]
        return DiagnosticReport(
            toolVersion: "9.9.9",
            target: TargetInspection(inputPath: path, resolvedPath: path, kind: .installerPackage, exists: true, isDirectory: false, isReadable: true),
            environment: EnvironmentInfo(operatingSystem: "Version 27.0 (Build 26A1)", hostArchitecture: "arm64", appleSilicon: true),
            inspectionStatus: .complete,
            launchStatus: .blocked,
            bundle: nil,
            container: ContainerInspection(
                kind: .installerPackage, unpackMethod: "pkgutil-expand-full", nestedApplicationPath: nested, available: true,
                quarantine: QuarantineInspection(present: true, timestamp: Date(timeIntervalSince1970: 1_793_697_120), agent: "Safari")
            ),
            installer: InstallerInspection(signature: .unsigned, status: "no signature", notarized: false, gatekeeper: GatekeeperInspection(result: .rejected, detail: gatekeeper)),
            findings: findings,
            diagnosis: Diagnosis(
                classification: .confirmedBlocker, primaryFindingID: "installer.unsigned", summary: "Unsigned.", confidence: .confirmed,
                limitations: ["The installer was unpacked into a temporary folder."]
            ),
            evidence: [
                Evidence(id: "installer.signature", kind: .security, source: path, detail: "Package \"\(path)\":\n   Status: no signature\n"),
                Evidence(id: "installer.gatekeeper", kind: .gatekeeper, source: path, detail: gatekeeper),
                Evidence(id: "container.expanded", kind: .container, source: path, detail: "Only in JSON.")
            ]
        )
    }
}

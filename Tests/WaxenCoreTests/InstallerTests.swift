import Foundation
import XCTest
@testable import WaxenCore

/// Installers are judged by their own signature. The packages here are real:
/// built on the spot with pkgbuild, or a signed one of Apple's from Xcode.
final class InstallerTests: XCTestCase {
    private var temporaryDirectories: [URL] = []

    override func tearDown() {
        temporaryDirectories.forEach { try? FileManager.default.removeItem(at: $0) }
        temporaryDirectories.removeAll()
        super.tearDown()
    }

    // MARK: - Reading Apple's answers

    func testReadsEveryStatusPkgutilCanPrint() {
        let expected: [(String, InstallerSignature)] = [
            ("signed Apple Software", .trusted),
            ("signed by a developer certificate issued by Apple for distribution", .trusted),
            ("signed by a developer certificate issued by Apple (Development)", .trusted),
            ("signed by a certificate trusted by macOS", .trusted),
            ("signed by untrusted certificate", .untrusted),
            ("signed by a certificate that has since expired", .expired),
            ("revoked signature", .revoked),
            ("no signature", .unsigned)
        ]
        for (status, signature) in expected {
            let output = "Package \"MyApp.pkg\":\n   Status: \(status)\n"
            XCTAssertEqual(InstallerInspector.status(in: output), status)
            XCTAssertEqual(InstallerInspector.signature(status: status, output: output, gatekeeperDetail: ""), signature, status)
        }
    }

    func testABadChecksumMeansChangedOnlyWhenThePackageWasSigned() {
        let status = "package is invalid (checksum did not verify)"
        XCTAssertEqual(
            InstallerInspector.signature(status: status, output: status, gatekeeperDetail: "MyApp.pkg: accepted\nsource=Notarized Developer ID"),
            .changed
        )
        XCTAssertEqual(
            InstallerInspector.signature(status: status, output: status, gatekeeperDetail: "MyApp.pkg: rejected\nsource=no usable signature"),
            .damaged
        )
    }

    func testReadsSignerTeamAndNotarization() {
        let output = """
        Package "MyApp.pkg":
           Status: signed by a developer certificate issued by Apple for distribution
           Notarization: trusted by the Apple notary service
           Certificate Chain:
            1. Developer ID Installer: Jane Doe (ABCDE12345)
               Expires: 2030-01-01 00:00:00 +0000
            2. Developer ID Certification Authority
        """
        let report = report(pkgutil: output, gatekeeper: (0, "MyApp.pkg: accepted\nsource=Notarized Developer ID"))
        XCTAssertEqual(report.installer?.identity, "Developer ID Installer: Jane Doe (ABCDE12345)")
        XCTAssertEqual(report.installer?.teamID, "ABCDE12345")
        XCTAssertEqual(report.installer?.notarized, true)
        XCTAssertEqual(report.launchStatus, .clean)
        XCTAssertEqual(report.exitCode, .ok)

        let verdict = VerdictBuilder().build(from: report)
        XCTAssertEqual(verdict.kind, .trusted)
        XCTAssertEqual(verdict.fact(VerdictBuilder.madeByLabel), "Jane Doe (ABCDE12345)")
        XCTAssertEqual(verdict.fact(VerdictBuilder.appleLabel), "Yes (notarized)")
    }

    func testSignedButNotNotarizedIsCautious() {
        let output = """
           Status: signed by a developer certificate issued by Apple for distribution
            1. Developer ID Installer: Jane Doe (ABCDE12345)
        """
        let report = report(pkgutil: output, gatekeeper: (3, "MyApp.pkg: rejected\nsource=Unnotarized Developer ID"))
        let verdict = VerdictBuilder().build(from: report)
        XCTAssertEqual(verdict.kind, .cautious)
        XCTAssertEqual(verdict.headline, "Apple hasn't checked this installer.")
        XCTAssertEqual(report.installer?.notarized, false)
        XCTAssertEqual(report.exitCode, .blocked)
    }

    func testExpiredRevokedAndUnknownSigners() {
        let rejected = (Int32(3), "MyApp.pkg: rejected")
        XCTAssertEqual(kind("signed by a certificate that has since expired", rejected), .cautious)
        XCTAssertEqual(kind("revoked signature", rejected), .tampered)
        XCTAssertEqual(kind("signed by untrusted certificate", rejected), .unsigned)
    }

    func testNoAnswerIsUnknownNotGuessed() {
        let report = report(pkgutil: "", gatekeeper: (1, ""))
        XCTAssertEqual(report.installer?.signature, .unavailable)
        XCTAssertEqual(VerdictBuilder().build(from: report).kind, .unknown)
        XCTAssertEqual(report.exitCode, .unavailable)
    }

    // MARK: - Real packages

    func testUnsignedPackageWithNoAppIsUnsignedNotBroken() throws {
        let package = try makePackage(name: "Moss Tool.pkg") { root in
            let bin = root.appendingPathComponent("usr/local/bin", isDirectory: true)
            try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
            try Data("#!/bin/sh\necho hello\n".utf8).write(to: bin.appendingPathComponent("moss-tool"))
        }
        let before = try Data(contentsOf: package)
        let report = DiagnosticPipeline().diagnose(path: package.path)

        XCTAssertEqual(report.installer?.signature, .unsigned)
        XCTAssertEqual(report.diagnosis.primaryFindingID, "installer.unsigned")
        XCTAssertEqual(report.inspectionStatus, .complete)
        XCTAssertEqual(report.exitCode, .blocked)
        XCTAssertNil(report.bundle)
        XCTAssertEqual(report.findings.first { $0.id == "container.no-app" }?.status, .passed)
        let verdict = VerdictBuilder().build(from: report)
        XCTAssertEqual(verdict.kind, .unsigned)
        XCTAssertEqual(verdict.headline, "Nobody signed this installer.")
        XCTAssertEqual(try Data(contentsOf: package), before, "the package is only read")
    }

    func testAppInsideAPackageInsideAPackageIsFound() throws {
        let component = try makePackage(name: "Moss Notes.pkg") { root in
            try makeApp(in: root.appendingPathComponent("Applications", isDirectory: true), name: "Moss Notes.app")
        }
        let suite = component.deletingLastPathComponent().appendingPathComponent("Moss Suite.pkg")
        try run("/usr/bin/productbuild", ["--quiet", "--package", component.path, suite.path])
        let report = DiagnosticPipeline().diagnose(path: suite.path)

        XCTAssertTrue(report.container?.nestedApplicationPath?.hasSuffix("Applications/Moss Notes.app") == true)
        XCTAssertEqual(report.bundle?.bundleIdentifier, "dev.waxen.moss")
        XCTAssertEqual(VerdictBuilder().build(from: report).noun, "installer", "the installer's own problem comes first")
    }

    func testDamagedPackagesAreBroken() throws {
        let package = try makePackage(name: "Moss.pkg") { root in
            try Data("hello".utf8).write(to: root.appendingPathComponent("moss.txt"))
        }
        let whole = try Data(contentsOf: package)
        let folder = package.deletingLastPathComponent()
        var flipped = whole
        flipped[flipped.count - 60] ^= 0xff
        let cases = [
            "Cut.pkg": whole.prefix(600),
            "Flipped.pkg": flipped,
            "Text.pkg": Data("not a package".utf8),
            "Empty.pkg": Data()
        ]
        for (name, data) in cases {
            let url = folder.appendingPathComponent(name)
            try data.write(to: url)
            let report = DiagnosticPipeline().diagnose(path: url.path)
            XCTAssertEqual(report.installer?.signature, .damaged, name)
            XCTAssertEqual(VerdictBuilder().build(from: report).kind, .broken, name)
            XCTAssertEqual(report.exitCode, .blocked, name)
        }
    }

    func testApplesOwnPackageChecksOutUntilItIsCutShort() throws {
        let apple = URL(fileURLWithPath: "/Applications/Xcode.app/Contents/Resources/Packages/MobileDeviceDevelopment.pkg")
        guard let whole = try? Data(contentsOf: apple) else { throw XCTSkip("needs Xcode's signed package") }
        let signed = DiagnosticPipeline().diagnose(path: apple.path)
        XCTAssertEqual(signed.installer?.signature, .trusted)
        XCTAssertEqual(signed.exitCode, .ok)
        let verdict = VerdictBuilder().build(from: signed)
        XCTAssertEqual(verdict.kind, .trusted)
        XCTAssertEqual(verdict.fact(VerdictBuilder.madeByLabel), "Apple")

        // Gatekeeper still accepts this copy. The package's own checksum doesn't.
        let cut = try makeRoot().appendingPathComponent("Cut Short.pkg")
        try whole.prefix(whole.count / 2).write(to: cut)
        let changed = DiagnosticPipeline().diagnose(path: cut.path)
        XCTAssertEqual(changed.installer?.signature, .changed)
        XCTAssertEqual(VerdictBuilder().build(from: changed).kind, .tampered)
        XCTAssertEqual(changed.exitCode, .blocked)
    }

    // MARK: - Helpers

    private struct Answers: CommandRunning {
        let pkgutil: String
        let gatekeeper: (Int32, String)

        func run(_ executable: String, arguments: [String], timeout: TimeInterval) -> CommandResult {
            if executable.hasSuffix("spctl") {
                XCTAssertEqual(Array(arguments.prefix(3)), ["--assess", "--type", "install"])
                return CommandResult(status: gatekeeper.0, stdout: "", stderr: gatekeeper.1, launchError: nil)
            }
            return CommandResult(status: 0, stdout: pkgutil, stderr: "", launchError: nil)
        }
    }

    private func report(pkgutil: String, gatekeeper: (Int32, String)) -> DiagnosticReport {
        let (installer, evidence, findings) = InstallerInspector(runner: Answers(pkgutil: pkgutil, gatekeeper: gatekeeper))
            .inspect(path: "/tmp/MyApp.pkg")
        let composed = DiagnosisComposer.composeInstaller(findings: findings, installer: installer, permissionLimited: false, limitations: [])
        return DiagnosticReport(
            target: TargetInspection(inputPath: "/tmp/MyApp.pkg", resolvedPath: nil, kind: .installerPackage, exists: true, isDirectory: false, isReadable: true),
            inspectionStatus: composed.inspectionStatus,
            launchStatus: composed.launchStatus,
            bundle: nil,
            installer: installer,
            findings: findings,
            diagnosis: composed.diagnosis,
            evidence: evidence
        )
    }

    private func kind(_ status: String, _ gatekeeper: (Int32, String)) -> VerdictKind {
        VerdictBuilder().build(from: report(pkgutil: "   Status: \(status)\n    1. Developer ID Installer: Jane Doe (ABCDE12345)", gatekeeper: gatekeeper)).kind
    }

    private func makeRoot() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("waxen-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        temporaryDirectories.append(root)
        return root
    }

    private func makePackage(name: String, fill: (URL) throws -> Void) throws -> URL {
        let root = try makeRoot()
        let payload = root.appendingPathComponent("payload", isDirectory: true)
        try FileManager.default.createDirectory(at: payload, withIntermediateDirectories: true)
        try fill(payload)
        let package = root.appendingPathComponent(name)
        try run("/usr/bin/pkgbuild", ["--quiet", "--root", payload.path, "--identifier", "dev.waxen.moss", "--version", "1.0", package.path])
        return package
    }

    private func makeApp(in folder: URL, name: String) throws {
        let contents = folder.appendingPathComponent(name).appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contents.appendingPathComponent("MacOS"), withIntermediateDirectories: true)
        let plist = ["CFBundleIdentifier": "dev.waxen.moss", "CFBundleExecutable": "Moss"]
        try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            .write(to: contents.appendingPathComponent("Info.plist"))
        let header: [UInt8] = [0xcf, 0xfa, 0xed, 0xfe, 0x0c, 0, 0, 0x01, 0, 0, 0, 0, 0x02] + Array(repeating: 0, count: 19)
        try Data(header).write(to: contents.appendingPathComponent("MacOS/Moss"))
    }

    private func run(_ tool: String, _ arguments: [String]) throws {
        let result = ReadOnlyCommandRunner().run(tool, arguments: arguments, timeout: 60)
        guard result.status == 0 else { throw XCTSkip("\(tool) failed: \(result.stderr)") }
    }
}

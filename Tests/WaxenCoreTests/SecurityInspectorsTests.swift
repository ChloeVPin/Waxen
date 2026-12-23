import Foundation
import XCTest
@testable import WaxenCore

final class SecurityInspectorsTests: XCTestCase {
    func testNonMacOSFallbacksAreUnavailableOrPortable() {
        let signature = SignatureInspector().inspect(path: "/tmp/example.app")
        let staple = NotarizationInspector().inspect(path: "/tmp/example.app")
        let gatekeeper = GatekeeperInspector().inspect(path: "/tmp/example.app")
        let quarantine = QuarantineInspector().inspect(path: "/tmp/example.app")

        #if os(macOS)
        XCTAssertNotNil(signature.0)
        XCTAssertNotNil(staple.0)
        XCTAssertNotNil(gatekeeper.0)
        XCTAssertNotNil(quarantine.0)
        #else
        XCTAssertEqual(signature.0.state, .unavailable)
        XCTAssertEqual(staple.0.staple, .unavailable)
        XCTAssertEqual(gatekeeper.0.result, .unavailable)
        XCTAssertFalse(quarantine.0.present)
        XCTAssertTrue(signature.1.contains { $0.id == "signature.unavailable" })
        #endif
    }

    func testJSONValuePreservesNestedEntitlementShapes() throws {
        let value = JSONValue.object([
            "enabled": .boolean(true),
            "groups": .array([.string("group.example")]),
            "count": .number(2)
        ])
        let data = try JSONEncoder().encode(value)
        let decoded = try JSONDecoder().decode(JSONValue.self, from: data)
        XCTAssertEqual(decoded, value)
    }

    func testQuarantineInspectionModelUsesDateAndRawValue() {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let inspection = QuarantineInspection(
            present: true,
            flags: 0x0083,
            timestamp: date,
            agent: "com.apple.Safari",
            eventIdentifier: "event-id",
            rawValue: "0083;6553f100;com.apple.Safari;event-id"
        )
        XCTAssertEqual(inspection.flags, 0x0083)
        XCTAssertEqual(inspection.timestamp, date)
        XCTAssertEqual(inspection.agent, "com.apple.Safari")
    }

    #if os(macOS)
    func testMalformedQuarantineIsInconclusiveNotAbsent() {
        let runner = StubCommandRunner(results: [
            "/usr/bin/xattr": CommandResult(status: 0, stdout: "0083;not-a-timestamp;Safari", stderr: "", launchError: nil)
        ])
        let result = QuarantineInspector(runner: runner).inspect(path: "/tmp/example.app")

        XCTAssertTrue(result.0.present)
        XCTAssertEqual(result.2.first?.id, "quarantine.malformed")
        XCTAssertEqual(result.2.first?.status, .inconclusive)
    }

    func testQuarantineWithoutAnEventIDIsFine() {
        for raw in ["01c3;69088f10;Safari;", "0083;69088f10;Safari"] {
            let runner = StubCommandRunner(results: [
                "/usr/bin/xattr -p com.apple.quarantine /tmp/example.app": CommandResult(status: 0, stdout: raw + "\n", stderr: "", launchError: nil)
            ])
            let result = QuarantineInspector(runner: runner).inspect(path: "/tmp/example.app")
            XCTAssertEqual(result.2.first?.id, "quarantine.present", raw)
            XCTAssertEqual(result.0.downloadedAt, "2025-11-03T11:16:32Z", raw)
        }
    }

    func testGatekeeperEmptyFailureIsInconclusiveNotRejected() {
        let runner = StubCommandRunner(results: [
            "/usr/sbin/spctl --assess --type execute --verbose=4 --ignore-cache /tmp/example.app": CommandResult(status: 1, stdout: "", stderr: "", launchError: nil)
        ])
        let result = GatekeeperInspector(runner: runner).inspect(path: "/tmp/example.app")

        XCTAssertEqual(result.0.result, .inconclusive)
        XCTAssertEqual(result.2.first?.status, .inconclusive)
        XCTAssertNotEqual(result.2.first?.id, "gatekeeper.rejected")
    }

    func testStaplerCurrentMissingTicketWordingIsAbsent() {
        let runner = StubCommandRunner(results: [
            "/usr/bin/xcrun stapler validate /tmp/example.app": CommandResult(
                status: 1,
                stdout: "Processing: /tmp/example.app\\nexample.app does not have a ticket stapled to it.\\n",
                stderr: "",
                launchError: nil
            )
        ])
        let result = NotarizationInspector(runner: runner).inspect(path: "/tmp/example.app")

        XCTAssertEqual(result.0.staple, .absent)
        XCTAssertEqual(result.2.first?.status, .warning)
        XCTAssertTrue(result.2.first?.title.contains("No stapled") == true)
    }

    func testStaplerOfflineIsInconclusiveNotInvalid() {
        // What stapler printed with its network access blocked.
        let runner = StubCommandRunner(results: [
            "/usr/bin/xcrun stapler validate /tmp/example.app": CommandResult(
                status: 68,
                stdout: "Processing: /tmp/example.app\nCloudKit's response is inconsistent with expections: (null)\nThe validate action failed! Error 68.\n",
                stderr: "",
                launchError: nil
            )
        ])
        let result = NotarizationInspector(runner: runner).inspect(path: "/tmp/example.app")

        XCTAssertEqual(result.0.staple, .inconclusive)
        XCTAssertEqual(result.2.first?.status, .inconclusive)
        XCTAssertTrue(result.2.first?.explanation.contains("internet") == true)
    }

    func testOfflineTicketDoesNotOutweighGatekeepersYes() {
        let ticket = NotarizationInspector(runner: StubCommandRunner(results: [
            "/usr/bin/xcrun stapler validate /tmp/example.app": CommandResult(status: 68, stdout: "Error 68.", stderr: "", launchError: nil)
        ])).inspect(path: "/tmp/example.app")
        func launchStatus(_ gatekeeper: AssessmentResult) -> LaunchStatus {
            DiagnosisComposer.compose(
                findings: ticket.2,
                securityInspection: SecurityInspection(
                    signature: SignatureInspection(state: .valid),
                    notarization: ticket.0,
                    gatekeeper: GatekeeperInspection(result: gatekeeper),
                    quarantine: QuarantineInspection(present: false)
                ),
                permissionLimited: false
            ).launchStatus
        }
        XCTAssertEqual(launchStatus(.accepted), .clean)
        XCTAssertEqual(launchStatus(.inconclusive), .inconclusive)
    }

    func testHardenedRuntimeIsReadFromTheCodeDirectoryLine() {
        // Lines as codesign -dvvv prints them.
        let on = "Identifier=dev.example\nCodeDirectory v=20500 size=149565 flags=0x10000(runtime) hashes=4663+7 location=embedded\nHash type=sha256"
        let adHoc = "CodeDirectory v=20400 size=271 flags=0x2(adhoc) hashes=2+3 location=embedded"
        let both = "CodeDirectory v=20500 size=400 flags=0x12000(library-validation,runtime) hashes=5+7 location=embedded"
        let none = "CodeDirectory v=20400 size=3661 flags=0x0(none) hashes=104+7 location=embedded"
        XCTAssertEqual(SignatureInspector.hardenedRuntime(in: on), true)
        XCTAssertEqual(SignatureInspector.hardenedRuntime(in: both), true)
        XCTAssertEqual(SignatureInspector.hardenedRuntime(in: adHoc), false)
        XCTAssertEqual(SignatureInspector.hardenedRuntime(in: none), false)
        XCTAssertNil(SignatureInspector.hardenedRuntime(in: "code object is not signed at all"))
    }

    func testHardenedRuntimeIsOnlyAskedOfDeveloperIDApps() {
        func findings(_ authority: String) -> [String] {
            let runner = StubCommandRunner(results: [
                "/usr/bin/codesign -dvvv /tmp/example.app": CommandResult(
                    status: 0, stdout: "",
                    stderr: "CodeDirectory v=20400 size=3661 flags=0x0(none) hashes=104+7 location=embedded\nAuthority=\(authority)",
                    launchError: nil
                )
            ])
            let framework = StubSecurityFrameworkChecker(result: SecurityFrameworkResult(available: true, valid: true, identifier: nil, teamID: nil, detail: ""))
            return SignatureInspector(runner: runner, frameworkInspector: framework).inspect(path: "/tmp/example.app").2.map(\.id)
        }
        XCTAssertTrue(findings("Developer ID Application: Jane Doe (ABCDE12345)").contains("signature.hardened-runtime"))
        XCTAssertFalse(findings("macOS Software Signing").contains("signature.hardened-runtime"))
    }

    func testStrictSignatureFailureCannotBeOverriddenByAnotherSource() {
        let runner = StubCommandRunner(results: [
            "/usr/bin/codesign --verify --strict --verbose=4 /tmp/example.app": CommandResult(status: 1, stdout: "", stderr: "code object is invalid", launchError: nil),
            "/usr/bin/codesign -dvvv /tmp/example.app": CommandResult(status: 0, stdout: "", stderr: "Identifier=dev.example\nTeamIdentifier=TEAM123", launchError: nil),
            "/usr/bin/codesign -d --entitlements :- /tmp/example.app": CommandResult(status: 0, stdout: "", stderr: "", launchError: nil)
        ])
        let framework = StubSecurityFrameworkChecker(result: SecurityFrameworkResult(
            available: true,
            valid: true,
            identifier: "dev.example",
            teamID: "TEAM123",
            detail: "fake Security.framework accepted the code"
        ))
        let result = SignatureInspector(runner: runner, frameworkInspector: framework).inspect(path: "/tmp/example.app")

        XCTAssertEqual(result.0.state, .invalid)
        XCTAssertTrue(result.2.contains { $0.id == "signature.invalid" })
    }

    func testEmptyStrictFailureDoesNotBecomeValid() {
        let runner = StubCommandRunner(results: [
            "/usr/bin/codesign --verify --strict --verbose=4 /tmp/example.app": CommandResult(status: 1, stdout: "", stderr: "", launchError: nil),
            "/usr/bin/codesign -dvvv /tmp/example.app": CommandResult(status: 0, stdout: "", stderr: "Identifier=dev.example", launchError: nil),
            "/usr/bin/codesign -d --entitlements :- /tmp/example.app": CommandResult(status: 0, stdout: "", stderr: "", launchError: nil)
        ])
        let framework = StubSecurityFrameworkChecker(result: SecurityFrameworkResult(
            available: true,
            valid: true,
            identifier: "dev.example",
            teamID: nil,
            detail: "fake Security.framework accepted the code"
        ))
        let result = SignatureInspector(runner: runner, frameworkInspector: framework).inspect(path: "/tmp/example.app")

        XCTAssertEqual(result.0.state, .inconclusive)
        XCTAssertFalse(result.2.contains { $0.id == "signature.valid" })
    }

    func testUnavailableSecurityFrameworkAndToolDoesNotBecomeInvalid() {
        let runner = StubCommandRunner(results: [
            "/usr/bin/codesign --verify --strict --verbose=4 /tmp/example.app": CommandResult(status: -1, stdout: "", stderr: "", launchError: "tool unavailable"),
            "/usr/bin/codesign -dvvv /tmp/example.app": CommandResult(status: -1, stdout: "", stderr: "", launchError: "tool unavailable"),
            "/usr/bin/codesign -d --entitlements :- /tmp/example.app": CommandResult(status: -1, stdout: "", stderr: "", launchError: "tool unavailable")
        ])
        let framework = StubSecurityFrameworkChecker(result: SecurityFrameworkResult(
            available: true,
            valid: nil,
            identifier: nil,
            teamID: nil,
            detail: "fake Security.framework could not inspect the code"
        ))
        let result = SignatureInspector(runner: runner, frameworkInspector: framework).inspect(path: "/tmp/example.app")

        XCTAssertEqual(result.0.state, .unavailable)
        XCTAssertTrue(result.2.contains { $0.id == "signature.unavailable" })
        XCTAssertFalse(result.2.contains { $0.severity == .blocker })
    }

    private struct StubSecurityFrameworkChecker: SecurityFrameworkChecking {
        let result: SecurityFrameworkResult
        func inspect(path: String) -> SecurityFrameworkResult { result }
    }

    private final class StubCommandRunner: CommandRunning {
        private let results: [String: CommandResult]

        init(results: [String: CommandResult]) {
            self.results = results
        }

        func run(_ executable: String, arguments: [String], timeout: TimeInterval) -> CommandResult {
            let key = ([executable] + arguments).joined(separator: " ")
            return results[key] ?? CommandResult(status: 0, stdout: "", stderr: "", launchError: nil)
        }
    }
    #endif
}

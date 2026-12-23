import Foundation
import XCTest
@testable import WaxenCore

final class SchemaValidationTests: XCTestCase {
    func testEveryReportCanBeDecodedAsTheStableReportShape() throws {
        let report = BundleInspector(performSecurityChecks: false).inspect(pathString: missingPath().path)
        let data = try JSONEncoder().encode(report)
        let decoded = try JSONDecoder().decode(DiagnosticReport.self, from: data)

        XCTAssertEqual(decoded.schemaVersion, "1.1")
        XCTAssertEqual(decoded, report)
        XCTAssertNotNil(decoded.diagnosis.summary)
    }

    func testReportEncodingIncludesAllSchemaRequiredTopLevelFields() throws {
        let report = BundleInspector(performSecurityChecks: false).inspect(pathString: missingPath().path)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(report)) as? [String: Any])
        let required = [
            "schemaVersion", "toolVersion", "target", "environment",
            "inspectionStatus", "launchStatus", "findings", "diagnosis", "evidence"
        ]
        for key in required {
            XCTAssertNotNil(object[key], "missing emitted field: \(key)")
        }
    }

    func testTheOldDownloadDateStaysAndANewOneIsClear() throws {
        // 3 Nov 2026 09:12 UTC.
        let date = Date(timeIntervalSince1970: 1_793_697_120)
        let quarantine = QuarantineInspection(present: true, timestamp: date)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(quarantine)) as? [String: Any])
        XCTAssertEqual(object["downloadedAt"] as? String, "2026-11-03T09:12:00Z")
        XCTAssertEqual(object["timestamp"] as? Double, 1_793_697_120 - 978_307_200, "seconds since 2001, as in schema 1.0")
    }

    func testJSONCarriesTheVerdictAndStillDecodes() throws {
        let report = BundleInspector(performSecurityChecks: false).inspect(pathString: missingPath().path)
        let data = Data(try ReportRenderer().renderJSON(report).utf8)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let verdict = try XCTUnwrap(object["verdict"] as? [String: Any])
        XCTAssertEqual(verdict["kind"] as? String, "unknown")
        XCTAssertEqual(verdict["findingID"] as? String, "target.missing")
        XCTAssertEqual(try JSONDecoder().decode(DiagnosticReport.self, from: data), report)
    }

    func testValidatorRejectsAnUnknownTopLevelProperty() throws {
        let report = BundleInspector(performSecurityChecks: false).inspect(pathString: missingPath().path)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(report)) as? [String: Any])
        object["unexpected"] = true
        let data = try JSONSerialization.data(withJSONObject: object)
        let temporary = FileManager.default.temporaryDirectory.appendingPathComponent("waxen-invalid-\(UUID().uuidString).json")
        try data.write(to: temporary)
        defer { try? FileManager.default.removeItem(at: temporary) }

        let script = repositoryRoot()
            .appendingPathComponent("scripts/validate-report.py")
        guard FileManager.default.fileExists(atPath: script.path) else {
            throw XCTSkip("repository validator is only available from the package root")
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["python3", script.path, temporary.path]
        try process.run()
        process.waitUntilExit()
        XCTAssertNotEqual(process.terminationStatus, 0)
    }

    private func missingPath() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("waxen-schema-\(UUID().uuidString)").appendingPathComponent("Missing.app")
    }

    private func repositoryRoot() -> URL {
        var candidate = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        for _ in 0..<4 {
            if FileManager.default.fileExists(atPath: candidate.appendingPathComponent("Package.swift").path) {
                return candidate
            }
            candidate.deleteLastPathComponent()
        }
        return URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    }
}

import XCTest
@testable import WaxenCore

final class CLIParserTests: XCTestCase {
    private let parser = CLIParser()

    func testDiagnoseOptionsParse() throws {
        let options = try parser.parse([
            "diagnose",
            "MyApp.app",
            "--json",
            "--no-color"
        ])

        XCTAssertEqual(options.command, .diagnose)
        XCTAssertEqual(options.path, "MyApp.app")
        XCTAssertTrue(options.json)
        XCTAssertTrue(options.noColor)
    }

    func testVerboseIsASilentAliasForDetails() throws {
        XCTAssertEqual(try parser.parse(["MyApp.app", "--verbose"]), try parser.parse(["MyApp.app", "--details"]))
        XCTAssertFalse(CLIParser.usage.contains("--verbose"))
    }

    func testHelpFitsANarrowTerminal() {
        for line in CLIParser.usage.split(separator: "\n") {
            XCTAssertLessThanOrEqual(line.count, 70, String(line))
        }
    }

    func testEvidenceCommandParses() throws {
        let options = try parser.parse(["evidence", "MyApp.app"])
        XCTAssertEqual(options.command, .evidence)
        XCTAssertEqual(options.path, "MyApp.app")
    }

    func testMissingCommandFails() {
        XCTAssertThrowsError(try parser.parse([])) { error in
            XCTAssertEqual(error as? CLIParseError, .missingCommand)
        }
    }

    func testMissingPathFails() {
        XCTAssertThrowsError(try parser.parse(["diagnose"])) { error in
            XCTAssertEqual(error as? CLIParseError, .missingPath)
        }
    }

    func testUnknownOptionFails() {
        XCTAssertThrowsError(try parser.parse(["diagnose", "MyApp.app", "--wat"])) { error in
            XCTAssertEqual(error as? CLIParseError, .unknownOption("--wat"))
        }
    }

    func testVersionFlag() {
        XCTAssertThrowsError(try parser.parse(["--version"])) { error in
            XCTAssertEqual(error as? CLIParseError, .version)
        }
        XCTAssertThrowsError(try parser.parse(["-V"])) { error in
            XCTAssertEqual(error as? CLIParseError, .version)
        }
    }

    func testHelpFlag() {
        XCTAssertThrowsError(try parser.parse(["--help"])) { error in
            XCTAssertEqual(error as? CLIParseError, .help)
        }
        XCTAssertThrowsError(try parser.parse(["diagnose", "--help"])) { error in
            XCTAssertEqual(error as? CLIParseError, .help)
        }
    }

    func testMultiplePathsFail() {
        XCTAssertThrowsError(try parser.parse(["diagnose", "A.app", "B.app"])) { error in
            XCTAssertEqual(error as? CLIParseError, .multiplePaths)
        }
    }

    func testDiskImageAndPackagePathsParse() throws {
        let dmg = try parser.parse(["diagnose", "MyApp.dmg", "--json"])
        XCTAssertEqual(dmg.path, "MyApp.dmg")
        XCTAssertTrue(dmg.json)
        let pkg = try parser.parse(["evidence", "MyApp.pkg"])
        XCTAssertEqual(pkg.command, .evidence)
        XCTAssertEqual(pkg.path, "MyApp.pkg")
    }

    func testBarePathMeansDiagnose() throws {
        let options = try parser.parse(["MyApp.dmg"])
        XCTAssertEqual(options.command, .diagnose)
        XCTAssertEqual(options.path, "MyApp.dmg")
        XCTAssertFalse(options.details)
    }

    func testOptionsBeforeBarePath() throws {
        let options = try parser.parse(["--share", "MyApp.app"])
        XCTAssertEqual(options.command, .diagnose)
        XCTAssertTrue(options.share)
        XCTAssertEqual(options.path, "MyApp.app")
    }

    func testNewFlagsParse() throws {
        let options = try parser.parse(["MyApp.app", "--details", "--share", "--alert"])
        XCTAssertTrue(options.details)
        XCTAssertTrue(options.share)
        XCTAssertTrue(options.alert)
    }

    func testBarePathStillRejectsUnknownOptions() {
        XCTAssertThrowsError(try parser.parse(["MyApp.app", "--wat"])) { error in
            XCTAssertEqual(error as? CLIParseError, .unknownOption("--wat"))
        }
    }

    func testFinderCommands() throws {
        XCTAssertEqual(try parser.parse(["finder", "install"]).command, .finder(.install))
        XCTAssertEqual(try parser.parse(["finder", "uninstall"]).command, .finder(.uninstall))
        XCTAssertThrowsError(try parser.parse(["finder"])) { error in
            XCTAssertEqual(error as? CLIParseError, .missingFinderAction)
        }
        XCTAssertThrowsError(try parser.parse(["finder", "explode"])) { error in
            XCTAssertEqual(error as? CLIParseError, .unknownCommand("finder explode"))
        }
        XCTAssertThrowsError(try parser.parse(["finder", "install", "--json"])) { error in
            XCTAssertEqual(error as? CLIParseError, .unknownOption("--json"))
        }
    }
}

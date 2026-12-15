import XCTest
@testable import ProtonVault

final class VDFTests: XCTestCase {
    let source = #""root" { "apps" { "42" { "other" "keep" } } "unrelated" "preserve" }"#
    func testMissingLaunchOptions() throws {
        let path = ["root", "apps", "42", "LaunchOptions"]
        let result = try VDF(try VDF(source).replacing(path, with: "FOO=1 %command%"))
        XCTAssertEqual(result.value(path), "FOO=1 %command%")
        XCTAssertEqual(result.value(["root", "apps", "42", "other"]), "keep")
        XCTAssertEqual(result.value(["root", "unrelated"]), "preserve")
    }
    func testMissingGame() throws {
        let path = ["root", "apps", "99", "LaunchOptions"]
        let result = try VDF(try VDF(source).replacing(path, with: "BAR=1 %command%"))
        XCTAssertEqual(result.value(path), "BAR=1 %command%")
        XCTAssertEqual(result.value(["root", "apps", "42", "other"]), "keep")
    }
    func testEscapedValues() throws {
        let path = ["root", "apps", "42", "other"]
        let value = #"EXE="C:\Games\Test.exe" %command%"#
        XCTAssertEqual(try VDF(try VDF(source).replacing(path, with: value)).value(path), value)
    }
    func testRejectScalarConflict() throws {
        XCTAssertThrowsError(try VDF(source).replacing(["root", "unrelated", "value"], with: "no"))
    }
    func testRejectBlockConflict() throws {
        XCTAssertThrowsError(try VDF(source).replacing(["root", "apps"], with: "no"))
    }
    func testRejectMalformed() {
        XCTAssertThrowsError(try VDF(#""root" { "value" "x""#))
    }
    func testRejectUnknownRoot() throws {
        XCTAssertThrowsError(try VDF(source).replacing(["unknown", "value"], with: "no"))
    }
    func testQuotedBraces() throws {
        XCTAssertEqual(try VDF(#""root" { "value" "}" }"#).value(["root", "value"]), "}")
    }
}

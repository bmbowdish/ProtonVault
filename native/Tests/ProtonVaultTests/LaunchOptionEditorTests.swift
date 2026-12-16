import XCTest
@testable import ProtonVault

final class LaunchOptionEditorTests: XCTestCase {
    func testPreservesCustomArgumentsAndQuotedValues() throws {
        let p = try XCTUnwrap(LaunchOptionEditor("CUSTOM='hello world' WINEMSYNC=0 %command% -windowed -width 1920"))
        XCTAssertEqual(p.value("WINEMSYNC"), "0")
        XCTAssertEqual(p.updating("WINEMSYNC",to:"1"), "CUSTOM='hello world' WINEMSYNC=1 %command% -windowed -width 1920")
        XCTAssertEqual(p.updating("WINEMSYNC",to:nil), "CUSTOM='hello world' %command% -windowed -width 1920")
    }
    func testComplexSyntaxProtected() {
        for value in ["env WINEMSYNC=1 %command%", "WINEMSYNC=1; %command%", "CUSTOM=\"a\"WINEMSYNC=1 %command%", "%command% && echo hi", "CUSTOM=$HOME %command%"] {
            XCTAssertNil(LaunchOptionEditor(value), value)
        }
    }
    func testEmptyAndDuplicateValues() throws {
        XCTAssertEqual(LaunchOptionEditor("")?.updating("WINEMSYNC",to:"1"),"WINEMSYNC=1 %command%")
        let p = try XCTUnwrap(LaunchOptionEditor("WINEMSYNC=0 WINEMSYNC=1 %command%"))
        XCTAssertEqual(p.value("WINEMSYNC"),"1")
        XCTAssertEqual(p.updating("WINEMSYNC",to:"0"),"WINEMSYNC=0 %command%")
        XCTAssertEqual(p.updating("WINEMSYNC",to:nil),"%command%")
    }
    func testNoOpPreservesOriginal() {
        let source = "  WINEMSYNC=1   %command%  -windowed"
        XCTAssertEqual(LaunchOptionEditor(source)?.updating("WINEMSYNC",to:"1"),source)
    }
}

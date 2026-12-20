import XCTest
@testable import ProtonVault

final class PresetSummaryTests: XCTestCase {
    func testExplicitSettingsAndMissingDefaults() {
        let summary = PresetSummary("CX_X86_EMULATOR=crossarch CX_GRAPHICS_BACKEND=dxmt WINEMSYNC=1 NOTPROTON_GAME_MODE=0 %command%")
        XCTAssertEqual(summary.cpu.first?.value, "CrossArch")
        XCTAssertEqual(summary.graphics.first?.value, "DXMT")
        XCTAssertEqual(summary.graphics.first { $0.label == "MSync" }?.value, "Enabled")
        XCTAssertEqual(summary.other.first { $0.label == "Disable macOS Game Mode" }?.value, "Enabled")
        XCTAssertEqual(summary.graphics.first { $0.label == "Metal HUD" }?.value, "Unknown")
    }
    func testQuotedAndRepeatedAssignments() {
        let summary = PresetSummary("CX_GRAPHICS_BACKEND=dxmt CX_GRAPHICS_BACKEND=\"d3dmetal\" %command% WINEMSYNC=1")
        XCTAssertEqual(summary.graphics.first?.value, "D3DMetal")
        XCTAssertNil(summary.values["WINEMSYNC"])
    }
    func testSavedDefaultsAndOverridePrecedence() {
        let summary = PresetSummary("WINEMSYNC=0 %command%", defaults: ["WINEMSYNC":"1", "MTL_HUD_ENABLED":"1"])
        XCTAssertEqual(summary.graphics.first { $0.label == "MSync" }?.value, "Disabled")
        XCTAssertEqual(summary.graphics.first { $0.label == "Metal HUD" }?.value, "Enabled")
        XCTAssertEqual(summary.graphics.first { $0.label == "Metal HUD" }?.explicit, false)
    }
    func testDPIInversion() {
        XCTAssertEqual(PresetSummary("NOTPROTON_RETINA_DPI=0 %command%").graphics.last?.value, "Enabled")
    }
    func testX87NotApplicableUnderRosetta() {
        let rosetta = PresetSummary("WINEMSYNC=1 %command%", defaults: ["CX_X86_EMULATOR": "rosetta"])
        XCTAssertEqual(rosetta.cpu.first { $0.label == "Reduced x87 precision" }?.value, "Not applicable")
        let fex = PresetSummary("WINEMSYNC=1 %command%", defaults: ["CX_X86_EMULATOR": "fex"])
        XCTAssertEqual(fex.cpu.first { $0.label == "Reduced x87 precision" }?.value, "Unknown")
        let auto = PresetSummary("%command%", defaults: ["CX_GRAPHICS_BACKEND": "auto"])
        XCTAssertEqual(auto.graphics.first { $0.label == "Backend" }?.value, "Automatic")
    }
}

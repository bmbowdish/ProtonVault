import XCTest
@testable import ProtonVault
final class WorkspaceTests: XCTestCase {
    func testPaletteSearchMultipleTermsAndAccents() {
        let commands = [
            WorkspaceCommand(id:"a",title:"Edit Balanced",subtitle:"Assassin’s Creed",icon:"slider",keywords:"preset configuration",perform:{}),
            WorkspaceCommand(id:"b",title:"Open Café",subtitle:"Game",icon:"gamecontroller",keywords:"library",perform:{}),
            WorkspaceCommand(id:"c",title:"Copy Balanced",subtitle:"RDR2",icon:"copy",keywords:"launch options",perform:{})
        ]
        XCTAssertEqual(WorkspaceCommand.search(commands,query:"  BALANCED   configuration ").map(\.id),["a"])
        XCTAssertEqual(WorkspaceCommand.search(commands,query:"cafe").map(\.id),["b"])
        XCTAssertEqual(WorkspaceCommand.search(commands,query:"balanced").map(\.id),["a","c"])
        XCTAssertEqual(WorkspaceCommand.search(commands,query:" ").count,3)
        XCTAssertTrue(WorkspaceCommand.search(commands,query:"missing").isEmpty)
    }
}

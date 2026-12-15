import XCTest
@testable import ProtonVault
final class AccountTests: XCTestCase {
    func testNames() throws {
        let v = try VDF("""
        "users" { "76561197960265729" { "PersonaName" "Player" "AccountName" "login" } }
        """)
        XCTAssertEqual(Vault.accountLabel("1", records: v), "Player (login)")
        XCTAssertEqual(Vault.accountLabel("2", records: v), "Steam account 2")
    }
    func testFallbacks() throws {
        let v = try VDF("""
        "users" { "76561197960265729" { "AccountName" "login" } "76561197960265730" { "PersonaName" "Player" } }
        """)
        XCTAssertEqual(Vault.accountLabel("1", records: v), "login")
        XCTAssertEqual(Vault.accountLabel("2", records: v), "Player")
    }
    func testLocalAccountResolution() throws {
        let users = Vault.users()
        guard !users.isEmpty else { throw XCTSkip("No local Steam accounts") }
        let resolved = users.filter { Vault.accountLabel($0) != "Steam account " + $0 }
        XCTAssertFalse(resolved.isEmpty)
        print("Resolved local account labels: \(resolved.count)/\(users.count)")
    }
}

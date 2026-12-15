import Foundation
import XCTest
@testable import ProtonVault

final class TransactionTests: XCTestCase {
    func testRollbackAfterSecondWriteFails() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let a = dir.appendingPathComponent("a"), b = dir.appendingPathComponent("b")
        try Data("old-a".utf8).write(to: a)
        try Data("old-b".utf8).write(to: b)
        XCTAssertThrowsError(try Vault.commitChanges([(a,"old-a","new-a"),(b,"old-b","new-b")]) { url, value in
            if url == b { throw VaultFailure(message: "Injected failure") }
            try Data(value.utf8).write(to: url, options: .atomic)
        })
        XCTAssertEqual(try String(contentsOf: a, encoding: .utf8), "old-a")
        XCTAssertEqual(try String(contentsOf: b, encoding: .utf8), "old-b")
    }
    func testConflictPreservesExternalChange() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let a = dir.appendingPathComponent("a")
        try Data("external".utf8).write(to: a)
        XCTAssertThrowsError(try Vault.commitChanges([(a,"old","new")]))
        XCTAssertEqual(try String(contentsOf: a, encoding: .utf8), "external")
    }
    func testRecoveryFailureReportsBackup() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let a = dir.appendingPathComponent("a"), b = dir.appendingPathComponent("b")
        try Data("old-a".utf8).write(to: a)
        try Data("old-b".utf8).write(to: b)
        XCTAssertThrowsError(try Vault.commitChanges([(a,"old-a","new-a"),(b,"old-b","new-b")]) { url, value in
            if url == b || value == "old-a" { throw VaultFailure(message: "Injected failure") }
            try Data(value.utf8).write(to: url, options: .atomic)
        }) { error in
            XCTAssertTrue(error.localizedDescription.contains("recovery is incomplete"))
            XCTAssertTrue(error.localizedDescription.contains("Backups:"))
        }
        let backups = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil).filter { $0.pathExtension == "bak" }
        XCTAssertEqual(backups.count, 2)
        XCTAssertTrue(try backups.contains { try String(contentsOf: $0, encoding: .utf8) == "old-a" })
    }
}

import XCTest
@testable import ProtonVault

final class RunnerSwitchTests: XCTestCase {
    func testActualOfflineRunnerRoundTrip() throws {
        guard ProcessInfo.processInfo.environment["PROTONVAULT_SWITCH_TEST"] == "1" else { throw XCTSkip("Opt-in real Steam configuration test") }
        guard !Vault.steamRunning else { throw VaultFailure(message: "Close native Steam before testing.") }
        let users = Vault.users()
        guard users.count == 1 else { throw VaultFailure(message: "Requires exactly one local account.") }
        let game = Game(id: "1174180", name: "Red Dead Redemption 2")
        let user = users[0]
        let fex = "notproton-fex-41428"
        let rosetta = "notproton-fex-rosetta-41428"
        for tool in [fex, rosetta] {
            let manifest = Vault.steam.appendingPathComponent("compatibilitytools.d/\(tool)/compatibilitytool.vdf")
            let v = try Vault.read(manifest)
            guard v.value(["compatibilitytools","compat_tools",tool,"display_name"]) != nil else { throw VaultFailure(message: "Required tool is not installed.") }
        }
        let original = try Vault.capture(game, user: user)
        guard original.compat_tool == fex else { throw VaultFailure(message: "Unexpected original runner; no changes made.") }
        let config = Vault.config
        let configBefore = try Data(contentsOf: config)
        let localBefore = try Data(contentsOf: Vault.local(user))
        let backup = config.appendingPathExtension("protonvault-switch-test-\(UUID().uuidString).bak")
        try FileManager.default.copyItem(at: config, to: backup)
        var expectedWritten = configBefore
        do {
            for tool in [rosetta, fex] {
                guard !Vault.steamRunning else { throw VaultFailure(message: "Steam reopened during test.") }
                let current = try Vault.capture(game,user:user)
                guard try Data(contentsOf:config) == expectedWritten else { throw VaultFailure(message: "External configuration change detected.") }
                var target = current
                target.compat_tool = tool
                let planned = try Vault.prepareToolRestore(target,expected:current,local:Vault.read(Vault.local(user)),config:Vault.read(config))
                expectedWritten = Data(planned.utf8)
                try Vault.apply(target,user:user,expected:current)
                let after = try Vault.capture(game,user:user)
                guard after.compat_tool == tool, try Data(contentsOf:config) == expectedWritten,
                      try Data(contentsOf:Vault.local(user)) == localBefore else {
                    throw VaultFailure(message: "Runner switch verification failed.")
                }
                print("Verified runner switch: \(current.compat_tool) -> \(tool); launch-options file unchanged")
            }
            guard try Data(contentsOf:config) == configBefore else { throw VaultFailure(message: "Original configuration bytes differ.") }
            print("Original Steam configuration restored byte-for-byte; recovery backup retained.")
        } catch {
            if !Vault.steamRunning, (try? Data(contentsOf:config)) == expectedWritten {
                try configBefore.write(to:config,options:.atomic)
                guard try Data(contentsOf:config) == configBefore else { throw VaultFailure(message: "Recovery failed; backup: \(backup.path)") }
            }
            throw error
        }
    }
}

import AppKit

/// Starts and stops the Steam client.
///
/// Steam is only ever asked to quit, never force-quit, so it can save its settings on the way out.
enum SteamProcess {
    static let bundleID = "com.valvesoftware.steam"
    /// Makes Steam open the loopback debugging interface that live capture reads.
    static let debuggingArgument = "-cef-enable-debugging"

    private static let quitTimeout: TimeInterval = 40
    private static let launchTimeout: TimeInterval = 30
    /// Pause after Steam exits, so it has let go of its files before anything else touches them.
    private static let settleDelay: UInt64 = 1_500_000_000

    private static var runningInstances: [NSRunningApplication] {
        NSWorkspace.shared.runningApplications.filter {
            $0.bundleIdentifier == bundleID
                || ["steam_osx", "steam"].contains($0.executableURL?.lastPathComponent.lowercased() ?? "")
        }
    }

    /// Asks Steam to quit and waits until it has. Does nothing if Steam is not running.
    @MainActor static func quit() async throws {
        guard Vault.steamRunning else { return }
        runningInstances.forEach { $0.terminate() }
        guard await wait(upTo: quitTimeout, until: { !Vault.steamRunning }) else {
            throw VaultFailure(message: "Steam did not quit within \(Int(quitTimeout)) seconds. Close any running game or dialog in Steam and try again.")
        }
        try? await Task.sleep(nanoseconds: settleDelay)
    }

    /// Starts Steam and waits for its process to appear.
    @MainActor static func launch(arguments: [String] = []) async throws {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            throw VaultFailure(message: "The Steam app could not be found.")
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.arguments = arguments
        _ = try await NSWorkspace.shared.openApplication(at: app, configuration: configuration)
        guard await wait(upTo: launchTimeout, until: { Vault.steamRunning }) else {
            throw VaultFailure(message: "Steam did not start within \(Int(launchTimeout)) seconds.")
        }
    }

    /// Polls `condition` until it holds or `timeout` seconds pass. Returns whether it held.
    @MainActor static func wait(upTo timeout: TimeInterval, checkingEvery interval: TimeInterval = 0.5,
                                until condition: () async -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if await condition() { return true }
            try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
        }
        return await condition()
    }
}

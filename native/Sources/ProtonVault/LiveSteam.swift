import Foundation

enum LiveSteam {
    private struct Target: Decodable {
        let title: String
        let type: String
        let webSocketDebuggerUrl: String?
    }
    /// Steam's loopback debugging endpoint is not there at all (Steam was started without it).
    struct InterfaceUnavailable: LocalizedError {
        var errorDescription: String? { "Steam debugging interface unavailable." }
    }
    /// Local patch: true when Steam's own client page answers on the loopback debugging port,
    /// which only happens when Steam was started with -cef-enable-debugging.
    static func interfaceAvailable() async -> Bool {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 2
        configuration.timeoutIntervalForResource = 3
        configuration.connectionProxyDictionary = [:]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        guard let (data, response) = try? await session.data(from: URL(string: "http://127.0.0.1:8080/json/list")!),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let targets = try? JSONDecoder().decode([Target].self, from: data) else { return false }
        return targets.contains { $0.type == "page" && $0.title == "SharedJSContext" }
    }
    /// Local patch: true once the Steam client has finished loading enough to answer
    /// settings requests and accept steam:// links (signed in, app details store present).
    static func clientReady() async -> Bool {
        let expression = "String(typeof globalThis.appDetailsStore?.RequestAppDetails==='function'&&!!globalThis.loginStore?.currentUser?.accountName)"
        guard let data = try? await evaluate(expression) else { return false }
        return String(decoding: data, as: UTF8.self) == "true"
    }
    struct Snapshot: Decodable {
        let accountBefore: String
        let accountAfter: String
        let appid: UInt32
        let launch: String
        let tool: String
    }
    static func validate(_ data: Data, appid: UInt32, account: String) throws -> Snapshot {
        let snapshot = try JSONDecoder().decode(Snapshot.self, from: data)
        guard !account.isEmpty, snapshot.accountBefore.caseInsensitiveCompare(account) == .orderedSame,
              snapshot.accountAfter.caseInsensitiveCompare(account) == .orderedSame,
              snapshot.appid == appid else {
            throw VaultFailure(message: "Steam account or game changed. Refresh and try again.")
        }
        return snapshot
    }
    static func capture(_ game: Game, user: String) async throws -> Preset {
        let (id, account) = try identity(game, user: user)
        let expression = """
        (async()=>{const accountBefore=globalThis.loginStore?.currentUser?.accountName;
        const d=await Promise.race([globalThis.appDetailsStore.RequestAppDetails(\(id)),new Promise(r=>setTimeout(()=>r(null),3000))]);
        return JSON.stringify({accountBefore,accountAfter:globalThis.loginStore?.currentUser?.accountName,appid:d?.unAppID,launch:d?.strLaunchOptions,tool:d?.strCompatToolName})})()
        """
        let snapshot = try validate(try await evaluate(expression), appid: id, account: account)
        return Preset(appid: game.id, game_name: game.name, name: "", launch_options: snapshot.launch, compat_tool: snapshot.tool, executable_name: "", default_snapshot: PresetSummary.localDefaults(snapshot.tool))
    }
    struct PrefixStatus: Decodable {
        let appid: UInt32
        let needsRebuild: Bool
        let running: Bool
        let rebuild: String
        var inProgress: Bool { ["setup", "copy", "finish"].contains(rebuild) }
    }
    private struct PrefixEnvelope: Decodable {
        let accountBefore: String
        let accountAfter: String
        let status: PrefixStatus?
    }
    enum PrefixUnavailable: LocalizedError {
        case timeout, unsupported
        var errorDescription: String? { self == .timeout ? "NotProton prefix status timed out." : "NotProton prefix status is unavailable." }
    }
    static func validatePrefix(_ data: Data, appid: UInt32, account: String) throws -> PrefixStatus {
        let result = try JSONDecoder().decode(PrefixEnvelope.self, from: data)
        guard !account.isEmpty,
              result.accountBefore.caseInsensitiveCompare(account) == .orderedSame,
              result.accountAfter.caseInsensitiveCompare(account) == .orderedSame,
              result.status == nil || result.status?.appid == appid else {
            throw VaultFailure(message: "Prefix status does not match the selected account or game.")
        }
        guard let status = result.status else { throw PrefixUnavailable.timeout }
        return status
    }
    static func prefixStatus(_ game: Game, user: String) async throws -> PrefixStatus {
        let (id, account) = try identity(game, user: user)
        let expression = """
        (async()=>{const accountBefore=globalThis.loginStore?.currentUser?.accountName;
        if(typeof globalThis.MSCXRoute!=='function')return JSON.stringify({unsupported:true});
        const raw=await Promise.race([globalThis.MSCXRoute('NotProton.PrefixState#1',\(id)),new Promise(r=>setTimeout(()=>r(null),3000))]);
        const s=JSON.parse(raw??'null');
        return JSON.stringify({accountBefore,accountAfter:globalThis.loginStore?.currentUser?.accountName,status:s?{appid:s.appid,needsRebuild:s.needsRebuild,running:s.running,rebuild:s.rebuild}:null})})()
        """
        return try await retryPrefix {
            let data = try await evaluate(expression)
            if let object = try JSONSerialization.jsonObject(with: data) as? [String: Any], object["unsupported"] as? Bool == true { throw PrefixUnavailable.unsupported }
            return try validatePrefix(data, appid: id, account: account)
        }
    }
    static func retryPrefix<T>(delay: UInt64 = 750_000_000, operation: () async throws -> T) async throws -> T {
        try Task.checkCancellation()
        do { return try await operation() }
        catch PrefixUnavailable.timeout {
            try await Task.sleep(nanoseconds: delay)
            try Task.checkCancellation()
            return try await operation()
        }
    }
    private static func identity(_ game: Game, user: String) throws -> (UInt32, String) {
        guard Vault.users().contains(user), let id = UInt32(game.id), let uid = UInt32(user) else {
            throw VaultFailure(message: "Select a valid Steam account and game.")
        }
        let records = try Vault.read(Vault.steam.appendingPathComponent("config/loginusers.vdf"))
        let path = ["users", String(76561197960265728 + UInt64(uid)), "AccountName"]
        guard let account = records.value(path), !account.isEmpty,
              records.fields.filter({ $0.key.count == 3 && $0.key.first == "users" && $0.key.last == "accountname" && $0.value.value.caseInsensitiveCompare(account) == .orderedSame }).count == 1 else {
            throw VaultFailure(message: "Cannot uniquely resolve the selected Steam account.")
        }
        return (id, account)
    }
    private static func evaluate(_ expression: String) async throws -> Data {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 4
        configuration.timeoutIntervalForResource = 8
        configuration.connectionProxyDictionary = [:]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        // Nothing listening, or something that is not Steam's target list, means the
        // interface is absent (not a failed verification), so callers may fall back.
        let data: Data
        let response: URLResponse
        do { (data, response) = try await session.data(from: URL(string: "http://127.0.0.1:8080/json/list")!) }
        catch is URLError { throw InterfaceUnavailable() }
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let listed = try? JSONDecoder().decode([Target].self, from: data) else {
            throw InterfaceUnavailable()
        }
        let targets = listed.filter {
            $0.type == "page" && $0.title == "SharedJSContext"
        }
        guard targets.count == 1, let raw = targets.first?.webSocketDebuggerUrl,
              let url = URL(string: raw), url.scheme == "ws", url.host == "127.0.0.1", url.port == 8080,
              url.user == nil, url.password == nil else {
            throw VaultFailure(message: "Steam live interface could not be verified.")
        }
        let socket = session.webSocketTask(with: url)
        socket.maximumMessageSize = 1_048_576
        socket.resume()
        defer { socket.cancel(with: .goingAway, reason: nil) }
        let request: [String: Any] = ["id": 1, "method": "Runtime.evaluate", "params": ["expression": expression, "returnByValue": true, "awaitPromise": true]]
        let encoded = try JSONSerialization.data(withJSONObject: request)
        let timeout = Task {
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            if !Task.isCancelled { socket.cancel(with: .goingAway, reason: nil) }
        }
        defer { timeout.cancel() }
        try await socket.send(.string(String(decoding: encoded, as: UTF8.self)))
        for _ in 0..<20 {
            try Task.checkCancellation()
            guard case .string(let value) = try await socket.receive(),
                  let reply = try JSONSerialization.jsonObject(with: Data(value.utf8)) as? [String: Any],
                  reply["id"] as? Int == 1 else { continue }
            guard let result = reply["result"] as? [String: Any], result["exceptionDetails"] == nil,
                  let object = result["result"] as? [String: Any], let json = object["value"] as? String else {
                throw VaultFailure(message: "Steam returned unsupported live configuration data.")
            }
            return Data(json.utf8)
        }
        throw VaultFailure(message: "Steam live configuration response missing.")
    }
}

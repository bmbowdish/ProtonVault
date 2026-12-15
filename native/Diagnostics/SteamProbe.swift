import Foundation

struct Target: Decodable {
    let title: String
    let type: String
    let webSocketDebuggerUrl: String?
}
@main struct SteamProbe {
    static func main() async throws {
        let session = URLSession(configuration: .ephemeral)
        let (data, _) = try await session.data(from: URL(string: "http://127.0.0.1:8080/json/list")!)
        let targets = try JSONDecoder().decode([Target].self, from: data)
        for target in targets where target.type == "page" && ["Steam", "SharedJSContext"].contains(target.title) {
            guard let raw = target.webSocketDebuggerUrl, let url = URL(string: raw),
                  url.scheme == "ws", url.host == "127.0.0.1", url.port == 8080 else { continue }
            let socket = session.webSocketTask(with: url)
            socket.resume()
            defer { socket.cancel(with: .goingAway, reason: nil) }
            let expression = "(async()=>{if(typeof globalThis.MSCXRoute!=='function')return JSON.stringify({available:false});const start=Date.now();const r=await Promise.race([globalThis.MSCXRoute('NotProton.PrefixState#1',1174180),new Promise(r=>setTimeout(()=>r(null),10000))]);const d=JSON.parse(r??'null');return JSON.stringify({available:true,elapsed:Date.now()-start,received:!!d,needsRebuild:d?.needsRebuild,running:d?.running,fields:Object.keys(d??{})})})()"
            let request: [String: Any] = ["id": 1, "method": "Runtime.evaluate", "params": ["expression": expression, "returnByValue": true, "awaitPromise": true]]
            let encoded = try JSONSerialization.data(withJSONObject: request)
            try await socket.send(.string(String(decoding: encoded, as: UTF8.self)))
            for _ in 0..<10 {
                let message = try await socket.receive()
                if case .string(let value) = message,
                   let response = try JSONSerialization.jsonObject(with: Data(value.utf8)) as? [String: Any],
                   response["id"] as? Int == 1 {
                    print(target.title + ": " + value)
                    break
                }
            }
        }
    }
}

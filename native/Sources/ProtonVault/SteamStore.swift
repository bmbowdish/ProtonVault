import Foundation

struct StoreDetails: Codable {
    struct Genre: Codable { let description: String }
    struct Release: Codable { let date: String?; let coming_soon: Bool? }
    struct Critic: Codable { let score: Int? }
    struct Recommendations: Codable { let total: Int? }
    let short_description: String?
    let developers: [String]?
    let publishers: [String]?
    let genres: [Genre]?
    let release_date: Release?
    let metacritic: Critic?
    let recommendations: Recommendations?
}
struct StoreReview: Codable, Equatable {
    let percent: Int
    let count: Int
    let label: String
    let scope: String
    var stars: Double { Double(percent) / 20 }
}
struct StoreSnapshot: Codable {
    var details: StoreDetails?
    var overall: StoreReview?
    var recent: StoreReview?
    var fetched: Date
}
enum SteamStore {
    private struct Envelope: Decodable { let success: Bool; let data: StoreDetails? }
    private struct Reviews: Decodable {
        struct Summary: Decodable {
            let review_score_desc: String
            let total_positive: Int
            let total_reviews: Int
        }
        let success: Int
        let query_summary: Summary?
    }
    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 10
        c.timeoutIntervalForResource = 15
        c.httpShouldSetCookies = false
        c.httpCookieStorage = nil
        c.urlCache = nil
        return URLSession(configuration: c)
    }()
    static func valid(_ id: String) -> Bool { UInt32(id) != nil && id.allSatisfy { $0.isASCII && $0.isNumber } }
    static let cacheDirectory = Vault.support.appendingPathComponent("ProtonVault/store-cache")
    private static func file(_ id: String, directory: URL) -> URL {
        directory.appendingPathComponent(id + ".json")
    }
    static func cached(_ id: String, directory: URL = cacheDirectory) -> StoreSnapshot? {
        guard valid(id), let bytes = try? Data(contentsOf: file(id, directory: directory)) else { return nil }
        return try? JSONDecoder().decode(StoreSnapshot.self, from: bytes)
    }
    private static func request(_ url: URL, appid: String? = nil) async throws -> Data {
        let (data, response) = try await session.data(from: url)
        guard let r = response as? HTTPURLResponse, r.statusCode == 200,
              r.url?.host == "store.steampowered.com", data.count <= 8_000_000 else { throw URLError(.badServerResponse) }
        if let appid, !validStorePath(r.url?.path ?? "", appid: appid) { throw URLError(.badServerResponse) }
        return data
    }
    static func validStorePath(_ path: String, appid: String) -> Bool {
        let expected = "/app/" + appid
        return path == expected || path.hasPrefix(expected + "/")
    }
    static func parseStoreReviews(_ html: String) -> (StoreReview?, StoreReview?) {
        // Only match Steam's explicit review tooltip, not arbitrary page percentages.
        let pattern = #"data-tooltip-html="(\d{1,3})% of the ([\d,]+) user reviews (in your language|in the last 30 days|for this game) are positive\.?".*?class="game_review_summary[^"]*"[^>]*>\s*([^<]+)"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]) else { return (nil,nil) }
        var overall: StoreReview?, recent: StoreReview?
        for match in regex.matches(in: html, range: NSRange(html.startIndex..., in: html)) {
            let parts = (1...4).compactMap { Range(match.range(at: $0), in: html).map { String(html[$0]) } }
            guard parts.count == 4, let pct = Int(parts[0]), (0...100).contains(pct),
                  let count = Int(parts[1].replacingOccurrences(of: ",", with: "")), count > 0 else { continue }
            let scope = parts[2] == "in your language" ? "English-language reviews" : parts[2] == "in the last 30 days" ? "Last 30 days" : "Store reviews"
            let review = StoreReview(percent: pct, count: count, label: parts[3].trimmingCharacters(in: .whitespacesAndNewlines), scope: scope)
            if scope == "Last 30 days" { recent = recent ?? review } else { overall = overall ?? review }
        }
        return (overall,recent)
    }
    private static func details(_ id: String) async -> StoreDetails? {
        guard let data = try? await request(URL(string: "https://store.steampowered.com/api/appdetails?appids=" + id + "&l=english")!),
              let envelope = try? JSONDecoder().decode([String: Envelope].self, from: data)[id],
              envelope.success else { return nil }
        return envelope.data
    }
    private static func reviews(_ id: String) async -> (StoreReview?, StoreReview?) {
        async let page = try? request(URL(string: "https://store.steampowered.com/app/" + id + "/?l=english")!, appid: id)
        async let api = try? request(URL(string: "https://store.steampowered.com/appreviews/" + id + "?json=1&filter=all&language=all&purchase_type=all&num_per_page=1")!)
        let (pageData, apiData) = await (page,api)
        let parsed = pageData.flatMap { String(data: $0, encoding: .utf8) }.map(parseStoreReviews) ?? (nil,nil)
        if let apiData, let response = try? JSONDecoder().decode(Reviews.self, from: apiData), response.success == 1,
           let s = response.query_summary, s.total_reviews > 0, s.total_positive >= 0, s.total_positive <= s.total_reviews {
            let pct = Int((Double(s.total_positive) / Double(s.total_reviews) * 100).rounded())
            return (StoreReview(percent:pct,count:s.total_reviews,label:s.review_score_desc,scope:"All-language reviews"), parsed.1)
        }
        return parsed
    }
    static func fetch(_ id: String, force: Bool = false, directory: URL = cacheDirectory) async -> StoreSnapshot? {
        guard valid(id) else { return nil }
        let old = cached(id, directory: directory)
        if !force, let old, old.overall != nil, old.details != nil, Date().timeIntervalSince(old.fetched) < 21_600 { return old }
        async let d = details(id)
        async let r = reviews(id)
        let (details, reviews) = await (d,r)
        guard !Task.isCancelled else { return nil }
        guard details != nil || reviews.0 != nil || reviews.1 != nil else { return old }
        let result = StoreSnapshot(details:details,overall:reviews.0,recent:reviews.1,fetched:Date())
        // Don't erase an existing cached result on a partial outage.
        if (old?.details != nil && details == nil) || (old?.overall != nil && reviews.0 == nil) { return old }
        if let data = try? JSONEncoder().encode(result) {
            let url = file(id, directory: directory)
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? data.write(to: url, options: .atomic)
        }
        return result
    }
}

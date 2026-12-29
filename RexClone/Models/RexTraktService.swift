import Foundation

// MARK: - Trakt 数据模型

struct RexTraktCalendarEntry: Identifiable, Codable, Hashable {
    let id: String
    let showTitle: String
    let showYear: Int?
    let episodeTitle: String
    let season: Int
    let number: Int
    let airDate: Date
    let showTraktID: Int?
    let tmdbID: Int?

    var episodeLine: String {
        let ep = String(format: "S%02dE%02d", season, number)
        return episodeTitle.isEmpty ? ep : "\(ep) · \(episodeTitle)"
    }
}

struct RexTraktWatchingShow: Identifiable, Codable, Hashable {
    let id: String
    let title: String
    let year: Int?
    let progress: Double
    let nextEpisodeTitle: String
    let nextSeason: Int?
    let nextNumber: Int?
    let nextAirDate: Date?

    var nextEpisodeLine: String {
        guard let s = nextSeason, let n = nextNumber else {
            return nextEpisodeTitle.isEmpty ? "继续观看" : nextEpisodeTitle
        }
        let ep = String(format: "S%02dE%02d", s, n)
        return nextEpisodeTitle.isEmpty ? ep : "\(ep) · \(nextEpisodeTitle)"
    }
}

// MARK: - Trakt 服务

@MainActor
final class RexTraktService: ObservableObject {
    static let shared = RexTraktService()

    private enum Keys {
        static let clientID = "rex.trakt.clientID"
        static let clientSecret = "rex.trakt.clientSecret"
        static let token = "rex.trakt.token"
        static let username = "rex.trakt.username"
        static let entries = "rex.trakt.calendarEntries"
        static let watching = "rex.trakt.watchingShows"
        static let lastSynced = "rex.trakt.lastSynced"
    }

    struct Token: Codable {
        let accessToken: String
        let refreshToken: String
        let expiresAt: Date
    }

    struct DeviceCode: Decodable {
        let deviceCode: String
        let userCode: String
        let verificationURL: String
        let expiresIn: Int
        let interval: Int

        enum CodingKeys: String, CodingKey {
            case deviceCode = "device_code"
            case userCode = "user_code"
            case verificationURL = "verification_url"
            case expiresIn = "expires_in"
            case interval
        }
    }

    enum TraktError: LocalizedError {
        case missingCredentials
        case invalidResponse
        case pending
        case rejected
        case expired
        case http(Int, String)

        var errorDescription: String? {
            switch self {
            case .missingCredentials: return "请先在设置中填写 Trakt Client ID 与 Client Secret"
            case .invalidResponse: return "Trakt 返回的数据无法识别"
            case .pending: return "等待你在 Trakt 页面完成授权"
            case .rejected: return "你拒绝了 Trakt 授权"
            case .expired: return "授权码已过期，请重新连接"
            case .http(let code, let msg): return "Trakt 请求失败（HTTP \(code)）\(msg.isEmpty ? "" : "：\(msg)")"
            }
        }
    }

    private let defaults = UserDefaults.standard
    private let session = URLSession.shared
    private let baseURL = "https://api.trakt.tv"
    static let redirectURI = "rexclone://trakt/callback"
    static let callbackScheme = "rexclone"

    @Published private(set) var isConnected = false
    @Published private(set) var username: String?
    @Published private(set) var entries: [RexTraktCalendarEntry] = []
    @Published private(set) var watching: [RexTraktWatchingShow] = []
    @Published private(set) var isLoading = false
    @Published private(set) var lastError: String?
    @Published private(set) var lastSyncedAt: Date?

    private var token: Token? {
        didSet {
            if let data = try? JSONEncoder().encode(token) {
                defaults.set(data, forKey: Keys.token)
            } else {
                defaults.removeObject(forKey: Keys.token)
            }
            isConnected = token != nil
        }
    }

    var clientID: String {
        get { defaults.string(forKey: Keys.clientID) ?? "" }
        set { defaults.set(newValue, forKey: Keys.clientID) }
    }

    var clientSecret: String {
        get { defaults.string(forKey: Keys.clientSecret) ?? "" }
        set { defaults.set(newValue, forKey: Keys.clientSecret) }
    }

    var hasCredentials: Bool {
        !clientID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !clientSecret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private init() {
        if let data = defaults.data(forKey: Keys.token),
           let saved = try? JSONDecoder().decode(Token.self, from: data) {
            token = saved
        }
        username = defaults.string(forKey: Keys.username)
        if let data = defaults.data(forKey: Keys.entries),
           let saved = try? JSONDecoder().decode([RexTraktCalendarEntry].self, from: data) {
            entries = saved
        }
        if let data = defaults.data(forKey: Keys.watching),
           let saved = try? JSONDecoder().decode([RexTraktWatchingShow].self, from: data) {
            watching = saved
        }
        lastSyncedAt = defaults.object(forKey: Keys.lastSynced) as? Date
    }

    // MARK: - 凭据与连接

    func disconnect() {
        token = nil
        username = nil
        entries = []
        watching = []
        lastSyncedAt = nil
        lastError = nil
        defaults.removeObject(forKey: Keys.username)
        defaults.removeObject(forKey: Keys.entries)
        defaults.removeObject(forKey: Keys.watching)
        defaults.removeObject(forKey: Keys.lastSynced)
    }

    /// 标准网页登录授权地址（在网页输账号密码与邮箱验证码，同意后自动跳回 App）
    func authorizeURL(state: String) -> URL? {
        guard hasCredentials else { return nil }
        var c = URLComponents(string: "https://trakt.tv/oauth/authorize")
        c?.queryItems = [
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: Self.redirectURI),
            URLQueryItem(name: "state", value: state)
        ]
        return c?.url
    }

    /// 处理跳回 App 的回调 URL，换取 token 并同步排播
    func handleCallbackURL(_ url: URL) async throws {
        guard let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let code = comps.queryItems?.first(where: { $0.name == "code" })?.value,
              !code.isEmpty else {
            throw TraktError.invalidResponse
        }
        try await exchangeAuthorizationCode(code)
    }

    /// 用授权码换取 access_token / refresh_token
    func exchangeAuthorizationCode(_ code: String) async throws {
        guard hasCredentials else { throw TraktError.missingCredentials }
        let body: [String: Any] = [
            "code": code,
            "client_id": clientID,
            "client_secret": clientSecret,
            "redirect_uri": Self.redirectURI,
            "grant_type": "authorization_code"
        ]
        let (data, response) = try await send(method: "POST", path: "/oauth/token", body: body, auth: false)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let access = json["access_token"] as? String,
              let refresh = json["refresh_token"] as? String else {
            throw TraktError.http(status, errorMessage(data))
        }
        let expires = (json["expires_in"] as? Int) ?? 7776000
        let updated = Token(accessToken: access, refreshToken: refresh, expiresAt: Date().addingTimeInterval(TimeInterval(expires)))
        token = updated
        lastError = nil
        await refreshAll()
    }

    /// 第一步：申请设备码，展示 user_code 让用户在浏览器完成授权
    func requestDeviceCode() async throws -> DeviceCode {
        guard hasCredentials else { throw TraktError.missingCredentials }
        let body: [String: Any] = ["client_id": clientID]
        let (data, response) = try await send(method: "POST", path: "/oauth/device/code", body: body, auth: false)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw TraktError.http(status, errorMessage(data)) }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let deviceCode = json["device_code"] as? String,
              let userCode = json["user_code"] as? String,
              let verificationURL = json["verification_url"] as? String else {
            throw TraktError.invalidResponse
        }
        return DeviceCode(
            deviceCode: deviceCode,
            userCode: userCode,
            verificationURL: verificationURL,
            expiresIn: (json["expires_in"] as? Int) ?? 600,
            interval: max(1, (json["interval"] as? Int) ?? 5)
        )
    }

    /// 第二步：按 interval 轮询，直到拿到 token、被拒绝或过期
    func pollForToken(device: DeviceCode) async throws {
        guard hasCredentials else { throw TraktError.missingCredentials }
        let deadline = Date().addingTimeInterval(TimeInterval(device.expiresIn))
        let body: [String: Any] = [
            "code": device.deviceCode,
            "client_id": clientID,
            "client_secret": clientSecret
        ]
        while Date() < deadline {
            try await Task.sleep(nanoseconds: UInt64(device.interval) * 1_000_000_000)
            let (data, response) = try await send(method: "POST", path: "/oauth/device/token", body: body, auth: false)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if status == 200 {
                guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let access = json["access_token"] as? String,
                      let refresh = json["refresh_token"] as? String else {
                    throw TraktError.invalidResponse
                }
                let expires = (json["expires_in"] as? Int) ?? 7776000
                token = Token(accessToken: access, refreshToken: refresh, expiresAt: Date().addingTimeInterval(TimeInterval(expires)))
                lastError = nil
                await refreshAll()
                return
            }
            let err = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
            if status == 400 && err == "pending" { continue }
            if status == 409 || err == "denied" { throw TraktError.rejected }
            if status == 410 || err == "expired" { throw TraktError.expired }
            throw TraktError.http(status, errorMessage(data))
        }
        throw TraktError.expired
    }

    private func ensureValidToken() async throws -> String {
        guard hasCredentials else { throw TraktError.missingCredentials }
        guard let token else { throw TraktError.missingCredentials }
        if token.expiresAt.timeIntervalSinceNow > 300 { return token.accessToken }
        let body: [String: Any] = [
            "refresh_token": token.refreshToken,
            "client_id": clientID,
            "client_secret": clientSecret,
            "grant_type": "refresh_token"
        ]
        let (data, response) = try await send(method: "POST", path: "/oauth/token", body: body, auth: false)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let access = json["access_token"] as? String else {
            disconnect()
            throw TraktError.http(status, errorMessage(data))
        }
        let refresh = json["refresh_token"] as? String ?? token.refreshToken
        let expires = (json["expires_in"] as? Int) ?? 7776000
        let updated = Token(accessToken: access, refreshToken: refresh, expiresAt: Date().addingTimeInterval(TimeInterval(expires)))
        self.token = updated
        return updated.accessToken
    }

    // MARK: - 数据拉取

    func refreshAll() async {
        guard isConnected else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let access = try await ensureValidToken()
            let name = await fetchUsername(access: access)
            let cal = try await fetchCalendar(access: access)
            let shows = try await fetchWatching(access: access)
            username = name
            defaults.set(name, forKey: Keys.username)
            entries = cal
            watching = shows
            lastSyncedAt = Date()
            defaults.set(lastSyncedAt, forKey: Keys.lastSynced)
            if let data = try? JSONEncoder().encode(cal) { defaults.set(data, forKey: Keys.entries) }
            if let data = try? JSONEncoder().encode(shows) { defaults.set(data, forKey: Keys.watching) }
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
    }

    /// 按周拉取「我的剧集日历」，兼容非 VIP 最多 7 天的限制
    func refreshCalendar(weekStart: Date) async {
        guard isConnected else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let access = try await ensureValidToken()
            let fetched = try await fetchCalendar(access: access, startDate: weekStart, days: 7)
            let cal = Calendar.current
            let startDay = cal.startOfDay(for: weekStart)
            let endDay = cal.date(byAdding: .day, value: 7, to: startDay) ?? startDay
            let kept = entries.filter { $0.airDate < startDay || $0.airDate >= endDay }
            entries = (kept + fetched).sorted { $0.airDate < $1.airDate }
            if let data = try? JSONEncoder().encode(entries) { defaults.set(data, forKey: Keys.entries) }
            lastSyncedAt = Date()
            defaults.set(lastSyncedAt, forKey: Keys.lastSynced)
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
    }

    func entries(on date: Date) -> [RexTraktCalendarEntry] {
        let day = Calendar.current.startOfDay(for: date)
        return entries.filter { Calendar.current.isDate($0.airDate, inSameDayAs: day) }
    }

    func upcomingEntries(days: Int = 14) -> [RexTraktCalendarEntry] {
        let today = Calendar.current.startOfDay(for: Date())
        let end = Calendar.current.date(byAdding: .day, value: days, to: today) ?? today
        return entries.filter { $0.airDate >= today && $0.airDate < end }
    }

    // MARK: - 私有请求

    private func fetchUsername(access: String) async -> String? {
        guard let (data, response) = try? await send(method: "GET", path: "/users/settings", body: nil, auth: true, access: access),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let user = json["user"] as? [String: Any] else { return nil }
        return user["username"] as? String
    }

    private func fetchCalendar(access: String, startDate: Date? = nil, days: Int = 7) async throws -> [RexTraktCalendarEntry] {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let daysFromMonday = (cal.component(.weekday, from: today) + 5) % 7
        let monday = cal.date(byAdding: .day, value: -daysFromMonday, to: today) ?? today
        let start = startDate ?? monday
        let path = "/calendars/my/shows/\(f.string(from: start))/\(days)"
        let (data, response) = try await send(method: "GET", path: path, body: nil, auth: true, access: access)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw TraktError.http(status, errorMessage(data)) }
        guard let list = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            throw TraktError.invalidResponse
        }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var out: [RexTraktCalendarEntry] = []
        for item in list {
            guard let show = item["show"] as? [String: Any],
                  let episode = item["episode"] as? [String: Any],
                  let title = show["title"] as? String,
                  let aired = item["first_aired"] as? String,
                  let date = iso.date(from: aired) ?? ISO8601DateFormatter().date(from: aired) else { continue }
            let ids = show["ids"] as? [String: Any]
            let key = "\(ids?["trakt"] as? Int ?? 0)-\(episode["season"] as? Int ?? 0)-\(episode["number"] as? Int ?? 0)-\(aired)"
            out.append(RexTraktCalendarEntry(
                id: key,
                showTitle: title,
                showYear: show["year"] as? Int,
                episodeTitle: episode["title"] as? String ?? "",
                season: episode["season"] as? Int ?? 0,
                number: episode["number"] as? Int ?? 0,
                airDate: date,
                showTraktID: ids?["trakt"] as? Int,
                tmdbID: ids?["tmdb"] as? Int
            ))
        }
        return out
    }

    private func fetchWatching(access: String) async throws -> [RexTraktWatchingShow] {
        let (data, response) = try await send(method: "GET", path: "/users/me/progress/watching?type=shows", body: nil, auth: true, access: access)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw TraktError.http(status, errorMessage(data)) }
        guard let list = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            throw TraktError.invalidResponse
        }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var out: [RexTraktWatchingShow] = []
        for item in list {
            guard let show = item["show"] as? [String: Any],
                  let title = show["title"] as? String else { continue }
            let ids = show["ids"] as? [String: Any]
            let next = item["next_episode"] as? [String: Any]
            let aired = next?["first_aired"] as? String
            out.append(RexTraktWatchingShow(
                id: "\(ids?["trakt"] as? Int ?? hash(title))",
                title: title,
                year: show["year"] as? Int,
                progress: (item["progress"] as? Double) ?? 0,
                nextEpisodeTitle: next?["title"] as? String ?? "",
                nextSeason: next?["season"] as? Int,
                nextNumber: next?["number"] as? Int,
                nextAirDate: aired.flatMap { iso.date(from: $0) ?? ISO8601DateFormatter().date(from: $0) }
            ))
        }
        return out
    }

    private func send(method: String, path: String, body: [String: Any]?, auth: Bool, access: String? = nil) async throws -> (Data, URLResponse) {
        guard let url = URL(string: baseURL + path) else { throw TraktError.invalidResponse }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = 20
        req.setValue("2", forHTTPHeaderField: "trakt-api-version")
        req.setValue(clientID, forHTTPHeaderField: "trakt-api-key")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if auth, let access { req.setValue("Bearer \(access)", forHTTPHeaderField: "Authorization") }
        if let body {
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        return try await session.data(for: req)
    }

    private func errorMessage(_ data: Data) -> String {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return "" }
        return (json["error_description"] as? String) ?? (json["error"] as? String) ?? ""
    }

    private func hash(_ text: String) -> Int {
        text.unicodeScalars.reduce(0) { ($0 &* 31) &+ Int($1.value) }
    }
}

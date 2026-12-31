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
    let tmdbID: Int?

    var nextEpisodeLine: String {
        guard let s = nextSeason, let n = nextNumber else {
            return nextEpisodeTitle.isEmpty ? "继续观看" : nextEpisodeTitle
        }
        let ep = String(format: "S%02dE%02d", s, n)
        return nextEpisodeTitle.isEmpty ? ep : "\(ep) · \(nextEpisodeTitle)"
    }
}

/// Trakt Watchlist 中一部剧的真实信息：用于把本地加入的中文影片自动对齐到 Trakt 英文名与 TMDB ID
struct RexTraktWatchlistShow: Identifiable, Codable, Hashable {
    let id: String
    let title: String
    let year: Int?
    let tmdbID: Int?
    let traktID: Int?
}

// MARK: - Trakt 服务

@MainActor
final class RexTraktService: ObservableObject {
    static let shared = RexTraktService()

    private enum Keys {
        static let clientID = "rex.trakt.customClientID"
        static let legacyClientID = "rex.trakt.clientID"
        static let clientSecret = "rex.trakt.clientSecret"
        static let token = "rex.trakt.token"
        static let username = "rex.trakt.username"
        static let entries = "rex.trakt.calendarEntries"
        static let watching = "rex.trakt.watchingShows"
        static let watchlist = "rex.trakt.watchlistShows"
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
            case .missingCredentials: return "请先在设置中填写 Trakt Client ID"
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
    /// Trakt 新授权域名：device code / device token / token 刷新都走这里
    private let authBaseURL = "https://auth.trakt.tv"
    /// 内置的 Trakt 应用 Client ID（RexClone 自建应用，Development 类型，设备码授权）
    static let bundledClientID = "29GUX-QwucvvgFUCIqFFhGxppOh2Yg5K4Rppi_TMIeQ"

    @Published private(set) var isConnected = false
    @Published private(set) var username: String?
    @Published private(set) var entries: [RexTraktCalendarEntry] = []
    @Published private(set) var watching: [RexTraktWatchingShow] = []
    @Published private(set) var watchlist: [RexTraktWatchlistShow] = []
    @Published private(set) var isLoading = false
    @Published private(set) var lastError: String?
    @Published private(set) var lastSyncedAt: Date?

    private var token: Token? {
        didSet { persistToken(token) }
    }

    private func persistToken(_ value: Token?) {
        if let value, let data = try? JSONEncoder().encode(value) {
            defaults.set(data, forKey: Keys.token)
        } else {
            defaults.removeObject(forKey: Keys.token)
        }
        isConnected = value != nil
    }

    /// 兼容旧格式的 token 读取，避免历史版本字段名差异导致冷启动误判为未授权
    private static func loadToken(from defaults: UserDefaults) -> Token? {
        guard let data = defaults.data(forKey: Keys.token) else { return nil }
        if let saved = try? JSONDecoder().decode(Token.self, from: data) { return saved }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let access = (json["accessToken"] as? String) ?? (json["access_token"] as? String),
              let refresh = (json["refreshToken"] as? String) ?? (json["refresh_token"] as? String) else { return nil }
        let expiresAt: Date
        if let d = json["expiresAt"] as? Date {
            expiresAt = d
        } else if let n = json["expiresAt"] as? NSNumber {
            expiresAt = Date(timeIntervalSinceReferenceDate: n.doubleValue)
        } else if let s = json["expiresAt"] as? String, let t = Double(s) {
            expiresAt = Date(timeIntervalSinceReferenceDate: t)
        } else if let s = json["expires_at"] as? String, let t = Double(s) {
            expiresAt = Date(timeIntervalSince1970: t)
        } else {
            expiresAt = Date().addingTimeInterval(3600)
        }
        let restored = Token(accessToken: access, refreshToken: refresh, expiresAt: expiresAt)
        if let encoded = try? JSONEncoder().encode(restored) {
            defaults.set(encoded, forKey: Keys.token)
        }
        return restored
    }

    /// 并发刷新保护：Trakt 的 refresh_token 单次使用，多个页面同时刷新会让旧 refresh_token 失效导致掉登录
    private var refreshTask: Task<String, Error>?
    private var isRestoring = false

    var clientID: String {
        get { defaults.string(forKey: Keys.clientID) ?? "" }
        set { defaults.set(newValue, forKey: Keys.clientID) }
    }

    /// 实际使用的 Client ID：优先用用户在设置页填写的，其次用内置的
    var effectiveClientID: String {
        let saved = clientID.trimmingCharacters(in: .whitespacesAndNewlines)
        return saved.isEmpty ? Self.bundledClientID : saved
    }

    var clientSecret: String {
        get { defaults.string(forKey: Keys.clientSecret) ?? "" }
        set { defaults.set(newValue, forKey: Keys.clientSecret) }
    }

    /// Trakt 新应用只有 Client ID，无需 Client Secret；设备流也不需要 Redirect URI
    var hasCredentials: Bool {
        !effectiveClientID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// 自动打开带 user_code 的 Trakt 授权页，用户在网页完成登录与授权即可
    func authorizationPageURL(for device: DeviceCode) -> URL? {
        guard var c = URLComponents(string: device.verificationURL) else { return nil }
        let existing = c.queryItems ?? []
        if !existing.contains(where: { $0.name == "user_code" }) {
            c.queryItems = existing + [URLQueryItem(name: "user_code", value: device.userCode)]
        }
        return c.url
    }

    private init() {
        // 清理旧版本可能残留的无效自定义 Client ID，避免覆盖内置应用
        defaults.removeObject(forKey: Keys.legacyClientID)
        if let saved = Self.loadToken(from: defaults) {
            token = saved
            // Swift 在 init 中给存储属性赋值不会触发 didSet，必须显式恢复连接状态
            isConnected = true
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
        if let data = defaults.data(forKey: Keys.watchlist),
           let saved = try? JSONDecoder().decode([RexTraktWatchlistShow].self, from: data) {
            watchlist = saved
        }
        lastSyncedAt = defaults.object(forKey: Keys.lastSynced) as? Date
    }

    // MARK: - 凭据与连接

    func disconnect() {
        token = nil
        username = nil
        entries = []
        watching = []
        watchlist = []
        lastSyncedAt = nil
        lastError = nil
        defaults.removeObject(forKey: Keys.username)
        defaults.removeObject(forKey: Keys.entries)
        defaults.removeObject(forKey: Keys.watching)
        defaults.removeObject(forKey: Keys.watchlist)
        defaults.removeObject(forKey: Keys.lastSynced)
    }

    /// 冷启动 / 回到前台时恢复授权：access token 快过期先续期，过期数据再按需同步
    func restoreOnLaunch() async {
        guard isConnected, !isRestoring else { return }
        isRestoring = true
        defer { isRestoring = false }
        do {
            _ = try await ensureValidToken()
        } catch {
            lastError = error.localizedDescription
            return
        }
        if let last = lastSyncedAt, Date().timeIntervalSince(last) < 600, !entries.isEmpty { return }
        await refreshAll()
    }

    /// 第一步：申请设备码，自动打开授权页让用户在网页完成登录与授权
    func requestDeviceCode() async throws -> DeviceCode {
        guard hasCredentials else { throw TraktError.missingCredentials }
        func request() async throws -> (Data, Int) {
            let body: [String: Any] = ["client_id": effectiveClientID]
            let (data, response) = try await send(method: "POST", path: "/oauth/device/code", body: body, auth: false, host: authBaseURL)
            return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
        }
        var (data, status) = try await request()
        // 若自定义凭据失效，自动清除并回退到内置应用重试一次
        if status == 401 && errorMessage(data).lowercased().contains("client not found"),
           !clientID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            clientID = ""
            clientSecret = ""
            (data, status) = try await request()
        }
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
        var body: [String: Any] = [
            "code": device.deviceCode,
            "client_id": effectiveClientID
        ]
        if !clientSecret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            body["client_secret"] = clientSecret
        }
        var interval = max(1, device.interval)
        while Date() < deadline {
            try await Task.sleep(nanoseconds: UInt64(interval) * 1_000_000_000)
            let (data, response) = try await send(method: "POST", path: "/oauth/device/token", body: body, auth: false, host: authBaseURL)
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
            let err = ((try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String)?.lowercased() ?? ""
            // 400 / 428：还没授权，继续等；429：请求太快，放慢一点
            if status == 400 || status == 428 || err == "pending" || err == "slow_down" {
                if status == 429 || err == "slow_down" { interval = min(interval + 2, 15) }
                continue
            }
            if status == 409 || status == 418 || err == "denied" || err == "access_denied" { throw TraktError.rejected }
            if status == 410 || err == "expired" { throw TraktError.expired }
            throw TraktError.http(status, errorMessage(data))
        }
        throw TraktError.expired
    }

    private func ensureValidToken() async throws -> String {
        guard hasCredentials else { throw TraktError.missingCredentials }
        guard let token else { throw TraktError.missingCredentials }
        if token.expiresAt.timeIntervalSinceNow > 300 { return token.accessToken }
        // 已有刷新在跑时复用同一个任务，避免多页面并发刷新把轮换后的 refresh_token 冲掉
        if let refreshTask { return try await refreshTask.value }
        let task = Task<String, Error> {
            guard let current = self.token else { throw TraktError.missingCredentials }
            func refresh(clientID: String, clientSecret: String) async throws -> (Data, URLResponse) {
                var body: [String: Any] = [
                    "refresh_token": current.refreshToken,
                    "client_id": clientID,
                    "grant_type": "refresh_token"
                ]
                if !clientSecret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    body["client_secret"] = clientSecret
                }
                return try await self.send(
                    method: "POST", path: "/oauth/token", body: body, auth: false, host: self.authBaseURL
                )
            }
            var (data, response) = try await refresh(
                clientID: self.effectiveClientID, clientSecret: self.clientSecret
            )
            var status = (response as? HTTPURLResponse)?.statusCode ?? 0
            var msg = self.errorMessage(data)
            // 自定义 Client ID 与授权时不匹配时，回退内置应用重试一次，避免误登出
            if (status == 400 || status == 401),
               msg.lowercased().contains("invalid_client"),
               !self.clientID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                self.clientID = ""
                self.clientSecret = ""
                (data, response) = try await refresh(
                    clientID: self.effectiveClientID, clientSecret: self.clientSecret
                )
                status = (response as? HTTPURLResponse)?.statusCode ?? 0
                msg = self.errorMessage(data)
            }
            guard status == 200,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let access = json["access_token"] as? String else {
                // 只有明确授权无效才登出；网络超时、429、5xx 等临时失败保留凭据，回到前台后可自动重试
                let lower = msg.lowercased()
                if status == 400 || status == 401,
                   lower.contains("invalid_grant") || lower.contains("invalid_client") {
                    self.disconnect()
                    self.lastError = "Trakt 授权已失效，请重新登录连接一次"
                }
                throw TraktError.http(status, msg)
            }
            let refresh = json["refresh_token"] as? String ?? current.refreshToken
            let expires = (json["expires_in"] as? Int) ?? 7776000
            let updated = Token(
                accessToken: access,
                refreshToken: refresh,
                expiresAt: Date().addingTimeInterval(TimeInterval(expires))
            )
            self.token = updated
            return updated.accessToken
        }
        refreshTask = task
        // 并发等待路径在上方提前 return，不会执行到这里的 defer，因此只会由发起者清理
        defer { refreshTask = nil }
        return try await task.value
    }

    // MARK: - 数据拉取

    func refreshAll() async {
        guard isConnected else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let access = try await ensureValidToken()
            let name = await fetchUsername(access: access)
            // 覆盖「我的」页周日起始与「追剧日历」周一起始两种周视图，并预拉下周
            let cal = try await fetchCalendarSpan(access: access)
            username = name
            defaults.set(name, forKey: Keys.username)
            entries = cal
            lastSyncedAt = Date()
            defaults.set(lastSyncedAt, forKey: Keys.lastSynced)
            if let data = try? JSONEncoder().encode(cal) { defaults.set(data, forKey: Keys.entries) }
            // 在追列表单独容错，失败不影响排播日历
            var watchingShows: [RexTraktWatchingShow] = []
            do {
                let shows = try await fetchWatching(access: access)
                watchingShows = shows
                watching = shows
                if let data = try? JSONEncoder().encode(shows) { defaults.set(data, forKey: Keys.watching) }
            } catch {
                print("[Trakt] up_next sync failed: \(error)")
            }
            // 双向对齐：把 Trakt 排播、watchlist 原名与 TMDB ID 回填到「加入追剧日历」的影片
            let list = await fetchWatchlistShows()
            watchlist = list
            if let data = try? JSONEncoder().encode(list) { defaults.set(data, forKey: Keys.watchlist) }
            RexCalendarReminderStore.shared.applyTraktSync(entries: cal, watching: watchingShows, watchlist: list, connected: true)
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
    }

    /// 加入 / 移出影片后轻量刷新：回读 watchlist 原名与最新排播，立即回填到日历
    func refreshWatchlistAndCalendar() async {
        guard isConnected else { return }
        guard let access = try? await ensureValidToken() else { return }
        let shows = await fetchWatchlistShows()
        let entries = try? await fetchCalendarSpan(access: access)
        watchlist = shows
        if let data = try? JSONEncoder().encode(shows) { defaults.set(data, forKey: Keys.watchlist) }
        if let entries {
            self.entries = entries
            if let data = try? JSONEncoder().encode(entries) { defaults.set(data, forKey: Keys.entries) }
            lastSyncedAt = Date()
            defaults.set(lastSyncedAt, forKey: Keys.lastSynced)
        }
        RexCalendarReminderStore.shared.applyTraktSync(
            entries: self.entries,
            watching: self.watching,
            watchlist: shows,
            connected: true
        )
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

    // MARK: - 追剧日历双向同步（Trakt Watchlist）

    /// 把本地「加入追剧日历」的影片写入 Trakt Watchlist。
    /// 先用 Trakt Search 解析出真实剧集 ID，再按 ID 写入，避免中文片名 /「动漫」等后缀导致匹配不到
    @discardableResult
    func syncWatchlistAdd(title: String, originalTitle: String = "", year: Int = 0, tmdbID: Int = 0) async -> Bool {
        if let show = await resolveShow(title: title, year: year, tmdbID: tmdbID),
           await postWatchlistByID(path: "/sync/watchlist", traktID: show.traktID ?? 0) {
            return true
        }
        if !originalTitle.isEmpty, originalTitle != title,
           let show = await resolveShow(title: originalTitle, year: year, tmdbID: tmdbID),
           await postWatchlistByID(path: "/sync/watchlist", traktID: show.traktID ?? 0) {
            return true
        }
        return await postWatchlist(path: "/sync/watchlist", title: title, year: year, tmdbID: tmdbID)
    }

    /// 从 Trakt Watchlist 移出，同样先解析真实 ID
    @discardableResult
    func syncWatchlistRemove(title: String, year: Int = 0, tmdbID: Int = 0) async -> Bool {
        if let show = await resolveShow(title: title, year: year, tmdbID: tmdbID),
           await postWatchlistByID(path: "/sync/watchlist/remove", traktID: show.traktID ?? 0) {
            return true
        }
        return await postWatchlist(path: "/sync/watchlist/remove", title: title, year: year, tmdbID: tmdbID)
    }

    /// 手动搜索 Trakt 剧集：自动匹配不准时由用户自己挑选并绑定
    func searchShows(query: String) async -> [RexTraktWatchlistShow] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isConnected, !trimmed.isEmpty, let access = try? await ensureValidToken(),
              let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else { return [] }
        let path = "/search?query=\(encoded)&type=show&extended=full&limit=20"
        guard let (data, response) = try? await send(method: "GET", path: path, body: nil, auth: true, access: access),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let list = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
        return list.compactMap { watchlistShow(from: $0["show"] as? [String: Any] ?? [:], fallbackTitle: trimmed) }
    }

    /// 按 Trakt 真实剧集 ID 写入 Watchlist（手动搜索绑定用）
    @discardableResult
    func syncWatchlistAddByID(traktID: Int) async -> Bool {
        await postWatchlistByID(path: "/sync/watchlist", traktID: traktID)
    }

    /// 用 Trakt 搜索把任意片名（含中文、带「动漫 / 动画 / 年番」后缀）解析成 Trakt 上的真实剧集
    private func resolveShow(title: String, year: Int, tmdbID: Int) async -> RexTraktWatchlistShow? {
        guard isConnected, let access = try? await ensureValidToken() else { return nil }
        if tmdbID > 0,
           let (data, response) = try? await send(
               method: "GET", path: "/search/tmdb/\(tmdbID)?type=show", body: nil, auth: true, access: access
           ),
           (response as? HTTPURLResponse)?.statusCode == 200,
           let list = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
           let show = list.first?["show"] as? [String: Any] {
            return watchlistShow(from: show, fallbackTitle: title)
        }
        for query in searchQueries(for: title) {
            guard let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else { continue }
            let path = "/search?query=\(encoded)&type=show&extended=full&limit=10"
            guard let (data, response) = try? await send(method: "GET", path: path, body: nil, auth: true, access: access),
                  (response as? HTTPURLResponse)?.statusCode == 200,
                  let list = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { continue }
            let candidates = list.compactMap { $0["show"] as? [String: Any] }
            guard !candidates.isEmpty else { continue }
            let best = (year > 0 ? candidates.first { abs(($0["year"] as? Int ?? 0) - year) <= 2 } : nil) ?? candidates[0]
            if let parsed = watchlistShow(from: best, fallbackTitle: title) { return parsed }
        }
        return nil
    }

    private func searchQueries(for title: String) -> [String] {
        var out: [String] = []
        func add(_ raw: String) {
            let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty && !out.contains(t) { out.append(t) }
        }
        add(title)
        let cleaned = title.replacingOccurrences(of: "[\\(\\[]\\s*\\d{4}\\s*[\\)\\]]", with: "", options: .regularExpression)
        add(cleaned)
        for suffix in ["动漫", "动画", "年番", "剧场版", "番外", "特别篇", "第一季"] {
            if cleaned.hasSuffix(suffix) {
                add(String(cleaned.dropLast(suffix.count)))
            }
        }
        return out
    }

    private func watchlistShow(from show: [String: Any], fallbackTitle: String) -> RexTraktWatchlistShow? {
        guard let ids = show["ids"] as? [String: Any], let traktID = ids["trakt"] as? Int else { return nil }
        return RexTraktWatchlistShow(
            id: "\(traktID)",
            title: (show["title"] as? String) ?? fallbackTitle,
            year: show["year"] as? Int,
            tmdbID: ids["tmdb"] as? Int,
            traktID: traktID
        )
    }

    private func postWatchlistByID(path: String, traktID: Int) async -> Bool {
        guard isConnected, let access = try? await ensureValidToken() else { return false }
        do {
            let (data, response) = try await send(
                method: "POST", path: path,
                body: ["shows": [["ids": ["trakt": traktID]]]],
                auth: true, access: access
            )
            return watchlistResponseOK(path: path, data: data, response: response)
        } catch {
            print("[Trakt] watchlist id sync failed: \(error)")
            return false
        }
    }

    private func postWatchlist(path: String, title: String, year: Int, tmdbID: Int) async -> Bool {
        guard isConnected, let access = try? await ensureValidToken() else { return false }
        var show: [String: Any] = [:]
        if tmdbID > 0 { show["ids"] = ["tmdb": tmdbID] }
        if !title.isEmpty {
            show["title"] = title
            if year > 0 { show["year"] = year }
        }
        guard !show.isEmpty else { return false }
        do {
            let (data, response) = try await send(method: "POST", path: path, body: ["shows": [show]], auth: true, access: access)
            return watchlistResponseOK(path: path, data: data, response: response)
        } catch {
            print("[Trakt] watchlist sync failed: \(error)")
            return false
        }
    }

    /// Trakt 对已存在的条目返回 existing 而非 added，两者任一非空都算同步成功
    private func watchlistResponseOK(path: String, data: Data, response: URLResponse) -> Bool {
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { return false }
        if path != "/sync/watchlist" { return true }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return false }
        let added = (json["added"] as? [String: Any])?["shows"] as? [[String: Any]] ?? []
        let existing = (json["existing"] as? [String: Any])?["shows"] as? [[String: Any]] ?? []
        return !added.isEmpty || !existing.isEmpty
    }

    /// 拉取 Trakt Watchlist 的完整剧集信息（原名、年份、TMDB ID），用于把任意本地影片自动对齐到 Trakt
    @discardableResult
    func fetchWatchlistShows() async -> [RexTraktWatchlistShow] {
        guard isConnected, let access = try? await ensureValidToken() else { return [] }
        guard let (data, response) = try? await send(method: "GET", path: "/sync/watchlist?extended=full", body: nil, auth: true, access: access),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let list = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
        var out: [RexTraktWatchlistShow] = []
        for item in list {
            guard let show = item["show"] as? [String: Any],
                  let title = show["title"] as? String else { continue }
            let ids = show["ids"] as? [String: Any]
            let traktID = ids?["trakt"] as? Int
            out.append(RexTraktWatchlistShow(
                id: "\(traktID ?? hash(title))",
                title: title,
                year: show["year"] as? Int,
                tmdbID: ids?["tmdb"] as? Int,
                traktID: traktID
            ))
        }
        return out
    }

    // MARK: - 私有请求

    private func fetchUsername(access: String) async -> String? {
        guard let (data, response) = try? await send(method: "GET", path: "/users/settings", body: nil, auth: true, access: access),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let user = json["user"] as? [String: Any] else { return nil }
        return (user["username"] as? String) ?? (user["login"] as? String) ?? (json["username"] as? String)
    }

    /// 一次同步覆盖本周日起的 7 天，以及下周一起的 7 天（兼容非 VIP 单次 7 天上限）
    private func fetchCalendarSpan(access: String) async throws -> [RexTraktCalendarEntry] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let sunday = cal.date(byAdding: .day, value: -(cal.component(.weekday, from: today) - 1), to: today) ?? today
        let first = try await fetchCalendar(access: access, startDate: sunday, days: 7)
        let nextMonday = cal.date(byAdding: .day, value: 8, to: sunday) ?? sunday
        let second = (try? await fetchCalendar(access: access, startDate: nextMonday, days: 7)) ?? []
        var seen = Set<String>()
        return (first + second).filter { seen.insert($0.id).inserted }.sorted { $0.airDate < $1.airDate }
    }

    private func fetchCalendar(access: String, startDate: Date? = nil, days: Int = 7) async throws -> [RexTraktCalendarEntry] {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let daysFromSunday = cal.component(.weekday, from: today) - 1
        let sunday = cal.date(byAdding: .day, value: -daysFromSunday, to: today) ?? today
        let start = startDate ?? sunday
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

    /// Trakt 2026 已下线 /users/{id}/progress/watching，改用 /sync/progress/up_next
    private func fetchWatching(access: String) async throws -> [RexTraktWatchingShow] {
        let (data, response) = try await send(method: "GET", path: "/sync/progress/up_next?extended=full&page=1&limit=50", body: nil, auth: true, access: access)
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
            let p = item["progress"] as? [String: Any]
            let airedCount = (p?["aired"] as? NSNumber)?.doubleValue ?? 0
            let completedCount = (p?["completed"] as? NSNumber)?.doubleValue ?? 0
            let pct = airedCount > 0 ? min(100, completedCount / airedCount * 100) : 0
            let next = (p?["next_episode"] as? [String: Any]) ?? (item["next_episode"] as? [String: Any])
            let aired = next?["first_aired"] as? String
            out.append(RexTraktWatchingShow(
                id: "\(ids?["trakt"] as? Int ?? hash(title))",
                title: title,
                year: show["year"] as? Int,
                progress: pct,
                nextEpisodeTitle: next?["title"] as? String ?? "",
                nextSeason: next?["season"] as? Int,
                nextNumber: next?["number"] as? Int,
                nextAirDate: aired.flatMap { iso.date(from: $0) ?? ISO8601DateFormatter().date(from: $0) },
                tmdbID: ids?["tmdb"] as? Int
            ))
        }
        return out
    }

    private func send(method: String, path: String, body: [String: Any]?, auth: Bool, access: String? = nil, host: String? = nil) async throws -> (Data, URLResponse) {
        guard let url = URL(string: (host ?? baseURL) + path) else { throw TraktError.invalidResponse }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = 20
        req.setValue("2", forHTTPHeaderField: "trakt-api-version")
        req.setValue(effectiveClientID, forHTTPHeaderField: "trakt-api-key")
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

// MARK: - Trakt 与本地目录的适配

/// 把 Trakt 的英文剧名 / TMDB ID 对齐到本地目录，避免同一部剧出现中英文两条、英文名被截断、没有海报
enum RexTraktLocalMatch {
    /// 已知英文译名 → 本地标题（仅覆盖本地目录里确实存在的剧，避免误匹配）
    private static let alias: [String: String] = [
        "a record of a mortal's journey to immortality": "凡人修仙传",
        "a record of a mortal's journey of immortality": "凡人修仙传",
        "battle through the heavens": "斗破苍穹",
        "battle through the heavens annual": "斗破苍穹年番",
        "joy of life": "庆余年",
        "frieren: beyond journey's end": "葬送的芙莉莲",
        "frieren beyond journey's end": "葬送的芙莉莲",
        "the untamed": "陈情令",
        "the knocking on the door": "叩问仙道",
        "renegade immortal": "仙逆",
        "shrouding the heavens": "遮天",
        "perfect world": "完美世界",
        "soul land": "斗罗大陆",
        "douluo dalu": "斗罗大陆"
    ]

    static func normalize(_ s: String) -> String {
        let lower = s.lowercased()
        let allowed = lower.unicodeScalars.filter { c in
            (c.value >= 48 && c.value <= 57) || (c.value >= 97 && c.value <= 122) || c.value >= 0x4E00
        }
        return String(String.UnicodeScalarView(allowed))
    }

    static func item(for title: String, tmdbID: Int? = nil) -> MediaItem? {
        if let tmdbID, tmdbID > 0,
           let hit = RexCatalog.all.first(where: { $0.tmdbID == tmdbID }) {
            return hit
        }
        let cleaned = title.replacingOccurrences(of: "[\\(\\[]\\s*\\d{4}\\s*[\\)\\]]", with: "", options: .regularExpression)
        let key = normalize(cleaned)
        guard !key.isEmpty else { return nil }
        let wanted = alias.first(where: { normalize($0.key) == key })?.value ?? key
        return RexCatalog.all.first {
            normalize($0.title) == wanted || normalize($0.originalTitle) == wanted
        }
    }

    /// 去掉剧名里的年份后缀，便于中英文标题比对
    static func clean(_ title: String) -> String {
        title.replacingOccurrences(of: "[\\(\\[]\\s*\\d{4}\\s*[\\)\\]]", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 本地化 Trakt 剧名：内置目录 → 用户已加入影片的中文名 → 已知别名表
    static func localizedTitle(for title: String, tmdbID: Int? = nil) -> String {
        if let item = item(for: title, tmdbID: tmdbID) { return item.title }
        let key = normalize(clean(title))
        if let saved = RexCalendarReminderStore.shared.savedItems.first(where: { s in
            (tmdbID != nil && tmdbID! > 0 && s.tmdbID == tmdbID!) ||
            (!s.traktTitle.isEmpty && normalize(clean(s.traktTitle)) == key)
        }), !saved.title.isEmpty { return saved.title }
        return alias.first(where: { normalize($0.key) == key })?.value ?? title
    }

    static func displayTitle(for title: String, tmdbID: Int? = nil) -> String {
        localizedTitle(for: title, tmdbID: tmdbID)
    }

    static func poster(for title: String, tmdbID: Int? = nil) -> String? {
        if let item = item(for: title, tmdbID: tmdbID) { return item.poster }
        let key = normalize(clean(title))
        return RexCalendarReminderStore.shared.savedItems.first { s in
            (tmdbID != nil && tmdbID! > 0 && s.tmdbID == tmdbID!) ||
            (!s.traktTitle.isEmpty && normalize(clean(s.traktTitle)) == key)
        }?.poster
    }

    /// 通用「是否同一部剧」：TMDB ID > Trakt 原名 > 已加入映射 > 内置目录中英文 > 规范化标题
    static func isSameShow(_ lhs: String, _ rhs: String, tmdbL: Int = 0, tmdbR: Int = 0) -> Bool {
        if tmdbL > 0 && tmdbR > 0 && tmdbL == tmdbR { return true }
        let a = normalize(clean(lhs))
        let b = normalize(clean(rhs))
        if !a.isEmpty && a == b { return true }
        if tmdbL > 0 && tmdbR > 0 && tmdbL != tmdbR { return false }
        if alias[lhs.lowercased()] == rhs || alias[rhs.lowercased()] == lhs { return true }
        if !a.isEmpty && normalize(clean(displayTitle(for: lhs, tmdbID: tmdbL > 0 ? tmdbL : nil))) == b { return true }
        if !b.isEmpty && normalize(clean(displayTitle(for: rhs, tmdbID: tmdbR > 0 ? tmdbR : nil))) == a { return true }
        // 内置目录自带 originalTitle 的中英对照
        for c in RexCatalog.all {
            let cn = normalize(clean(c.title))
            let en = normalize(clean(c.originalTitle))
            if (cn == a && en == b) || (en == a && cn == b) { return true }
        }
        return false
    }

    /// 一条 Trakt 排播对应哪部「已加入追剧日历」的影片
    static func savedItem(for entry: RexTraktCalendarEntry, in savedItems: [RexCalendarSavedItem]) -> RexCalendarSavedItem? {
        savedItems.first { s in
            (s.tmdbID > 0 && entry.tmdbID == s.tmdbID) ||
            (!s.traktTitle.isEmpty && isSameShow(entry.showTitle, s.traktTitle, tmdbL: entry.tmdbID ?? 0, tmdbR: s.tmdbID))
        } ?? savedItems.first { s in
            isSameShow(entry.showTitle, s.title, tmdbL: entry.tmdbID ?? 0, tmdbR: s.tmdbID)
        }
    }
}

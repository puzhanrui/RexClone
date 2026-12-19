import Foundation

// MARK: - 猫源设置数据模型
//
// 猫源 bundle 的配置中心原本跑在内嵌网页里（/website），这里用原生界面承载：
// - 网盘账号与 Cookie（夸克 / UC / 百度 / 115 / 阿里 ...）
// - 站源设置（启用开关、域名、Cookie、账号密码）
// - 综合设置（播放选项、直播 DIY、网盘排序、Emby 服务器、配置备份）
// 配置按猫源分别保存在 Application Support/RexCatConfig/<key>.json，只存在本机。

struct CatSourceCredentialField: Identifiable, Hashable {
    let key: String
    let label: String
    let placeholder: String
    var multiline: Bool = false
    var secret: Bool = false

    var id: String { key }
}

struct CatSourceProviderSpec: Identifiable, Hashable {
    let id: String
    let title: String
    let symbol: String
    let tintHex: UInt32
    let fields: [CatSourceCredentialField]
    let hint: String

    private static let cookieField = CatSourceCredentialField(
        key: "cookie",
        label: "Cookie",
        placeholder: "粘贴 Cookie，例如 key=value; key2=value2",
        multiline: true
    )

    private static let accountField = CatSourceCredentialField(
        key: "account",
        label: "账号",
        placeholder: "请输入账号"
    )

    private static let passwordField = CatSourceCredentialField(
        key: "password",
        label: "密码",
        placeholder: "请输入密码",
        secret: true
    )

    static let all: [CatSourceProviderSpec] = [
        CatSourceProviderSpec(
            id: "quark", title: "夸克网盘", symbol: "cloud.fill", tintHex: 0x4E9BF0,
            fields: [cookieField],
            hint: "在夸克 App 或猫源配置中心扫码登录后，把 Cookie 粘贴到这里保存。"
        ),
        CatSourceProviderSpec(
            id: "baidu", title: "百度网盘", symbol: "cloud.fill", tintHex: 0x3A7BF0,
            fields: [cookieField],
            hint: "在百度网盘网页版登录后，从请求头里复制 Cookie 粘贴保存。"
        ),
        CatSourceProviderSpec(
            id: "uc", title: "UC 网盘", symbol: "cloud.fill", tintHex: 0xF59A2E,
            fields: [
                cookieField,
                CatSourceCredentialField(key: "token", label: "TV Token", placeholder: "选填，UC TV 端 Token"),
                CatSourceCredentialField(key: "refreshtoken", label: "TV Refresh Token", placeholder: "选填，TV Token 刷新凭据")
            ],
            hint: "Cookie 用于网页端接口；TV Token / Refresh Token 用于 TV 端接口，可只填其中一项。"
        ),
        CatSourceProviderSpec(
            id: "thunder", title: "迅雷网盘", symbol: "bolt.fill", tintHex: 0x2F8BF5,
            fields: [
                CatSourceCredentialField(
                    key: "config",
                    label: "thunderCfg",
                    placeholder: "粘贴迅雷配置 JSON（thunderCfg）",
                    multiline: true
                )
            ],
            hint: "在猫源配置中心通过手机号验证码登录迅雷后，把生成的 thunderCfg 粘贴到这里。"
        ),
        CatSourceProviderSpec(
            id: "pan123", title: "123 网盘", symbol: "externaldrive.fill", tintHex: 0x2C9DF5,
            fields: [accountField, passwordField],
            hint: "填写 123 网盘账号与密码，用于转存和播放分享链接。"
        ),
        CatSourceProviderSpec(
            id: "pan115", title: "115 网盘", symbol: "externaldrive.fill", tintHex: 0x3BA66B,
            fields: [cookieField],
            hint: "在 115 网页版登录后复制 Cookie 粘贴保存。"
        ),
        CatSourceProviderSpec(
            id: "guangya", title: "光鸭网盘", symbol: "cloud.fill", tintHex: 0x6C8DE8,
            fields: [
                CatSourceCredentialField(
                    key: "token",
                    label: "Token",
                    placeholder: "粘贴光鸭 Token JSON",
                    multiline: true
                )
            ],
            hint: "光鸭网盘登录后生成的 Token JSON，用于读取分享与播放。"
        ),
        CatSourceProviderSpec(
            id: "pan189", title: "天翼网盘", symbol: "cloud.fill", tintHex: 0x4E9BF0,
            fields: [cookieField, accountField, passwordField],
            hint: "可只填 Cookie，或填写天翼账号密码用于自动登录。"
        ),
        CatSourceProviderSpec(
            id: "new139", title: "移动云盘", symbol: "cloud.fill", tintHex: 0x3BA66B,
            fields: [
                CatSourceCredentialField(key: "account", label: "手机号", placeholder: "移动手机号"),
                CatSourceCredentialField(
                    key: "session",
                    label: "登录会话",
                    placeholder: "粘贴登录会话 JSON（session）",
                    multiline: true
                )
            ],
            hint: "移动云盘使用手机号验证码登录，这里可填写手机号和登录会话。"
        ),
        CatSourceProviderSpec(
            id: "ali", title: "阿里云盘", symbol: "cloud.fill", tintHex: 0x4E6BF0,
            fields: [
                CatSourceCredentialField(
                    key: "token",
                    label: "Token",
                    placeholder: "粘贴阿里云盘 refresh_token / Token",
                    multiline: true
                )
            ],
            hint: "阿里云盘扫码登录后生成的 Token，用于转存与播放。"
        ),
        CatSourceProviderSpec(
            id: "bili", title: "Bili Cookie", symbol: "play.tv.fill", tintHex: 0xFB7299,
            fields: [cookieField],
            hint: "Bili 与 BiliYs 站源共用这个 Cookie。"
        ),
        CatSourceProviderSpec(
            id: "pan123ziyuan", title: "123分享社区", symbol: "square.grid.2x2.fill", tintHex: 0xE8875A,
            fields: [cookieField],
            hint: "123 分享社区（pan1.me）的 Cookie。"
        ),
        CatSourceProviderSpec(
            id: "woniu4k", title: "蜗牛影视", symbol: "tortoise.fill", tintHex: 0x8B6CF5,
            fields: [cookieField, accountField, passwordField],
            hint: "蜗牛影视验证码登录后保存的 Cookie，用于查看完整网盘链接。"
        )
    ]

    private static let aliases: [String: String] = [
        "xunlei": "thunder",
        "tianyi": "pan189",
        "yidong": "new139",
        "guangyapan": "guangya",
        "123": "pan123",
        "115": "pan115",
        "alipan": "ali",
        "aliyun": "ali"
    ]

    static func normalizeID(_ raw: String) -> String {
        let lower = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return aliases[lower] ?? lower
    }

    static func spec(for rawID: String, fallbackTitle: String? = nil) -> CatSourceProviderSpec {
        let id = normalizeID(rawID)
        if let found = all.first(where: { $0.id == id }) { return found }
        let title = (fallbackTitle?.isEmpty == false ? fallbackTitle! : rawID)
        return CatSourceProviderSpec(
            id: id, title: title, symbol: "cloud.fill", tintHex: 0x4E9BF0,
            fields: [cookieField],
            hint: "粘贴该网盘的 Cookie 或登录凭据。"
        )
    }
}

struct CatSourceEmbyServer: Codable, Equatable, Identifiable {
    var id: String = UUID().uuidString
    var name: String = ""
    var host: String = ""
    var username: String = ""
    var password: String = ""
}

/// TG 类站点的频道条目（源自带配置：名称 + 频道 ID）
struct CatSourceChannel: Codable, Equatable, Identifiable {
    var key: String = UUID().uuidString
    var channelID: String = ""
    var name: String = ""

    var id: String { key }

    enum CodingKeys: String, CodingKey {
        case key
        case channelID = "id"
        case name
    }

    init(channelID: String = "", name: String = "", key: String = UUID().uuidString) {
        self.key = key
        self.channelID = channelID
        self.name = name
    }
}

/// 直播点播 / 115 分享等列表条目
struct CatSourceSourceItem: Codable, Equatable, Identifiable {
    var id: String = UUID().uuidString
    var name: String = ""
    var url: String = ""
    var category: String = ""

    init(id: String = UUID().uuidString, name: String = "", url: String = "", category: String = "") {
        self.id = id
        self.name = name
        self.url = url
        self.category = category
    }
}

/// 自定义网页入口（豆儿 baseset 的 webPages，例如 Apple Music）
struct CatSourceWebPage: Codable, Equatable, Identifiable {
    var id: String = UUID().uuidString
    var name: String = ""
    var url: String = ""

    init(id: String = UUID().uuidString, name: String = "", url: String = "") {
        self.id = id
        self.name = name
        self.url = url
    }
}

/// 弹幕服务 API 条目（弹幕设置里的 urls：address + 别名）
struct CatSourceDanmuAPI: Codable, Equatable, Identifiable {
    var id: String = UUID().uuidString
    var address: String = ""
    var name: String = ""

    init(id: String = UUID().uuidString, address: String = "", name: String = "") {
        self.id = id
        self.address = address
        self.name = name
    }
}

struct CatSourceSiteSetting: Codable, Equatable {
    var enabled: Bool = true
    var searchable: Bool = true
    var quickSearch: Bool = true
    var cookie: String = ""
    var url: String = ""
    var username: String = ""
    var password: String = ""
    // TG 类站点（tgsou / tgchannel / tgfilebot）源自带配置
    var channels: [CatSourceChannel] = []
    var count: String = ""
    var showPic: Bool = false
    // 直播点播 / 分享资源列表
    var sources: [CatSourceSourceItem] = []

    init() {}

    enum CodingKeys: String, CodingKey {
        case enabled, searchable, quickSearch, cookie, url, username, password
        case channels, count, showPic, sources
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = (try? c.decodeIfPresent(Bool.self, forKey: .enabled)) ?? true
        searchable = (try? c.decodeIfPresent(Bool.self, forKey: .searchable)) ?? true
        quickSearch = (try? c.decodeIfPresent(Bool.self, forKey: .quickSearch)) ?? true
        cookie = (try? c.decodeIfPresent(String.self, forKey: .cookie)) ?? ""
        url = (try? c.decodeIfPresent(String.self, forKey: .url)) ?? ""
        username = (try? c.decodeIfPresent(String.self, forKey: .username)) ?? ""
        password = (try? c.decodeIfPresent(String.self, forKey: .password)) ?? ""
        channels = (try? c.decodeIfPresent([CatSourceChannel].self, forKey: .channels)) ?? []
        count = (try? c.decodeIfPresent(String.self, forKey: .count)) ?? ""
        showPic = (try? c.decodeIfPresent(Bool.self, forKey: .showPic)) ?? false
        sources = (try? c.decodeIfPresent([CatSourceSourceItem].self, forKey: .sources)) ?? []
    }

    var hasContent: Bool {
        !cookie.isEmpty || !url.isEmpty || !username.isEmpty || !password.isEmpty
            || !channels.isEmpty || !count.isEmpty || !sources.isEmpty
    }
}

struct CatSourceCustomSite: Codable, Equatable, Identifiable {
    var id: String = UUID().uuidString
    var name: String = ""
    var url: String = ""
}

struct CatSourceOptions: Codable, Equatable {
    var showTranscode: Bool = true
    var autoDanmaku: Bool = true
    var proxyMode: String = "legacy"
    var liveToVodURL: String = ""
    var panPriority: [String] = []
    // 通用配置：登录 / 设置 / 同步 / 备份
    var panFreeLogin: Bool = false
    var danmuDebug: Bool = false
    var danmuAPI: String = ""
    var subAccount: String = ""
    var subPassword: String = ""
    var panelPasswordEnabled: Bool = false
    var panelPassword: String = ""
    var webdavURL: String = ""
    var webdavUser: String = ""
    var webdavPassword: String = ""
    var webdavDir: String = "/wexfnw"
    // 豆儿 baseset 的自定义网页入口（通用配置 / 弹幕服务为内置，其余在这里）
    var webPages: [CatSourceWebPage] = []
    // 是否已把猫源自带的网页入口（如 Apple Music）写入本地配置
    var webPagesSeeded: Bool = false
    // 弹幕服务：API 列表 / 自动推送 / 调试信息
    var danmuURLs: [CatSourceDanmuAPI] = []
    var danmuAutoPush: Bool = true

    init() {}

    enum CodingKeys: String, CodingKey {
        case showTranscode, autoDanmaku, proxyMode, liveToVodURL, panPriority
        case panFreeLogin, danmuDebug, danmuAPI, subAccount, subPassword
        case panelPasswordEnabled, panelPassword
        case webdavURL, webdavUser, webdavPassword, webdavDir
        case webPages, webPagesSeeded, danmuURLs, danmuAutoPush
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        showTranscode = (try? c.decodeIfPresent(Bool.self, forKey: .showTranscode)) ?? true
        autoDanmaku = (try? c.decodeIfPresent(Bool.self, forKey: .autoDanmaku)) ?? true
        proxyMode = (try? c.decodeIfPresent(String.self, forKey: .proxyMode)) ?? "legacy"
        liveToVodURL = (try? c.decodeIfPresent(String.self, forKey: .liveToVodURL)) ?? ""
        panPriority = (try? c.decodeIfPresent([String].self, forKey: .panPriority)) ?? []
        panFreeLogin = (try? c.decodeIfPresent(Bool.self, forKey: .panFreeLogin)) ?? false
        danmuDebug = (try? c.decodeIfPresent(Bool.self, forKey: .danmuDebug)) ?? false
        danmuAPI = (try? c.decodeIfPresent(String.self, forKey: .danmuAPI)) ?? ""
        subAccount = (try? c.decodeIfPresent(String.self, forKey: .subAccount)) ?? ""
        subPassword = (try? c.decodeIfPresent(String.self, forKey: .subPassword)) ?? ""
        panelPasswordEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .panelPasswordEnabled)) ?? false
        panelPassword = (try? c.decodeIfPresent(String.self, forKey: .panelPassword)) ?? ""
        webdavURL = (try? c.decodeIfPresent(String.self, forKey: .webdavURL)) ?? ""
        webdavUser = (try? c.decodeIfPresent(String.self, forKey: .webdavUser)) ?? ""
        webdavPassword = (try? c.decodeIfPresent(String.self, forKey: .webdavPassword)) ?? ""
        webdavDir = (try? c.decodeIfPresent(String.self, forKey: .webdavDir)) ?? "/wexfnw"
        webPages = (try? c.decodeIfPresent([CatSourceWebPage].self, forKey: .webPages)) ?? []
        webPagesSeeded = (try? c.decodeIfPresent(Bool.self, forKey: .webPagesSeeded)) ?? false
        danmuURLs = (try? c.decodeIfPresent([CatSourceDanmuAPI].self, forKey: .danmuURLs)) ?? []
        danmuAutoPush = (try? c.decodeIfPresent(Bool.self, forKey: .danmuAutoPush)) ?? true
    }
}

struct CatSourceConfig: Codable, Equatable {
    var credentials: [String: [String: String]] = [:]
    var sites: [String: CatSourceSiteSetting] = [:]
    var siteOrder: [String] = []
    var options: CatSourceOptions = CatSourceOptions()
    var embyServers: [CatSourceEmbyServer] = []
    var disabledProviders: [String] = []
    var customSites: [CatSourceCustomSite] = []
    var updatedAt: Date = Date()

    init() {}

    enum CodingKeys: String, CodingKey {
        case credentials, sites, siteOrder, options, embyServers, disabledProviders, customSites, updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        credentials = (try? c.decodeIfPresent([String: [String: String]].self, forKey: .credentials)) ?? [:]
        sites = (try? c.decodeIfPresent([String: CatSourceSiteSetting].self, forKey: .sites)) ?? [:]
        siteOrder = (try? c.decodeIfPresent([String].self, forKey: .siteOrder)) ?? []
        options = (try? c.decodeIfPresent(CatSourceOptions.self, forKey: .options)) ?? CatSourceOptions()
        embyServers = (try? c.decodeIfPresent([CatSourceEmbyServer].self, forKey: .embyServers)) ?? []
        disabledProviders = (try? c.decodeIfPresent([String].self, forKey: .disabledProviders)) ?? []
        customSites = (try? c.decodeIfPresent([CatSourceCustomSite].self, forKey: .customSites)) ?? []
        updatedAt = (try? c.decodeIfPresent(Date.self, forKey: .updatedAt)) ?? Date()
    }
}

// MARK: - 本地存储

extension Notification.Name {
    static let catSourceConfigDidChange = Notification.Name("RexCatSourceConfigDidChange")
}

final class CatSourceConfigStore {
    static let shared = CatSourceConfigStore()

    private let directory: URL
    private let lock = NSLock()
    private var cache: [String: CatSourceConfig] = [:]
    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }()
    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    init(directory: URL? = nil) {
        if let directory = directory {
            self.directory = directory
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            self.directory = base.appendingPathComponent("RexCatConfig", isDirectory: true)
        }
    }

    /// 用猫源 JS 地址生成稳定的配置 key（去掉账号密码与 .md5 后缀）。
    static func key(forAddress raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let scheme = s.range(of: "://") {
            let rest = s[scheme.upperBound...]
            if let at = rest.firstIndex(of: "@") {
                s = String(s[..<scheme.upperBound]) + String(rest[rest.index(after: at)...])
            }
        }
        if s.hasSuffix(".md5") { s = String(s.dropLast(4)) }
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in s.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        return String(format: "%016llx", hash)
    }

    private func fileURL(forKey key: String) -> URL {
        directory.appendingPathComponent("\(key).json")
    }

    func config(forKey key: String) -> CatSourceConfig {
        lock.lock()
        if let cached = cache[key] {
            lock.unlock()
            return cached
        }
        lock.unlock()
        let loaded = loadFromDisk(key: key)
        lock.lock()
        cache[key] = loaded
        lock.unlock()
        return loaded
    }

    private func loadFromDisk(key: String) -> CatSourceConfig {
        let url = fileURL(forKey: key)
        guard let data = try? Data(contentsOf: url),
              let decoded = try? decoder.decode(CatSourceConfig.self, from: data) else {
            return CatSourceConfig()
        }
        return decoded
    }

    private func persist(_ config: CatSourceConfig, key: String) {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            var next = config
            next.updatedAt = Date()
            let data = try encoder.encode(next)
            try data.write(to: fileURL(forKey: key), options: .atomic)
            cache[key] = next
        } catch {
            RexLog.warn(.cat, "猫源设置写入失败: \(error.localizedDescription)")
        }
        NotificationCenter.default.post(name: .catSourceConfigDidChange, object: key)
    }

    func update(forKey key: String, _ body: (inout CatSourceConfig) -> Void) {
        lock.lock()
        var current = cache[key] ?? loadFromDisk(key: key)
        body(&current)
        cache[key] = current
        lock.unlock()
        persist(current, key: key)
    }

    // MARK: 网盘凭据

    func credential(provider: String, field: String, forKey key: String) -> String {
        let id = CatSourceProviderSpec.normalizeID(provider)
        return config(forKey: key).credentials[id]?[field] ?? ""
    }

    func setCredential(provider: String, field: String, value: String, forKey key: String) {
        let id = CatSourceProviderSpec.normalizeID(provider)
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        update(forKey: key) { cfg in
            var bucket = cfg.credentials[id] ?? [:]
            if trimmed.isEmpty {
                bucket.removeValue(forKey: field)
            } else {
                bucket[field] = trimmed
            }
            if bucket.isEmpty {
                cfg.credentials.removeValue(forKey: id)
            } else {
                cfg.credentials[id] = bucket
            }
        }
        let title = CatSourceProviderSpec.spec(for: id).title
        if trimmed.isEmpty {
            RexLog.info(.cat, "猫源设置：清除 \(title) 的 \(field)")
        } else {
            RexLog.info(.cat, "猫源设置：保存 \(title) 的 \(field)（\(trimmed.count) 字符）")
        }
    }

    func clearProvider(_ provider: String, forKey key: String) {
        let id = CatSourceProviderSpec.normalizeID(provider)
        update(forKey: key) { cfg in
            cfg.credentials.removeValue(forKey: id)
        }
        RexLog.info(.cat, "猫源设置：清除 \(CatSourceProviderSpec.spec(for: id).title) 全部凭据")
    }

    func isProviderConfigured(_ provider: String, forKey key: String) -> Bool {
        let id = CatSourceProviderSpec.normalizeID(provider)
        guard let bucket = config(forKey: key).credentials[id] else { return false }
        return bucket.values.contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    // MARK: 站源设置

    func siteSetting(_ siteKey: String, forKey key: String) -> CatSourceSiteSetting {
        config(forKey: key).sites[siteKey] ?? CatSourceSiteSetting()
    }

    func setSiteSetting(_ setting: CatSourceSiteSetting, siteKey: String, forKey key: String) {
        var cleaned = setting
        cleaned.cookie = cleaned.cookie.trimmingCharacters(in: .whitespacesAndNewlines)
        cleaned.url = cleaned.url.trimmingCharacters(in: .whitespacesAndNewlines)
        cleaned.username = cleaned.username.trimmingCharacters(in: .whitespacesAndNewlines)
        cleaned.password = cleaned.password.trimmingCharacters(in: .whitespacesAndNewlines)
        update(forKey: key) { cfg in
            if cleaned == CatSourceSiteSetting() {
                cfg.sites.removeValue(forKey: siteKey)
            } else {
                cfg.sites[siteKey] = cleaned
            }
        }
        RexLog.info(.cat, "猫源设置：保存站源 \(siteKey)（启用=\(cleaned.enabled)）")
    }

    func setSiteEnabled(_ enabled: Bool, siteKey: String, forKey key: String) {
        update(forKey: key) { cfg in
            var s = cfg.sites[siteKey] ?? CatSourceSiteSetting()
            s.enabled = enabled
            cfg.sites[siteKey] = s
        }
        RexLog.info(.cat, "猫源设置：站源 \(siteKey) \(enabled ? "启用" : "停用")")
    }

    func setAllSites(_ siteKeys: [String], enabled: Bool, forKey key: String) {
        update(forKey: key) { cfg in
            for siteKey in siteKeys {
                var s = cfg.sites[siteKey] ?? CatSourceSiteSetting()
                s.enabled = enabled
                cfg.sites[siteKey] = s
            }
        }
        RexLog.info(.cat, "猫源设置：\(enabled ? "全部启用" : "全部停用") \(siteKeys.count) 个站源")
    }

    /// 按保存的顺序排列站源，未记录的新站源追加到末尾。
    func orderedSites(_ sites: [CatSourceSite], forKey key: String) -> [CatSourceSite] {
        let order = config(forKey: key).siteOrder
        guard !order.isEmpty else { return sites }
        let rank = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0) })
        let index = Dictionary(uniqueKeysWithValues: sites.enumerated().map { ($1.id, $0) })
        return sites.sorted { a, b in
            let ra = rank[a.id] ?? (order.count + (index[a.id] ?? 0))
            let rb = rank[b.id] ?? (order.count + (index[b.id] ?? 0))
            return ra < rb
        }
    }

    func saveSiteOrder(_ orderedKeys: [String], forKey key: String) {
        update(forKey: key) { cfg in
            cfg.siteOrder = orderedKeys
        }
    }

    func enabledSiteCount(_ sites: [CatSourceSite], forKey key: String) -> Int {
        let cfg = config(forKey: key)
        return sites.filter { (cfg.sites[$0.id]?.enabled ?? true) }.count
    }

    // MARK: 综合设置

    func setOptions(_ options: CatSourceOptions, forKey key: String) {
        update(forKey: key) { cfg in
            cfg.options = options
        }
    }

    func setEmbyServers(_ servers: [CatSourceEmbyServer], forKey key: String) {
        update(forKey: key) { cfg in
            cfg.embyServers = servers
        }
        RexLog.info(.cat, "猫源设置：保存 \(servers.count) 个 Emby 服务器")
    }

    func providerEnabled(_ provider: String, forKey key: String) -> Bool {
        let id = CatSourceProviderSpec.normalizeID(provider)
        return !config(forKey: key).disabledProviders.contains(id)
    }

    func setProviderEnabled(_ enabled: Bool, provider: String, forKey key: String) {
        let id = CatSourceProviderSpec.normalizeID(provider)
        update(forKey: key) { cfg in
            if enabled {
                cfg.disabledProviders.removeAll { $0 == id }
            } else if !cfg.disabledProviders.contains(id) {
                cfg.disabledProviders.append(id)
            }
        }
        RexLog.info(.cat, "猫源设置：网盘 \(id) \(enabled ? "启用" : "停用")")
    }

    func addCustomSite(name: String, url: String, cookie: String, forKey key: String) -> CatSourceCustomSite {
        let site = CatSourceCustomSite(id: "custom_\(UUID().uuidString.prefix(8))", name: name, url: url)
        update(forKey: key) { cfg in
            cfg.customSites.append(site)
            var setting = cfg.sites[site.id] ?? CatSourceSiteSetting()
            setting.url = url.trimmingCharacters(in: .whitespacesAndNewlines)
            setting.cookie = cookie.trimmingCharacters(in: .whitespacesAndNewlines)
            cfg.sites[site.id] = setting
        }
        RexLog.info(.cat, "猫源设置：添加自定义站源 \(name)")
        return site
    }

    func removeCustomSite(id: String, forKey key: String) {
        update(forKey: key) { cfg in
            cfg.customSites.removeAll { $0.id == id }
            cfg.sites.removeValue(forKey: id)
            cfg.siteOrder.removeAll { $0 == id }
        }
        RexLog.info(.cat, "猫源设置：移除自定义站源 \(id)")
    }

    func resetDanmu(forKey key: String) {
        update(forKey: key) { cfg in
            cfg.options.danmuURLs = []
            cfg.options.danmuAutoPush = true
            cfg.options.danmuDebug = false
        }
        RexLog.info(.cat, "弹幕服务：已重置")
    }

    func reset(forKey key: String) {
        update(forKey: key) { cfg in
            cfg = CatSourceConfig()
        }
        RexLog.info(.cat, "猫源设置：已重置")
    }

    func exportJSON(forKey key: String) -> String {
        let cfg = config(forKey: key)
        guard let data = try? encoder.encode(cfg),
              let text = String(data: data, encoding: .utf8) else { return "{}" }
        return text
    }

    @discardableResult
    func importJSON(_ text: String, forKey key: String) -> Bool {
        guard let data = text.data(using: .utf8),
              let decoded = try? decoder.decode(CatSourceConfig.self, from: data) else {
            return false
        }
        update(forKey: key) { cfg in
            cfg = decoded
        }
        RexLog.info(.cat, "猫源设置：已导入配置")
        return true
    }
}

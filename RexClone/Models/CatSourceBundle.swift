import Foundation

/// 猫源（CatPaw bundle）里除了 MacCMS 采集接口，还打包了一整套站源与配置中心：
/// - 站源 meta 列表（影视 / 直播 / 体育 / 网盘 / 搜索 / 动漫 / 短剧 / 听书 / 配置中心 ...）
/// - 配置中心「网盘登录」的网盘列表及对应登录页链接
/// - 配置中心「设置」项（站源设置、播放选项、直播 DIY、网盘排序、备份等）
/// 这里对 JS 文本做静态解析，把上述内容还原成结构化数据供界面展示。

enum CatSourceSiteCategory: String, CaseIterable, Identifiable {
    case live = "直播"
    case sports = "体育"
    case video = "影视"
    case pan = "网盘"
    case search = "搜索"
    case anime = "动漫"
    case shortDrama = "短剧"
    case audio = "听书电台"
    case config = "配置"
    case other = "其他"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .live: return "tv.fill"
        case .sports: return "sportscourt.fill"
        case .video: return "play.rectangle.fill"
        case .pan: return "externaldrive.fill"
        case .search: return "magnifyingglass"
        case .anime: return "sparkles"
        case .shortDrama: return "film.fill"
        case .audio: return "headphones"
        case .config: return "gearshape.fill"
        case .other: return "square.grid.2x2.fill"
        }
    }

    var tintHex: UInt32 {
        switch self {
        case .live: return 0xE8687A
        case .sports: return 0x3BA66B
        case .video: return 0x7A5CF0
        case .pan: return 0x4E9BF0
        case .search: return 0xE8875A
        case .anime: return 0xFF5CA8
        case .shortDrama: return 0xE8B85A
        case .audio: return 0x49D3B4
        case .config: return 0x8B8798
        case .other: return 0x8B8798
        }
    }
}

struct CatSourceSite: Identifiable, Hashable {
    let id: String
    let name: String
    let type: Int
    let category: CatSourceSiteCategory
    /// 猫源配置中心里该站点的设置类型：domain / cookie / domain-cookie / account / tg ...
    let configType: String?
    /// 站点自带的采集接口地址（meta.api 原文，可能为空）；用于把搜索命中的接口对回站点名。
    let api: String

    init(id: String, name: String, type: Int, category: CatSourceSiteCategory, configType: String? = nil, api: String = "") {
        self.id = id
        self.name = name
        self.type = type
        self.category = category
        self.configType = configType
        self.api = api
    }
}

struct CatSourcePanEntry: Identifiable, Hashable {
    let id: String
    let title: String
    let loginURL: String?
}

struct CatSourceSettingEntry: Identifiable, Hashable {
    let id: String
    let title: String
    let detail: String
}

struct CatSourceSiteGroup: Identifiable {
    let category: CatSourceSiteCategory
    let sites: [CatSourceSite]
    var id: String { category.rawValue }
}

/// 配置中心首页形态：
/// - webPages：豆儿这类，站点首页直接列出网页入口（通用配置 / 弹幕服务 / 自定义网页）
/// - htmlCenter：唐三这类，站点首页只有「扫码配置」，点进去才是配置中心
enum CatSourceConfigMode: String {
    case webPages
    case htmlCenter
}

/// 配置中心里的卡片（唐三 HTML 里的 cardDefs）
struct CatSourceConfigCard: Identifiable, Hashable {
    let id: String
    let tab: String
    let title: String
    let provider: String?
}

/// 配置中心页签（唐三 HTML 里的 tabs）
struct CatSourceConfigTab: Identifiable, Hashable {
    let id: String
    let title: String
    let detail: String
}

struct CatSourceBundle {
    let sites: [CatSourceSite]
    let panEntries: [CatSourcePanEntry]
    let configTabs: [CatSourceSettingEntry]
    let settingEntries: [CatSourceSettingEntry]
    let hasConfigCenter: Bool
    let version: String?
    /// 源自带的配置中心站点 id（豆儿 nodejs_baseset / 唐三 baseset）
    let configCenterSiteID: String?
    let configMode: CatSourceConfigMode?
    /// 唐三配置中心的卡片（网盘登录 / 站源设置 / 综合设置 / 备份数据）
    let configCards: [CatSourceConfigCard]
    /// 唐三配置中心的页签
    let configCardTabs: [CatSourceConfigTab]
    /// 是否带内置弹幕服务
    let hasDanmuService: Bool
    /// 豆儿等 web-pages 配置中心自带的网页入口（如 Apple Music）
    let defaultWebPages: [CatSourceWebPage]
    /// 猫源原始脚本（供内嵌 Node 运行源自带配置页面）
    let sourceScript: String

    var liveSites: [CatSourceSite] {
        sites.filter { $0.category == .live || $0.category == .sports }
    }

    var groupedSites: [CatSourceSiteGroup] {
        let order: [CatSourceSiteCategory] = [.live, .sports, .video, .pan, .search, .anime, .shortDrama, .audio, .config, .other]
        return order.compactMap { category in
            let list = sites.filter { $0.category == category }
            return list.isEmpty ? nil : CatSourceSiteGroup(category: category, sites: list)
        }
    }
}

// MARK: - 静态解析

extension CatSourceBundle {
    private struct Card {
        let id: String
        let tab: String
        let title: String
    }

    private struct PanSpec {
        let id: String
        let title: String
        let loginPatterns: [String]
        let detectTokens: [String]
        let fallbackURL: String?
    }

    private static let panSpecs: [PanSpec] = [
        PanSpec(id: "quark", title: "夸克网盘",
                loginPatterns: ["https://pan.quark.cn/desktop/account/login"],
                detectTokens: ["pan.quark.cn"],
                fallbackURL: "https://pan.quark.cn/"),
        PanSpec(id: "baidu", title: "百度网盘",
                loginPatterns: ["https://passport.baidu.com/v3/login/api/auth/"],
                detectTokens: ["pan.baidu.com", "passport.baidu.com"],
                fallbackURL: "https://pan.baidu.com/"),
        PanSpec(id: "uc", title: "UC 网盘",
                loginPatterns: ["https://drive.uc.cn/desktop/account/login"],
                detectTokens: ["drive.uc.cn"],
                fallbackURL: "https://drive.uc.cn/"),
        PanSpec(id: "thunder", title: "迅雷网盘",
                loginPatterns: [],
                detectTokens: ["pan.xunlei.com"],
                fallbackURL: "https://pan.xunlei.com/"),
        PanSpec(id: "pan123", title: "123 网盘",
                loginPatterns: ["https://login.123pan.com/centerlogin"],
                detectTokens: ["123pan.com"],
                fallbackURL: "https://www.123pan.com/"),
        PanSpec(id: "pan115", title: "115 网盘",
                loginPatterns: [],
                detectTokens: ["115.com"],
                fallbackURL: "https://115.com/"),
        PanSpec(id: "guangya", title: "光鸭网盘",
                loginPatterns: [],
                detectTokens: ["guangyapan.com"],
                fallbackURL: "https://www.guangyapan.com/"),
        PanSpec(id: "pan189", title: "天翼网盘",
                loginPatterns: ["https://cloud.189.cn/api/portal/loginUrl.action"],
                detectTokens: ["cloud.189.cn"],
                fallbackURL: "https://cloud.189.cn/"),
        PanSpec(id: "new139", title: "移动云盘",
                loginPatterns: [],
                detectTokens: ["yun.139.com"],
                fallbackURL: "https://yun.139.com/"),
        PanSpec(id: "bili", title: "Bili Cookie",
                loginPatterns: [],
                detectTokens: ["passport.bilibili.com", "bilibili.com"],
                fallbackURL: "https://passport.bilibili.com/login"),
        PanSpec(id: "pan123ziyuan", title: "123分享社区",
                loginPatterns: [],
                detectTokens: ["123684.com"],
                fallbackURL: "https://www.123684.com/"),
        PanSpec(id: "woniu4k", title: "蜗牛影视",
                loginPatterns: [],
                detectTokens: ["woniu4k"],
                fallbackURL: nil),
        PanSpec(id: "ali", title: "阿里云盘",
                loginPatterns: [],
                detectTokens: ["aliyundrive.com", "alipan.com"],
                fallbackURL: "https://www.alipan.com/")
    ]

    /// 站点列表为空（CatVod Node 源把站点写在 /config 里）时，用运行时读取到的站点替换
    func withSites(_ newSites: [CatSourceSite]) -> CatSourceBundle {
        CatSourceBundle(
            sites: newSites,
            panEntries: panEntries,
            configTabs: configTabs,
            settingEntries: settingEntries,
            hasConfigCenter: hasConfigCenter,
            version: version,
            configCenterSiteID: configCenterSiteID,
            configMode: configMode,
            configCards: configCards,
            configCardTabs: configCardTabs,
            hasDanmuService: hasDanmuService,
            defaultWebPages: defaultWebPages,
            sourceScript: sourceScript
        )
    }

    static func parse(js: String) -> CatSourceBundle {
        let text = decodeEscapes(js)

        // 1) 站源 meta（手写扫描比全量正则快很多）
        var sites: [CatSourceSite] = []
        var seenKeys = Set<String>()
        var version: String? = nil
        let metaBytes = Array(text.utf8)
        for meta in parseMetaLiterals(metaBytes) {
            if meta.name.contains("日期:") || meta.name.contains("日期：") {
                if version == nil {
                    let parts = meta.name.components(separatedBy: CharacterSet(charactersIn: ":："))
                    let value = parts.last?.trimmingCharacters(in: .whitespaces) ?? ""
                    if !value.isEmpty { version = value }
                }
                continue
            }
            guard meta.type != 4, meta.key != "webpage" else { continue }
            guard seenKeys.insert(meta.key).inserted else { continue }
            sites.append(CatSourceSite(
                id: meta.key,
                name: meta.name,
                type: meta.type,
                category: classify(name: meta.name, key: meta.key),
                api: meta.api
            ))
        }

        // 1.1) 豆儿等猫源：配置中心里有一张 nodejs_* 站点表，记录每个站点的配置类型
        // （tg / domain-cookie / account / web-pages ...）。meta 里通常已有站点列表，
        // 这里把类型合并进去；若 meta 缺失则用 nodejs 站点表兜底生成。
        let nodeSites = parseNodeSiteConfigs(text)
        var nodeTypeByKey: [String: String] = [:]
        for node in nodeSites {
            if let type = node.configType {
                let raw = node.id.hasPrefix("nodejs_") ? String(node.id.dropFirst("nodejs_".count)) : node.id
                nodeTypeByKey[raw] = type
            }
        }
        if sites.count < 5 && nodeSites.count >= 5 {
            sites = nodeSites
        } else if !nodeTypeByKey.isEmpty {
            sites = sites.map { site in
                guard site.configType == nil else { return site }
                let raw = site.id.hasPrefix("nodejs_") ? String(site.id.dropFirst("nodejs_".count)) : site.id
                guard let type = nodeTypeByKey[raw] else { return site }
                return CatSourceSite(id: site.id, name: site.name, type: site.type, category: site.category, configType: type, api: site.api)
            }
        }

        // 2) 配置中心卡片 / 页签
        let cards = parseCards(text)
        let tabs = parseConfigTabs(text)
        let hasConfig = text.contains("/website") || text.contains("wexfnwconfig")

        // 3) 网盘登录
        let panCards = cards.filter { $0.tab == "pan" }
        var panEntries: [CatSourcePanEntry] = []
        if !panCards.isEmpty {
            for card in panCards {
                let spec = panSpecs.first(where: { $0.id == card.id })
                let login = spec.flatMap { extractLoginURL(spec: $0, text: text) } ?? spec?.fallbackURL
                panEntries.append(CatSourcePanEntry(id: card.id, title: card.title, loginURL: login))
            }
        } else {
            for spec in panSpecs where spec.detectTokens.contains(where: { text.contains($0) }) {
                let login = extractLoginURL(spec: spec, text: text) ?? spec.fallbackURL
                panEntries.append(CatSourcePanEntry(id: spec.id, title: spec.title, loginURL: login))
            }
        }

        // 4) 设置项
        let details: [String: String] = [
            "sites": "启用、停用与调整站源顺序",
            "emby": "Emby 服务器配置",
            "livetovod": "直播 DIY · 支持 TXT 和 M3U",
            "settings": "播放选项 · 极速线路 / 自动弹幕 / 多线程",
            "order": "网盘排序",
            "quarkLog": "夸克播放链路日志",
            "backup": "本地导入导出与 WebDAV 云备份"
        ]
        var settingEntries: [CatSourceSettingEntry] = []
        for card in cards where card.tab == "sites" || card.tab == "settings" || card.tab == "data" {
            settingEntries.append(CatSourceSettingEntry(
                id: card.id,
                title: card.title,
                detail: details[card.id] ?? "猫源配置中心设置项"
            ))
        }
        if settingEntries.isEmpty {
            if text.contains("通用配置") {
                settingEntries.append(CatSourceSettingEntry(
                    id: "general",
                    title: "通用配置",
                    detail: "网盘登录、站源设置、综合设置、备份数据"
                ))
            }
            if text.contains("弹幕服务") {
                settingEntries.append(CatSourceSettingEntry(
                    id: "danmu",
                    title: "弹幕服务",
                    detail: "内置弹幕接口配置"
                ))
            }
            if settingEntries.isEmpty && hasConfig {
                settingEntries.append(CatSourceSettingEntry(
                    id: "website",
                    title: "配置中心",
                    detail: "网盘登录、站源设置、综合设置、备份数据"
                ))
            }
        }

        // 5) 源自带的配置中心入口
        // 豆儿：meta 里站点 key 是 baseset，但配置类型来自 nodejs_baseset 的 web-pages（选项页：通用配置/弹幕服务/网页入口）
        // 唐三：meta 里站点 key 是 baseset，配置中心是 HTML 页（扫码配置 → 网盘登录/站源设置/综合设置/备份数据）
        var configSiteID: String? = nil
        var configMode: CatSourceConfigMode? = nil
        var configCards: [CatSourceConfigCard] = []
        var configCardTabs: [CatSourceConfigTab] = []
        var defaultWebPages: [CatSourceWebPage] = []
        if let baseSite = sites.first(where: { $0.id == "nodejs_baseset" }) ?? sites.first(where: { $0.id == "baseset" }) {
            configSiteID = baseSite.id
            let webPagesMode = baseSite.configType == "web-pages"
                || (nodeTypeByKey["baseset"] == "web-pages")
                || (text.contains("nodejs_baseset") && text.contains("web-pages"))
            if webPagesMode {
                configMode = .webPages
                defaultWebPages = parseDefaultWebPages(text)
            } else {
                configMode = .htmlCenter
                configCards = parseConfigCards(text)
                configCardTabs = tabs.map { CatSourceConfigTab(id: $0.id, title: $0.title, detail: $0.detail) }
            }
        }

        return CatSourceBundle(
            sites: sites,
            panEntries: panEntries,
            configTabs: tabs,
            settingEntries: settingEntries,
            hasConfigCenter: hasConfig,
            version: version,
            configCenterSiteID: configSiteID,
            configMode: configMode,
            configCards: configCards,
            configCardTabs: configCardTabs,
            hasDanmuService: text.contains("danmuBundle"),
            defaultWebPages: defaultWebPages,
            sourceScript: js
        )
    }

    static func classify(name: String, key: String) -> CatSourceSiteCategory {
        if name.contains("直播") { return .live }
        if name.contains("体育") { return .sports }
        if name.contains("动漫") || name.contains("漫剧") || name.contains("国漫") { return .anime }
        if name.contains("短剧") || name.contains("短漫") { return .shortDrama }
        if name.contains("听书") || name.contains("电台") || name.contains("舞曲") { return .audio }
        if name.contains("TG搜") || name.contains("TG 搜") { return .search }
        if name.contains("搜索") { return .search }
        if name.contains("TG") { return .video }
        if name.contains("网盘") || name.contains("分享") { return .pan }
        if name.contains("配置") { return .config }
        if name.contains("4K") || name.contains("秒播") || name.contains("采集")
            || name.contains("首页") || name.contains("影视") || name.contains("剧") || name.contains("推荐") {
            return .video
        }
        if name.contains("「盘」") { return .pan }
        if name.contains("「设」") { return .config }
        if name.contains("「直」") || name.contains("「荐」") { return .video }
        if key == "baseset" { return .config }
        return .other
    }

    // MARK: 正则提取

    private static func parseNodeSiteConfigs(_ text: String) -> [CatSourceSite] {
        // 先做轻量判断再复制整份文本，避免每次都多占几 MB
        guard text.contains("nodejs_baseset") else { return [] }
        let normalized = text.replacingOccurrences(of: "\\\"", with: "\"")
        guard normalized.contains("nodejs_baseset") else { return [] }
        let pattern = "\\{\\s*key\\s*:\\s*\"nodejs_([A-Za-z0-9_-]+)\"\\s*,\\s*api\\s*:\\s*\"[^\"]*\"(?:\\s*,\\s*type\\s*:\\s*\"([a-z-]+)\")?"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = normalized as NSString
        var out: [CatSourceSite] = []
        var seen = Set<String>()
        for m in regex.matches(in: normalized, range: NSRange(location: 0, length: ns.length)) {
            let rawKey = ns.substring(with: m.range(at: 1))
            guard seen.insert(rawKey).inserted else { continue }
            var configType: String? = nil
            if m.range(at: 2).location != NSNotFound {
                configType = ns.substring(with: m.range(at: 2))
            }
            let name = nodeSiteName(rawKey)
            let key = "nodejs_\(rawKey)"
            out.append(CatSourceSite(
                id: key,
                name: name,
                type: 3,
                category: classify(name: name, key: key),
                configType: configType
            ))
        }
        return out
    }

    private static func nodeSiteName(_ rawKey: String) -> String {
        let names: [String: String] = [
            "baseset": "「设」配置", "muou": "木偶", "huajuan": "花卷", "libvio": "立播",
            "wanou": "玩偶", "shandian": "闪电", "zhizhen": "指南", "duoduo": "多多",
            "erxiao": "二小", "huban": "虎斑", "labi": "蜡笔", "ouge": "欧歌",
            "xiaoban": "小伴", "4kzn": "4K指南", "tgchannel": "TG频道", "tgsou": "TG搜",
            "tgfilebot": "TG文件", "pinglian": "盘链", "miniyingshi": "迷你影视",
            "woniu": "蜗牛", "guanying": "观影", "bdjuhe": "百度聚合", "jutoushe": "剧透社",
            "rrdyw": "人人电影", "pomo": "Pomo", "cloudseekr": "CLOSEDSEEK", "gimy": "Gimy",
            "wbbb": "汪汪", "xifan": "喜番", "xifannext": "喜番Next", "ppnix": "片片",
            "jinpai": "金牌", "dbku": "豆瓣库", "girigiri": "Girigiri", "ciyuancheng": "次元城",
            "anime1": "Anime1", "kafei": "咖啡", "czzy": "厂长资源", "doubi": "逗比",
            "123ypzysq": "123影视", "live2vod": "直播点播", "emby": "Emby 服务器",
            "alist-video": "Alist 服务器", "fenxiang": "分享"
        ]
        return names[rawKey] ?? rawKey
    }

    /// 豆儿 web-pages 配置里自带的网页入口数组，形如
    /// `[{name:"Apple Music",url:"https://am-4u2.pages.dev/"}]`
    private static func parseDefaultWebPages(_ text: String) -> [CatSourceWebPage] {
        let arrayPattern = "\\[\\s*((?:\\{\\s*name\\s*:\\s*[\"'][^\"']+[\"']\\s*,\\s*url\\s*:\\s*[\"']https?://[^\"']+[\"']\\s*\\}\\s*,?\\s*)+)\\]"
        guard let regex = try? NSRegularExpression(pattern: arrayPattern) else { return [] }
        let itemPattern = "\\{\\s*name\\s*:\\s*[\"']([^\"']+)[\"']\\s*,\\s*url\\s*:\\s*[\"']([^\"']+)[\"']\\s*\\}"
        guard let itemRegex = try? NSRegularExpression(pattern: itemPattern) else { return [] }
        let ns = text as NSString
        var out: [CatSourceWebPage] = []
        var seen = Set<String>()
        for m in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            let body = ns.substring(with: m.range(at: 1)) as NSString
            for item in itemRegex.matches(in: body as String, range: NSRange(location: 0, length: body.length)) {
                let name = body.substring(with: item.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
                let url = body.substring(with: item.range(at: 2)).trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty, !url.isEmpty, seen.insert(url).inserted else { continue }
                out.append(CatSourceWebPage(name: name, url: url))
            }
        }
        return out
    }

    private static func parseCards(_ text: String) -> [Card] {
        let pattern = "\\{\\s*id\\s*:\\s*[\"']([^\"']+)[\"']\\s*,\\s*tab\\s*:\\s*[\"']([^\"']+)[\"']\\s*,\\s*title\\s*:\\s*[\"']([^\"']+)[\"'](?:\\s*,\\s*provider\\s*:\\s*[\"']([^\"']+)[\"'])?\\s*\\}"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = text as NSString
        var out: [Card] = []
        for m in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            // 配置中心 HTML 里被 // 注释掉的卡片（如 光鸭臻影 / 盘链账号）不算有效入口
            if isCommented(ns: ns, at: m.range.location) { continue }
            let id = ns.substring(with: m.range(at: 1))
            let tab = ns.substring(with: m.range(at: 2))
            let title = ns.substring(with: m.range(at: 3))
            out.append(Card(id: id, tab: tab, title: title))
        }
        return out
    }

    private static func parseConfigTabs(_ text: String) -> [CatSourceSettingEntry] {
        let pattern = "\\[\\s*[\"'](pan|sites|settings|data)[\"']\\s*,\\s*[\"']([^\"']+)[\"']\\s*,\\s*[\"']([^\"']+)[\"']\\s*\\]"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = text as NSString
        var out: [CatSourceSettingEntry] = []
        for m in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            let id = ns.substring(with: m.range(at: 1))
            let title = ns.substring(with: m.range(at: 2))
            let hint = ns.substring(with: m.range(at: 3))
            out.append(CatSourceSettingEntry(id: id, title: title, detail: hint))
        }
        return out
    }

    /// 唐三配置中心 HTML 里的 cardDefs：{ id:'quark', tab:'pan', title:'夸克网盘', provider:'quark' }
    private static func parseConfigCards(_ text: String) -> [CatSourceConfigCard] {
        let pattern = "\\{\\s*id\\s*:\\s*[\"']([^\"']+)[\"']\\s*,\\s*tab\\s*:\\s*[\"']([^\"']+)[\"']\\s*,\\s*title\\s*:\\s*[\"']([^\"']+)[\"'](?:\\s*,\\s*provider\\s*:\\s*[\"']([^\"']+)[\"'])?\\s*\\}"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = text as NSString
        var out: [CatSourceConfigCard] = []
        for m in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            if isCommented(ns: ns, at: m.range.location) { continue }
            let id = ns.substring(with: m.range(at: 1))
            let tab = ns.substring(with: m.range(at: 2))
            let title = ns.substring(with: m.range(at: 3))
            var provider: String? = nil
            if m.range(at: 4).location != NSNotFound {
                provider = ns.substring(with: m.range(at: 4))
            }
            out.append(CatSourceConfigCard(id: id, tab: tab, title: title, provider: provider))
        }
        return out
    }

    private static func isCommented(ns: NSString, at location: Int) -> Bool {
        var i = location - 1
        while i >= 0 {
            let ch = ns.character(at: i)
            if ch == 32 || ch == 9 || ch == 10 || ch == 13 {
                i -= 1
                continue
            }
            if ch == 47, i - 1 >= 0, ns.character(at: i - 1) == 47 {
                return true
            }
            return false
        }
        return false
    }

    private static func extractLoginURL(spec: PanSpec, text: String) -> String? {
        for pattern in spec.loginPatterns {
            guard let range = text.range(of: pattern) else { continue }
            let tail = text[range.lowerBound...]
            var end = tail.endIndex
            var idx = tail.startIndex
            while idx < tail.endIndex {
                let ch = tail[idx]
                if ch == "\"" || ch == "'" || ch == "`" || ch == "\\" || ch == " "
                    || ch == "\n" || ch == "\r" || ch == ")" || ch == ">" || ch == "<"
                    || ch == "}" || ch == "{" || ch == "$" {
                    end = idx
                    break
                }
                idx = tail.index(after: idx)
            }
            var raw = String(tail[..<end])
            raw = raw.trimmingCharacters(in: CharacterSet(charactersIn: ".,;:'\"`)]}> "))
            // 被模板插值截断的尾部参数（如 &st= / &browserId=）直接丢掉
            if raw.hasSuffix("=") || raw.hasSuffix("&") || raw.hasSuffix("?") {
                while let last = raw.last, last == "=" || last == "&" || last == "?" {
                    raw.removeLast()
                }
                if let q = raw.range(of: "?") {
                    let query = raw[q.upperBound...]
                    if let amp = query.range(of: "&", options: .backwards) {
                        let lastParam = query[amp.upperBound...]
                        if !lastParam.contains("=") {
                            raw = String(raw[..<amp.lowerBound])
                        }
                    } else if !query.contains("=") {
                        raw = String(raw[..<q.lowerBound])
                    }
                }
            }
            if raw.hasPrefix("http") { return raw }
        }
        return nil
    }

    // MARK: 轻量解析（详情页网盘 / 直播只用站点列表）

    /// 只提取站源 meta 列表：直接扫描原始 UTF-8 字节，不做整份转义解码、不跑多轮全量正则。
    /// 几 MB 的猫源脚本完整解析要十几到二十几秒且内存峰值高，详情页只需要站点列表，
    /// 用这里手写扫描可以降到百毫秒级。
    static func parseSites(js: String) -> [CatSourceSite] {
        let bytes = Array(js.utf8)
        var sites: [CatSourceSite] = []
        var seen = Set<String>()
        for meta in parseMetaLiterals(bytes) {
            if meta.name.contains("日期:") || meta.name.contains("日期：") { continue }
            guard meta.type != 4, meta.key != "webpage" else { continue }
            guard seen.insert(meta.key).inserted else { continue }
            sites.append(CatSourceSite(
                id: meta.key,
                name: meta.name,
                type: meta.type,
                category: classify(name: meta.name, key: meta.key),
                api: meta.api
            ))
        }
        return sites
    }

    private static func isIdentByte(_ b: UInt8) -> Bool {
        (b >= 48 && b <= 57) || (b >= 65 && b <= 90) || (b >= 97 && b <= 122) || b == 95 || b == 36
    }

    private static func skipWS(_ p: UnsafePointer<UInt8>, _ i: inout Int, _ n: Int) {
        while i < n {
            let b = p[i]
            if b == 32 || b == 9 || b == 10 || b == 13 { i += 1 } else { break }
        }
    }

    /// 读取一个引号字符串（支持单 / 双引号与反斜杠转义），返回解码后的文本与下一个位置
    private static func readQuoted(_ p: UnsafePointer<UInt8>, _ start: Int, _ n: Int) -> (String, Int) {
        let quote = p[start]
        var j = start + 1
        let contentStart = j
        while j < n {
            let b = p[j]
            if b == 92 { j += 2; continue }
            if b == quote { break }
            j += 1
        }
        let end = min(j, n)
        let raw = String(decoding: UnsafeBufferPointer(start: p + contentStart, count: max(0, end - contentStart)), as: UTF8.self)
        let decoded = raw.contains("\\") ? decodeEscapes(raw) : raw
        return (decoded, min(end + 1, n))
    }

    /// 跳过一个字段值（字符串 / 嵌套对象 / 数组 / 表达式），停在顶层 `,` 或 `}` 之前
    private static func skipValue(_ p: UnsafePointer<UInt8>, _ idx: inout Int, _ n: Int) {
        var depth = 0
        while idx < n {
            let b = p[idx]
            if b == 34 || b == 39 || b == 96 {
                let q = b
                idx += 1
                while idx < n {
                    if p[idx] == 92 { idx += 2; continue }
                    if p[idx] == q { idx += 1; break }
                    idx += 1
                }
                continue
            }
            if b == 123 || b == 91 || b == 40 { depth += 1; idx += 1; continue }
            if b == 125 || b == 93 || b == 41 {
                if depth == 0 { return }
                depth -= 1
                idx += 1
                continue
            }
            if depth == 0 && b == 44 { return }
            idx += 1
        }
    }

    /// 解析 `{ key: 'xxx', name: 'yyy', type: 1 }` 形式的 meta 对象；值不是字面量的返回 nil
    private static func parseMetaObject(_ p: UnsafePointer<UInt8>, _ idx: inout Int, _ n: Int) -> (key: String, name: String, type: Int, api: String)? {
        var key: String? = nil
        var name: String? = nil
        var api: String? = nil
        var type = 0
        while idx < n {
            skipWS(p, &idx, n)
            guard idx < n else { break }
            if p[idx] == 125 { idx += 1; break }
            if p[idx] == 44 { idx += 1; continue }
            let field: String
            if p[idx] == 34 || p[idx] == 39 {
                let (s, next) = readQuoted(p, idx, n)
                field = s
                idx = next
            } else {
                let start = idx
                while idx < n, isIdentByte(p[idx]) { idx += 1 }
                if idx == start { return nil }
                field = String(decoding: UnsafeBufferPointer(start: p + start, count: idx - start), as: UTF8.self)
            }
            skipWS(p, &idx, n)
            guard idx < n, p[idx] == 58 else { return nil } // ':'
            idx += 1
            skipWS(p, &idx, n)
            if field == "key" || field == "name" || field == "api" {
                guard idx < n, p[idx] == 34 || p[idx] == 39 else { return nil }
                let (s, next) = readQuoted(p, idx, n)
                idx = next
                if field == "key" { key = s } else if field == "name" { name = s } else { api = s }
            } else if field == "type" {
                if idx < n, p[idx] >= 48, p[idx] <= 57 {
                    var value = 0
                    while idx < n, p[idx] >= 48, p[idx] <= 57 {
                        value = value * 10 + Int(p[idx] - 48)
                        idx += 1
                    }
                    type = value
                } else {
                    skipValue(p, &idx, n)
                }
            } else {
                skipValue(p, &idx, n)
            }
            skipWS(p, &idx, n)
            if idx < n, p[idx] == 44 {
                idx += 1
            } else if idx < n, p[idx] == 125 {
                idx += 1
                break
            } else {
                break
            }
        }
        guard let k = key, !k.isEmpty, let nm = name else { return nil }
        return (k, nm, type, api ?? "")
    }

    private static func parseMetaLiterals(_ bytes: [UInt8]) -> [(key: String, name: String, type: Int, api: String)] {
        var out: [(key: String, name: String, type: Int, api: String)] = []
        let n = bytes.count
        bytes.withUnsafeBufferPointer { buf in
            guard let p = buf.baseAddress else { return }
            var i = 0
            while i + 4 <= n {
                if p[i] == 109, p[i + 1] == 101, p[i + 2] == 116, p[i + 3] == 97 { // "meta"
                    let prevOK = i == 0 || !isIdentByte(p[i - 1])
                    let nextOK = i + 4 >= n || !isIdentByte(p[i + 4])
                    if prevOK && nextOK {
                        var j = i + 4
                        if j < n, p[j] == 34 || p[j] == 39 { j += 1 } // "meta" / 'meta'
                        skipWS(p, &j, n)
                        if j < n, p[j] == 58 { // ':'
                            j += 1
                            skipWS(p, &j, n)
                            if j < n, p[j] == 123 { // '{'
                                j += 1
                                if let meta = parseMetaObject(p, &j, n) {
                                    out.append(meta)
                                }
                                i = max(j, i + 4)
                                continue
                            }
                        }
                    }
                }
                i += 1
            }
        }
        return out
    }

    // MARK: 转义解码

    /// 猫源 bundle 里中文以 \uXXXX 形式存在，解析前统一还原（同时处理 \xXX 与 \/）。
    /// 直接按 UTF-8 字节处理，避免把几 MB 文本转成两份 UTF-16 数组造成内存峰值。
    private static func decodeEscapes(_ s: String) -> String {
        let bytes = Array(s.utf8)
        var out = [UInt8]()
        out.reserveCapacity(bytes.count)
        let n = bytes.count
        var i = 0
        func appendCodePoint(_ v: UInt32) {
            if v < 0x80 {
                out.append(UInt8(v))
            } else if v < 0x800 {
                out.append(UInt8(0xC0 | (v >> 6)))
                out.append(UInt8(0x80 | (v & 0x3F)))
            } else if v < 0x10000 {
                out.append(UInt8(0xE0 | (v >> 12)))
                out.append(UInt8(0x80 | ((v >> 6) & 0x3F)))
                out.append(UInt8(0x80 | (v & 0x3F)))
            } else {
                out.append(UInt8(0xF0 | (v >> 18)))
                out.append(UInt8(0x80 | ((v >> 12) & 0x3F)))
                out.append(UInt8(0x80 | ((v >> 6) & 0x3F)))
                out.append(UInt8(0x80 | (v & 0x3F)))
            }
        }
        while i < n {
            let b = bytes[i]
            if b == 92 && i + 1 < n {
                let next = bytes[i + 1]
                if next == 117, i + 5 < n, let v = hex4(bytes, i + 2) { // \uXXXX
                    if v >= 0xD800 && v <= 0xDBFF,
                       i + 11 < n, bytes[i + 6] == 92, bytes[i + 7] == 117,
                       let low = hex4(bytes, i + 8), low >= 0xDC00 && low <= 0xDFFF {
                        let code = 0x10000 + ((UInt32(v) - 0xD800) << 10) + (UInt32(low) - 0xDC00)
                        appendCodePoint(code)
                        i += 12
                        continue
                    }
                    appendCodePoint(v >= 0xD800 && v <= 0xDFFF ? 0xFFFD : UInt32(v))
                    i += 6
                    continue
                }
                if next == 120, i + 3 < n, let v = hex2(bytes, i + 2) { // \xXX
                    appendCodePoint(UInt32(v))
                    i += 4
                    continue
                }
                if next == 47 { // \/
                    out.append(47)
                    i += 2
                    continue
                }
            }
            out.append(b)
            i += 1
        }
        return String(decoding: out, as: UTF8.self)
    }

    private static func hex2(_ bytes: [UInt8], _ start: Int) -> UInt16? {
        var value: UInt16 = 0
        for k in 0..<2 {
            let c = bytes[start + k]
            let d: UInt16
            switch c {
            case 48...57: d = UInt16(c - 48)
            case 65...70: d = UInt16(c - 55)
            case 97...102: d = UInt16(c - 87)
            default: return nil
            }
            value = (value << 4) | d
        }
        return value
    }

    private static func hex4(_ bytes: [UInt8], _ start: Int) -> UInt16? {
        var value: UInt16 = 0
        for k in 0..<4 {
            let c = bytes[start + k]
            let d: UInt16
            switch c {
            case 48...57: d = UInt16(c - 48)
            case 65...70: d = UInt16(c - 55)
            case 97...102: d = UInt16(c - 87)
            default: return nil
            }
            value = (value << 4) | d
        }
        return value
    }
}

import Foundation

// MARK: - 宽松 JSON 读取

enum RexJSON {
    static func str<K: CodingKey>(_ c: KeyedDecodingContainer<K>, _ key: K) -> String? {
        if let v = try? c.decode(String.self, forKey: key) { return v }
        if let v = try? c.decode(Int.self, forKey: key) { return String(v) }
        if let v = try? c.decode(Double.self, forKey: key) { return String(v) }
        if let v = try? c.decode(Bool.self, forKey: key) { return v ? "true" : "false" }
        return nil
    }

    static func bool<K: CodingKey>(_ c: KeyedDecodingContainer<K>, _ key: K) -> Bool? {
        if let v = try? c.decode(Bool.self, forKey: key) { return v }
        if let v = try? c.decode(Int.self, forKey: key) { return v != 0 }
        if let v = try? c.decode(String.self, forKey: key) {
            let s = v.lowercased()
            if s == "true" || s == "1" { return true }
            if s == "false" || s == "0" { return false }
        }
        return nil
    }

    static func int<K: CodingKey>(_ c: KeyedDecodingContainer<K>, _ key: K) -> Int? {
        if let v = try? c.decode(Int.self, forKey: key) { return v }
        if let v = try? c.decode(Double.self, forKey: key) { return Int(v) }
        if let v = try? c.decode(String.self, forKey: key) { return Int(v) }
        return nil
    }

    static func array<K: CodingKey, T: Decodable>(_ c: KeyedDecodingContainer<K>, _ key: K, _ type: [T].Type) -> [T] {
        (try? c.decodeIfPresent([T].self, forKey: key)) ?? []
    }

    static func stringArray<K: CodingKey>(_ c: KeyedDecodingContainer<K>, _ key: K) -> [String] {
        if let v = try? c.decodeIfPresent([String].self, forKey: key) { return v }
        if let v = try? c.decodeIfPresent([Int].self, forKey: key) { return v.map(String.init) }
        if let v = try? c.decodeIfPresent([Double].self, forKey: key) { return v.map { String($0) } }
        return []
    }
}

// MARK: - 订阅清单

struct RexSubscriptionWidget: Codable, Identifiable, Hashable {
    var id: String
    var title: String
    var summary: String
    var requiredVersion: String
    var version: String
    var author: String
    var icon: String
    var url: String

    enum CodingKeys: String, CodingKey {
        case id, title, summary = "description", requiredVersion, version, author, icon, url
    }

    init(id: String, title: String, summary: String = "", requiredVersion: String = "", version: String = "", author: String = "", icon: String = "", url: String) {
        self.id = id
        self.title = title
        self.summary = summary
        self.requiredVersion = requiredVersion
        self.version = version
        self.author = author
        self.icon = icon
        self.url = url
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = RexJSON.str(c, .id) ?? ""
        title = RexJSON.str(c, .title) ?? ""
        summary = RexJSON.str(c, .summary) ?? ""
        requiredVersion = RexJSON.str(c, .requiredVersion) ?? ""
        version = RexJSON.str(c, .version) ?? ""
        author = RexJSON.str(c, .author) ?? ""
        icon = RexJSON.str(c, .icon) ?? ""
        url = RexJSON.str(c, .url) ?? ""
        if id.isEmpty { id = url }
    }
}

struct RexSubscription: Codable, Identifiable, Equatable {
    var url: String
    var name: String
    var summary: String
    var icon: String
    var logo: String
    var widgets: [RexSubscriptionWidget]
    var updatedAt: Date

    var id: String { url }

    enum CodingKeys: String, CodingKey {
        case url, name, summary = "description", icon, logo, widgets, updatedAt
    }

    init(url: String, name: String, summary: String = "", icon: String = "", logo: String = "", widgets: [RexSubscriptionWidget] = [], updatedAt: Date = Date()) {
        self.url = url
        self.name = name
        self.summary = summary
        self.icon = icon
        self.logo = logo
        self.widgets = widgets
        self.updatedAt = updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        url = RexJSON.str(c, .url) ?? ""
        name = RexJSON.str(c, .name) ?? ""
        summary = RexJSON.str(c, .summary) ?? ""
        icon = RexJSON.str(c, .icon) ?? ""
        logo = RexJSON.str(c, .logo) ?? ""
        widgets = RexJSON.array(c, .widgets, [RexSubscriptionWidget].self)
        updatedAt = (try? c.decode(Date.self, forKey: .updatedAt)) ?? Date()
    }
}

// MARK: - 模块元数据

struct RexWidgetOption: Codable, Hashable {
    var title: String
    var value: String

    enum CodingKeys: String, CodingKey { case title, value }

    init(title: String, value: String) {
        self.title = title
        self.value = value
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = RexJSON.str(c, .title) ?? ""
        value = RexJSON.str(c, .value) ?? ""
    }
}

struct RexWidgetParam: Codable, Hashable, Identifiable {
    var name: String
    var title: String
    var summary: String
    var type: String
    var value: String
    var enumOptions: [RexWidgetOption]
    var values: [String]

    var id: String { name }

    enum CodingKeys: String, CodingKey {
        case name, title, summary = "description", type, value, enumOptions, values
    }

    init(name: String, title: String = "", summary: String = "", type: String = "input", value: String = "", enumOptions: [RexWidgetOption] = [], values: [String] = []) {
        self.name = name
        self.title = title
        self.summary = summary
        self.type = type
        self.value = value
        self.enumOptions = enumOptions
        self.values = values
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = RexJSON.str(c, .name) ?? ""
        title = RexJSON.str(c, .title) ?? ""
        summary = RexJSON.str(c, .summary) ?? ""
        type = RexJSON.str(c, .type) ?? "input"
        value = RexJSON.str(c, .value) ?? ""
        enumOptions = RexJSON.array(c, .enumOptions, [RexWidgetOption].self)
        values = RexJSON.stringArray(c, .values)
        if title.isEmpty { title = name }
    }

    var displayTitle: String { title.isEmpty ? name : title }
}

struct RexWidgetModule: Codable, Identifiable, Hashable {
    var id: String
    var title: String
    var summary: String
    var functionName: String
    var type: String
    var params: [RexWidgetParam]
    var sectionMode: Bool
    var requiresWebView: Bool
    var cacheDuration: Int

    enum CodingKeys: String, CodingKey {
        case id, title, summary = "description", functionName, type, params, sectionMode, requiresWebView, cacheDuration
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let rawID = RexJSON.str(c, .id) ?? ""
        let rawFn = RexJSON.str(c, .functionName) ?? ""
        functionName = rawFn.isEmpty ? rawID : rawFn
        id = rawID.isEmpty ? functionName : rawID
        title = RexJSON.str(c, .title) ?? ""
        summary = RexJSON.str(c, .summary) ?? ""
        type = RexJSON.str(c, .type) ?? "video"
        params = RexJSON.array(c, .params, [RexWidgetParam].self)
        sectionMode = RexJSON.bool(c, .sectionMode) ?? false
        requiresWebView = RexJSON.bool(c, .requiresWebView) ?? false
        cacheDuration = RexJSON.int(c, .cacheDuration) ?? 0
        if title.isEmpty { title = functionName }
    }

    var isStream: Bool { type.lowercased() == "stream" }
}

struct RexWidgetSearch: Codable, Hashable {
    var functionName: String
    var params: [RexWidgetParam]

    enum CodingKeys: String, CodingKey { case functionName, params }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        functionName = RexJSON.str(c, .functionName) ?? "search"
        params = RexJSON.array(c, .params, [RexWidgetParam].self)
    }
}

struct RexWidgetMetadata: Codable, Hashable {
    var id: String
    var title: String
    var summary: String
    var author: String
    var site: String
    var version: String
    var requiredVersion: String
    var logo: String
    var icon: String
    var modules: [RexWidgetModule]
    var search: RexWidgetSearch?
    var globalParams: [RexWidgetParam]
    var detailCacheDuration: Int

    /// 模块自带图标：优先用元数据里的 icon/iconurl，其次 logo。
    /// 订阅清单里的 widget.icon 往往是订阅作者共用的一张图，不能代表单个模块。
    var displayIconURL: String {
        if !icon.isEmpty { return icon }
        if !logo.isEmpty { return logo }
        return ""
    }

    enum CodingKeys: String, CodingKey {
        case id, title, summary = "description", author, site, version, requiredVersion
        case logo, icon = "iconurl", iconAlt = "icon"
        case modules, search, globalParams, detailCacheDuration
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = RexJSON.str(c, .id) ?? ""
        title = RexJSON.str(c, .title) ?? ""
        summary = RexJSON.str(c, .summary) ?? ""
        author = RexJSON.str(c, .author) ?? ""
        site = RexJSON.str(c, .site) ?? ""
        version = RexJSON.str(c, .version) ?? ""
        requiredVersion = RexJSON.str(c, .requiredVersion) ?? ""
        logo = RexJSON.str(c, .logo) ?? ""
        let altIcon = RexJSON.str(c, .iconAlt) ?? ""
        let mainIcon = RexJSON.str(c, .icon) ?? ""
        icon = altIcon.isEmpty ? mainIcon : altIcon
        modules = RexJSON.array(c, .modules, [RexWidgetModule].self)
        search = try? c.decodeIfPresent(RexWidgetSearch.self, forKey: .search)
        globalParams = RexJSON.array(c, .globalParams, [RexWidgetParam].self)
        detailCacheDuration = RexJSON.int(c, .detailCacheDuration) ?? 0
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(title, forKey: .title)
        try c.encode(summary, forKey: .summary)
        try c.encode(author, forKey: .author)
        try c.encode(site, forKey: .site)
        try c.encode(version, forKey: .version)
        try c.encode(requiredVersion, forKey: .requiredVersion)
        try c.encode(logo, forKey: .logo)
        try c.encode(icon, forKey: .icon)
        try c.encode(modules, forKey: .modules)
        try c.encodeIfPresent(search, forKey: .search)
        try c.encode(globalParams, forKey: .globalParams)
        try c.encode(detailCacheDuration, forKey: .detailCacheDuration)
    }
}

// MARK: - 条目 / 资源

struct RexWidgetItem: Codable, Hashable, Identifiable {
    var id: String
    var title: String
    var type: String
    var coverUrl: String
    var posterPath: String
    var backdropPath: String
    var releaseDate: String
    var mediaType: String
    var rating: String
    var genreTitle: String
    var duration: String
    var summary: String
    var videoUrl: String
    var link: String
    var episode: String
    var playerType: String
    var childItems: [RexWidgetItem]
    var episodeItems: [RexWidgetItem]
    var relatedItems: [RexWidgetItem]

    enum CodingKeys: String, CodingKey {
        case id, title, type, coverUrl, posterPath, backdropPath, releaseDate, mediaType
        case rating, genreTitle, duration, summary = "description", videoUrl, link, episode
        case playerType, childItems, episodeItems, relatedItems
    }

    init(id: String, title: String, coverUrl: String = "", link: String = "", videoUrl: String = "", episodeItems: [RexWidgetItem] = []) {
        self.id = id
        self.title = title
        self.type = ""
        self.coverUrl = coverUrl
        self.posterPath = ""
        self.backdropPath = ""
        self.releaseDate = ""
        self.mediaType = ""
        self.rating = ""
        self.genreTitle = ""
        self.duration = ""
        self.summary = ""
        self.videoUrl = videoUrl
        self.link = link
        self.episode = ""
        self.playerType = ""
        self.childItems = []
        self.episodeItems = episodeItems
        self.relatedItems = []
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = RexJSON.str(c, .id) ?? ""
        title = RexJSON.str(c, .title) ?? ""
        type = RexJSON.str(c, .type) ?? ""
        coverUrl = RexJSON.str(c, .coverUrl) ?? ""
        posterPath = RexJSON.str(c, .posterPath) ?? ""
        backdropPath = RexJSON.str(c, .backdropPath) ?? ""
        releaseDate = RexJSON.str(c, .releaseDate) ?? ""
        mediaType = RexJSON.str(c, .mediaType) ?? ""
        rating = RexJSON.str(c, .rating) ?? ""
        genreTitle = RexJSON.str(c, .genreTitle) ?? ""
        duration = RexJSON.str(c, .duration) ?? ""
        summary = RexJSON.str(c, .summary) ?? ""
        videoUrl = RexJSON.str(c, .videoUrl) ?? ""
        link = RexJSON.str(c, .link) ?? ""
        episode = RexJSON.str(c, .episode) ?? ""
        playerType = RexJSON.str(c, .playerType) ?? ""
        childItems = RexJSON.array(c, .childItems, [RexWidgetItem].self)
        episodeItems = RexJSON.array(c, .episodeItems, [RexWidgetItem].self)
        relatedItems = RexJSON.array(c, .relatedItems, [RexWidgetItem].self)
        if id.isEmpty { id = link.isEmpty ? title : link }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(title, forKey: .title)
        try c.encode(type, forKey: .type)
        try c.encode(coverUrl, forKey: .coverUrl)
        try c.encode(posterPath, forKey: .posterPath)
        try c.encode(backdropPath, forKey: .backdropPath)
        try c.encode(releaseDate, forKey: .releaseDate)
        try c.encode(mediaType, forKey: .mediaType)
        try c.encode(rating, forKey: .rating)
        try c.encode(genreTitle, forKey: .genreTitle)
        try c.encode(duration, forKey: .duration)
        try c.encode(summary, forKey: .summary)
        try c.encode(videoUrl, forKey: .videoUrl)
        try c.encode(link, forKey: .link)
        try c.encode(episode, forKey: .episode)
        try c.encode(playerType, forKey: .playerType)
        try c.encode(childItems, forKey: .childItems)
        try c.encode(episodeItems, forKey: .episodeItems)
        try c.encode(relatedItems, forKey: .relatedItems)
    }

    var imageURL: String { coverUrl.isEmpty ? posterPath : coverUrl }
    var displayTitle: String { title.isEmpty ? "未命名" : title }
    var yearText: String { String(releaseDate.prefix(4)) }
    var metaLine: String {
        [yearText, genreTitle, duration].filter { !$0.isEmpty }.joined(separator: " · ")
    }
    var children: [RexWidgetItem] {
        if !episodeItems.isEmpty { return episodeItems }
        if !childItems.isEmpty { return childItems }
        return relatedItems
    }
}

struct RexWidgetResource: Codable, Hashable, Identifiable {
    var name: String
    var summary: String
    var url: String
    var playerType: String
    var customHeaders: [String: String] = [:]

    var id: String { name + "|" + url }

    enum CodingKeys: String, CodingKey { case name, summary = "description", url, playerType, customHeaders }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = RexJSON.str(c, .name) ?? ""
        summary = RexJSON.str(c, .summary) ?? ""
        url = RexJSON.str(c, .url) ?? ""
        playerType = RexJSON.str(c, .playerType) ?? ""
        customHeaders = (try? c.decodeIfPresent([String: String].self, forKey: .customHeaders)) ?? [:]
        if name.isEmpty { name = "线路" }
    }

    init(name: String, summary: String = "", url: String, playerType: String = "app", customHeaders: [String: String] = [:]) {
        self.name = name
        self.summary = summary
        self.url = url
        self.playerType = playerType
        self.customHeaders = customHeaders
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(name, forKey: .name)
        try c.encode(summary, forKey: .summary)
        try c.encode(url, forKey: .url)
        try c.encode(playerType, forKey: .playerType)
        try c.encode(customHeaders, forKey: .customHeaders)
    }

    static func == (lhs: RexWidgetResource, rhs: RexWidgetResource) -> Bool {
        lhs.name == rhs.name && lhs.summary == rhs.summary && lhs.url == rhs.url
            && lhs.playerType == rhs.playerType && lhs.customHeaders == rhs.customHeaders
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(name)
        hasher.combine(url)
        hasher.combine(playerType)
    }
}

struct RexWidgetSearchHit: Identifiable, Equatable {
    let id: String
    let widgetURL: String
    let widgetTitle: String
    let item: RexWidgetItem
}

import Foundation
import Combine
import CryptoKit

enum RexResourceCategory: String, CaseIterable, Identifiable {
    case cloud = "网盘与 NAS"
    case mediaServer = "媒体服务器"
    case music = "音乐"
    case cat = "猫源"
    case device = "当前设备"

    var id: String { rawValue }

    var kinds: [RexResourceKind] {
        RexResourceKind.allCases.filter { $0.category == self }
    }
}

enum RexResourceKind: String, CaseIterable, Codable, Identifiable {
    // 网盘与 NAS
    case pan115 = "115"
    case webdav = "WebDAV"
    case smb = "SMB"
    case guangya = "光鸭云盘"
    case baidu = "百度云盘"
    case onedrive = "OneDrive"
    case nas = "NAS"
    case feiniu = "飞牛"

    // 媒体服务器
    case drivemby = "Drivemby"
    case emby = "Emby"
    case jellyfin = "Jellyfin"
    case plex = "Plex"

    // 音乐
    case navidrome = "Navidrome"
    case subsonic = "Subsonic"
    case appleMusic = "Apple Music"
    case audiobookshelf = "Audiobookshelf"

    // 猫源
    case catSource = "猫源"

    // 当前设备
    case local = "当前设备"

    var id: String { rawValue }

    var category: RexResourceCategory {
        switch self {
        case .pan115, .webdav, .smb, .guangya, .baidu, .onedrive, .nas, .feiniu:
            return .cloud
        case .drivemby, .emby, .jellyfin, .plex:
            return .mediaServer
        case .navidrome, .subsonic, .appleMusic, .audiobookshelf:
            return .music
        case .catSource:
            return .cat
        case .local:
            return .device
        }
    }

    var symbol: String {
        switch self {
        case .pan115: return "externaldrive.fill"
        case .webdav: return "globe"
        case .smb: return "desktopcomputer"
        case .guangya, .baidu, .onedrive: return "cloud.fill"
        case .nas, .feiniu: return "server.rack"
        case .drivemby, .emby: return "play.rectangle.fill"
        case .jellyfin: return "play.tv.fill"
        case .plex: return "play.square.fill"
        case .navidrome, .subsonic: return "music.note.list"
        case .appleMusic: return "music.note"
        case .audiobookshelf: return "book.fill"
        case .catSource: return "pawprint.fill"
        case .local: return "folder.fill"
        }
    }

    var tintHex: UInt32 {
        switch self {
        case .pan115: return 0x3A8DDE
        case .webdav: return 0x5B8DFF
        case .smb: return 0x6C8DE8
        case .guangya, .baidu, .onedrive: return 0x4E9BF0
        case .nas, .feiniu: return 0x6C8DE8
        case .drivemby, .emby: return 0x4C9D7E
        case .jellyfin: return 0x8B7BE8
        case .plex: return 0xE8B85A
        case .navidrome, .subsonic: return 0xE8875A
        case .appleMusic: return 0xE85C6A
        case .audiobookshelf: return 0x8B6CF5
        case .catSource: return 0xE8875A
        case .local: return 0xE8875A
        }
    }

    var placeholder: String {
        switch self {
        case .pan115: return "115 账号 Cookie 或访问地址"
        case .webdav: return "https://example.com/dav"
        case .smb: return "smb://192.168.1.10/media"
        case .guangya: return "光鸭云盘访问地址"
        case .baidu: return "百度网盘访问地址"
        case .onedrive: return "OneDrive 访问地址"
        case .nas: return "nas://192.168.1.10"
        case .feiniu: return "http://192.168.1.10:5666"
        case .drivemby: return "http://192.168.1.10:8096"
        case .emby: return "http://192.168.1.10:8096"
        case .jellyfin: return "http://192.168.1.10:8096"
        case .plex: return "http://192.168.1.10:32400"
        case .navidrome: return "http://192.168.1.10:4533"
        case .subsonic: return "http://192.168.1.10:4040"
        case .appleMusic: return "Apple Music 媒体资料库"
        case .audiobookshelf: return "http://192.168.1.10:13378"
        case .catSource: return "https://example.com/index.js.md5"
        case .local: return "/var/mobile/Media"
        }
    }
}

enum CatSourceStatus: String, Codable {
    case verified = "已验证"
    case mismatch = "校验失败"
    case unreachable = "无法访问"
    case unchecked = "未验证"
}

struct CatSourceCheckResult {
    let jsURL: String
    let md5: String?
    let status: CatSourceStatus
}

struct CatSourcePreset: Identifiable {
    let id = UUID()
    let name: String
    let url: String
}

enum CatSourceResolver {
    /// 快捷预置（仅方便一键填入，不影响自由输入任意 index.js.md5 地址）
    static let presets: [CatSourcePreset] = [
        CatSourcePreset(name: "唐三", url: "https://9280.kstore.space/ceshi/index.js.md5"),
        CatSourcePreset(name: "豆儿", url: "https://woleigedouer:woleigedouer@catpaw.douer.me/index.js.md5"),
        CatSourcePreset(name: "彩豆", url: "https://raw.githubusercontent.com/fiihxrt/cat/refs/heads/main/index.js.md5"),
        CatSourcePreset(name: "路遥", url: "https://raw.githubusercontent.com/Darklessing/catvod/refs/heads/main/luyett/index.js.md5"),
        CatSourcePreset(name: "YouTube国漫", url: "https://raw.githubusercontent.com/puzhanrui/youtube-cat-source/main/youtube.js")
    ]

    private static func splitCredentials(_ raw: String) -> (url: URL, authHeader: String?)? {
        guard var comps = URLComponents(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
        let user = comps.user ?? ""
        let pass = comps.password ?? ""
        comps.user = nil
        comps.password = nil
        guard let url = comps.url else { return nil }
        var header: String? = nil
        if !user.isEmpty || !pass.isEmpty {
            let token = Data("\(user):\(pass)".utf8).base64EncodedString()
            header = "Basic \(token)"
        }
        return (url, header)
    }

    private static func fetch(_ url: URL, auth: String?) async throws -> Data {        var request = URLRequest(url: url)
        request.timeoutInterval = 30
        request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        if let auth = auth {
            request.setValue(auth, forHTTPHeaderField: "Authorization")
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return data
    }

    /// 猫源地址一般是 index.js.md5：文件里写着 JS 的 MD5，JS 本体在同目录去掉 .md5。
    /// 也兼容直接给 index.js，以及没有 .md5 校验文件、只提供 JS 本体的第三方猫源。
    static func resolve(_ raw: String) async -> CatSourceCheckResult {
        guard let (baseURL, auth) = splitCredentials(raw) else {
            return CatSourceCheckResult(jsURL: raw, md5: nil, status: .unreachable)
        }
        let baseString = baseURL.absoluteString
        let isMd5 = baseString.hasSuffix(".md5")
        let jsURLString = isMd5 ? String(baseString.dropLast(4)) : baseString
        let md5URLString = isMd5 ? baseString : baseString + ".md5"
        guard let jsURL = URL(string: jsURLString), let md5URL = URL(string: md5URLString) else {
            return CatSourceCheckResult(jsURL: jsURLString, md5: nil, status: .unreachable)
        }
        // .md5 是可选的：取不到时降级为「未验证」，只要 JS 本体能下载就允许添加使用
        let expectedMD5: String? = (try? await fetch(md5URL, auth: auth)).flatMap { data in
            let text = (String(data: data, encoding: .utf8) ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            guard text.count >= 32, text.prefix(32).allSatisfy({ "0123456789abcdef".contains($0) }) else {
                return nil
            }
            return String(text.prefix(32))
        }
        guard let jsData = try? await fetch(jsURL, auth: auth) else {
            return CatSourceCheckResult(jsURL: jsURLString, md5: nil, status: .unreachable)
        }
        guard let expected = expectedMD5 else {
            return CatSourceCheckResult(jsURL: jsURLString, md5: nil, status: .unchecked)
        }
        let actual = Insecure.MD5.hash(data: jsData)
            .map { String(format: "%02x", $0) }
            .joined()
        return CatSourceCheckResult(jsURL: jsURLString, md5: expected, status: actual == expected ? .verified : .mismatch)
    }

    /// 去掉地址里的账号密码与 .md5 后缀，便于比较同一个猫源。
    static func normalizedAddress(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let scheme = s.range(of: "://") {
            let rest = s[scheme.upperBound...]
            if let at = rest.firstIndex(of: "@") {
                s = String(s[..<scheme.upperBound]) + String(rest[rest.index(after: at)...])
            }
        }
        if s.hasSuffix(".md5") { s = String(s.dropLast(4)) }
        return s
    }

    /// 模块页里的条目地址是否是猫源 bundle。
    /// 结构驱动：认 index.js / index.js.md5 / 任意 .js.md5，不绑定特定域名或预置。
    static func looksLikeCatSourceURL(_ raw: String) -> Bool {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return false }
        if presets.contains(where: { $0.url == s }) { return true }
        let norm = normalizedAddress(s).lowercased()
        if norm.hasSuffix("/index.js") || norm.hasSuffix(".js.md5") || norm.hasSuffix(".md5") { return true }
        return false
    }

    /// 在模块页点击唐三 / 豆儿等猫源条目时，转换成猫源详情页需要的资源。
    static func catSourceResource(forURL url: String, title: String) -> RexResource? {
        guard looksLikeCatSourceURL(url) else { return nil }
        let norm = normalizedAddress(url)
        if let existing = RexResourceStore.shared.resources.first(where: {
            $0.kind == .catSource && normalizedAddress($0.address) == norm
        }) {
            return existing
        }
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return RexResource(
            id: UUID(),
            name: name.isEmpty ? "猫源" : name,
            kind: .catSource,
            address: url,
            createdAt: Date()
        )
    }
}

struct RexResource: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var kind: RexResourceKind
    var address: String
    var createdAt: Date
    var resolvedAddress: String? = nil
    var md5: String? = nil
    var catStatus: CatSourceStatus? = nil

    /// 隐藏地址里的账号密码
    var displayAddress: String {
        guard var comps = URLComponents(string: address) else { return address }
        if comps.user != nil || comps.password != nil {
            comps.user = "••••"
            comps.password = "••••"
            return comps.string ?? address
        }
        return address
    }
}

final class RexResourceStore: ObservableObject {
    static let shared = RexResourceStore()
    /// 资源库内容或显隐开关变化时发出，搜索层据此清空缓存并重新联动
    static let didChangeNotification = Notification.Name("RexResourceStoreDidChange")

    @Published private(set) var resources: [RexResource] = []
    /// 用户在「资源库分组」里关闭的分组（存 RexResourceCategory.rawValue 或 "模块"）
    @Published private(set) var hiddenGroupKeys: Set<String> = []
    /// 用户在分组展开后单独关闭的某个猫源 / 模块 / 资源（存资源 UUID 或模块 URL）
    @Published private(set) var hiddenItemKeys: Set<String> = []

    private let storageKeyBase = "rex.resources.v2"
    private let hiddenGroupsKeyBase = "rex.library.hiddenGroups.v1"
    private let hiddenItemsKeyBase = "rex.library.hiddenItems.v1"
    private var envObserver: NSObjectProtocol?

    private var storageKey: String { RexEnvironmentScope.key(storageKeyBase) }
    private var hiddenGroupsKey: String { RexEnvironmentScope.key(hiddenGroupsKeyBase) }
    private var hiddenItemsKey: String { RexEnvironmentScope.key(hiddenItemsKeyBase) }

    init() {
        load()
        envObserver = NotificationCenter.default.addObserver(
            forName: RexEnvironmentScope.didChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.load()
        }
    }

    /// 复制环境时把源环境的资源库配置复制到新环境（观影记录不复制）
    func copyResources(from sourceEnvID: String, to targetEnvID: String) {
        let sourceKey = RexEnvironmentScope.key(storageKeyBase, environmentID: sourceEnvID)
        guard let data = UserDefaults.standard.data(forKey: sourceKey) else { return }
        let targetKey = RexEnvironmentScope.key(storageKeyBase, environmentID: targetEnvID)
        UserDefaults.standard.set(data, forKey: targetKey)
        let sourceHidden = RexEnvironmentScope.key(hiddenGroupsKeyBase, environmentID: sourceEnvID)
        let targetHidden = RexEnvironmentScope.key(hiddenGroupsKeyBase, environmentID: targetEnvID)
        if let hidden = UserDefaults.standard.stringArray(forKey: sourceHidden) {
            UserDefaults.standard.set(hidden, forKey: targetHidden)
        }
        let sourceHiddenItems = RexEnvironmentScope.key(hiddenItemsKeyBase, environmentID: sourceEnvID)
        let targetHiddenItems = RexEnvironmentScope.key(hiddenItemsKeyBase, environmentID: targetEnvID)
        if let hidden = UserDefaults.standard.stringArray(forKey: sourceHiddenItems) {
            UserDefaults.standard.set(hidden, forKey: targetHiddenItems)
        }
        if targetEnvID == RexEnvironmentScope.currentID {
            load()
        }
    }

    @discardableResult
    func add(name: String, kind: RexResourceKind, address: String,
             resolvedAddress: String? = nil, md5: String? = nil,
             catStatus: CatSourceStatus? = nil) -> RexResource? {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedAddress = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty, !trimmedAddress.isEmpty else { return nil }
        let resource = RexResource(
            id: UUID(),
            name: trimmedName,
            kind: kind,
            address: trimmedAddress,
            createdAt: Date(),
            resolvedAddress: resolvedAddress,
            md5: md5,
            catStatus: catStatus
        )
        resources.append(resource)
        persist()
        if kind == .catSource {
            CatSourceWarmup.prepare(resource)
        }
        return resource
    }

    func rename(_ resource: RexResource, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let index = resources.firstIndex(where: { $0.id == resource.id }) else { return }
        resources[index].name = trimmed
        persist()
    }

    func updateCatCheck(for id: UUID, result: CatSourceCheckResult) {
        guard let index = resources.firstIndex(where: { $0.id == id }) else { return }
        resources[index].resolvedAddress = result.jsURL
        resources[index].md5 = result.md5
        resources[index].catStatus = result.status
        persist()
    }

    func remove(_ resource: RexResource) {
        resources.removeAll { $0.id == resource.id }
        persist()
    }

    /// 长按拖动调整资源顺序：把 source 移到 target 所在的索引位置后持久化。
    func move(_ source: RexResource, to target: RexResource) {
        guard let from = resources.firstIndex(where: { $0.id == source.id }),
              let to = resources.firstIndex(where: { $0.id == target.id }),
              from != to else { return }
        let moved = resources.remove(at: from)
        resources.insert(moved, at: to)
        persist()
    }

    /// 搜索页可见的猫源：与资源库「猫源」分组开关、单项开关完全联动。
    /// 新增任意猫源后无需单独适配，只要资源库里可见就会自动参与搜索。
    var searchableCatSources: [RexResource] {
        resources.filter { resource in
            resource.kind == .catSource &&
            isGroupVisible(resource.kind.category.rawValue) &&
            isItemVisible(resource.id.uuidString)
        }
    }

    /// 模块是否在资源库里可见（供模块搜索按 URL 过滤）
    func isModuleVisible(_ url: String) -> Bool {
        isGroupVisible("模块") && isItemVisible(url)
    }

    /// 分组显隐开关（key 为 RexResourceCategory.rawValue 或 "模块"）
    func isGroupVisible(_ key: String) -> Bool {
        !hiddenGroupKeys.contains(key)
    }

    func setGroupVisible(_ key: String, visible: Bool) {
        if visible {
            hiddenGroupKeys.remove(key)
        } else {
            hiddenGroupKeys.insert(key)
        }
        persistHiddenGroups()
    }

    /// 单个条目显隐开关（key 为 RexResource.id.uuidString 或 RexSubscriptionWidget.url）
    func isItemVisible(_ key: String) -> Bool {
        !hiddenItemKeys.contains(key)
    }

    func setItemVisible(_ key: String, visible: Bool) {
        if visible {
            hiddenItemKeys.remove(key)
        } else {
            hiddenItemKeys.insert(key)
        }
        persistHiddenItems()
    }

    private func persistHiddenGroups() {
        UserDefaults.standard.set(Array(hiddenGroupKeys), forKey: hiddenGroupsKey)
        notifyChanged()
    }

    private func persistHiddenItems() {
        UserDefaults.standard.set(Array(hiddenItemKeys), forKey: hiddenItemsKey)
        notifyChanged()
    }

    private func notifyChanged() {
        NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
    }

    private func load() {
        // 切换环境时重新读取该环境自己的资源库
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let saved = try? JSONDecoder().decode([RexResource].self, from: data) else {
            resources = []
            hiddenGroupKeys = Set(UserDefaults.standard.stringArray(forKey: hiddenGroupsKey) ?? [])
            hiddenItemKeys = Set(UserDefaults.standard.stringArray(forKey: hiddenItemsKey) ?? [])
            return
        }
        resources = saved
        hiddenGroupKeys = Set(UserDefaults.standard.stringArray(forKey: hiddenGroupsKey) ?? [])
        hiddenItemKeys = Set(UserDefaults.standard.stringArray(forKey: hiddenItemsKey) ?? [])
        notifyChanged()
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(resources) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
        notifyChanged()
    }
}

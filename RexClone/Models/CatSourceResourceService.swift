import Foundation
import Combine
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// 播放资源清晰度分组（对应猫源影片详情里的 4K / 1080P / 其他）
enum CatSourceQuality: String, CaseIterable, Identifiable, Hashable {
    case uhd4k = "4K"
    case fhd1080 = "1080P"
    case other = "其他"

    var id: String { rawValue }
}

/// 播放资源网盘分类（对应详情页播放资源的标签：115 / 夸克 / UC / 百度 / 阿里 / 迅雷 / 移动 / 天翼 / 光鸭 / 123 / 其他）
enum CatSourcePanCategory: String, CaseIterable, Identifiable, Hashable {
    case pan115 = "115"
    case quark = "夸克"
    case uc = "UC"
    case baidu = "百度"
    case ali = "阿里"
    case xunlei = "迅雷"
    case yidong = "移动"
    case tianyi = "天翼"
    case guangya = "光鸭"
    case pan123 = "123"
    case other = "其他"

    var id: String { rawValue }

    /// 从识别出的网盘名映射到分类
    static func from(panName: String) -> CatSourcePanCategory {
        switch panName {
        case "115": return .pan115
        case "夸克": return .quark
        case "UC": return .uc
        case "百度": return .baidu
        case "阿里": return .ali
        case "迅雷": return .xunlei
        case "移动": return .yidong
        case "天翼": return .tianyi
        case "光鸭": return .guangya
        case "123": return .pan123
        default: return .other
        }
    }
}

/// 播放资源网盘标签顺序（用户可在标签栏调整顺序，持久化到 UserDefaults）
final class CatSourcePanOrderStore: ObservableObject {
    static let shared = CatSourcePanOrderStore()
    private let defaultsKey = "rex.playResource.panOrder"

    @Published var order: [CatSourcePanCategory] {
        didSet { save() }
    }

    private init() {
        let saved = UserDefaults.standard.stringArray(forKey: defaultsKey) ?? []
        var list: [CatSourcePanCategory] = []
        for raw in saved {
            if let cat = CatSourcePanCategory(rawValue: raw), !list.contains(cat) {
                list.append(cat)
            }
        }
        for cat in CatSourcePanCategory.allCases where !list.contains(cat) {
            list.append(cat)
        }
        order = list
    }

    private func save() {
        UserDefaults.standard.set(order.map { $0.rawValue }, forKey: defaultsKey)
    }

    func moveUp(_ category: CatSourcePanCategory) {
        guard let index = order.firstIndex(of: category), index > 0 else { return }
        order.swapAt(index, index - 1)
    }

    func moveDown(_ category: CatSourcePanCategory) {
        guard let index = order.firstIndex(of: category), index < order.count - 1 else { return }
        order.swapAt(index, index + 1)
    }

    func reset() {
        order = CatSourcePanCategory.allCases
    }
}

/// 从猫源内置搜索站点（盘搜 / TG搜 / 迷影 / 盘迷 …）返回的一条播放资源
struct CatSourcePlayResource: Identifiable, Hashable {
    let id: String
    let sourceKey: String
    let sourceName: String
    /// 源内站点原始 key（不带 nodejs_ 前缀）
    let siteID: String
    let siteType: Int
    let siteName: String
    /// 搜索结果的来源/分组（例如 Drivemby (5) / 夸克 (5)）
    let groupName: String
    /// 识别出的网盘名称（夸克 / 百度 / 115 / 迅雷 …）
    let panName: String
    let title: String
    let shareID: String
    let pic: String
    let quality: CatSourceQuality
    let tags: [String]
    let sizeText: String
    let bitrateText: String
    let isAudio: Bool

    var groupKey: String { "\(sourceKey)|\(siteID)|\(groupName)|\(panName)" }

    /// 网盘分类（未识别出的归到「其他」）
    var panCategory: CatSourcePanCategory { CatSourcePanCategory.from(panName: panName) }

    /// 卡片主标题（对应视频里的 Dolby Vision / HDR 10 / 4K）
    var badgeTitle: String {
        let order = ["Dolby Vision", "HDR 10+", "HDR 10", "Dolby Atmos", "HDR", "REMUX", "高码率", "4K", "1080P"]
        for name in order where tags.contains(name) {
            return name
        }
        return quality.rawValue
    }

    /// 网盘 + 大小 + 码率
    var metaLine: String {
        var parts: [String] = []
        if !panName.isEmpty { parts.append(panName) }
        if !sizeText.isEmpty { parts.append(sizeText) }
        if !bitrateText.isEmpty { parts.append(bitrateText) }
        return parts.joined(separator: " · ")
    }
}

/// 同一来源 / 网盘下的一组资源（点击卡片后弹出的半屏列表）
struct CatSourceResourceGroup: Identifiable, Hashable {
    let id: String
    let sourceName: String
    let groupName: String
    let panName: String
    let quality: CatSourceQuality
    let resources: [CatSourcePlayResource]

    var videoResources: [CatSourcePlayResource] { resources.filter { !$0.isAudio } }
    var audioResources: [CatSourcePlayResource] { resources.filter { $0.isAudio } }

    var displayTitle: String {
        groupName.isEmpty ? panName : groupName
    }
}

enum CatSourcePlayTarget {
    case stream(url: String, headers: [String: String])
    case web(url: String)
}

/// 通过内嵌的猫源 Node 服务调用源自己的搜索站点（`/spider/<key>/<type>/search`、`/category`、`/detail`、`/play`），
/// 复刻猫源影片详情页「播放资源」的网盘/TG 资源搜索与分组展示。
final class CatSourceResourceService {
    static let shared = CatSourceResourceService()

    private static let searchSiteWhitelist: Set<String> = [
        "pansou", "quanpansou", "tgsou", "tgchannel", "miniyingshi", "jjsou",
        "soaihaiyin", "soaipansoo", "soaiquanpan", "soaiqupanshe",
        "pan123ziyuan", "fake115share", "sokaka"
    ]

    private init() {}

    // MARK: - 搜索

    func search(
        title: String,
        resources: [RexResource],
        onUpdate: (([CatSourcePlayResource]) -> Void)? = nil
    ) async -> [CatSourcePlayResource] {
        let q = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        let started = Date()
        var all: [CatSourcePlayResource] = []
        var seen = Set<String>()
        for resource in resources {
            if Task.isCancelled { break }
            let found = await searchSource(title: q, resource: resource)
            for item in found where seen.insert(item.id).inserted {
                all.append(item)
            }
            if !found.isEmpty { onUpdate?(all) }
        }
        RexLog.info(.cat, "播放资源搜索 \"\(q)\": \(all.count) 条 · \(Int(Date().timeIntervalSince(started) * 1000))ms")
        return all
    }

    private func searchSource(title: String, resource: RexResource) async -> [CatSourcePlayResource] {
        guard let bundle = await CatSourceService.shared.bundle(for: resource) else { return [] }
        let sites = Self.searchSites(from: bundle)
        guard !sites.isEmpty, !bundle.sourceScript.isEmpty else { return [] }
        let sourceKey = CatSourceConfigStore.key(forAddress: resource.address)
        let port: Int
        do {
            port = try await CatSourceNodeRuntime.shared.servicePort(sourceKey: sourceKey, script: bundle.sourceScript)
        } catch {
            RexLog.warn(.cat, "播放资源：猫源节点不可用 \(resource.name)：\(error.localizedDescription)")
            return []
        }
        let sourceName = resource.name
        return await withTaskGroup(of: [CatSourcePlayResource].self) { group in
            for site in sites {
                group.addTask {
                    await self.searchSite(port: port, site: site, title: title, sourceKey: sourceKey, sourceName: sourceName)
                }
            }
            var out: [CatSourcePlayResource] = []
            for await list in group { out.append(contentsOf: list) }
            return out
        }
    }

    private func searchSite(port: Int, site: CatSourceSite, title: String, sourceKey: String, sourceName: String) async -> [CatSourcePlayResource] {
        let rawKey = Self.rawKey(site.id)
        guard !rawKey.isEmpty else { return [] }
        let type = max(site.type, 0)
        let base = "http://127.0.0.1:\(port)/spider/\(rawKey)/\(type)"
        guard let json = await Self.postJSON("\(base)/search", body: ["wd": title, "key": title, "page": 1], timeout: 12),
              let items = Self.listItems(from: json), !items.isEmpty else { return [] }

        var direct: [[String: Any]] = []
        var folders: [(id: String, name: String)] = []
        for item in items.prefix(24) {
            let id = Self.str(item, "vod_id") ?? ""
            let name = Self.str(item, "vod_name") ?? ""
            if Self.isFolder(item) {
                if !id.isEmpty, folders.count < 4, !folders.contains(where: { $0.id == id }) {
                    folders.append((id, name))
                }
            } else if !id.isEmpty {
                direct.append(item)
            }
        }

        var out: [CatSourcePlayResource] = []
        for item in direct {
            let group = Self.str(item, "vod_remarks") ?? site.name
            if let r = Self.makeResource(item, site: site, rawKey: rawKey, sourceKey: sourceKey, sourceName: sourceName, groupName: group) {
                out.append(r)
            }
        }
        guard !folders.isEmpty else { return out }

        let folderResults = await withTaskGroup(of: [CatSourcePlayResource].self) { group in
            for folder in folders {
                group.addTask {
                    guard let json = await Self.postJSON("\(base)/category", body: ["id": folder.id, "page": 1], timeout: 12),
                          let items = Self.listItems(from: json) else { return [] }
                    var list: [CatSourcePlayResource] = []
                    for item in items.prefix(40) {
                        guard !Self.isFolder(item) else { continue }
                        if let r = Self.makeResource(item, site: site, rawKey: rawKey, sourceKey: sourceKey, sourceName: sourceName, groupName: folder.name) {
                            list.append(r)
                        }
                    }
                    return list
                }
            }
            var merged: [CatSourcePlayResource] = []
            for await list in group { merged.append(contentsOf: list) }
            return merged
        }
        out.append(contentsOf: folderResults)
        return out
    }

    static func searchSites(from bundle: CatSourceBundle) -> [CatSourceSite] {
        var out: [CatSourceSite] = []
        var seen = Set<String>()
        for site in bundle.sites {
            let raw = rawKey(site.id)
            let lower = raw.lowercased()
            let name = site.name
            let hit = searchSiteWhitelist.contains(lower)
                || name.contains("搜索")
                || name.contains("盘搜")
                || lower.contains("pansou")
                || lower.contains("search")
            guard hit else { continue }
            if lower.hasPrefix("my") || lower == "pans" { continue }
            guard seen.insert("\(raw)|\(site.type)").inserted else { continue }
            out.append(site)
        }
        return out
    }

    static func rawKey(_ id: String) -> String {
        id.hasPrefix("nodejs_") ? String(id.dropFirst("nodejs_".count)) : id
    }

    // MARK: - 播放解析

    /// 点击资源后：先调源 detail 拿播放线路，再调源 play 解析直链；解析不出则返回打开分享页（源内网页）。
    func resolvePlay(resource: CatSourcePlayResource, catResources: [RexResource]) async -> CatSourcePlayTarget? {
        let targetResource = catResources.first { CatSourceConfigStore.key(forAddress: $0.address) == resource.sourceKey }
        guard let source = targetResource,
              let bundle = await CatSourceService.shared.bundle(for: source),
              !bundle.sourceScript.isEmpty else { return nil }
        let port: Int
        do {
            port = try await CatSourceNodeRuntime.shared.servicePort(sourceKey: resource.sourceKey, script: bundle.sourceScript)
        } catch {
            RexLog.warn(.cat, "播放资源：猫源节点不可用 \(error.localizedDescription)")
            return nil
        }
        let base = "http://127.0.0.1:\(port)/spider/\(resource.siteID)/\(resource.siteType)"
        let origin = "http://127.0.0.1:\(port)"

        // 1) 源自己的 detail：读取 vod_play_from / vod_play_url（不同网盘线路与文件 id）
        var candidates: [(flag: String, id: String)] = []
        for payload: Any in [[resource.shareID] as [String], resource.shareID] {
            guard let detail = await Self.postJSON("\(base)/detail", body: ["id": payload], timeout: 20),
                  let list = Self.listItems(from: detail) else { continue }
            for item in list {
                let froms = (Self.str(item, "vod_play_from") ?? "").components(separatedBy: "$$$")
                let groups = (Self.str(item, "vod_play_url") ?? "").components(separatedBy: "$$$")
                for (gi, group) in groups.enumerated() where !group.isEmpty {
                    let flag = gi < froms.count ? froms[gi] : ""
                    for line in group.components(separatedBy: "#") where !line.isEmpty {
                        let id = Self.episodeID(from: line)
                        if !id.isEmpty { candidates.append((flag, id)) }
                    }
                }
            }
            if !candidates.isEmpty { break }
        }
        for candidate in candidates.prefix(6) {
            if let target = await Self.play(base: base, origin: origin, flag: candidate.flag, id: candidate.id) {
                return target
            }
        }

        // 2) 直接拿分享链接尝试（部分源 play 直接接受分享链接）；都失败则退回到打开源/网盘分享页
        if resource.shareID.lowercased().hasPrefix("http") {
            for flag in Self.playFlags(for: resource) {
                if let target = await Self.play(base: base, origin: origin, flag: flag, id: resource.shareID) {
                    return target
                }
            }
            return .web(url: resource.shareID)
        }
        return nil
    }

    private static func play(base: String, origin: String, flag: String, id: String) async -> CatSourcePlayTarget? {
        guard let json = await postJSON("\(base)/play", body: ["flag": flag, "id": id], timeout: 18) else { return nil }
        return parsePlayTarget(json, origin: origin)
    }

    private static func playFlags(for resource: CatSourcePlayResource) -> [String] {
        let pan = resource.panName
        var list: [String] = []
        let map: [(String, [String])] = [
            ("115", ["115", "115网盘"]),
            ("夸克", ["夸克", "quark"]),
            ("百度", ["百度", "baidu"]),
            ("迅雷", ["迅雷", "xunlei"]),
            ("阿里", ["阿里", "ali"]),
            ("UC", ["UC", "uc"]),
            ("天翼", ["天翼", "tianyi"]),
            ("123", ["123"]),
            ("光鸭", ["光鸭", "guangyapan"]),
            ("移动", ["移动", "yidong"])
        ]
        for (name, flags) in map where pan.contains(name) {
            list.append(contentsOf: flags)
        }
        list.append("原画")
        return Array(list.prefix(3))
    }

    private static func episodeID(from line: String) -> String {
        let parts = line.components(separatedBy: "$")
        if parts.count >= 2, let last = parts.last {
            return last.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return line.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func parsePlayTarget(_ json: [String: Any], origin: String) -> CatSourcePlayTarget? {
        var headers: [String: String] = [:]
        if let h = json["header"] as? [String: Any] {
            for (k, v) in h {
                if let s = v as? String { headers[k] = s }
                else if let n = v as? NSNumber { headers[k] = n.stringValue }
            }
        } else if let h = json["headers"] as? [String: Any] {
            for (k, v) in h {
                if let s = v as? String { headers[k] = s }
                else if let n = v as? NSNumber { headers[k] = n.stringValue }
            }
        }
        guard let raw = extractURL(from: json["url"]) ?? extractURL(from: json["data"]) ?? extractURL(from: json),
              !raw.isEmpty else { return nil }
        var urlString = raw
        if !urlString.lowercased().hasPrefix("http") {
            if urlString.hasPrefix("/") {
                urlString = origin + urlString
            } else {
                return nil
            }
        }
        guard let url = URL(string: urlString), let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return nil }
        return .stream(url: urlString, headers: headers)
    }

    private static func extractURL(from value: Any?) -> String? {
        if let s = value as? String {
            let trimmedAll = s.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmedAll.lowercased().hasPrefix("http") { return trimmedAll }
            for separator in ["$$$", "#"] {
                for part in trimmedAll.components(separatedBy: separator) {
                    let trimmed = part.trimmingCharacters(in: .whitespacesAndNewlines)
                    if trimmed.lowercased().hasPrefix("http") { return trimmed }
                    if let dollar = trimmed.lastIndex(of: "$") {
                        let tail = String(trimmed[trimmed.index(after: dollar)...]).trimmingCharacters(in: .whitespaces)
                        if tail.lowercased().hasPrefix("http") || tail.hasPrefix("/") { return tail }
                    }
                }
            }
            return nil
        }
        if let arr = value as? [Any] {
            for v in arr { if let r = extractURL(from: v) { return r } }
            return nil
        }
        if let dict = value as? [String: Any] {
            for key in ["url", "playUrl", "link", "data"] {
                if let r = extractURL(from: dict[key]) { return r }
            }
        }
        return nil
    }

    // MARK: - 解析工具

    private static func makeResource(_ item: [String: Any], site: CatSourceSite, rawKey: String, sourceKey: String, sourceName: String, groupName: String) -> CatSourcePlayResource? {
        let title = (str(item, "vod_name") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let shareID = (str(item, "vod_id") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, !shareID.isEmpty else { return nil }
        let remarks = str(item, "vod_remarks") ?? ""
        let rawPic = str(item, "vod_pic") ?? ""
        let pic = rawPic.lowercased().hasPrefix("data:") ? "" : rawPic
        let joined = [title, remarks, groupName, site.name].joined(separator: " ")
        let metaText = [remarks, groupName, site.name].joined(separator: " ")
        var pan = detectPan(metaText, allowWeak: true)
        if pan == "网盘" { pan = detectPan(title, allowWeak: false) }
        let trimmedGroup = groupName.trimmingCharacters(in: .whitespacesAndNewlines)
        let group = trimmedGroup.isEmpty ? (remarks.isEmpty ? pan : remarks) : trimmedGroup
        return CatSourcePlayResource(
            id: "\(sourceKey)|\(rawKey)|\(shareID)|\(title)",
            sourceKey: sourceKey,
            sourceName: sourceName,
            siteID: rawKey,
            siteType: max(site.type, 0),
            siteName: site.name,
            groupName: group,
            panName: pan,
            title: title,
            shareID: shareID,
            pic: pic,
            quality: detectQuality(joined),
            tags: detectTags(joined),
            sizeText: detectSize(joined) ?? "",
            bitrateText: detectBitrate(joined) ?? "",
            isAudio: detectAudio("\(title) \(remarks)")
        )
    }

    private static func isFolder(_ item: [String: Any]) -> Bool {
        if let tag = str(item, "vod_tag"), tag == "folder" { return true }
        if let style = item["style"] as? [String: Any], (style["type"] as? String) == "folder" { return true }
        let id = str(item, "vod_id") ?? ""
        if id.hasPrefix("pansou_group@@@") || id.hasPrefix("hy:") || id.hasPrefix("miniyingshi:") || id.hasPrefix("jjsou:") || id.hasPrefix("group") {
            return true
        }
        let name = str(item, "vod_name") ?? ""
        if name.range(of: #"\(\d+\)\s*$"#, options: .regularExpression) != nil { return true }
        return false
    }

    private static func detectPan(_ text: String, allowWeak: Bool = true) -> String {
        let lowered = text.lowercased()
        // 明确的网盘标记（任意位置都认）
        let rules: [(String, [String])] = [
            ("115", ["115网盘", "115.com", "115cdn", "pansou_group@@@115", "115:"]),
            ("夸克", ["夸克", "quark", "pansou_group@@@quark"]),
            ("UC", ["uc网盘", "uc 网盘", "drive.uc.cn", "pansou_group@@@uc", "uc:"]),
            ("百度", ["百度", "baidu", "pansou_group@@@baidu"]),
            ("阿里", ["阿里", "aliyun", "alipan", "pansou_group@@@ali"]),
            ("迅雷", ["迅雷", "xunlei", "thunder", "pansou_group@@@xunlei"]),
            ("天翼", ["天翼", "tianyi", "cloud.189", "189云盘", "pansou_group@@@189"]),
            ("123", ["123网盘", "123 网盘", "123云盘", "123pan", "pansou_group@@@123"]),
            ("光鸭", ["光鸭", "guangya", "pansou_group@@@guangya"]),
            ("移动", ["移动云盘", "中国移动", "139云盘", "caiyun.139", "pansou_group@@@139", "yidong"])
        ]
        for (name, keys) in rules {
            for key in keys where lowered.contains(key) {
                return name
            }
        }
        guard allowWeak else { return "网盘" }
        // 弱标记（只在备注 / 分组名 / 站点名里匹配，避免影片标题误判，如「移动迷宫」）
        let weakRules: [(String, String)] = [
            ("115", #"(?<![0-9])115(?![0-9])"#),
            ("UC", #"(?<![a-z])uc(?![a-z])"#),
            ("百度", #"百度"#),
            ("阿里", #"阿里"#),
            ("迅雷", #"迅雷"#),
            ("移动", #"移动|(?<![0-9])139(?![0-9])"#),
            ("天翼", #"天翼|(?<![0-9])189(?![0-9])"#),
            ("光鸭", #"光鸭"#),
            ("123", #"(?<![0-9])123(?![0-9])"#)
        ]
        for (name, pattern) in weakRules where has(pattern, in: text) {
            return name
        }
        return "网盘"
    }

    private static func has(_ pattern: String, in text: String) -> Bool {
        text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    private static func detectQuality(_ text: String) -> CatSourceQuality {
        if has(#"2160p?"#, in: text)
            || has(#"(?<![a-z0-9])4k(?![a-z0-9])"#, in: text)
            || has(#"(?<![a-z])uhd(?![a-z])"#, in: text)
            || has(#"(?<![a-z])hdr(?:10\+?)?(?![a-z])"#, in: text)
            || has(#"dolby\s*vision|杜比视界"#, in: text)
            || has(#"remux|高码率"#, in: text) {
            return .uhd4k
        }
        if has(#"1080p?"#, in: text) || has(#"(?<![a-z])fhd(?![a-z])"#, in: text) {
            return .fhd1080
        }
        return .other
    }

    private static func detectTags(_ text: String) -> [String] {
        let rules: [(String, String)] = [
            ("Dolby Vision", #"dolby\s*vision|杜比视界"#),
            ("HDR 10+", #"hdr\s*10\+|hdr10\+"#),
            ("HDR 10", #"hdr\s*10(?!\+)|hdr10(?!\+)"#),
            ("HDR", #"(?<![a-z])hdr(?![a-z0-9])"#),
            ("Dolby Atmos", #"atmos|杜比全景声"#),
            ("Dolby", #"杜比|dolby"#),
            ("4K", #"2160p?|(?<![a-z0-9])4k(?![a-z0-9])|(?<![a-z])uhd(?![a-z])"#),
            ("1080P", #"1080p?|(?<![a-z])fhd(?![a-z])"#),
            ("HEVC", #"hevc|h\.?265|x265"#),
            ("10bit", #"10\s*bit"#),
            ("高码率", #"高码率"#),
            ("REMUX", #"remux"#),
            ("蓝光", #"蓝光|blu-?ray"#),
            ("中字", #"中字|中文字幕|中英字幕|双语字幕"#)
        ]
        var out: [String] = []
        for (name, pattern) in rules where has(pattern, in: text) {
            if name == "HDR" && (out.contains("HDR 10") || out.contains("HDR 10+")) { continue }
            if name == "Dolby" && (out.contains("Dolby Vision") || out.contains("Dolby Atmos")) { continue }
            if name == "1080P" && out.contains("4K") { continue }
            if !out.contains(name) { out.append(name) }
        }
        return out
    }

    private static func detectSize(_ text: String) -> String? {
        guard let range = text.range(of: #"\d+(?:\.\d+)?\s*(?:TB|GB|MB)"#, options: [.regularExpression, .caseInsensitive]) else { return nil }
        let raw = String(text[range]).replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        return raw.uppercased()
    }

    private static func detectBitrate(_ text: String) -> String? {
        guard let range = text.range(of: #"\d+(?:\.\d+)?\s*Mbps"#, options: [.regularExpression, .caseInsensitive]) else { return nil }
        let raw = String(text[range]).replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        return raw
    }

    private static func detectAudio(_ text: String) -> Bool {
        let lower = text.lowercased()
        let extensions = [".mp3", ".flac", ".wav", ".m4a", ".aac", ".ape", ".ogg"]
        if extensions.contains(where: { lower.contains($0) }) { return true }
        let keywords = ["原声带", "原声", "ost", "soundtrack", "音频", "纯音乐", "配乐", "主题曲"]
        return keywords.contains(where: { lower.contains($0) })
    }

    // MARK: - JSON / HTTP

    private static func postJSON(_ urlString: String, body: [String: Any], timeout: TimeInterval) async -> [String: Any]? {
        guard let url = URL(string: urlString) else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = timeout
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        let started = Date()
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else { return nil }
            guard (200..<300).contains(http.statusCode) else {
                let preview = String(data: data, encoding: .utf8)?.prefix(160) ?? ""
                RexLog.debug(.cat, "播放资源接口 \(http.statusCode) \(url.path) \(preview)")
                return nil
            }
            guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
            _ = started
            return obj
        } catch {
            RexLog.debug(.cat, "播放资源接口失败 \(url.path): \(error.localizedDescription)")
            return nil
        }
    }

    private static func listItems(from obj: [String: Any]) -> [[String: Any]]? {
        if let list = obj["list"] as? [[String: Any]] { return list }
        if let data = obj["data"] as? [String: Any], let list = data["list"] as? [[String: Any]] { return list }
        if let data = obj["data"] as? [[String: Any]] { return data }
        return nil
    }

    private static func str(_ dict: [String: Any], _ key: String) -> String? {
        if let s = dict[key] as? String { return s }
        if let n = dict[key] as? NSNumber { return n.stringValue }
        return nil
    }
}

import Foundation

enum PlayResourceSourceKind: String {
    case catSource = "猫源"
    case module = "模块"
}

/// 详情页「网盘」标签下的来源筛选
enum PlayPanSourceFilter: String, CaseIterable, Identifiable {
    case all = "全部来源"
    case catSource = "猫源"
    case module = "模块"

    var id: String { rawValue }
}

/// 详情页「播放资源 → 网盘」里合并展示的一条资源：
/// 猫源内置搜索站点返回的网盘分享，或模块搜索返回的条目。
struct PlayResourceItem: Identifiable, Hashable {
    let id: String
    let kind: PlayResourceSourceKind
    let catResource: CatSourcePlayResource?
    let moduleHit: RexWidgetSearchHit?
    let panCategory: CatSourcePanCategory
    /// 猫源名 / 模块名
    let sourceName: String
    /// 列表与卡片上的来源角标：猫源 · 唐三 / 模块 · 网盘搜索
    let sourceBadge: String
    let title: String
    let badgeTitle: String
    let metaLine: String
    let tags: [String]
    let pic: String
    let isAudio: Bool

    static func cat(_ res: CatSourcePlayResource) -> PlayResourceItem {
        PlayResourceItem(
            id: "cat|\(res.id)",
            kind: .catSource,
            catResource: res,
            moduleHit: nil,
            panCategory: res.panCategory,
            sourceName: res.sourceName,
            sourceBadge: "猫源 · \(res.sourceName)",
            title: res.title,
            badgeTitle: res.badgeTitle,
            metaLine: res.metaLine,
            tags: res.tags,
            pic: res.pic,
            isAudio: res.isAudio
        )
    }

    static func module(_ hit: RexWidgetSearchHit) -> PlayResourceItem {
        let item = hit.item
        let rawTitle = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let display = item.displayTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let joined = [display, hit.widgetTitle, item.summary, item.link, item.videoUrl, item.genreTitle, item.episode]
            .joined(separator: " ")
        let detectedPan = CatSourceResourceService.detectPan(joined, allowWeak: true)
        let category = detectedPan == "网盘" ? CatSourcePanCategory.other : CatSourcePanCategory.from(panName: detectedPan)
        let tags = CatSourceResourceService.detectTags(joined)
        let quality = CatSourceResourceService.detectQuality(joined)
        let badge: String = {
            if let first = tags.first, first == "Dolby Vision" || first.hasPrefix("HDR") || first == "4K" || first == "1080P" || first == "REMUX" || first == "高码率" {
                return first
            }
            return quality.rawValue
        }()
        var metaParts: [String] = []
        metaParts.append(hit.widgetTitle)
        if let size = CatSourceResourceService.detectSize(joined), !size.isEmpty { metaParts.append(size) }
        if !item.releaseDate.isEmpty { metaParts.append(item.releaseDate) }
        if !item.rating.isEmpty { metaParts.append("评分 \(item.rating)") }
        if !item.episode.isEmpty { metaParts.append(item.episode) }
        return PlayResourceItem(
            id: "mod|\(hit.id)",
            kind: .module,
            catResource: nil,
            moduleHit: hit,
            panCategory: category,
            sourceName: hit.widgetTitle,
            sourceBadge: "模块 · \(hit.widgetTitle)",
            title: display.isEmpty ? rawTitle : display,
            badgeTitle: badge,
            metaLine: metaParts.joined(separator: " · "),
            tags: tags,
            pic: item.imageURL,
            isAudio: CatSourceResourceService.detectAudio(joined)
        )
    }

    static func == (lhs: PlayResourceItem, rhs: PlayResourceItem) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

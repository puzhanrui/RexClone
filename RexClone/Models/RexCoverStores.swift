import Foundation
import Combine
import SwiftUI

// MARK: - 最近打开

/// 搜索页底部「最近打开」：真实记录用户打开过的内置目录条目，按最近一次打开排序并持久化。
final class RexRecentOpenedStore: ObservableObject {
    static let shared = RexRecentOpenedStore()

    @Published private(set) var ids: [String] = []

    private let key = "rex.recentOpened.v1"
    private let maxCount = 12

    private init() {
        if let saved = UserDefaults.standard.stringArray(forKey: key) {
            ids = saved.filter { id in RexCatalog.all.contains(where: { $0.id == id }) }
        } else {
            // 首次升级：用观看历史里的目录条目做初始记录，避免「最近打开」一片空白
            let historyIDs = RexWatchHistoryStore.shared.records.compactMap { $0.mediaID }
            var seed: [String] = []
            for id in historyIDs where RexCatalog.all.contains(where: { $0.id == id }) && !seed.contains(id) {
                seed.append(id)
            }
            ids = Array(seed.prefix(maxCount))
            if !ids.isEmpty { persist() }
        }
    }

    func record(_ id: String) {
        guard RexCatalog.all.contains(where: { $0.id == id }) else { return }
        var next = ids.filter { $0 != id }
        next.insert(id, at: 0)
        if next.count > maxCount { next = Array(next.prefix(maxCount)) }
        guard next != ids else { return }
        ids = next
        persist()
    }

    func clear() {
        guard !ids.isEmpty else { return }
        ids = []
        UserDefaults.standard.set([String](), forKey: key)
    }

    var items: [MediaItem] {
        ids.compactMap { id in RexCatalog.all.first(where: { $0.id == id }) }
    }

    private func persist() {
        UserDefaults.standard.set(ids, forKey: key)
    }
}

// MARK: - 目录条目的远程海报（TMDB poster w500）

/// 内置目录条目的封面修正：用 TMDB `poster_path`（w500）替换目录里重复 / 错配的本地海报。
/// 结果按目录 id 持久化，搜索页 / 最近打开 / 继续观看等卡片共用。
final class RexMediaPosterStore: ObservableObject {
    static let shared = RexMediaPosterStore()

    @Published private(set) var posters: [String: String] = [:]

    private let key = "rex.mediaPosters.v1"
    private var inFlight: Set<String> = []

    private init() {
        if let saved = UserDefaults.standard.dictionary(forKey: key) as? [String: String] {
            posters = saved
        }
    }

    /// TMDB 未配置时返回 nil，调用方回退本地海报
    func url(for id: String) -> String? {
        guard RexTMDBConfig.isConfigured else { return nil }
        let value = posters[id]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return value.isEmpty ? nil : value
    }

    func set(_ url: String, for id: String) {
        let trimmed = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty, trimmed.lowercased().hasPrefix("http"), posters[id] != trimmed else { return }
        posters[id] = trimmed
        UserDefaults.standard.set(posters, forKey: key)
    }

    func clearAll() {
        guard !posters.isEmpty else { return }
        posters = [:]
        UserDefaults.standard.removeObject(forKey: key)
    }

    /// 按片名懒加载 TMDB 海报（每个 id 只请求一次，结果写入 UserDefaults）
    func resolve(id: String, title: String, originalTitle: String? = nil) async {
        let shouldStart = await MainActor.run { () -> Bool in
            guard RexTMDBConfig.isConfigured, url(for: id) == nil, !inFlight.contains(id) else { return false }
            inFlight.insert(id)
            return true
        }
        guard shouldStart else { return }
        let lookup = await RexTMDBService.lookupArtwork(title: title, originalTitle: originalTitle)
        await MainActor.run {
            inFlight.remove(id)
            guard !Task.isCancelled else { return }
            if let poster = lookup?.posterURL, !poster.isEmpty {
                set(poster, for: id)
            }
        }
    }
}

/// 详情页 / 搜索页共用的封面视图：优先远程真实海报，加载前或失败时显示本地 poster
struct RexMediaCover: View {
    let item: MediaItem

    @ObservedObject private var posterStore = RexMediaPosterStore.shared
    @ObservedObject private var coverStore = RexCoverOverrideStore.shared

    private var remoteURL: String? {
        posterStore.url(for: item.id) ?? coverStore.url(for: item.id)
    }

    var body: some View {
        Group {
            if let url = remoteURL {
                RexRemoteImage(urlString: url)
            } else {
                RexArt(name: item.poster, contentMode: .fill)
            }
        }
        .task(id: item.id) {
            await posterStore.resolve(id: item.id, title: item.title, originalTitle: item.originalTitle)
        }
    }
}

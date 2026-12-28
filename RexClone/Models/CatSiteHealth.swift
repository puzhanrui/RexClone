import Foundation

/// 猫源「播放资源」站点健康度：记录每个站点历史搜索是否有产出、耗时与失败情况，
/// 用于给站点排序——有产出的站点先跑，长期超时 / 空结果的排到最后。
/// 这样站点很多的源（豆儿 25 站、彩豆 28 站）能在有限时间内先覆盖真正有效的站点。
final class CatSiteHealth {
    static let shared = CatSiteHealth()

    private struct Record: Codable {
        var attempts: Int = 0
        var hits: Int = 0
        var failures: Int = 0
        var totalMs: Int = 0
        var lastHitAt: Double = 0
    }

    private let lock = NSLock()
    private var records: [String: Record] = [:]
    private let defaultsKey = "rex.catSiteHealth.v1"
    private let maxRecords = 4000
    private var saveScheduled = false

    private init() {
        if let data = UserDefaults.standard.data(forKey: defaultsKey),
           let decoded = try? JSONDecoder().decode([String: Record].self, from: data) {
            records = decoded
        }
    }

    /// 按健康度排序：有产出 > 未尝试 > 一直空结果 > 多次失败；同一档内保持原顺序（白名单站点仍靠前）
    func ordered(_ sites: [CatSourceSite], sourceKey: String) -> [CatSourceSite] {
        lock.lock()
        let snapshot = records
        lock.unlock()
        let indexed = sites.enumerated().map { item in
            (offset: item.offset, site: item.element, key: Self.key(sourceKey, Self.rawSiteID(item.element.id)))
        }
        let sorted = indexed.sorted { a, b in
            let ra = snapshot[a.key]
            let rb = snapshot[b.key]
            let ta = Self.tier(ra)
            let tb = Self.tier(rb)
            if ta != tb { return ta < tb }
            if ta == 0 {
                let sa = Self.score(ra)
                let sb = Self.score(rb)
                if sa != sb { return sa > sb }
            }
            return a.offset < b.offset
        }
        return sorted.map { $0.site }
    }

    /// 记录一次站点搜索结果：count 为直接结果 + 目录数，failed 为请求失败 / 超时 / 非 2xx
    func record(sourceKey: String, siteID: String, count: Int, ms: Int, failed: Bool) {
        let key = Self.key(sourceKey, siteID)
        lock.lock()
        var record = records[key] ?? Record()
        record.attempts += 1
        record.totalMs += max(0, ms)
        if count > 0 {
            record.hits += 1
            record.lastHitAt = Date().timeIntervalSince1970
        }
        if failed { record.failures += 1 }
        records[key] = record
        if records.count > maxRecords {
            // 超出上限时淘汰最久没有命中的记录
            let overflow = records.count - maxRecords + 200
            let oldest = records.sorted { $0.value.lastHitAt < $1.value.lastHitAt }.prefix(overflow)
            for item in oldest { records.removeValue(forKey: item.key) }
        }
        lock.unlock()
        scheduleSave()
    }

    private func scheduleSave() {
        lock.lock()
        if saveScheduled {
            lock.unlock()
            return
        }
        saveScheduled = true
        lock.unlock()
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 3) { [weak self] in
            guard let self else { return }
            self.lock.lock()
            let snapshot = self.records
            self.saveScheduled = false
            self.lock.unlock()
            if let data = try? JSONEncoder().encode(snapshot) {
                UserDefaults.standard.set(data, forKey: self.defaultsKey)
            }
        }
    }

    private static func key(_ sourceKey: String, _ siteID: String) -> String {
        "\(sourceKey)|\(siteID)"
    }

    private static func rawSiteID(_ id: String) -> String {
        id.hasPrefix("nodejs_") ? String(id.dropFirst("nodejs_".count)) : id
    }

    private static func tier(_ record: Record?) -> Int {
        guard let record, record.attempts > 0 else { return 1 }
        if record.hits > 0 { return 0 }
        if record.failures > 0 && record.failures * 2 >= record.attempts { return 3 }
        return 2
    }

    private static func score(_ record: Record?) -> Double {
        guard let record, record.hits > 0 else { return 0 }
        let hitRate = Double(record.hits) / Double(max(record.attempts, 1))
        let avgMs = Double(max(record.totalMs, 0)) / Double(max(record.attempts, 1))
        return hitRate * 1000.0 / max(avgMs, 400.0)
    }
}

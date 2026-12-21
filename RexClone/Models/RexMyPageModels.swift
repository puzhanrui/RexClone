import SwiftUI
import Combine

// MARK: - 「我的」页面模块（按 Rex 管理模块列表）

enum RexMyModuleKind: String, Codable, CaseIterable {
    case calendar
    case overview
    case history
    case watchlist
    case favorites
    case watching
    case subscriptions
    case downloads
    case monthly
    case genre
    case trend1
    case trend2
}

struct RexMyModuleConfig: Codable, Identifiable, Equatable {
    var id: String
    var kind: RexMyModuleKind
    var title: String
    var symbol: String
    var hidden: Bool = false
    /// square = 方块 / 网格样式，poster = 海报横滑样式
    var style: String = "square"
}

@MainActor
final class RexMyConfigStore: ObservableObject {
    static let shared = RexMyConfigStore()

    static let defaults: [RexMyModuleConfig] = [
        RexMyModuleConfig(id: "calendar", kind: .calendar, title: "日历", symbol: "calendar"),
        RexMyModuleConfig(id: "overview", kind: .overview, title: "观看概览", symbol: "chart.bar"),
        RexMyModuleConfig(id: "history", kind: .history, title: "历史观看", symbol: "clock.arrow.circlepath"),
        RexMyModuleConfig(id: "watchlist", kind: .watchlist, title: "待看", symbol: "rectangle.stack"),
        RexMyModuleConfig(id: "favorites", kind: .favorites, title: "收藏", symbol: "heart"),
        RexMyModuleConfig(id: "watching", kind: .watching, title: "在看", symbol: "play.circle"),
        RexMyModuleConfig(id: "subscriptions", kind: .subscriptions, title: "订阅", symbol: "bell"),
        RexMyModuleConfig(id: "downloads", kind: .downloads, title: "下载", symbol: "arrow.down.circle"),
        RexMyModuleConfig(id: "monthly", kind: .monthly, title: "本月观看", symbol: "calendar.badge.clock"),
        RexMyModuleConfig(id: "genre", kind: .genre, title: "类型分布", symbol: "chart.pie"),
        RexMyModuleConfig(id: "trend1", kind: .trend1, title: "分类走势 1", symbol: "chart.line.uptrend.xyaxis"),
        RexMyModuleConfig(id: "trend2", kind: .trend2, title: "分类走势 2", symbol: "chart.line.uptrend.xyaxis")
    ]

    @Published private(set) var modules: [RexMyModuleConfig] = RexMyConfigStore.defaults

    private let keyBase = "rex.my.modules.v1"
    private var envObserver: NSObjectProtocol?

    /// 「我的」模块开关、顺序与样式按观影环境隔离
    private var key: String { RexEnvironmentScope.key(keyBase) }

    private init() {
        load()
        envObserver = NotificationCenter.default.addObserver(
            forName: RexEnvironmentScope.didChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            DispatchQueue.main.async {
                self?.load()
            }
        }
    }

    var visibleModules: [RexMyModuleConfig] {
        modules.filter { !$0.hidden }
    }

    func config(for id: String) -> RexMyModuleConfig? {
        modules.first { $0.id == id }
    }

    func style(for kind: RexMyModuleKind) -> String {
        modules.first { $0.kind == kind }?.style ?? "square"
    }

    /// 管理模块 sheet：整组替换（含顺序与开关）
    func replace(_ items: [RexMyModuleConfig]) {
        // 补回被遗漏的默认模块，避免旧数据缺少新增模块
        var merged = items
        for def in Self.defaults where !merged.contains(where: { $0.id == def.id }) {
            merged.append(def)
        }
        guard merged != modules else { return }
        modules = merged
        persist()
    }

    func setHidden(_ id: String, _ hidden: Bool) {
        guard let idx = modules.firstIndex(where: { $0.id == id }) else { return }
        modules[idx].hidden = hidden
        persist()
    }

    func setStyle(_ id: String, _ style: String) {
        guard let idx = modules.firstIndex(where: { $0.id == id }) else { return }
        modules[idx].style = style
        persist()
    }

    /// 上移 / 下移：只在可见模块之间交换位置
    func move(_ id: String, offset: Int) {
        let visibleIDs = modules.filter { !$0.hidden }.map { $0.id }
        guard let vIdx = visibleIDs.firstIndex(of: id) else { return }
        let target = vIdx + offset
        guard target >= 0, target < visibleIDs.count else { return }
        let otherID = visibleIDs[target]
        guard let a = modules.firstIndex(where: { $0.id == id }),
              let b = modules.firstIndex(where: { $0.id == otherID }) else { return }
        modules.swapAt(a, b)
        persist()
    }

    func canMove(_ id: String, offset: Int) -> Bool {
        let visibleIDs = modules.filter { !$0.hidden }.map { $0.id }
        guard let vIdx = visibleIDs.firstIndex(of: id) else { return false }
        let target = vIdx + offset
        return target >= 0 && target < visibleIDs.count
    }

    func reset() {
        modules = Self.defaults
        persist()
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: key),
              let saved = try? JSONDecoder().decode([RexMyModuleConfig].self, from: data),
              !saved.isEmpty else {
            modules = Self.defaults
            return
        }
        var merged = saved
        for def in Self.defaults where !merged.contains(where: { $0.id == def.id }) {
            merged.append(def)
        }
        modules = merged
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(modules) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

// MARK: - 观影环境数据作用域

/// 各数据存储按当前观影环境隔离：
/// - 默认环境继续沿用旧 key（已有数据无损迁移）；
/// - 其他环境使用 `旧key.env.<环境ID>`。
enum RexEnvironmentScope {
    static let didChangeNotification = Notification.Name("rex.environment.didChange")
    static let activeKey = "rex.environments.active.v1"

    static var currentID: String {
        UserDefaults.standard.string(forKey: activeKey) ?? "default"
    }

    static func key(_ base: String, environmentID: String? = nil) -> String {
        let id = environmentID ?? currentID
        return id == "default" ? base : "\(base).env.\(id)"
    }
}

// MARK: - 观影环境

struct RexEnvironment: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var colorSeed: Int
    var isDefault: Bool = false
}

@MainActor
final class RexEnvironmentStore: ObservableObject {
    static let shared = RexEnvironmentStore()

    /// 自用版：PRO 已解锁，观影环境数量不设限

    @Published private(set) var environments: [RexEnvironment] = []
    @Published private(set) var activeID: String = "default"

    private let key = "rex.environments.v1"
    private let activeKey = "rex.environments.active.v1"

    private init() {
        load()
    }

    var active: RexEnvironment {
        environments.first { $0.id == activeID } ?? environments[0]
    }

    /// 供发现页存储监听环境切换
    var activeIDPublisher: AnyPublisher<String, Never> {
        $activeID.eraseToAnyPublisher()
    }

    var canCreateMore: Bool { true }

    @discardableResult
    func add(name: String, copying: Bool = false) -> RexEnvironment? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = trimmed.isEmpty ? "环境 \(environments.count + 1)" : trimmed
        let seed = (environments.map { $0.colorSeed }.max() ?? 0) + 1
        let env = RexEnvironment(id: "env-\(UUID().uuidString.prefix(6))", name: finalName, colorSeed: seed)
        environments.append(env)
        persist()
        return env
    }

    func activate(_ id: String) {
        guard environments.contains(where: { $0.id == id }) else { return }
        let changed = activeID != id
        activeID = id
        UserDefaults.standard.set(id, forKey: activeKey)
        if changed {
            NotificationCenter.default.post(name: RexEnvironmentScope.didChangeNotification, object: nil, userInfo: ["id": id])
        }
    }

    func setDefault(_ id: String) {
        for idx in environments.indices {
            environments[idx].isDefault = environments[idx].id == id
        }
        persist()
    }

    func rename(_ id: String, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let idx = environments.firstIndex(where: { $0.id == id }) else { return }
        environments[idx].name = trimmed
        persist()
    }

    /// 初始默认环境不可删除；其他环境至少保留一个
    func canDelete(_ id: String) -> Bool {
        id != "default" && environments.count > 1 && environments.contains(where: { $0.id == id })
    }

    func remove(_ id: String) {
        guard canDelete(id), let idx = environments.firstIndex(where: { $0.id == id }) else { return }
        let env = environments[idx]
        environments.remove(at: idx)
        // 被删环境若是「默认进入」环境，把默认标记还给初始默认环境
        if env.isDefault, let dIdx = environments.firstIndex(where: { $0.id == "default" }) {
            environments[dIdx].isDefault = true
        }
        let wasActive = activeID == id
        if wasActive {
            // 正在使用的环境被删除时切回默认环境
            activeID = environments.first(where: { $0.id == "default" })?.id
                ?? environments.first(where: { $0.isDefault })?.id
                ?? environments[0].id
        }
        persist()
        purgeEnvironmentData(id)
        if wasActive {
            NotificationCenter.default.post(name: RexEnvironmentScope.didChangeNotification, object: nil, userInfo: ["id": activeID])
        }
    }

    /// 删除环境时清掉该环境专属的观看记录、待看/收藏、资源库、下载任务与发现页
    private func purgeEnvironmentData(_ id: String) {
        let defaults = UserDefaults.standard
        let suffix = ".env.\(id)"
        for key in defaults.dictionaryRepresentation().keys where key.hasSuffix(suffix) {
            defaults.removeObject(forKey: key)
        }
        RexHomeConfigStore.shared.removePages(in: id)
        RexDownloadManager.shared.removeTasks(forEnvironment: id)
    }

    func move(from offsets: IndexSet, to destination: Int) {
        environments.move(fromOffsets: offsets, toOffset: destination)
        persist()
    }

    private func load() {
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode([RexEnvironment].self, from: data),
           !saved.isEmpty {
            environments = saved
        } else {
            environments = [RexEnvironment(id: "default", name: "默认环境", colorSeed: 0, isDefault: true)]
        }
        if let savedActive = UserDefaults.standard.string(forKey: activeKey),
           environments.contains(where: { $0.id == savedActive }) {
            activeID = savedActive
        } else {
            activeID = environments.first?.id ?? "default"
        }
        // 保证各数据存储读取作用域时拿到的 activeID 与环境存储一致
        UserDefaults.standard.set(activeID, forKey: activeKey)
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(environments) {
            UserDefaults.standard.set(data, forKey: key)
        }
        UserDefaults.standard.set(activeID, forKey: activeKey)
    }
}

// MARK: - 环境头像（彩色圆形恐龙图标）

struct RexEnvironmentAvatar: View {
    let seed: Int
    var size: CGFloat = 36

    private static let palettes: [(Color, Color)] = [
        (Color(hex: 0x8E6BFF), Color(hex: 0xFF9AD5)),
        (Color(hex: 0x4FA8FF), Color(hex: 0x8E6BFF)),
        (Color(hex: 0xFF8A65), Color(hex: 0xFFC46B)),
        (Color(hex: 0x49D3B4), Color(hex: 0x4FA8FF)),
        (Color(hex: 0xFF6FA5), Color(hex: 0xFFB36B))
    ]

    var body: some View {
        let pair = Self.palettes[abs(seed) % Self.palettes.count]
        ZStack {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [pair.0, pair.1],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            if let ui = RexArtLoader.image(named: "RexDinoIcon-blue-medium-light.png") {
                Image(uiImage: ui)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: size * 0.74, height: size * 0.74)
            } else {
                Image(systemName: "sparkles")
                    .font(.system(size: size * 0.42, weight: .bold))
                    .foregroundColor(.white)
            }
        }
        .frame(width: size, height: size)
    }
}

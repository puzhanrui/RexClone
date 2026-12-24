import Foundation

/// 用户可管理的弹幕接口（独立于猫源配置，App 自带默认接口）。
struct RexDanmakuSource: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var address: String
    var isEnabled: Bool

    init(id: String = UUID().uuidString, name: String = "", address: String = "", isEnabled: Bool = true) {
        self.id = id
        self.name = name
        self.address = address
        self.isEnabled = isEnabled
    }

    var trimmedAddress: String {
        address.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 列表展示名称：优先自定义名称，其次 host + 路径
    var displayName: String {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !n.isEmpty { return n }
        let raw = trimmedAddress
        let value = raw.lowercased().hasPrefix("http") ? raw : "https://" + raw
        if let comps = URLComponents(string: value), let host = comps.host {
            let path = comps.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            return path.isEmpty ? host : "\(host)/\(path)"
        }
        return raw
    }

    /// 内置弹幕接口：均为 danmu_api / 弹弹play 兼容服务，开箱即用
    static let builtins: [RexDanmakuSource] = [
        RexDanmakuSource(id: "builtin-dandan-wenjian", name: "弹弹弹幕 · wenjian.de", address: "https://dandan.wenjian.de/wenjian"),
        RexDanmakuSource(id: "builtin-logvar-dmfl", name: "LogVar 弹幕 · dmfl.us.ci", address: "https://dmfl.us.ci/87654321"),
        RexDanmakuSource(id: "builtin-logvar-278612356", name: "LogVar 弹幕 · 278612356.xyz", address: "https://logvardm.278612356.xyz/steven"),
        RexDanmakuSource(id: "builtin-logvar-ljiaovm", name: "LogVar 弹幕 · ljiaovm.com", address: "https://dm.ljiaovm.com/luosen"),
        RexDanmakuSource(id: "builtin-logvar-hhht", name: "LogVar 弹幕 · hhht.cc.cd", address: "https://logvar.hhht.cc.cd/87654321")
    ]
}

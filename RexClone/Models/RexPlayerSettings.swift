import Foundation
import Combine
import UIKit

/// 播放器偏好设置（持久化到 UserDefaults，设置页与播放器共用同一份）
final class RexPlayerSettings: ObservableObject {
    static let shared = RexPlayerSettings()

    private let defaults = UserDefaults.standard
    private let prefix = "rex.player.v1."

    static let speedValues: [Float] = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0, 3.0]
    static let secondsValues: [Double] = [5, 10, 15, 30]
    static let longPressRates: [Float] = [1.5, 2.0, 3.0]

    static let fitTitles = ["适应屏幕", "填充屏幕", "拉伸"]

    private init() {}

    // MARK: - 存储辅助

    private func key(_ name: String) -> String { prefix + name }

    private func integer(_ name: String, _ fallback: Int) -> Int {
        let k = key(name)
        guard defaults.object(forKey: k) != nil else { return fallback }
        return defaults.integer(forKey: k)
    }

    private func boolean(_ name: String, _ fallback: Bool) -> Bool {
        let k = key(name)
        guard defaults.object(forKey: k) != nil else { return fallback }
        return defaults.bool(forKey: k)
    }

    private func store(_ value: Int, _ name: String) {
        defaults.set(value, forKey: key(name))
        objectWillChange.send()
    }

    private func store(_ value: Bool, _ name: String) {
        defaults.set(value, forKey: key(name))
        objectWillChange.send()
    }

    private func clamp(_ value: Int, _ low: Int, _ high: Int) -> Int {
        max(low, min(high, value))
    }

    // MARK: - 画面

    /// 画面适配：0 适应屏幕 / 1 填充屏幕 / 2 拉伸
    var fitMode: Int {
        get { clamp(integer("fitMode", 0), 0, 2) }
        set { store(clamp(newValue, 0, 2), "fitMode") }
    }

    /// 退出播放器时恢复进入前的系统亮度
    var adjustBrightness: Bool {
        get { boolean("adjustBrightness", false) }
        set { store(newValue, "adjustBrightness") }
    }

    /// 跟随设备旋转（关闭时进入播放器强制横屏）
    var followDeviceRotation: Bool {
        get { boolean("followDeviceRotation", false) }
        set { store(newValue, "followDeviceRotation") }
    }

    var showRotateButton: Bool {
        get { boolean("showRotateButton", true) }
        set { store(newValue, "showRotateButton") }
    }

    var pipButton: Bool {
        get { boolean("pipButton", true) }
        set { store(newValue, "pipButton") }
    }

    var nextEpisodeButton: Bool {
        get { boolean("nextEpisodeButton", true) }
        set { store(newValue, "nextEpisodeButton") }
    }

    var seekButtons: Bool {
        get { boolean("seekButtons", true) }
        set { store(newValue, "seekButtons") }
    }

    var snapshotButton: Bool {
        get { boolean("snapshotButton", true) }
        set { store(newValue, "snapshotButton") }
    }

    // MARK: - 快进 / 快退

    var forwardIndex: Int {
        get { clamp(integer("forwardIndex", 1), 0, RexPlayerSettings.secondsValues.count - 1) }
        set { store(clamp(newValue, 0, RexPlayerSettings.secondsValues.count - 1), "forwardIndex") }
    }

    var backwardIndex: Int {
        get { clamp(integer("backwardIndex", 1), 0, RexPlayerSettings.secondsValues.count - 1) }
        set { store(clamp(newValue, 0, RexPlayerSettings.secondsValues.count - 1), "backwardIndex") }
    }

    var forwardSeconds: Double {
        RexPlayerSettings.secondsValues[clamp(forwardIndex, 0, RexPlayerSettings.secondsValues.count - 1)]
    }

    var backwardSeconds: Double {
        RexPlayerSettings.secondsValues[clamp(backwardIndex, 0, RexPlayerSettings.secondsValues.count - 1)]
    }

    // MARK: - 手势

    /// 双击中间：0 播放/暂停 / 1 无操作
    var doubleTapMiddle: Int {
        get { clamp(integer("doubleTapMiddle", 0), 0, 1) }
        set { store(clamp(newValue, 0, 1), "doubleTapMiddle") }
    }

    /// 双击两侧：0 快进/快退 / 1 无操作
    var doubleTapSides: Int {
        get { clamp(integer("doubleTapSides", 0), 0, 1) }
        set { store(clamp(newValue, 0, 1), "doubleTapSides") }
    }

    var swipeVolumeBrightness: Bool {
        get { boolean("swipeVolumeBrightness", true) }
        set { store(newValue, "swipeVolumeBrightness") }
    }

    var pinchZoom: Bool {
        get { boolean("pinchZoom", true) }
        set { store(newValue, "pinchZoom") }
    }

    var lockAllowLongPress: Bool {
        get { boolean("lockAllowLongPress", true) }
        set { store(newValue, "lockAllowLongPress") }
    }

    // MARK: - 倍速

    var defaultSpeedIndex: Int {
        get { clamp(integer("defaultSpeedIndex", 2), 0, RexPlayerSettings.speedValues.count - 1) }
        set { store(clamp(newValue, 0, RexPlayerSettings.speedValues.count - 1), "defaultSpeedIndex") }
    }

    var defaultSpeed: Float {
        RexPlayerSettings.speedValues[clamp(defaultSpeedIndex, 0, RexPlayerSettings.speedValues.count - 1)]
    }

    var longPressSpeed: Bool {
        get { boolean("longPressSpeed", true) }
        set { store(newValue, "longPressSpeed") }
    }

    var longPressRateIndex: Int {
        get { clamp(integer("longPressRateIndex", 1), 0, RexPlayerSettings.longPressRates.count - 1) }
        set { store(clamp(newValue, 0, RexPlayerSettings.longPressRates.count - 1), "longPressRateIndex") }
    }

    var longPressRate: Float {
        RexPlayerSettings.longPressRates[clamp(longPressRateIndex, 0, RexPlayerSettings.longPressRates.count - 1)]
    }

    // MARK: - 播放习惯

    var playFromStart: Bool {
        get { boolean("playFromStart", false) }
        set { store(newValue, "playFromStart") }
    }

    var preciseSeek: Bool {
        get { boolean("preciseSeek", false) }
        set { store(newValue, "preciseSeek") }
    }

    /// 0 关闭 / 1 动态（显示剩余时长）
    var showRemaining: Int {
        get { clamp(integer("showRemaining", 0), 0, 1) }
        set { store(clamp(newValue, 0, 1), "showRemaining") }
    }

    var showSourceInfo: Bool {
        get { boolean("showSourceInfo", true) }
        set { store(newValue, "showSourceInfo") }
    }

    var progressPreview: Bool {
        get { boolean("progressPreview", true) }
        set { store(newValue, "progressPreview") }
    }

    // MARK: - 后台

    var backgroundAudio: Bool {
        get { boolean("backgroundAudio", false) }
        set { store(newValue, "backgroundAudio") }
    }

    var autoResume: Bool {
        get { boolean("autoResume", false) }
        set { store(newValue, "autoResume") }
    }

    var autoPiP: Bool {
        get { boolean("autoPiP", false) }
        set { store(newValue, "autoPiP") }
    }

    // MARK: - 弹幕

    /// 弹幕开关
    var danmakuEnabled: Bool {
        get { boolean("danmakuEnabled", true) }
        set { store(newValue, "danmakuEnabled") }
    }

    static let danmakuOpacityTitles = ["40%", "60%", "80%", "100%"]
    static let danmakuOpacityValues: [Double] = [0.4, 0.6, 0.8, 1.0]

    var danmakuOpacityIndex: Int {
        get { clamp(integer("danmakuOpacityIndex", 2), 0, 3) }
        set { store(clamp(newValue, 0, 3), "danmakuOpacityIndex") }
    }

    var danmakuOpacity: Double {
        RexPlayerSettings.danmakuOpacityValues[danmakuOpacityIndex]
    }

    static let danmakuFontTitles = ["小", "中", "大"]
    static let danmakuFontValues: [CGFloat] = [12, 14, 17]

    var danmakuFontIndex: Int {
        get { clamp(integer("danmakuFontIndex", 1), 0, 2) }
        set { store(clamp(newValue, 0, 2), "danmakuFontIndex") }
    }

    var danmakuFontSize: CGFloat {
        RexPlayerSettings.danmakuFontValues[danmakuFontIndex]
    }

    static let danmakuAreaTitles = ["1/4 屏", "1/2 屏", "3/4 屏", "全屏"]
    static let danmakuAreaValues: [Double] = [0.25, 0.5, 0.75, 1.0]

    var danmakuAreaIndex: Int {
        get { clamp(integer("danmakuAreaIndex", 1), 0, 3) }
        set { store(clamp(newValue, 0, 3), "danmakuAreaIndex") }
    }

    var danmakuAreaFraction: Double {
        RexPlayerSettings.danmakuAreaValues[danmakuAreaIndex]
    }

    static let danmakuSpeedTitles = ["慢", "中", "快"]
    static let danmakuSpeedFactors: [Double] = [0.75, 1.0, 1.35]

    var danmakuSpeedIndex: Int {
        get { clamp(integer("danmakuSpeedIndex", 1), 0, 2) }
        set { store(clamp(newValue, 0, 2), "danmakuSpeedIndex") }
    }

    var danmakuSpeedFactor: Double {
        RexPlayerSettings.danmakuSpeedFactors[danmakuSpeedIndex]
    }

    /// 弹幕类型过滤：滚动 / 顶部固定 / 底部固定
    var danmakuShowScroll: Bool {
        get { boolean("danmakuShowScroll", true) }
        set { store(newValue, "danmakuShowScroll") }
    }

    var danmakuShowTop: Bool {
        get { boolean("danmakuShowTop", true) }
        set { store(newValue, "danmakuShowTop") }
    }

    var danmakuShowBottom: Bool {
        get { boolean("danmakuShowBottom", true) }
        set { store(newValue, "danmakuShowBottom") }
    }

    var danmakuTypeCount: Int {
        (danmakuShowScroll ? 1 : 0) + (danmakuShowTop ? 1 : 0) + (danmakuShowBottom ? 1 : 0)
    }

    // MARK: - 弹幕接口（独立于猫源配置）

    /// 弹幕接口列表；未改动过时返回内置的 5 个兼容接口。
    var danmakuSources: [RexDanmakuSource] {
        get {
            let k = key("danmakuSources")
            guard let data = defaults.data(forKey: k),
                  let list = try? JSONDecoder().decode([RexDanmakuSource].self, from: data) else {
                return RexDanmakuSource.builtins
            }
            return list
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) {
                defaults.set(data, forKey: key("danmakuSources"))
            }
            objectWillChange.send()
        }
    }

    /// 当前启用且地址有效的弹幕接口地址（按列表顺序去重）
    var enabledDanmakuAddresses: [String] {
        var seen = Set<String>()
        var out: [String] = []
        for source in danmakuSources where source.isEnabled {
            let addr = source.trimmedAddress
            guard !addr.isEmpty, seen.insert(addr).inserted else { continue }
            out.append(addr)
        }
        return out
    }
}

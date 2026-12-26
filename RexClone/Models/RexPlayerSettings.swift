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

    /// 播完自动播放下一集
    var autoNextEpisode: Bool {
        get { boolean("autoNextEpisode", true) }
        set { store(newValue, "autoNextEpisode") }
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

    // 下面五项都用步进器调节（播放页右侧抽屉 / 设置页共用同一份存储）。

    /// 显示区域 20%~100%，步进 10%
    static let danmakuAreaRange = 20...100

    var danmakuAreaPercent: Int {
        get { clamp(integer("danmakuAreaPercent", 30), 20, 100) }
        set { store(clamp(newValue, 20, 100), "danmakuAreaPercent") }
    }

    var danmakuAreaFraction: Double {
        Double(danmakuAreaPercent) / 100.0
    }

    /// 不透明度 40%~100%，步进 10%
    static let danmakuOpacityRange = 40...100

    var danmakuOpacityPercent: Int {
        get { clamp(integer("danmakuOpacityPercent", 70), 40, 100) }
        set { store(clamp(newValue, 40, 100), "danmakuOpacityPercent") }
    }

    var danmakuOpacity: Double {
        Double(danmakuOpacityPercent) / 100.0
    }

    /// 字体大小 70%~150%，步进 10%；100% = 15pt
    static let danmakuFontRange = 70...150
    static let danmakuFontBase: CGFloat = 15

    var danmakuFontPercent: Int {
        get { clamp(integer("danmakuFontPercent", 100), 70, 150) }
        set { store(clamp(newValue, 70, 150), "danmakuFontPercent") }
    }

    var danmakuFontSize: CGFloat {
        CGFloat(danmakuFontPercent) / 100.0 * RexPlayerSettings.danmakuFontBase
    }

    /// 弹幕延迟（秒），-5.0 ~ 10.0，步进 0.5；正值表示弹幕更晚出现
    static let danmakuDelayMin = -5.0
    static let danmakuDelayMax = 10.0
    static let danmakuDelayStep = 0.5

    var danmakuDelay: Double {
        get {
            let k = key("danmakuDelay")
            guard defaults.object(forKey: k) != nil else { return 0 }
            return min(max(defaults.double(forKey: k), Self.danmakuDelayMin), Self.danmakuDelayMax)
        }
        set {
            let stepped = (newValue / Self.danmakuDelayStep).rounded() * Self.danmakuDelayStep
            let clamped = min(max(stepped, Self.danmakuDelayMin), Self.danmakuDelayMax)
            defaults.set(clamped, forKey: key("danmakuDelay"))
            objectWillChange.send()
        }
    }

    var danmakuDelayText: String {
        String(format: "%.1fs", locale: Locale(identifier: "en_US_POSIX"), danmakuDelay)
    }

    /// 弹幕速度 0.5x ~ 2.0x，步进 0.25x（4 = 1x）
    static let danmakuSpeedQuarterRange = 2...8

    var danmakuSpeedQuarter: Int {
        get { clamp(integer("danmakuSpeedQuarter", 4), 2, 8) }
        set { store(clamp(newValue, 2, 8), "danmakuSpeedQuarter") }
    }

    var danmakuSpeedFactor: Double {
        Double(danmakuSpeedQuarter) / 4.0
    }

    var danmakuSpeedText: String {
        var text = String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), danmakuSpeedFactor)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text + "x"
    }

    /// 弹幕密度 20% ~ 100%：越低同屏弹幕越稀疏（轨道间隔更大、超量弹幕丢弃）
    static let danmakuDensityRange = 20...100

    var danmakuDensityPercent: Int {
        get { clamp(integer("danmakuDensityPercent", 50), 20, 100) }
        set { store(clamp(newValue, 20, 100), "danmakuDensityPercent") }
    }

    var danmakuDensityFraction: Double {
        Double(danmakuDensityPercent) / 100.0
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

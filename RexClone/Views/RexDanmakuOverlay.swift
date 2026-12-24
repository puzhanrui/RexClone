import SwiftUI
import UIKit

/// 弹幕轨道条目：预先算好轨道与速度，绘制时只按当前播放时间求位置。
struct RexDanmakuTrackItem: Identifiable {
    let id: String
    let comment: RexDanmakuComment
    let lane: Int
    /// 滚动速度（点/秒），固定弹幕为 0
    let speed: Double
    /// 预估文本宽度（点）
    let width: Double
    let isTop: Bool
    let isBottom: Bool
}

/// 轨道分配：滚动弹幕按「上一条尾部离开右边缘」复用轨道，顶部/底部固定弹幕各占一半轨道。
enum RexDanmakuLayout {
    static func makeItems(comments: [RexDanmakuComment],
                          fontSize: CGFloat,
                          areaFraction: Double,
                          speedFactor: Double) -> [RexDanmakuTrackItem] {
        guard !comments.isEmpty else { return [] }
        let sorted = comments.sorted { $0.time < $1.time }
        let laneHeight = Double(fontSize) * 1.5
        let screenHeight = max(320.0, Double(UIScreen.main.bounds.height))
        let areaHeight = screenHeight * max(0.2, min(1.0, areaFraction))
        let scrollLanes = max(1, Int(areaHeight / laneHeight))
        let fixedLanes = max(1, scrollLanes / 2)
        var scrollFree = [Double](repeating: 0, count: scrollLanes)
        var topFree = [Double](repeating: 0, count: fixedLanes)
        var bottomFree = [Double](repeating: 0, count: fixedLanes)
        let baseSpeed = 130.0 * max(0.5, min(2.0, speedFactor))
        var items: [RexDanmakuTrackItem] = []
        items.reserveCapacity(sorted.count)

        for comment in sorted {
            let width = estimateWidth(comment.text, fontSize: fontSize)
            if comment.isTop {
                let lane = pickLane(&topFree, at: comment.time, occupy: 4.0)
                items.append(RexDanmakuTrackItem(id: comment.id, comment: comment, lane: lane, speed: 0, width: width, isTop: true, isBottom: false))
            } else if comment.isBottom {
                let lane = pickLane(&bottomFree, at: comment.time, occupy: 4.0)
                items.append(RexDanmakuTrackItem(id: comment.id, comment: comment, lane: lane, speed: 0, width: width, isTop: false, isBottom: true))
            } else {
                let lane = pickLane(&scrollFree, at: comment.time, occupy: width / baseSpeed + 0.35)
                items.append(RexDanmakuTrackItem(id: comment.id, comment: comment, lane: lane, speed: baseSpeed, width: width, isTop: false, isBottom: false))
            }
        }
        return items
    }

    private static func pickLane(_ free: inout [Double], at time: Double, occupy: Double) -> Int {
        if let idx = free.firstIndex(where: { $0 <= time }) {
            free[idx] = time + occupy
            return idx
        }
        var best = 0
        for i in 1..<free.count where free[i] < free[best] { best = i }
        free[best] = time + occupy
        return best
    }

    /// 估算文本宽度：CJK 约 1 个字宽，ASCII 约 0.56 个字宽
    static func estimateWidth(_ text: String, fontSize: CGFloat) -> Double {
        var width = 0.0
        for scalar in text.unicodeScalars {
            if scalar.value >= 0x2E80 {
                width += Double(fontSize)
            } else {
                width += Double(fontSize) * 0.56
            }
        }
        return max(16, width)
    }
}

/// 弹幕覆盖层：TimelineView 30fps 驱动 Canvas 绘制，只画当前时间窗口内的弹幕。
struct RexDanmakuOverlay: View {
    let items: [RexDanmakuTrackItem]
    let baseTime: Double
    let anchorDate: Date
    let isPlaying: Bool
    let rate: Double
    let opacity: Double
    let fontSize: CGFloat
    let areaFraction: Double
    /// 弹幕延迟（秒）：正值让弹幕更晚出现
    let delay: Double
    let topInset: CGFloat
    let bottomInset: CGFloat

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !isPlaying)) { timeline in
            Canvas { context, size in
                let now = baseTime + (isPlaying ? timeline.date.timeIntervalSince(anchorDate) * rate : 0) - delay
                var ctx = context
                draw(into: &ctx, size: size, now: now)
            }
        }
        .opacity(opacity)
        .allowsHitTesting(false)
    }

    private func draw(into context: inout GraphicsContext, size: CGSize, now: Double) {
        guard size.width > 0, size.height > 0, !items.isEmpty else { return }
        let laneHeight = fontSize * 1.5
        let usableHeight = max(laneHeight, (size.height - topInset - bottomInset) * CGFloat(max(0.2, min(1.0, areaFraction))))
        let scrollLanes = max(1, Int(usableHeight / laneHeight))
        let fixedLanes = max(1, scrollLanes / 2)
        let maxLife = 16.0
        var index = lowerBound(now - maxLife)
        var drawn = 0
        let drawLimit = 180
        context.addFilter(.shadow(color: .black.opacity(0.8), radius: 1.4, x: 0, y: 1))

        while index < items.count, drawn < drawLimit {
            let item = items[index]
            if item.comment.time > now + 0.05 { break }
            let elapsed = now - item.comment.time
            index += 1
            if item.isTop || item.isBottom {
                guard elapsed >= 0, elapsed <= 4.0 else { continue }
            } else {
                guard elapsed >= 0 else { continue }
            }
            let text = Text(item.comment.text)
                .font(.system(size: fontSize, weight: .semibold))
                .foregroundColor(color(from: item.comment.color))
            let resolved = context.resolve(text)
            if item.isTop {
                let lane = item.lane % fixedLanes
                let y = topInset + fontSize * 0.7 + CGFloat(lane) * laneHeight
                context.draw(resolved, at: CGPoint(x: size.width / 2, y: y), anchor: .center)
                drawn += 1
            } else if item.isBottom {
                let lane = item.lane % fixedLanes
                let y = size.height - bottomInset - fontSize * 0.7 - CGFloat(lane) * laneHeight
                context.draw(resolved, at: CGPoint(x: size.width / 2, y: y), anchor: .center)
                drawn += 1
            } else {
                let x = Double(size.width) - elapsed * item.speed
                guard x > -item.width else { continue }
                let lane = item.lane % scrollLanes
                let y = topInset + fontSize * 0.7 + CGFloat(lane) * laneHeight
                context.draw(resolved, at: CGPoint(x: CGFloat(x), y: y), anchor: .leading)
                drawn += 1
            }
        }
    }

    private func lowerBound(_ time: Double) -> Int {
        var low = 0
        var high = items.count
        while low < high {
            let mid = (low + high) / 2
            if items[mid].comment.time < time {
                low = mid + 1
            } else {
                high = mid
            }
        }
        return low
    }

    /// 深色背景上过暗的颜色提亮为浅灰，避免看不清
    private func color(from rgb: UInt32) -> Color {
        let r = Double((rgb >> 16) & 0xFF) / 255.0
        let g = Double((rgb >> 8) & 0xFF) / 255.0
        let b = Double(rgb & 0xFF) / 255.0
        let luma = 0.299 * r + 0.587 * g + 0.114 * b
        if luma < 0.22 { return Color(red: 0.92, green: 0.92, blue: 0.92) }
        return Color(red: r, green: g, blue: b)
    }
}

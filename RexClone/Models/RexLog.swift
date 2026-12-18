import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// 日志级别，数值越大越严重。记录时只保存不低于「记录级别」的日志。
enum RexLogLevel: Int, CaseIterable, Comparable {
    case debug = 0
    case info = 1
    case warn = 2
    case error = 3

    static func < (lhs: RexLogLevel, rhs: RexLogLevel) -> Bool { lhs.rawValue < rhs.rawValue }

    var title: String {
        switch self {
        case .debug: return "调试"
        case .info: return "信息"
        case .warn: return "警告"
        case .error: return "错误"
        }
    }

    var tag: String {
        switch self {
        case .debug: return "DEBUG"
        case .info: return "INFO"
        case .warn: return "WARN"
        case .error: return "ERROR"
        }
    }
}

/// 日志分类，按功能模块划分，便于在日志页过滤和排错。
enum RexLogCategory: String, CaseIterable {
    case app
    case network
    case module
    case js
    case cat
    case search

    var title: String {
        switch self {
        case .app: return "应用"
        case .network: return "网络"
        case .module: return "模块"
        case .js: return "JS"
        case .cat: return "猫源"
        case .search: return "搜索"
        }
    }

    var tag: String {
        switch self {
        case .app: return "APP"
        case .network: return "NET"
        case .module: return "MOD"
        case .js: return "JS"
        case .cat: return "CAT"
        case .search: return "SRCH"
        }
    }
}

/// 一条日志。时间文本在写入时格式化好，避免多线程共用 DateFormatter。
struct RexLogEntry: Identifiable {
    let id: Int
    let date: Date
    let level: RexLogLevel
    let category: RexLogCategory
    let message: String
    /// 短时间 "23:10:22.123"，列表展示用。
    let timeText: String
    /// 完整一行 "2026-12-18 23:10:22.123 INFO  [MOD ] 消息"，复制 / 导出用。
    let line: String
}

/// 全局日志中心：
/// - 内存保留最近 `maxEntries` 条供页面实时查看（节流通知刷新）；
/// - 异步顺序写入磁盘（按天一个文件，单文件超限滚动为 `.1.log`，保留 7 天）；
/// - 写入前统一脱敏 token / cookie / 密码等敏感字段；
/// - 支持导出为 txt 分享、清空。
final class RexLog {
    static let shared = RexLog()
    static let didChangeNotification = Notification.Name("RexLogDidChange")

    static let enabledKey = "rex.log.enabled"
    static let levelKey = "rex.log.level"

    private let ioQueue = DispatchQueue(label: "rex.log.io", qos: .utility)
    private let stateLock = NSLock()
    private let fileManager = FileManager.default
    private let directory: URL

    private var entries: [RexLogEntry] = []
    private var nextID = 1
    private var handle: FileHandle?
    private var currentDayKey = ""
    private var currentFileSize: UInt64 = 0
    /// 只在主线程访问。
    private var notifyScheduled = false

    private let maxEntries = 3000
    private let maxMessageLength = 4000
    private let maxFileBytes: UInt64 = 4 * 1024 * 1024
    private let retentionDays = 7

    private static let fullFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        return f
    }()

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm:ss.SSS"
        return f
    }()

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd"
        return f
    }()

    private static let exportFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmmss"
        return f
    }()

    init(directory: URL? = nil) {
        if let directory = directory {
            self.directory = directory
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory())
            self.directory = base.appendingPathComponent("RexLogs", isDirectory: true)
        }
        try? FileManager.default.createDirectory(at: self.directory, withIntermediateDirectories: true)
    }

    // MARK: - 配置

    var isEnabled: Bool {
        let d = UserDefaults.standard
        if d.object(forKey: Self.enabledKey) == nil { return true }
        return d.bool(forKey: Self.enabledKey)
    }

    var minLevel: RexLogLevel {
        guard let raw = UserDefaults.standard.object(forKey: Self.levelKey) as? Int,
              let level = RexLogLevel(rawValue: raw) else { return .info }
        return level
    }

    // MARK: - 写入

    static func debug(_ category: RexLogCategory, _ message: @autoclosure () -> String) {
        shared.write(.debug, category, message)
    }

    static func info(_ category: RexLogCategory, _ message: @autoclosure () -> String) {
        shared.write(.info, category, message)
    }

    static func warn(_ category: RexLogCategory, _ message: @autoclosure () -> String) {
        shared.write(.warn, category, message)
    }

    static func error(_ category: RexLogCategory, _ message: @autoclosure () -> String) {
        shared.write(.error, category, message)
    }

    func log(_ level: RexLogLevel, _ category: RexLogCategory, _ message: @autoclosure () -> String) {
        write(level, category, message)
    }

    /// 闭包形式接收消息：关闭日志或级别不够时完全不求值，不产生字符串拼接开销。
    private func write(_ level: RexLogLevel, _ category: RexLogCategory, _ message: () -> String) {
        guard isEnabled, level >= minLevel else { return }
        let raw = message()
        let now = Date()
        ioQueue.async { [weak self] in
            guard let self = self else { return }
            var text = Self.sanitize(raw)
            if text.count > self.maxMessageLength {
                text = String(text.prefix(self.maxMessageLength)) + "…（已截断）"
            }
            let full = Self.fullFormatter.string(from: now)
            let short = Self.timeFormatter.string(from: now)
            let line = "\(full) \(Self.padded(level.tag, 5)) [\(Self.padded(category.tag, 4))] \(text)"
            self.stateLock.lock()
            let entry = RexLogEntry(id: self.nextID, date: now, level: level, category: category, message: text, timeText: short, line: line)
            self.nextID += 1
            self.entries.append(entry)
            if self.entries.count > self.maxEntries {
                self.entries.removeFirst(self.entries.count - self.maxEntries)
            }
            self.stateLock.unlock()
            self.appendToFile(line: line, now: now)
            self.scheduleNotify()
        }
    }

    /// 启动时记录环境信息，方便排查版本 / 系统相关问题。
    func bootstrap() {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? "?"
        let build = info["CFBundleVersion"] as? String ?? "?"
        let os = ProcessInfo.processInfo.operatingSystemVersionString
        var device = ""
        #if canImport(UIKit) && !os(watchOS)
        device = " · \(UIDevice.current.model)"
        #endif
        log(.info, .app, "RexClone 启动 v\(version) (\(build)) · \(os)\(device)")
    }

    // MARK: - 读取

    /// 当前内存中的日志快照（按时间正序）。
    func snapshot() -> [RexLogEntry] {
        stateLock.lock()
        defer { stateLock.unlock() }
        return entries
    }

    /// 磁盘日志占用（字节数, 文件数）。
    func diskUsage() -> (bytes: UInt64, files: Int) {
        guard let files = try? fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.fileSizeKey]) else {
            return (0, 0)
        }
        var total: UInt64 = 0
        var count = 0
        for f in files where f.lastPathComponent.hasPrefix("rex-") && f.pathExtension == "log" {
            let size = (try? f.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            total += UInt64(size)
            count += 1
        }
        return (total, count)
    }

    // MARK: - 导出 / 清空

    /// 合并磁盘上全部日志文件（按日期排序）为一段文本；磁盘为空时回退到内存日志。
    func exportText() -> String {
        var out = ""
        ioQueue.sync {
            let files = (try? self.fileManager.contentsOfDirectory(at: self.directory, includingPropertiesForKeys: nil)) ?? []
            let logs = files
                .filter { $0.lastPathComponent.hasPrefix("rex-") && $0.pathExtension == "log" }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
            for f in logs {
                if let text = try? String(contentsOf: f, encoding: .utf8), !text.isEmpty {
                    out += text
                    if !out.hasSuffix("\n") { out += "\n" }
                }
            }
            if out.isEmpty {
                out = self.snapshot().map { $0.line }.joined(separator: "\n")
            }
        }
        return out
    }

    /// 导出为临时 txt 文件，供系统分享面板使用。
    func exportFile() -> URL? {
        let text = exportText()
        guard !text.isEmpty else { return nil }
        let name = "RexLog-\(Self.exportFormatter.string(from: Date())).txt"
        let url = fileManager.temporaryDirectory.appendingPathComponent(name)
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }

    /// 清空内存与磁盘上的全部日志。
    func clear() {
        ioQueue.async { [weak self] in
            guard let self = self else { return }
            self.stateLock.lock()
            self.entries.removeAll()
            self.stateLock.unlock()
            self.closeHandle()
            self.currentDayKey = ""
            if let files = try? self.fileManager.contentsOfDirectory(at: self.directory, includingPropertiesForKeys: nil) {
                for f in files where f.lastPathComponent.hasPrefix("rex-") {
                    try? self.fileManager.removeItem(at: f)
                }
            }
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: RexLog.didChangeNotification, object: nil)
            }
        }
    }

    // MARK: - 脱敏

    private static let secretPatterns: [(NSRegularExpression, String)] = {
        let specs: [(String, String)] = [
            ("(?i)\\b(token|access_token|refresh_token|key|api_key|apikey|pwd|password|passwd|secret|sign|signature|auth|authorization|cookie)=([^&\\s\"'<>]+)", "$1=***"),
            ("(?i)(Bearer\\s+)[A-Za-z0-9._~+/=-]{6,}", "$1***"),
            ("(?i)((?:authorization|cookie|set-cookie):\\s*)[^\\n]+", "$1***")
        ]
        return specs.compactMap { (pattern, template) in
            guard let re = try? NSRegularExpression(pattern: pattern) else { return nil }
            return (re, template)
        }
    }()

    /// 对日志文本里的 token / cookie / 密码等做脱敏，避免日志导出时泄露凭据。
    static func sanitize(_ text: String) -> String {
        let lower = text.lowercased()
        guard lower.contains("token") || lower.contains("key=") || lower.contains("pwd")
            || lower.contains("pass") || lower.contains("secret") || lower.contains("bearer")
            || lower.contains("cookie") || lower.contains("auth") || lower.contains("sign=") else {
            return text
        }
        var result = text
        for (re, template) in secretPatterns {
            let range = NSRange(result.startIndex..., in: result)
            result = re.stringByReplacingMatches(in: result, range: range, withTemplate: template)
        }
        return result
    }

    // MARK: - 磁盘写入（只在 ioQueue 调用）

    private func appendToFile(line: String, now: Date) {
        let dayKey = Self.dayFormatter.string(from: now)
        if dayKey != currentDayKey {
            closeHandle()
            cleanupOldFiles(now: now)
            currentDayKey = dayKey
            openCurrentFile(dayKey: dayKey)
        }
        guard let data = (line + "\n").data(using: .utf8) else { return }
        if currentFileSize + UInt64(data.count) > maxFileBytes {
            rotateCurrentFile(dayKey: dayKey)
        }
        guard let handle = handle else { return }
        do {
            try handle.write(contentsOf: data)
            currentFileSize += UInt64(data.count)
        } catch {
            closeHandle()
        }
    }

    private func openCurrentFile(dayKey: String) {
        let url = directory.appendingPathComponent("rex-\(dayKey).log")
        if !fileManager.fileExists(atPath: url.path) {
            fileManager.createFile(atPath: url.path, contents: nil)
        }
        let attrs = try? fileManager.attributesOfItem(atPath: url.path)
        let size = (attrs?[.size] as? NSNumber)?.uint64Value ?? 0
        if let h = try? FileHandle(forWritingTo: url) {
            _ = try? h.seekToEnd()
            handle = h
            currentFileSize = size
        }
    }

    private func rotateCurrentFile(dayKey: String) {
        closeHandle()
        let url = directory.appendingPathComponent("rex-\(dayKey).log")
        let rotated = directory.appendingPathComponent("rex-\(dayKey).1.log")
        try? fileManager.removeItem(at: rotated)
        try? fileManager.moveItem(at: url, to: rotated)
        openCurrentFile(dayKey: dayKey)
    }

    private func closeHandle() {
        if let h = handle { try? h.close() }
        handle = nil
        currentFileSize = 0
    }

    private func cleanupOldFiles(now: Date) {
        let cutoff = now.addingTimeInterval(-Double(retentionDays) * 86400)
        guard let files = try? fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey]) else { return }
        for f in files where f.lastPathComponent.hasPrefix("rex-") && f.pathExtension == "log" {
            let date = (try? f.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            if date < cutoff {
                try? fileManager.removeItem(at: f)
            }
        }
    }

    // MARK: - 通知（节流）

    private func scheduleNotify() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self, !self.notifyScheduled else { return }
            self.notifyScheduled = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                guard let self = self else { return }
                self.notifyScheduled = false
                NotificationCenter.default.post(name: RexLog.didChangeNotification, object: nil)
            }
        }
    }

    // MARK: - 工具

    static func padded(_ s: String, _ width: Int) -> String {
        s.count >= width ? s : s + String(repeating: " ", count: width - s.count)
    }
}

import Foundation
#if canImport(Combine)
import Combine
#endif
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// MARK: - 下载任务模型

enum RexDownloadState: String, Codable {
    case queued
    case downloading
    case paused
    case completed
    case failed

    var title: String {
        switch self {
        case .queued: return "等待中"
        case .downloading: return "下载中"
        case .paused: return "已暂停"
        case .completed: return "已完成"
        case .failed: return "下载失败"
        }
    }
}

struct RexDownloadTask: Codable, Identifiable, Equatable {
    var id: String
    var title: String
    var subtitle: String
    var coverURL: String
    var sourceURL: String
    var headers: [String: String]
    var state: RexDownloadState
    var progress: Double
    var receivedBytes: Int64
    var totalBytes: Int64
    var localRelativePath: String
    var errorText: String
    var createdAt: Date
    var isHLS: Bool
    var mediaID: String?

    var stateText: String {
        switch state {
        case .queued:
            return "等待下载"
        case .downloading:
            if totalBytes > 0 {
                return "下载中 \(Int(progress * 100))% · \(RexDownloadManager.formatBytes(receivedBytes)) / \(RexDownloadManager.formatBytes(totalBytes))"
            }
            return "下载中 \(Int(progress * 100))% · \(RexDownloadManager.formatBytes(receivedBytes))"
        case .paused:
            if totalBytes > 0 {
                return "已暂停 \(Int(progress * 100))% · \(RexDownloadManager.formatBytes(receivedBytes)) / \(RexDownloadManager.formatBytes(totalBytes))"
            }
            return "已暂停 · \(RexDownloadManager.formatBytes(receivedBytes))"
        case .completed:
            return "已完成 · \(RexDownloadManager.formatBytes(totalBytes > 0 ? totalBytes : receivedBytes))"
        case .failed:
            return errorText.isEmpty ? "下载失败" : "下载失败：\(errorText)"
        }
    }
}

// MARK: - 下载管理（直链文件 + HLS 离线缓存）

/// 下载中心：
/// - 直链文件（mp4 / mov 等）用 URLSessionDataTask 流式写入本地文件，支持暂停 / 断点续传；
/// - HLS（m3u8）把播放列表、分片、密钥全部落到本地目录，并重写成本地相对路径的 m3u8，离线也能播；
/// - 任务与进度持久化到 Documents/RexDownloads/index.json。
final class RexDownloadManager: NSObject, ObservableObject {
    static let shared = RexDownloadManager()

    @Published private(set) var tasks: [RexDownloadTask] = []

    private final class DirectContext {
        let id: String
        let fileURL: URL
        var offset: Int64
        var handle: FileHandle?

        init(id: String, fileURL: URL, offset: Int64) {
            self.id = id
            self.fileURL = fileURL
            self.offset = offset
        }
    }

    private var session: URLSession!
    private let contextLock = NSLock()
    private var contexts: [Int: DirectContext] = [:]
    private var hlsTasks: [String: Task<Void, Never>] = [:]
    private var lastPublish: [String: Date] = [:]
    private let maxConcurrent = 2
    private let keyIndex = "rex.download.index.v2"

    private override init() {
        super.init()
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 45
        config.timeoutIntervalForResource = 7200
        config.httpMaximumConnectionsPerHost = 4
        session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        load()
    }

    // MARK: - 存储路径

    static var downloadsDirectory: URL {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSSearchPathForDirectoriesInDomains(.documentDirectory, .userDomainMask, true).first ?? NSTemporaryDirectory())
        let dir = base.appendingPathComponent("RexDownloads", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    private func taskDirectory(_ id: String) -> URL {
        Self.downloadsDirectory.appendingPathComponent(id, isDirectory: true)
    }

    func localURL(for task: RexDownloadTask) -> URL? {
        guard !task.localRelativePath.isEmpty else { return nil }
        return Self.downloadsDirectory.appendingPathComponent(task.localRelativePath)
    }

    static func formatBytes(_ bytes: Int64) -> String {
        if bytes <= 0 { return "0 B" }
        let value = Double(bytes)
        if value >= 1024 * 1024 * 1024 { return String(format: "%.2f GB", value / (1024 * 1024 * 1024)) }
        if value >= 1024 * 1024 { return String(format: "%.1f MB", value / (1024 * 1024)) }
        if value >= 1024 { return String(format: "%.1f KB", value / 1024) }
        return "\(bytes) B"
    }

    // MARK: - 队列操作（主线程调用）

    @discardableResult
    func enqueue(title: String, subtitle: String = "", coverURL: String = "", sourceURL: String, headers: [String: String] = [:], mediaID: String? = nil) -> Bool {
        let url = sourceURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let parsed = URL(string: url), let scheme = parsed.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return false }
        if tasks.contains(where: { $0.sourceURL == url && $0.state != .failed }) { return false }
        let id = UUID().uuidString
        let isHLS = parsed.pathExtension.lowercased() == "m3u8"
        let task = RexDownloadTask(
            id: id,
            title: title.isEmpty ? "未命名影片" : title,
            subtitle: subtitle,
            coverURL: coverURL,
            sourceURL: url,
            headers: headers,
            state: .queued,
            progress: 0,
            receivedBytes: 0,
            totalBytes: 0,
            localRelativePath: "",
            errorText: "",
            createdAt: Date(),
            isHLS: isHLS,
            mediaID: mediaID
        )
        tasks.insert(task, at: 0)
        persist()
        RexLog.info(.app, "加入下载：\(task.title) \(task.subtitle) \(isHLS ? "[HLS]" : "")")
        startNextIfNeeded()
        return true
    }

    func pause(_ id: String) {
        guard let task = task(for: id) else { return }
        switch task.state {
        case .queued:
            update(id) { t in t.state = .paused }
            persist()
        case .downloading:
            if task.isHLS {
                hlsTasks[id]?.cancel()
                hlsTasks[id] = nil
                update(id) { t in
                    t.state = .paused
                    t.errorText = ""
                }
                persist()
                startNextIfNeeded()
            } else {
                update(id) { t in
                    t.state = .paused
                }
                // 取消活动任务：delegate 收到 NSURLErrorCancelled 后保留已写文件与 receivedBytes 供断点续传
                cancelActiveDirect(id: id)
                persist()
                startNextIfNeeded()
            }
        default:
            break
        }
    }

    func resume(_ id: String) {
        guard let task = task(for: id) else { return }
        guard task.state == .paused || task.state == .failed || task.state == .queued else { return }
        update(id) { t in
            t.state = .queued
            t.errorText = ""
        }
        persist()
        startNextIfNeeded()
    }

    func retry(_ id: String) {
        guard let task = task(for: id) else { return }
        update(id) { t in
            t.state = .queued
            t.errorText = ""
        }
        persist()
        startNextIfNeeded()
    }

    func remove(_ id: String) {
        hlsTasks[id]?.cancel()
        hlsTasks[id] = nil
        cancelActiveDirect(id: id)
        contextLock.lock()
        contexts = contexts.filter { $0.value.id != id }
        contextLock.unlock()
        try? FileManager.default.removeItem(at: taskDirectory(id))
        tasks.removeAll { $0.id == id }
        persist()
        startNextIfNeeded()
    }

    func clearCompleted() {
        let ids = tasks.filter { $0.state == .completed }.map { $0.id }
        for id in ids {
            try? FileManager.default.removeItem(at: taskDirectory(id))
        }
        tasks.removeAll { $0.state == .completed }
        persist()
    }

    func pauseAll() {
        for t in tasks where t.state == .downloading || t.state == .queued {
            pause(t.id)
        }
    }

    func resumeAll() {
        for t in tasks where t.state == .paused || t.state == .failed {
            resume(t.id)
        }
    }

    func removeAll() {
        for t in tasks { remove(t.id) }
    }

    var activeCount: Int {
        tasks.filter { $0.state == .downloading || $0.state == .queued }.count
    }

    var totalBytesText: String {
        let total = tasks.reduce(Int64(0)) { $0 + ($1.state == .completed ? $1.totalBytes : $1.receivedBytes) }
        return Self.formatBytes(total)
    }

    // MARK: - 内部调度

    private func task(for id: String) -> RexDownloadTask? {
        tasks.first { $0.id == id }
    }

    private func update(_ id: String, _ body: (inout RexDownloadTask) -> Void) {
        guard let idx = tasks.firstIndex(where: { $0.id == id }) else { return }
        body(&tasks[idx])
    }

    private func urlRequest(for task: RexDownloadTask, rangeStart: Int64 = 0) -> URLRequest {
        var request = URLRequest(url: URL(string: task.sourceURL) ?? URL(string: "https://invalid.local")!)
        request.timeoutInterval = 45
        for (k, v) in task.headers { request.setValue(v, forHTTPHeaderField: k) }
        if rangeStart > 0 { request.setValue("bytes=\(rangeStart)-", forHTTPHeaderField: "Range") }
        return request
    }

    private func startNextIfNeeded() {
        var running = tasks.filter { $0.state == .downloading }.count
        for task in tasks where task.state == .queued && running < maxConcurrent {
            running += 1
            if task.isHLS {
                startHLS(task)
            } else {
                startDirect(task)
            }
        }
    }

    private func startDirect(_ task: RexDownloadTask) {
        let dir = taskDirectory(task.id)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        } catch {
            update(task.id) { t in
                t.state = .failed
                t.errorText = "无法创建下载目录"
            }
            persist()
            return
        }
        var working = task
        if working.localRelativePath.isEmpty {
            let ext = Self.fileExtension(for: working.sourceURL)
            working.localRelativePath = "\(working.id)/video.\(ext)"
            update(task.id) { t in t.localRelativePath = working.localRelativePath }
        }
        let fileURL = Self.downloadsDirectory.appendingPathComponent(working.localRelativePath)
        let existingSize: Int64 = {
            guard FileManager.default.fileExists(atPath: fileURL.path) else { return 0 }
            let attrs = try? FileManager.default.attributesOfItem(atPath: fileURL.path)
            return (attrs?[.size] as? NSNumber)?.int64Value ?? 0
        }()
        let resumeOffset = (working.state == .paused || existingSize > 0) ? existingSize : 0
        update(task.id) { t in
            t.state = .downloading
            t.errorText = ""
            t.receivedBytes = resumeOffset
            t.totalBytes = max(t.totalBytes, resumeOffset)
            t.progress = t.totalBytes > 0 ? min(1, Double(resumeOffset) / Double(t.totalBytes)) : 0
        }
        let request = urlRequest(for: working, rangeStart: resumeOffset)
        let dataTask = session.dataTask(with: request)
        dataTask.taskDescription = "rex-download:\(task.id)"
        contextLock.lock()
        contexts[dataTask.taskIdentifier] = DirectContext(id: task.id, fileURL: fileURL, offset: resumeOffset)
        contextLock.unlock()
        lastPublish[task.id] = Date.distantPast
        dataTask.resume()
        persist()
    }

    private func cancelActiveDirect(id: String) {
        session.getAllTasks { list in
            for t in list where t.taskDescription == "rex-download:\(id)" {
                t.cancel()
            }
        }
    }

    private static func fileExtension(for urlString: String) -> String {
        let ext = URL(string: urlString)?.pathExtension.lowercased() ?? ""
        let allowed: Set<String> = ["mp4", "mov", "m4v", "mkv", "webm", "ts", "flv", "avi"]
        return allowed.contains(ext) ? ext : "mp4"
    }

    // MARK: - 持久化

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: keyIndex),
              let saved = try? JSONDecoder().decode([RexDownloadTask].self, from: data) else { return }
        // App 重启后未完成的任务先置为已暂停，用户可手动继续
        tasks = saved.map { t in
            var copy = t
            if copy.state == .downloading || copy.state == .queued {
                copy.state = .paused
            }
            if copy.state == .completed, let url = localURL(for: copy), !FileManager.default.fileExists(atPath: url.path) {
                copy.state = .failed
                copy.errorText = "本地文件已丢失"
            }
            return copy
        }
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(tasks) {
            UserDefaults.standard.set(data, forKey: keyIndex)
        }
    }
}

// MARK: - 直链文件下载代理

extension RexDownloadManager: URLSessionDataDelegate {
    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse, completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        contextLock.lock()
        let ctx = contexts[dataTask.taskIdentifier]
        contextLock.unlock()
        guard let ctx = ctx else {
            completionHandler(.cancel)
            return
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let expected = response.expectedContentLength
        guard status == 200 || status == 206 else {
            completionHandler(.cancel)
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.contextLock.lock()
                self.contexts.removeValue(forKey: dataTask.taskIdentifier)
                self.contextLock.unlock()
                self.update(ctx.id) { t in
                    t.state = .failed
                    t.errorText = "HTTP \(status)"
                }
                self.persist()
                self.startNextIfNeeded()
            }
            return
        }
        // 服务器忽略 Range 返回 200：从头覆盖写入
        let overwrite = status == 200
        if overwrite { ctx.offset = 0 }
        let fm = FileManager.default
        if overwrite || !fm.fileExists(atPath: ctx.fileURL.path) {
            fm.createFile(atPath: ctx.fileURL.path, contents: nil)
        }
        if let handle = try? FileHandle(forWritingTo: ctx.fileURL) {
            if overwrite {
                try? handle.truncate(atOffset: 0)
            } else {
                _ = try? handle.seekToEnd()
            }
            ctx.handle = handle
        }
        let total = expected > 0 ? ctx.offset + expected : 0
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.update(ctx.id) { t in
                if overwrite { t.receivedBytes = 0 }
                if total > 0 { t.totalBytes = total }
            }
            self.publishProgress(id: ctx.id, force: true)
        }
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        contextLock.lock()
        let ctx = contexts[dataTask.taskIdentifier]
        contextLock.unlock()
        guard let ctx = ctx else { return }
        ctx.handle?.write(data)
        ctx.offset += Int64(data.count)
        let now = Date()
        if now.timeIntervalSince(lastPublish[ctx.id] ?? .distantPast) >= 0.15 {
            lastPublish[ctx.id] = now
            let offset = ctx.offset
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.update(ctx.id) { t in
                    t.receivedBytes = offset
                    t.progress = t.totalBytes > 0 ? min(0.99, Double(offset) / Double(t.totalBytes)) : 0
                }
                self.persist()
            }
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        contextLock.lock()
        let ctx = contexts.removeValue(forKey: task.taskIdentifier)
        contextLock.unlock()
        guard let ctx = ctx else { return }
        try? ctx.handle?.close()
        ctx.handle = nil
        let id = ctx.id
        let finalOffset = ctx.offset
        DispatchQueue.main.async { [weak self] in
            guard let self = self, self.tasks.contains(where: { $0.id == id }) else { return }
            if let error = error {
                let ns = error as NSError
                if ns.domain == NSURLErrorDomain && ns.code == NSURLErrorCancelled {
                    // 暂停或删除触发，不动状态
                } else {
                    self.update(id) { t in
                        t.state = .failed
                        t.errorText = error.localizedDescription
                    }
                }
            } else {
                let size = (try? FileManager.default.attributesOfItem(atPath: ctx.fileURL.path)[.size] as? NSNumber)?.int64Value ?? finalOffset
                self.update(id) { t in
                    t.state = .completed
                    t.progress = 1
                    t.receivedBytes = size
                    if t.totalBytes <= 0 { t.totalBytes = size }
                    t.errorText = ""
                }
                RexLog.info(.app, "下载完成：\(self.task(for: id)?.title ?? "")")
            }
            self.persist()
            self.startNextIfNeeded()
        }
    }

    private func publishProgress(id: String, force: Bool) {
        guard let idx = tasks.firstIndex(where: { $0.id == id }) else { return }
        var t = tasks[idx]
        if t.totalBytes > 0 {
            t.progress = min(0.99, Double(t.receivedBytes) / Double(t.totalBytes))
        }
        tasks[idx] = t
    }
}

// MARK: - HLS（m3u8）离线下载

extension RexDownloadManager {
    private struct HLSResource {
        let remote: URL
        let localName: String
        let isKey: Bool
    }

    private func startHLS(_ task: RexDownloadTask) {
        update(task.id) { t in
            t.state = .downloading
            t.errorText = ""
        }
        persist()
        let snapshot = task
        hlsTasks[task.id] = Task { [weak self] in
            await self?.runHLS(snapshot)
        }
    }

    private func runHLS(_ task: RexDownloadTask) async {
        let id = task.id
        let dir = taskDirectory(id)
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            guard let playlistURL = URL(string: task.sourceURL) else {
                throw NSError(domain: "RexDownload", code: 1, userInfo: [NSLocalizedDescriptionKey: "播放列表地址无效"])
            }
            let headers = task.headers
            var mediaURL = playlistURL
            var mediaText = try await Self.fetchText(playlistURL, headers: headers)
            if let variant = Self.bestVariant(in: mediaText, base: playlistURL) {
                mediaURL = variant
                mediaText = try await Self.fetchText(variant, headers: headers)
            }
            try Task.checkCancellation()

            let parsed = Self.buildLocalPlaylist(text: mediaText, base: mediaURL)
            guard !parsed.resources.isEmpty else {
                throw NSError(domain: "RexDownload", code: 2, userInfo: [NSLocalizedDescriptionKey: "播放列表里没有可下载的分片"])
            }
            let totalUnits = parsed.resources.count
            var doneUnits = 0
            var received: Int64 = 0
            let batchSize = 4

            // 先下载密钥 / 初始化分片，再批量下载媒体分片
            let ordered = parsed.resources.filter { $0.isKey } + parsed.resources.filter { !$0.isKey }
            for start in stride(from: 0, to: ordered.count, by: batchSize) {
                try Task.checkCancellation()
                let end = min(start + batchSize, ordered.count)
                let batch = Array(ordered[start..<end])
                let bytes = try await withThrowingTaskGroup(of: Int64.self) { group -> Int64 in
                    for res in batch {
                        group.addTask {
                            try Task.checkCancellation()
                            let data = try await Self.fetchData(res.remote, headers: headers)
                            try data.write(to: dir.appendingPathComponent(res.localName), options: .atomic)
                            return Int64(data.count)
                        }
                    }
                    var sum: Int64 = 0
                    for try await b in group { sum += b }
                    return sum
                }
                doneUnits += batch.count
                received += bytes
                let progress = Double(doneUnits) / Double(max(1, totalUnits))
                let snapshotBytes = received
                await MainActor.run { [weak self] in
                    guard let self = self, let t = self.task(for: id), t.state == .downloading else { return }
                    self.update(id) { item in
                        item.progress = min(0.99, progress)
                        item.receivedBytes = snapshotBytes
                    }
                }
            }
            try Task.checkCancellation()
            let playlistLocal = dir.appendingPathComponent("index.m3u8")
            try parsed.playlist.write(to: playlistLocal, atomically: true, encoding: .utf8)
            let finalBytes = received
            let finalUnits = totalUnits
            await MainActor.run { [weak self] in
                guard let self = self else { return }
                self.hlsTasks[id] = nil
                guard self.tasks.contains(where: { $0.id == id }) else { return }
                self.update(id) { t in
                    t.state = .completed
                    t.progress = 1
                    t.receivedBytes = finalBytes
                    t.totalBytes = finalBytes
                    t.localRelativePath = "\(id)/index.m3u8"
                    t.errorText = ""
                }
                self.persist()
                RexLog.info(.app, "离线缓存完成：\(task.title) \(task.subtitle)（\(finalUnits) 个分片）")
                self.startNextIfNeeded()
            }
        } catch is CancellationError {
            // 暂停 / 删除：状态已由调用方处理
            await MainActor.run { [weak self] in
                self?.hlsTasks[id] = nil
            }
        } catch {
            await MainActor.run { [weak self] in
                guard let self = self else { return }
                self.hlsTasks[id] = nil
                guard self.tasks.contains(where: { $0.id == id }) else { return }
                let ns = error as NSError
                if ns.domain == NSURLErrorDomain && ns.code == NSURLErrorCancelled { return }
                self.update(id) { t in
                    t.state = .failed
                    t.errorText = error.localizedDescription
                }
                self.persist()
                self.startNextIfNeeded()
            }
        }
    }

    private static func fetchData(_ url: URL, headers: [String: String]) async throws -> Data {
        var req = URLRequest(url: url)
        req.timeoutInterval = 45
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        let (data, response) = try await URLSession.shared.data(for: req)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw NSError(domain: "RexDownload", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "HTTP \(http.statusCode)"])
        }
        return data
    }

    private static func fetchText(_ url: URL, headers: [String: String]) async throws -> String {
        let data = try await fetchData(url, headers: headers)
        if let s = String(data: data, encoding: .utf8) { return s }
        return String(decoding: data, as: UTF8.self)
    }

    /// 主播放列表（master）里选码率最高的子播放列表
    private static func bestVariant(in text: String, base: URL) -> URL? {
        let lines = text.split(whereSeparator: { $0 == "\n" || $0 == "\r\n" || $0 == "\r" }).map { String($0).trimmingCharacters(in: .whitespaces) }
        var best: (url: URL, bandwidth: Int)?
        var idx = 0
        while idx < lines.count {
            let line = lines[idx]
            if line.hasPrefix("#EXT-X-STREAM-INF") {
                var bandwidth = 0
                if let regex = try? NSRegularExpression(pattern: "BANDWIDTH=(\\d+)") {
                    let ns = line as NSString
                    if let m = regex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)),
                       m.numberOfRanges > 1 {
                        bandwidth = Int(ns.substring(with: m.range(at: 1))) ?? 0
                    }
                }
                var j = idx + 1
                while j < lines.count && (lines[j].isEmpty || lines[j].hasPrefix("#")) { j += 1 }
                if j < lines.count, let url = URL(string: lines[j], relativeTo: base)?.absoluteURL {
                    if best == nil || bandwidth > (best?.bandwidth ?? -1) {
                        best = (url, bandwidth)
                    }
                }
                idx = j + 1
                continue
            }
            idx += 1
        }
        return best?.url
    }

    /// 把媒体播放列表改写成全部指向本地相对文件，并返回需要下载的资源清单
    private static func buildLocalPlaylist(text: String, base: URL) -> (playlist: String, resources: [HLSResource]) {
        let lines = text.split(whereSeparator: { $0 == "\n" || $0 == "\r\n" || $0 == "\r" }).map { String($0).trimmingCharacters(in: .whitespaces) }
        var out: [String] = []
        var resources: [HLSResource] = []
        var remoteToLocal: [String: String] = [:]
        var keyIndex = 0
        var segmentIndex = 0

        func localName(for remote: URL, key: Bool) -> String {
            let abs = remote.absoluteString
            if let existing = remoteToLocal[abs] { return existing }
            let ext = remote.pathExtension.isEmpty ? (key ? "key" : "ts") : remote.pathExtension
            let name: String
            if key {
                name = String(format: "key_%03d.%@", keyIndex, ext)
                keyIndex += 1
            } else {
                name = String(format: "seg_%05d.%@", segmentIndex, ext)
                segmentIndex += 1
            }
            remoteToLocal[abs] = name
            resources.append(HLSResource(remote: remote, localName: name, isKey: key))
            return name
        }

        func rewriteURI(in line: String) -> String {
            guard let regex = try? NSRegularExpression(pattern: "URI=\"([^\"]*)\"") else { return line }
            let ns = line as NSString
            guard let m = regex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)), m.numberOfRanges > 1 else { return line }
            let raw = ns.substring(with: m.range(at: 1))
            guard let remote = URL(string: raw, relativeTo: base)?.absoluteURL else { return line }
            let isKey = line.hasPrefix("#EXT-X-KEY") || line.hasPrefix("#EXT-X-SESSION-KEY")
            let name = localName(for: remote, key: isKey)
            return ns.replacingCharacters(in: m.range(at: 1), with: name)
        }

        for rawLine in lines where !rawLine.isEmpty {
            if rawLine.hasPrefix("#") {
                if rawLine.hasPrefix("#EXT-X-KEY") || rawLine.hasPrefix("#EXT-X-MAP") || rawLine.hasPrefix("#EXT-X-SESSION-KEY") {
                    out.append(rewriteURI(in: rawLine))
                } else if rawLine.hasPrefix("#EXT-X-SESSION-KEY") {
                    continue
                } else {
                    out.append(rawLine)
                }
            } else if let remote = URL(string: rawLine, relativeTo: base)?.absoluteURL {
                out.append(localName(for: remote, key: false))
            }
        }
        return (out.joined(separator: "\n") + "\n", resources)
    }
}

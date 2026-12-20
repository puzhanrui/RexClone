import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// MARK: - 可重放的资源描述

/// 猫源播放地址经常是 127.0.0.1 的本地代理（依赖当前 Node 源与端口），
/// 一旦 App 重启 / 切换猫源 / 退出播放就失效。
/// 这里保存「怎么重新解析出地址」所需的最少信息，供续播和下载时重新解析。
struct RexReplayDescriptor: Codable, Equatable, Hashable {
    enum Kind: String, Codable {
        /// 猫源播放资源（网盘 / 采集站分享解析出的剧集文件）
        case catSourceResource
        /// 猫源采集接口（catvod 爬虫）
        case catSourceVod
    }

    var kind: Kind
    var resource: CatSourcePlayResource?
    var resourceEpisode: CatSourceResourceEpisode?
    var hit: RexHistoryHit?
    var vodEpisode: RexHistoryEpisode?

    static func resource(_ resource: CatSourcePlayResource, episode: CatSourceResourceEpisode) -> RexReplayDescriptor {
        RexReplayDescriptor(kind: .catSourceResource, resource: resource, resourceEpisode: episode, hit: nil, vodEpisode: nil)
    }

    static func vod(hit: CatSourceHit, episode: CatSourceEpisode) -> RexReplayDescriptor {
        RexReplayDescriptor(
            kind: .catSourceVod,
            resource: nil,
            resourceEpisode: nil,
            hit: RexHistoryHit(hit),
            vodEpisode: RexHistoryEpisode(id: episode.id, name: episode.name, url: episode.url)
        )
    }

    var displayKey: String {
        switch kind {
        case .catSourceResource:
            let res = resource
            return "res|\(res?.sourceKey ?? "")|\(res?.siteID ?? "")|\(res?.shareID ?? "")|\(resourceEpisode?.id ?? "")"
        case .catSourceVod:
            return "vod|\(hit?.sourceName ?? "")|\(hit?.vodID ?? "")|\(vodEpisode?.id ?? "")"
        }
    }
}

// MARK: - 重新解析播放地址

enum RexPlaybackResolver {
    /// 按描述的来源重新解析出可以播放的地址与请求头
    static func resolve(_ replay: RexReplayDescriptor) async -> (url: String, headers: [String: String])? {
        switch replay.kind {
        case .catSourceResource:
            guard let resource = replay.resource, let episode = replay.resourceEpisode else { return nil }
            let catResources = RexResourceStore.shared.resources.filter { $0.kind == .catSource }
            let result = await CatSourceResourceService.shared.playEpisode(resource: resource, episode: episode, catResources: catResources)
            if case .stream(let url, let headers) = result, !url.isEmpty {
                return (url, headers)
            }
            return nil
        case .catSourceVod:
            guard let hit = replay.hit?.asHit, let ep = replay.vodEpisode else { return nil }
            let episode = CatSourceEpisode(id: ep.id, name: ep.name, url: ep.url)
            if let url = await CatSourceService.shared.resolvePlay(hit: hit, episode: episode), !url.isEmpty {
                return (url, [:])
            }
            return nil
        }
    }
}

// MARK: - 播放地址探测 / 上游地址

enum RexStreamProbe {
    static func isLocalHost(_ urlString: String) -> Bool {
        guard let host = URL(string: urlString.trimmingCharacters(in: .whitespacesAndNewlines))?.host?.lowercased() else { return false }
        return host == "127.0.0.1" || host == "localhost" || host == "::1" || host == "0.0.0.0"
    }

    /// 轻量探测地址是否可用：发 Range 0-1 的 GET，收到 2xx/3xx 响应头即判定可达
    static func isReachable(_ urlString: String, headers: [String: String], timeout: TimeInterval = 4) async -> Bool {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return false }
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout + 1
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.httpCookieStorage = nil
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("bytes=0-1", forHTTPHeaderField: "Range")
        request.timeoutInterval = timeout
        for (k, v) in headers { request.setValue(v, forHTTPHeaderField: k) }
        let probe = RexStatusProbe()
        return await probe.run(session: session, request: request, timeout: timeout)
    }

    /// 下载用的地址：本地代理地址尝试解析出真实上游直链（本地代理无法被后台下载/长期续传使用）
    static func downloadURL(for streamURL: String, headers: [String: String], timeout: TimeInterval = 6) async -> String {
        let trimmed = streamURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isLocalHost(trimmed) else { return trimmed }
        // 1. 代理地址若把真实地址放在 url 参数里，直接取出来
        if let comps = URLComponents(string: trimmed),
           let raw = comps.queryItems?.first(where: { $0.name.lowercased() == "url" || $0.name.lowercased() == "playurl" })?.value,
           case let decoded = raw.removingPercentEncoding ?? raw,
           decoded.lowercased().hasPrefix("http"), !isLocalHost(decoded) {
            return decoded
        }
        // 2. 请求本地代理，看是否 302 到外部地址
        guard let url = URL(string: trimmed) else { return trimmed }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("bytes=0-0", forHTTPHeaderField: "Range")
        request.timeoutInterval = timeout
        for (k, v) in headers { request.setValue(v, forHTTPHeaderField: k) }
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout + 1
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }
        let redirect = RexRedirectProbe()
        let finalURL = await redirect.run(session: session, request: request, timeout: timeout)
        if let finalURL = finalURL, !isLocalHost(finalURL) {
            return finalURL
        }
        return trimmed
    }
}

private final class RexStatusProbe {
    private let lock = NSLock()
    private var done = false
    private var continuation: CheckedContinuation<Bool, Never>?

    func run(session: URLSession, request: URLRequest, timeout: TimeInterval) async -> Bool {
        await withCheckedContinuation { (cont: CheckedContinuation<Bool, Never>) in
            lock.lock()
            continuation = cont
            lock.unlock()
            let task = session.dataTask(with: request) { [weak self] _, response, error in
                let ok: Bool
                if let http = response as? HTTPURLResponse {
                    ok = (200...399).contains(http.statusCode)
                } else {
                    ok = error == nil
                }
                self?.finish(ok)
            }
            task.resume()
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout + 0.5) { [weak self] in
                self?.finish(false)
            }
        }
    }

    private func finish(_ value: Bool) {
        lock.lock()
        guard !done, let cont = continuation else { lock.unlock(); return }
        done = true
        continuation = nil
        lock.unlock()
        cont.resume(returning: value)
    }
}

private final class RexRedirectProbe: NSObject, URLSessionDataDelegate {
    private let lock = NSLock()
    private var done = false
    private var finalURL: String?
    private var continuation: CheckedContinuation<String?, Never>?
    private var lastResponseURL: String?

    func run(session: URLSession, request: URLRequest, timeout: TimeInterval) async -> String? {
        // 使用自定义 session 以接管重定向并尽早取消数据
        _ = session
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout + 1
        config.httpCookieStorage = nil
        let ownSession = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        defer { ownSession.finishTasksAndInvalidate() }
        return await withCheckedContinuation { (cont: CheckedContinuation<String?, Never>) in
            lock.lock()
            continuation = cont
            lock.unlock()
            let task = ownSession.dataTask(with: request)
            task.resume()
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout + 0.3) { [weak self] in
                self?.finish(self?.lastResponseURL)
            }
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse, completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        let url = response.url?.absoluteString
        lock.lock()
        lastResponseURL = url
        lock.unlock()
        completionHandler(.cancel)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        lock.lock()
        let url = lastResponseURL
        lock.unlock()
        finish(url)
    }

    private func finish(_ url: String?) {
        lock.lock()
        guard !done, let cont = continuation else { lock.unlock(); return }
        done = true
        continuation = nil
        lock.unlock()
        cont.resume(returning: url)
    }
}

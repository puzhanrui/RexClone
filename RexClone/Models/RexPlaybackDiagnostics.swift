import Foundation
import AVFoundation
import CoreMedia

/// 播放诊断：把「起播信息 / 地址探测 / 实际解码格式 / 失败原因」写入日志，
/// 用来定位「为什么这个源播不了」（格式不支持、403、超时、代理失效等）。
/// 所有输出都经 RexLog 统一脱敏。
enum RexPlaybackDiagnostics {

    // MARK: - 起播摘要

    static func startSummary(url: String,
                             headers: [String: String],
                             title: String,
                             isLive: Bool,
                             replay: RexReplayDescriptor?,
                             episodeIndex: Int?) -> String {
        var parts: [String] = []
        parts.append("标题=\(title)")
        if let episodeIndex = episodeIndex { parts.append("集=\(episodeIndex + 1)") }
        parts.append(isLive ? "直播" : "点播")
        if let replay = replay {
            parts.append("重放=\(replay.kind.rawValue)")
        } else {
            parts.append("无重放信息")
        }
        let trimmed = url.trimmingCharacters(in: .whitespacesAndNewlines)
        if let comps = URLComponents(string: trimmed), let host = comps.host {
            let scheme = comps.scheme?.lowercased() ?? "?"
            let port = comps.port.map { ":\($0)" } ?? ""
            let local = RexStreamProbe.isLocalHost(trimmed)
            parts.append("协议=\(scheme)")
            parts.append("主机=\(host)\(port)\(local ? "(本地代理)" : "")")
            let ext = (comps.path as NSString).pathExtension.lowercased()
            if !ext.isEmpty { parts.append("后缀=.\(ext)") }
            let queryNames = (comps.queryItems ?? []).map { $0.name }
            if !queryNames.isEmpty { parts.append("参数=\(queryNames.joined(separator: ","))") }
        } else {
            parts.append("地址无法解析")
        }
        if !headers.isEmpty {
            parts.append("请求头=\(headers.keys.sorted().joined(separator: ","))")
        }
        return parts.joined(separator: " · ")
    }

    // MARK: - 地址探测

    /// 轻量探测：GET Range 0-255，记录 HTTP 状态、Content-Type、长度与文件头魔数，
    /// 用来判断服务端返回的到底是 m3u8 / mp4 / FLV 还是错误页。
    static func probe(urlString: String, headers: [String: String], timeout: TimeInterval = 5) async -> String {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            return "非 http(s) 地址，跳过探测"
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("bytes=0-255", forHTTPHeaderField: "Range")
        request.timeoutInterval = timeout
        request.cachePolicy = .reloadIgnoringLocalCacheData
        for (k, v) in headers { request.setValue(v, forHTTPHeaderField: k) }
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout + 1
        config.httpCookieStorage = nil
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { return "无 HTTP 响应" }
            var parts: [String] = ["HTTP \(http.statusCode)"]
            if let contentType = http.value(forHTTPHeaderField: "Content-Type") {
                parts.append("Content-Type=\(contentType)")
            }
            if let range = http.value(forHTTPHeaderField: "Content-Range") {
                parts.append("Content-Range=\(range)")
            } else if let length = http.value(forHTTPHeaderField: "Content-Length") {
                parts.append("Content-Length=\(length)")
            }
            if let finalURL = http.url?.absoluteString, finalURL != trimmed {
                parts.append("重定向=\(URL(string: finalURL)?.host ?? finalURL)")
            }
            let hint = sniff(data)
            if !hint.isEmpty { parts.append("文件头=\(hint)") }
            return parts.joined(separator: " · ")
        } catch {
            let ns = error as NSError
            return "探测失败 \(ns.domain)#\(ns.code) \(ns.localizedDescription)"
        }
    }

    /// 根据文件头魔数猜测容器格式（服务端 Content-Type 经常是 application/octet-stream，不可靠）。
    private static func sniff(_ data: Data) -> String {
        guard !data.isEmpty else { return "空响应体" }
        let bytes = [UInt8](data.prefix(200))
        if bytes.count >= 3, bytes[0] == 0x46, bytes[1] == 0x4C, bytes[2] == 0x56 { return "FLV" }
        if let text = String(data: data.prefix(64), encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           text.hasPrefix("#EXTM3U") { return "M3U8(HLS)" }
        if bytes.count >= 8, bytes[4] == 0x66, bytes[5] == 0x74, bytes[6] == 0x79, bytes[7] == 0x70 { return "MP4(ftyp)" }
        if bytes.count >= 4, bytes[0] == 0x1A, bytes[1] == 0x45, bytes[2] == 0xDF, bytes[3] == 0xA3 { return "Matroska/WebM" }
        if bytes.count >= 4, bytes[0] == 0x52, bytes[1] == 0x49, bytes[2] == 0x46, bytes[3] == 0x46 { return "RIFF/AVI" }
        if bytes.count >= 189, bytes[0] == 0x47, bytes[188] == 0x47 { return "MPEG-TS" }
        if bytes.count >= 2, bytes[0] == 0x47, bytes[1] == 0x40 { return "MPEG-TS?" }
        if bytes.count >= 3, bytes[0] == 0x49, bytes[1] == 0x44, bytes[2] == 0x33 { return "ID3(TS/音频)" }
        return ""
    }

    // MARK: - 就绪格式

    static func readySummary(item: AVPlayerItem, url: String) -> String {
        var parts: [String] = []
        let size = item.presentationSize
        if size.width > 0, size.height > 0 {
            parts.append("画面=\(Int(size.width))×\(Int(size.height))")
        }
        if let track = item.asset.tracks(withMediaType: .video).first {
            let fps = track.nominalFrameRate
            if fps > 1 { parts.append(String(format: "帧率=%.0ffps", fps)) }
            if let desc = track.formatDescriptions.first {
                let code = CMFormatDescriptionGetMediaSubType(desc as! CMFormatDescription)
                parts.append("视频编码=\(fourCC(code))")
            }
        } else {
            parts.append("无视频轨")
        }
        if let audio = item.asset.tracks(withMediaType: .audio).first,
           let desc = audio.formatDescriptions.first {
            let code = CMFormatDescriptionGetMediaSubType(desc as! CMFormatDescription)
            parts.append("音频编码=\(fourCC(code))")
        } else {
            parts.append("无音频轨")
        }
        let duration = item.duration.seconds
        if duration.isFinite, duration > 0 {
            parts.append(String(format: "时长=%.1fs", duration))
        }
        if let host = URL(string: url)?.host { parts.append("主机=\(host)") }
        return parts.joined(separator: " · ")
    }

    // MARK: - 失败诊断

    static func failureSummary(error: Error?, item: AVPlayerItem?, url: String) -> String {
        var parts: [String] = []
        if let error = error ?? item?.error {
            let ns = error as NSError
            parts.append("错误=\(ns.domain)#\(ns.code) \(ns.localizedDescription)")
            if let underlying = ns.userInfo[NSUnderlyingErrorKey] as? NSError {
                parts.append("底层=\(underlying.domain)#\(underlying.code) \(underlying.localizedDescription)")
            }
        } else {
            parts.append("错误=无")
        }
        if let item = item {
            parts.append("item状态=\(statusText(item.status))")
            let size = item.presentationSize
            if size.width > 0, size.height > 0 {
                parts.append("画面=\(Int(size.width))×\(Int(size.height))")
            }
        }
        parts.append("主机=\(URL(string: url)?.host ?? "-")")
        return parts.joined(separator: " · ")
    }

    /// 失败后延迟读取：AVPlayerItem 的 errorLog / accessLog 往往在失败瞬间还没填充，
    /// 隔一秒再取能拿到更完整的服务端状态与错误域信息。
    static func errorLogSummary(item: AVPlayerItem) -> String {
        var parts: [String] = []
        if let log = item.errorLog(), let event = log.events.last {
            var seg: [String] = []
            let comment: String? = event.errorComment
            if let comment = comment, !comment.isEmpty { seg.append(comment) }
            seg.append("status=\(event.errorStatusCode)")
            let domain: String? = event.errorDomain
            if let domain = domain, !domain.isEmpty { seg.append("domain=\(domain)") }
            if let server = event.serverAddress, !server.isEmpty { seg.append("server=\(server)") }
            if let uri = event.uri, !uri.isEmpty, let host = URL(string: uri)?.host { seg.append("host=\(host)") }
            parts.append("错误日志=\(seg.joined(separator: ","))")
        }
        let access = accessLogSummary(item: item)
        if !access.isEmpty { parts.append("访问日志=\(access)") }
        return parts.joined(separator: " · ")
    }

    static func accessLogSummary(item: AVPlayerItem) -> String {
        guard let log = item.accessLog(), let event = log.events.last else { return "" }
        var parts: [String] = []
        if let type = event.playbackType, !type.isEmpty { parts.append("类型=\(type)") }
        parts.append("卡顿次数=\(event.numberOfStalls)")
        if event.observedBitrate > 0 {
            parts.append(String(format: "码率=%.0fkbps", event.observedBitrate / 1000))
        }
        if event.numberOfBytesTransferred > 0 {
            parts.append("已传输=\(event.numberOfBytesTransferred / 1024)KB")
        }
        if let server = event.serverAddress, !server.isEmpty { parts.append("服务器=\(server)") }
        if event.durationWatched > 0 {
            parts.append(String(format: "已看=%.0fs", event.durationWatched))
        }
        return parts.joined(separator: " · ")
    }

    static func timeoutSummary(item: AVPlayerItem?, url: String) -> String {
        var parts: [String] = ["超时未就绪"]
        if let item = item {
            parts.append("item状态=\(statusText(item.status))")
            if let error = item.error {
                let ns = error as NSError
                parts.append("错误=\(ns.domain)#\(ns.code) \(ns.localizedDescription)")
            }
            if let last = item.loadedTimeRanges.last?.timeRangeValue {
                let end = last.start.seconds + last.duration.seconds
                parts.append(String(format: "已缓冲=%.1fs", end.isFinite ? end : 0))
            } else {
                parts.append("已缓冲=0s")
            }
        }
        parts.append("主机=\(URL(string: url)?.host ?? "-")")
        return parts.joined(separator: " · ")
    }

    // MARK: - 工具

    private static func statusText(_ status: AVPlayerItem.Status) -> String {
        switch status {
        case .unknown: return "unknown"
        case .readyToPlay: return "readyToPlay"
        case .failed: return "failed"
        @unknown default: return "unknown(\(status.rawValue))"
        }
    }

    static func fourCC(_ code: FourCharCode) -> String {
        let bytes: [UInt8] = [
            UInt8((code >> 24) & 0xFF),
            UInt8((code >> 16) & 0xFF),
            UInt8((code >> 8) & 0xFF),
            UInt8(code & 0xFF)
        ]
        return String(bytes: bytes, encoding: .ascii) ?? ""
    }
}

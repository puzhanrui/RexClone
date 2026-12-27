import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// 猫源自带配置中心（/website）与 App 本地设置之间的桥接：
/// - 读取源自己保存的网盘账号状态，同步到 App 本地（详情页「已配置账号」与设置面板都以源为准）
/// - 在 App 设置里保存的 Cookie 也推送给源，源的 /spider play 才能直接拿到登录态解析直链
final class CatSourceConfigBridge {
    static let shared = CatSourceConfigBridge()

    private init() {}

    // MARK: - 源配置 → App 本地

    /// 从源自己的配置中心读取各网盘配置并同步到本地，返回已配置的账号数量（源不可用时返回 nil）
    @discardableResult
    func syncFromSource(resource: RexResource) async -> Int? {
        guard let bundle = await CatSourceService.shared.bundle(for: resource),
              !bundle.sourceScript.isEmpty else { return nil }
        let key = CatSourceConfigStore.key(forAddress: resource.address)
        let port: Int
        do {
            port = try await CatSourceNodeRuntime.shared.servicePort(sourceKey: key, script: bundle.sourceScript)
        } catch {
            RexLog.warn(.cat, "读取源配置失败：猫源节点不可用（\(error.localizedDescription)）")
            return nil
        }
        let base = "http://127.0.0.1:\(port)"

        var allowed: Set<String> = []
        for entry in bundle.panEntries {
            allowed.insert(CatSourceProviderSpec.normalizeID(entry.id))
        }

        if bundle.configMode == .htmlCenter {
            // 唐三：/website/api/status 的 providers.configured 才是真实的已配置状态
            // （/website/api/credentials 里 thunder.config 默认带设备信息，不能只看非空）
            var configuredProviders: Set<String>?
            var count = 0
            if let status = await Self.getJSON(base + "/website/api/status"),
               let data = status["data"] as? [String: Any],
               let providers = data["providers"] as? [String: Any] {
                var set = Set<String>()
                for (rawProvider, rawInfo) in providers {
                    guard let info = rawInfo as? [String: Any] else { continue }
                    let configured = (info["configured"] as? Bool)
                        ?? ((info["configured"] as? NSNumber)?.boolValue ?? false)
                    if configured { set.insert(CatSourceProviderSpec.normalizeID(rawProvider)) }
                }
                configuredProviders = set
                count = set.filter { allowed.isEmpty || allowed.contains($0) }.count
            }
            // 把源里保存的凭据同步到 App 本地，设置面板里也能看到并修改
            if let json = await Self.getJSON(base + "/website/api/credentials"),
               let data = json["data"] as? [String: Any] {
                for (rawProvider, rawBucket) in data {
                    guard let bucket = rawBucket as? [String: Any] else { continue }
                    let provider = CatSourceProviderSpec.normalizeID(rawProvider)
                    if let configured = configuredProviders, !configured.contains(provider) { continue }
                    for (field, rawValue) in bucket {
                        let value = Self.stringValue(rawValue)
                        guard !value.isEmpty else { continue }
                        if CatSourceConfigStore.shared.credential(provider: provider, field: field, forKey: key) != value {
                            CatSourceConfigStore.shared.setCredential(provider: provider, field: field, value: value, forKey: key)
                        }
                    }
                }
            } else if configuredProviders == nil {
                return nil
            }
            RexLog.info(.cat, "源配置同步（\(resource.name)）：已配置账号 \(count)")
            return count
        }

        // 豆儿：逐个网盘读取保存的凭据
        let pans = Self.douerPans
        let results = await withTaskGroup(of: (String, [(String, String)]).self) { group in
            for pan in pans {
                group.addTask {
                    let values = await Self.fetchDouerPan(base: base, pan: pan)
                    return (pan.localProvider, values)
                }
            }
            var out: [(String, [(String, String)])] = []
            for await r in group { out.append(r) }
            return out
        }
        var count = 0
        for (provider, values) in results {
            var anyValue = false
            for (field, value) in values where !value.isEmpty {
                anyValue = true
                if CatSourceConfigStore.shared.credential(provider: provider, field: field, forKey: key) != value {
                    CatSourceConfigStore.shared.setCredential(provider: provider, field: field, value: value, forKey: key)
                }
            }
            if anyValue, allowed.isEmpty || allowed.contains(provider) { count += 1 }
        }
        // 通用兜底：非豆儿族但同属 webPages 形态的第三方源，可能提供 /website/api/status 通用状态接口
        if count == 0, let generic = await Self.syncGenericStatus(base: base, key: key, allowed: allowed) {
            count = generic
        }
        RexLog.info(.cat, "源配置同步（\(resource.name)）：已配置账号 \(count)")
        return count
    }

    /// 读取通用 /website/api/status + /website/api/credentials（唐三及采用同一套接口的第三方源）
    private static func syncGenericStatus(base: String, key: String, allowed: Set<String>) async -> Int? {
        guard let status = await getJSON(base + "/website/api/status"),
              let data = status["data"] as? [String: Any],
              let providers = data["providers"] as? [String: Any] else { return nil }
        var configuredProviders = Set<String>()
        for (rawProvider, rawInfo) in providers {
            guard let info = rawInfo as? [String: Any] else { continue }
            let configured = (info["configured"] as? Bool)
                ?? ((info["configured"] as? NSNumber)?.boolValue ?? false)
            if configured { configuredProviders.insert(CatSourceProviderSpec.normalizeID(rawProvider)) }
        }
        if let json = await getJSON(base + "/website/api/credentials"),
           let data = json["data"] as? [String: Any] {
            for (rawProvider, rawBucket) in data {
                guard let bucket = rawBucket as? [String: Any] else { continue }
                let provider = CatSourceProviderSpec.normalizeID(rawProvider)
                if !configuredProviders.contains(provider) { continue }
                for (field, rawValue) in bucket {
                    let value = stringValue(rawValue)
                    guard !value.isEmpty else { continue }
                    if CatSourceConfigStore.shared.credential(provider: provider, field: field, forKey: key) != value {
                        CatSourceConfigStore.shared.setCredential(provider: provider, field: field, value: value, forKey: key)
                    }
                }
            }
        }
        return configuredProviders.filter { allowed.isEmpty || allowed.contains($0) }.count
    }

    // MARK: - App 本地 → 源配置

    /// 把 App 设置里保存的凭据推送给源（让源自己的 play 接口能读到 Cookie）
    func pushCredential(sourceKey: String, provider: String, fields: [String: String]) async {
        let resource = await MainActor.run {
            RexResourceStore.shared.resources.first {
                $0.kind == .catSource && CatSourceConfigStore.key(forAddress: $0.address) == sourceKey
            }
        }
        guard let resource = resource,
              let bundle = await CatSourceService.shared.bundle(for: resource),
              !bundle.sourceScript.isEmpty else { return }
        guard let port = try? await CatSourceNodeRuntime.shared.servicePort(sourceKey: sourceKey, script: bundle.sourceScript) else {
            RexLog.warn(.cat, "推送凭据失败：猫源节点不可用")
            return
        }
        let base = "http://127.0.0.1:\(port)"
        let pid = CatSourceProviderSpec.normalizeID(provider)

        if bundle.configMode == .htmlCenter {
            // 唐三：常见网盘走各自专用接口，其余走通用凭据接口
            var done = false
            switch pid {
            case "pan115":
                if let v = fields["cookie"] {
                    done = true
                    _ = await Self.sendJSON(method: "PUT", url: base + "/website/api/pan115/cookie", body: ["value": v])
                }
            case "pan123":
                if fields["account"] != nil || fields["password"] != nil {
                    done = true
                    _ = await Self.sendJSON(method: "PUT", url: base + "/website/api/pan123/account", body: [
                        "account": fields["account"] ?? "",
                        "password": fields["password"] ?? ""
                    ])
                }
            case "pan189":
                if let v = fields["cookie"] {
                    done = true
                    _ = await Self.sendJSON(method: "PUT", url: base + "/website/api/pan189/cookie", body: ["value": v])
                }
                if fields["account"] != nil || fields["password"] != nil {
                    done = true
                    _ = await Self.sendJSON(method: "PUT", url: base + "/website/api/pan189/account", body: [
                        "account": fields["account"] ?? "",
                        "password": fields["password"] ?? ""
                    ])
                }
            case "guangya":
                if let v = fields["token"] {
                    done = true
                    _ = await Self.sendJSON(method: "PUT", url: base + "/website/api/guangya/token", body: ["value": v])
                }
            case "thunder":
                if let v = fields["config"] {
                    done = true
                    _ = await Self.sendJSON(method: "PUT", url: base + "/website/api/thunder/config", body: ["value": v])
                }
            case "bili":
                if let v = fields["cookie"] {
                    done = true
                    _ = await Self.sendJSON(method: "PUT", url: base + "/website/api/bili/cookie", body: ["cookie": v])
                }
            default:
                break
            }
            if done { return }
            // 通用凭据接口 PUT /website/api/credential/:provider/:field
            for (field, value) in fields {
                let ep = pid.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? pid
                let ef = field.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? field
                let ok = await Self.sendJSON(method: "PUT", url: "\(base)/website/api/credential/\(ep)/\(ef)", body: ["value": value])
                if !ok {
                    RexLog.warn(.cat, "推送凭据失败：\(pid).\(field)")
                }
            }
            return
        }

        // 豆儿：各网盘各自的保存接口
        var requests: [(path: String, body: [String: Any])] = []
        switch pid {
        case "quark":
            if let v = fields["cookie"] { requests.append(("/website/quark/cookie", ["cookie": v])) }
        case "uc":
            if let v = fields["cookie"] { requests.append(("/website/uc/cookie", ["cookie": v])) }
        case "baidu":
            if let v = fields["cookie"] { requests.append(("/website/baidu/cookie", ["cookie": v])) }
        case "pan115":
            if let v = fields["cookie"] { requests.append(("/website/115/cookie", ["cookie": v])) }
        case "ali":
            if let v = fields["token"] { requests.append(("/website/ali/token", ["token": v])) }
        case "guangya":
            if let v = fields["token"] { requests.append(("/website/guangyapan/token", ["token": v])) }
        case "new139":
            if let v = fields["session"] { requests.append(("/website/yidong/authorization", ["authorization": v])) }
        case "pan189":
            if fields["account"] != nil || fields["password"] != nil {
                let account = fields["account"] ?? ""
                let password = fields["password"] ?? ""
                requests.append(("/website/tianyi/account", [
                    "username": account,
                    "account": account,
                    "password": password
                ]))
            }
        case "pan123":
            if fields["account"] != nil || fields["password"] != nil {
                let account = fields["account"] ?? ""
                let password = fields["password"] ?? ""
                requests.append(("/website/pan123/account", [
                    "account": account,
                    "username": account,
                    "password": password
                ]))
            }
        default:
            break
        }
        for req in requests {
            let ok = await Self.sendJSON(method: "PUT", url: base + req.path, body: req.body)
            if !ok {
                RexLog.warn(.cat, "推送凭据失败：\(pid) → \(req.path)")
            }
        }
    }

    // MARK: - 豆儿网盘接口定义

    private struct DouerPan {
        let key: String
        let localProvider: String
        let path: String
        let stringField: String?
        let dictFields: [(sourceKey: String, localField: String)]
        let boolKeys: [String]
    }

    private static let douerPans: [DouerPan] = [
        DouerPan(key: "quark", localProvider: "quark", path: "/website/quark/cookie",
                 stringField: "cookie", dictFields: [], boolKeys: []),
        DouerPan(key: "uc", localProvider: "uc", path: "/website/uc/cookie",
                 stringField: "cookie", dictFields: [], boolKeys: []),
        DouerPan(key: "baidu", localProvider: "baidu", path: "/website/baidu/cookie",
                 stringField: "cookie", dictFields: [], boolKeys: []),
        DouerPan(key: "ali", localProvider: "ali", path: "/website/ali/token",
                 stringField: "token", dictFields: [], boolKeys: []),
        DouerPan(key: "xunlei", localProvider: "thunder", path: "/website/xunlei/account",
                 stringField: nil, dictFields: [("username", "account"), ("password", "password")],
                 boolKeys: ["hasAuth"]),
        DouerPan(key: "tianyi", localProvider: "pan189", path: "/website/tianyi/account",
                 stringField: nil, dictFields: [("username", "account"), ("password", "password")],
                 boolKeys: []),
        DouerPan(key: "yidong", localProvider: "new139", path: "/website/yidong/authorization",
                 stringField: nil, dictFields: [("authorization", "session")],
                 boolKeys: ["hasAuth"]),
        DouerPan(key: "123", localProvider: "pan123", path: "/website/pan123/account",
                 stringField: nil, dictFields: [("username", "account"), ("password", "password")],
                 boolKeys: []),
        DouerPan(key: "115", localProvider: "pan115", path: "/website/115/cookie",
                 stringField: "cookie", dictFields: [], boolKeys: []),
        DouerPan(key: "guangyapan", localProvider: "guangya", path: "/website/guangyapan/token",
                 stringField: "token", dictFields: [], boolKeys: [])
    ]

    private static func fetchDouerPan(base: String, pan: DouerPan) async -> [(String, String)] {
        guard let json = await getJSON(base + pan.path) else { return [] }
        var out: [(String, String)] = []
        if let field = pan.stringField {
            let value = stringValue(json["data"])
            if !value.isEmpty { out.append((field, value)) }
            return out
        }
        guard let dict = json["data"] as? [String: Any] else { return out }
        for (sourceKey, localField) in pan.dictFields {
            let value = stringValue(dict[sourceKey])
            if !value.isEmpty { out.append((localField, value)) }
        }
        return out
    }

    // MARK: - HTTP 工具

    private static func getJSON(_ urlString: String) async -> [String: Any]? {
        guard let url = URL(string: urlString) else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return nil }
            return try JSONSerialization.jsonObject(with: data) as? [String: Any]
        } catch {
            return nil
        }
    }

    private static func sendJSON(method: String, url urlString: String, body: [String: Any]) async -> Bool {
        guard let url = URL(string: urlString) else { return false }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 12
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("1", forHTTPHeaderField: "X-CatPaw-Panel")
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        do {
            let (_, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { return false }
            return (200..<300).contains(http.statusCode)
        } catch {
            return false
        }
    }

    private static func stringValue(_ value: Any?) -> String {
        if let s = value as? String { return s.trimmingCharacters(in: .whitespacesAndNewlines) }
        if let n = value as? NSNumber { return n.stringValue }
        return ""
    }
}

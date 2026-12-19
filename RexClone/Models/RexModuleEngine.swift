import Foundation
import JavaScriptCore

/// ForwardWidget 模块引擎：在 JavaScriptCore 里跑 RexRuntime.js（自带的 HTML 解析 / jQuery 子集 /
/// Widget API）与 RexCatVodShim.js（TVBox 爬虫兼容层）。原生侧通过同步 block 桥接提供：
/// __nativeRequest / __nativeLog / __nativeStorage* / __nativeShared* / __nativeTmdbKey。
final class RexModuleEngine {
    static let shared = RexModuleEngine()

    enum EngineError: LocalizedError {
        case contextUnavailable
        case resourceMissing(String)
        case timeout
        case js(String)
        case badResult

        var errorDescription: String? {
            switch self {
            case .contextUnavailable: return "JavaScript 引擎不可用"
            case .resourceMissing(let n): return "缺少运行时资源：\(n)"
            case .timeout: return "模块执行超时"
            case .js(let m): return m
            case .badResult: return "模块返回内容无法解析"
            }
        }
    }

    /// 供 Swift Task 取消时打断正在轮询的 JS 执行。
    private final class CancelToken: @unchecked Sendable {
        private let lock = NSLock()
        private var cancelled = false
        func cancel() { lock.lock(); cancelled = true; lock.unlock() }
        var isCancelled: Bool { lock.lock(); defer { lock.unlock() }; return cancelled }
    }

    /// 并发 worker：每个 worker 持有独立的 JSVirtualMachine / JSContext 与串行队列，
    /// 多个模块可以同时等待网络请求，慢模块（超时站点）不会阻塞其他模块。
    private final class Worker: @unchecked Sendable {
        let index: Int
        let queue: DispatchQueue
        var vm: JSVirtualMachine?
        var context: JSContext?
        /// 只在 queue 线程读写
        var token: CancelToken?
        var deadline: Date?

        init(index: Int) {
            self.index = index
            // 低一档 QoS：模块 JS 解析放到后台优先级，避免抢占主线程导致页面滑动/输入掉帧
            self.queue = DispatchQueue(label: "rex.module.engine.\(index)", qos: .utility)
        }
    }

    private final class WorkerPool: @unchecked Sendable {
        private let lock = NSLock()
        private var idle: [Worker]
        private var waiters: [CheckedContinuation<Worker, Never>] = []

        init(_ workers: [Worker]) { self.idle = workers }

        func acquire() async -> Worker {
            await withCheckedContinuation { cont in
                lock.lock()
                if !idle.isEmpty {
                    let worker = idle.removeLast()
                    lock.unlock()
                    cont.resume(returning: worker)
                } else {
                    waiters.append(cont)
                    lock.unlock()
                }
            }
        }

        func release(_ worker: Worker) {
            lock.lock()
            if !waiters.isEmpty {
                let cont = waiters.removeFirst()
                lock.unlock()
                cont.resume(returning: worker)
            } else {
                idle.append(worker)
                lock.unlock()
            }
        }
    }

    /// 同时执行的模块数量（每个占用一个独立 JS 虚拟机）。
    static let maxConcurrentWorkers = 3
    private let pool: WorkerPool

    private init() {
        let workers = (0..<RexModuleEngine.maxConcurrentWorkers).map { Worker(index: $0) }
        pool = WorkerPool(workers)
    }

    private static let ua = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"

    // MARK: - 公共接口

    /// 预加载运行时（可选）。
    func warmUp() async {
        _ = try? await perform { _, _ in true }
    }

    func metadata(source: String, timeout: TimeInterval = 30) async throws -> RexWidgetMetadata {
        let json = try await perform { ctx, worker in
            ctx.setObject(source as NSString, forKeyedSubscript: "__rexSrc" as NSString)
            return try self.runLocked(ctx, worker: worker, script: "__rex.metadata(__rexSrc)", timeout: timeout)
        }
        guard let data = json.data(using: .utf8) else { throw EngineError.badResult }
        do {
            return try JSONDecoder().decode(RexWidgetMetadata.self, from: data)
        } catch {
            throw EngineError.badResult
        }
    }

    /// 运行模块顶层函数（loadHome / loadDetail / search / loadResource …），返回 JSON 文本。
    func run(source: String, functionName: String, params: [String: Any], timeout: TimeInterval = 45) async throws -> String {
        let fn = Self.safeIdentifier(functionName)
        guard !fn.isEmpty else { throw EngineError.js("模块函数名无效") }
        let paramsJSON = Self.jsonString(Self.sanitize(params))
        return try await perform { ctx, worker in
            ctx.setObject(source as NSString, forKeyedSubscript: "__rexSrc" as NSString)
            ctx.setObject(paramsJSON as NSString, forKeyedSubscript: "__rexParams" as NSString)
            return try self.runLocked(ctx, worker: worker, script: "__rex.run(__rexSrc, '\(fn)', __rexParams)", timeout: timeout)
        }
    }

    func runItems(source: String, functionName: String, params: [String: Any], timeout: TimeInterval = 45) async throws -> [RexWidgetItem] {
        let json = try await run(source: source, functionName: functionName, params: params, timeout: timeout)
        return try Self.decodeItems(json)
    }

    func runResources(source: String, functionName: String, params: [String: Any], timeout: TimeInterval = 45) async throws -> [RexWidgetResource] {
        let json = try await run(source: source, functionName: functionName, params: params, timeout: timeout)
        return try Self.decodeResources(json)
    }

    func runDetail(source: String, link: String, timeout: TimeInterval = 45) async throws -> RexWidgetItem? {
        let argsJSON = Self.jsonString([link])
        let json = try await perform { ctx, worker in
            ctx.setObject(source as NSString, forKeyedSubscript: "__rexSrc" as NSString)
            ctx.setObject(argsJSON as NSString, forKeyedSubscript: "__rexArgs" as NSString)
            return try self.runLocked(ctx, worker: worker, script: "__rex.runArgs(__rexSrc, 'loadDetail', __rexArgs)", timeout: timeout)
        }
        return Self.decodeItem(json)
    }

    /// TVBox / CatVod 爬虫：action = home / homeVod / category / detail / play / search / init。
    func catvod(source: String, action: String, args: [Any], timeout: TimeInterval = 45) async throws -> String {
        let act = Self.safeIdentifier(action)
        guard !act.isEmpty else { throw EngineError.js("爬虫动作无效") }
        let argsJSON = Self.jsonString(Self.sanitize(args))
        return try await perform { ctx, worker in
            ctx.setObject(source as NSString, forKeyedSubscript: "__rexSrc" as NSString)
            ctx.setObject(argsJSON as NSString, forKeyedSubscript: "__rexArgs" as NSString)
            return try self.runLocked(ctx, worker: worker, script: "__rex.catvod(__rexSrc, '\(act)', __rexArgs)", timeout: timeout)
        }
    }

    // MARK: - 解码

    static func decodeItems(_ json: String) throws -> [RexWidgetItem] {
        let data = Data(json.utf8)
        let decoder = JSONDecoder()
        if let arr = try? decoder.decode([RexWidgetItem].self, from: data) { return arr }
        if let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
            for key in ["list", "items", "results", "data"] {
                if let arr = obj[key] as? [[String: Any]],
                   let d = try? JSONSerialization.data(withJSONObject: arr),
                   let items = try? decoder.decode([RexWidgetItem].self, from: d) {
                    return items
                }
            }
        }
        if let single = decodeItem(json) { return [single] }
        throw EngineError.badResult
    }

    static func decodeItem(_ json: String) -> RexWidgetItem? {
        let data = Data(json.utf8)
        let decoder = JSONDecoder()
        if let item = try? decoder.decode(RexWidgetItem.self, from: data) { return item }
        if let arr = try? decoder.decode([RexWidgetItem].self, from: data) { return arr.first }
        if let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
            for key in ["list", "items", "results", "data"] {
                if let arr = obj[key] as? [[String: Any]],
                   let d = try? JSONSerialization.data(withJSONObject: arr),
                   let items = try? decoder.decode([RexWidgetItem].self, from: d),
                   let first = items.first {
                    return first
                }
                if let single = obj[key] as? [String: Any],
                   let d = try? JSONSerialization.data(withJSONObject: single),
                   let item = try? decoder.decode(RexWidgetItem.self, from: d) {
                    return item
                }
            }
        }
        return nil
    }

    static func decodeResources(_ json: String) throws -> [RexWidgetResource] {
        let data = Data(json.utf8)
        let decoder = JSONDecoder()
        if let arr = try? decoder.decode([RexWidgetResource].self, from: data) { return arr }
        if let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
            for key in ["list", "items", "resources", "data"] {
                if let arr = obj[key] as? [[String: Any]],
                   let d = try? JSONSerialization.data(withJSONObject: arr),
                   let items = try? decoder.decode([RexWidgetResource].self, from: d) {
                    return items
                }
            }
        }
        return []
    }

    // MARK: - 执行

    private func perform<T>(_ work: @escaping (JSContext, Worker) throws -> T) async throws -> T {
        if Task.isCancelled { throw CancellationError() }
        let worker = await pool.acquire()
        defer { pool.release(worker) }
        if Task.isCancelled { throw CancellationError() }
        let token = CancelToken()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<T, Error>) in
                worker.queue.async {
                    if token.isCancelled {
                        cont.resume(throwing: CancellationError())
                        return
                    }
                    worker.token = token
                    worker.deadline = nil
                    defer {
                        worker.token = nil
                        worker.deadline = nil
                    }
                    do {
                        let ctx = try self.contextLocked(for: worker)
                        cont.resume(returning: try work(ctx, worker))
                    } catch {
                        cont.resume(throwing: error)
                    }
                }
            }
        } onCancel: {
            token.cancel()
        }
    }

    private func contextLocked(for worker: Worker) throws -> JSContext {
        if let ctx = worker.context { return ctx }
        let vm = JSVirtualMachine()
        guard let ctx = JSContext(virtualMachine: vm) else { throw EngineError.contextUnavailable }
        ctx.exceptionHandler = { _, exception in
            if let exception = exception {
                NSLog("[RexModuleEngine] JS exception: %@", exception.toString() ?? "")
            }
        }
        installBridges(ctx, worker: worker)
        let runtime = try loadScript("RexRuntime")
        ctx.evaluateScript(runtime, withSourceURL: URL(string: "rex://RexRuntime.js"))
        let catvod = try loadScript("RexCatVodShim")
        ctx.evaluateScript(catvod, withSourceURL: URL(string: "rex://RexCatVodShim.js"))
        worker.vm = vm
        worker.context = ctx
        return ctx
    }

    private func loadScript(_ name: String) throws -> String {
        guard let url = Bundle.main.url(forResource: name, withExtension: "js"),
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            throw EngineError.resourceMissing("\(name).js")
        }
        return text
    }

    private func runLocked(_ ctx: JSContext, worker: Worker, script: String, timeout: TimeInterval) throws -> String {
        let deadline = Date().addingTimeInterval(timeout)
        worker.deadline = deadline
        defer { worker.deadline = nil }
        ctx.evaluateScript("__rex.state.done = false; __rex.state.result = ''; __rex.state.error = '';")
        ctx.exception = nil
        ctx.evaluateScript(script)
        if let ex = ctx.exception {
            ctx.exception = nil
            let message = ex.toString() ?? "JS 异常"
            RexLog.error(.module, "JS 异常: \(message)")
            throw EngineError.js(message)
        }
        while true {
            if worker.token?.isCancelled == true {
                ctx.evaluateScript("__rex.state.done = true; __rex.state.error = 'cancelled';")
                throw CancellationError()
            }
            let done = ctx.evaluateScript("__rex.state.done")?.toBool() ?? false
            if done { break }
            if Date() >= deadline {
                ctx.evaluateScript("__rex.state.done = true; __rex.state.error = 'timeout';")
                RexLog.warn(.module, "JS 执行超时（\(Int(timeout))s）")
                throw EngineError.timeout
            }
            // 让出一点时间，JSC 在下一次脚本调用结束时排空 microtask 队列
            Thread.sleep(forTimeInterval: 0.01)
        }
        let error = ctx.evaluateScript("__rex.state.error")?.toString() ?? ""
        if !error.isEmpty && error != "undefined" && error != "null" {
            throw EngineError.js(error)
        }
        return ctx.evaluateScript("__rex.state.result")?.toString() ?? ""
    }

    // MARK: - 原生桥

    private func installBridges(_ ctx: JSContext, worker: Worker) {
        let log: @convention(block) (String) -> Void = { msg in
            RexLog.debug(.js, msg)
        }
        setBridge(ctx, name: "__nativeLog", block: log)

        let request: @convention(block) (String, String, String, String, String) -> String = { method, url, headers, body, timeout in
            return RexModuleEngine.syncRequest(
                method: method, url: url, headersJSON: headers, body: body, timeout: timeout,
                token: worker.token, deadline: worker.deadline
            )
        }
        setBridge(ctx, name: "__nativeRequest", block: request)

        let storageGet: @convention(block) (String) -> String = { key in
            UserDefaults.standard.string(forKey: "rex.jsstore." + key) ?? ""
        }
        setBridge(ctx, name: "__nativeStorageGet", block: storageGet)

        let storageSet: @convention(block) (String, String) -> Void = { key, value in
            UserDefaults.standard.set(value, forKey: "rex.jsstore." + key)
        }
        setBridge(ctx, name: "__nativeStorageSet", block: storageSet)

        let storageRemove: @convention(block) (String) -> Void = { key in
            UserDefaults.standard.removeObject(forKey: "rex.jsstore." + key)
        }
        setBridge(ctx, name: "__nativeStorageRemove", block: storageRemove)

        let sharedGet: @convention(block) (String, String) -> String = { ns, key in
            let dict = (UserDefaults.standard.dictionary(forKey: "rex.jsshared." + ns) as? [String: String]) ?? [:]
            return dict[key] ?? ""
        }
        setBridge(ctx, name: "__nativeSharedGet", block: sharedGet)

        let sharedSet: @convention(block) (String, String, String) -> Void = { ns, key, value in
            let name = "rex.jsshared." + ns
            var dict = (UserDefaults.standard.dictionary(forKey: name) as? [String: String]) ?? [:]
            dict[key] = value
            UserDefaults.standard.set(dict, forKey: name)
        }
        setBridge(ctx, name: "__nativeSharedSet", block: sharedSet)

        let sharedRemove: @convention(block) (String, String) -> Void = { ns, key in
            let name = "rex.jsshared." + ns
            var dict = (UserDefaults.standard.dictionary(forKey: name) as? [String: String]) ?? [:]
            dict.removeValue(forKey: key)
            UserDefaults.standard.set(dict, forKey: name)
        }
        setBridge(ctx, name: "__nativeSharedRemove", block: sharedRemove)

        let sharedKeys: @convention(block) (String) -> String = { ns in
            let dict = (UserDefaults.standard.dictionary(forKey: "rex.jsshared." + ns) as? [String: String]) ?? [:]
            return RexModuleEngine.jsonString(Array(dict.keys))
        }
        setBridge(ctx, name: "__nativeSharedKeys", block: sharedKeys)

        let tmdbKey: @convention(block) () -> String = {
            UserDefaults.standard.string(forKey: "rex.tmdb.key") ?? ""
        }
        setBridge(ctx, name: "__nativeTmdbKey", block: tmdbKey)
    }

    private func setBridge<T>(_ ctx: JSContext, name: String, block: T) {
        ctx.setObject(unsafeBitCast(block, to: AnyObject.self), forKeyedSubscript: name as NSString)
    }

    // MARK: - 同步 HTTP

    private final class RequestBox {
        var status = 0
        var data = Data()
        var headers: [String: String] = [:]
        var error: String?
    }

    private static func syncRequest(method: String, url: String, headersJSON: String, body: String, timeout: String, token: CancelToken? = nil, deadline: Date? = nil) -> String {
        let trimmed = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let u = URL(string: trimmed) else {
            RexLog.warn(.network, "请求地址无效: \(url)")
            return errorJSON("bad url")
        }
        let started = Date()
        var t = min(max(Double(timeout) ?? 20, 1), 120)
        // 模块整体执行时限更紧时，请求也跟着提前截止，避免慢站点长时间占住 worker
        if let deadline = deadline {
            t = max(0.3, min(t, deadline.timeIntervalSinceNow))
        }
        let hardDeadline = started.addingTimeInterval(t)
        var req = URLRequest(url: u, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: t + 3)
        let verb = method.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        req.httpMethod = verb.isEmpty ? "GET" : verb
        req.setValue(ua, forHTTPHeaderField: "User-Agent")
        if let data = headersJSON.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data),
           let h = obj as? [String: Any] {
            for (k, v) in h {
                if let s = v as? String {
                    req.setValue(s, forHTTPHeaderField: k)
                } else if let n = v as? NSNumber {
                    req.setValue(n.stringValue, forHTTPHeaderField: k)
                }
            }
        }
        if !body.isEmpty, req.httpMethod != "GET", req.httpMethod != "HEAD" {
            req.httpBody = body.data(using: .utf8)
        }

        let box = RequestBox()
        let sem = DispatchSemaphore(value: 0)
        let task = URLSession.shared.dataTask(with: req) { data, response, error in
            defer { sem.signal() }
            if let error = error {
                box.error = error.localizedDescription
                return
            }
            let http = response as? HTTPURLResponse
            box.status = http?.statusCode ?? 0
            if let data = data { box.data = data }
            if let fields = http?.allHeaderFields {
                var out: [String: String] = [:]
                for (k, v) in fields { out["\(k)"] = "\(v)" }
                box.headers = out
            }
        }
        task.resume()
        while true {
            if sem.wait(timeout: .now() + 0.1) != .timedOut { break }
            if token?.isCancelled == true {
                task.cancel()
                RexLog.debug(.network, "请求已取消 \(req.httpMethod ?? "GET") \(trimmed)")
                return errorJSON("cancelled")
            }
            if Date() >= hardDeadline {
                task.cancel()
                RexLog.warn(.network, "请求超时 \(req.httpMethod ?? "GET") \(trimmed) \(String(format: "%.1f", t))s")
                return errorJSON("timeout")
            }
        }
        let elapsed = Int(Date().timeIntervalSince(started) * 1000)
        if let err = box.error {
            RexLog.warn(.network, "请求失败 \(req.httpMethod ?? "GET") \(trimmed) · \(err)")
            return errorJSON(err)
        }
        if (200..<300).contains(box.status) {
            RexLog.debug(.network, "\(req.httpMethod ?? "GET") \(trimmed) -> \(box.status) \(elapsed)ms \(box.data.count)B")
        } else {
            RexLog.warn(.network, "请求异常 \(req.httpMethod ?? "GET") \(trimmed) -> HTTP \(box.status) \(elapsed)ms")
        }
        let text = decodeText(box.data)
        let payload: [String: Any] = [
            "status": box.status,
            "data": text,
            "headers": box.headers
        ]
        return jsonString(payload)
    }

    static func decodeText(_ data: Data) -> String {
        if data.isEmpty { return "" }
        if let s = String(data: data, encoding: .utf8) { return s }
        let gb = CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue))
        if let s = String(data: data, encoding: String.Encoding(rawValue: gb)) { return s }
        return String(decoding: data, as: UTF8.self)
    }

    // MARK: - 工具

    private static func errorJSON(_ message: String) -> String {
        jsonString(["status": 0, "data": "", "headers": [String: String](), "error": message])
    }

    static func jsonString(_ obj: Any) -> String {
        guard JSONSerialization.isValidJSONObject(obj),
              let data = try? JSONSerialization.data(withJSONObject: obj, options: []),
              let s = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return s
    }

    static func safeIdentifier(_ raw: String) -> String {
        let allowed = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_$")
        return String(raw.filter { allowed.contains($0) })
    }

    private static func sanitize(_ value: Any) -> Any {
        switch value {
        case let s as String: return s
        case let n as NSNumber: return n
        case let a as [Any]: return a.map { sanitize($0) }
        case let d as [String: Any]:
            var out: [String: Any] = [:]
            for (k, v) in d { out[k] = sanitize(v) }
            return out
        case is NSNull: return NSNull()
        default: return String(describing: value)
        }
    }
}

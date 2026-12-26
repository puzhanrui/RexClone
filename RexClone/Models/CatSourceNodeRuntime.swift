import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import NodeMobile

/// 猫源（CatPaw）本质上是一套自带 Node 服务的整包脚本：
/// 源里包含完整的 Fastify 服务与 React 配置页（/homepage、/website、弹幕服务 ...）。
/// 为了不改动源自带的任何页面与逻辑，这里内嵌 NodeMobile（Node 18）在后台线程运行源脚本，
/// 由源自己监听 127.0.0.1 上的随机端口，App 只需用 WKWebView 打开源自己的页面。
final class CatSourceNodeRuntime {
    static let shared = CatSourceNodeRuntime()

    private let lock = NSLock()
    private var booted = false
    private var booting = false
    private var bootAttempted = false
    private var controlPort: Int?
    private var waiters: [(Result<Int, Error>) -> Void] = []
    /// Node 运行时同一时刻只驻留一个猫源；记录当前已启动源的端口，重复调用不再走 /start 触发切换
    private var activeSource: (key: String, signature: Int, port: Int, page: String)?
    /// 串行化「启动猫源」流程的异步互斥锁
    private let startMutex = AsyncMutex()

    private let rootDir: URL = {
        let fm = FileManager.default
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("CatSourceNode", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: nil)
        return dir
    }()

    private init() {}

    // MARK: - 对外入口

    /// 把猫源脚本写入沙盒并交给 Node 运行，返回源自己页面的地址。
    /// - Parameter page: 指定入口路径（如站点设置固定用 `/website`）；为 nil 时使用源默认入口（豆儿 `/homepage`、唐三 `/website`）。
    func pageURL(sourceKey: String, script: String, page: String? = nil) async throws -> URL {
        let started = try await prepareSource(sourceKey: sourceKey, script: script)
        let requested = page?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let pagePath = requested.hasPrefix("/") ? requested : started.page
        guard let pageURL = URL(string: "http://127.0.0.1:\(started.port)\(pagePath)") else {
            throw NSError(domain: "CatSourceNode", code: 3, userInfo: [
                NSLocalizedDescriptionKey: "猫源页面地址无效"
            ])
        }
        RexLog.info(.cat, "猫源内置页 \(started.key)：端口 \(started.port) · 入口 \(pagePath)")
        return pageURL
    }

    /// 只保证源服务已启动并返回 127.0.0.1 端口（详情页播放资源直接调用源自己的 /spider 搜索接口）。
    func servicePort(sourceKey: String, script: String) async throws -> Int {
        let started = try await prepareSource(sourceKey: sourceKey, script: script)
        RexLog.info(.cat, "猫源资源节点 \(started.key)：端口 \(started.port)")
        return started.port
    }

    private func prepareSource(sourceKey: String, script: String) async throws -> (key: String, port: Int, page: String) {
        let key = Self.sanitized(key: sourceKey)
        let signature = script.hashValue

        // 快速路径：当前源已由上一次启动流程拉起
        lock.lock()
        if let active = activeSource, active.key == key, active.signature == signature {
            lock.unlock()
            return (key, active.port, active.page)
        }
        lock.unlock()

        // 串行启动：打开详情页时会同步源配置、紧接着点「设置 / 配置中心」又会请求页面，
        // 两边并发打到 /start 会让源进程绑定两个端口，其中一次等 90 秒后报 "port not listening"。
        await startMutex.lock()
        do {
            let result = try await startSource(key: key, signature: signature, script: script)
            await startMutex.unlock()
            return result
        } catch {
            await startMutex.unlock()
            throw error
        }
    }

    private func startSource(key: String, signature: Int, script: String) async throws -> (key: String, port: Int, page: String) {
        // 排到自己时，前一个等待者可能刚把同一个源启动完，直接复用
        lock.lock()
        if let active = activeSource, active.key == key, active.signature == signature {
            lock.unlock()
            return (key, active.port, active.page)
        }
        lock.unlock()

        let root = rootDir
        let fileURL = root.appendingPathComponent("sources", isDirectory: true).appendingPathComponent(key, isDirectory: true)
        let logURL = root.appendingPathComponent("node.log")

        try await Task.detached(priority: .userInitiated) {
            let fm = FileManager.default
            try fm.createDirectory(at: fileURL, withIntermediateDirectories: true, attributes: nil)
            let indexURL = fileURL.appendingPathComponent("index.js")
            let existing = try? String(contentsOf: indexURL, encoding: .utf8)
            if existing != script {
                try script.write(to: indexURL, atomically: true, encoding: .utf8)
            }
            let runnerURL = root.appendingPathComponent("runner.js")
            try Self.runnerScript.write(to: runnerURL, atomically: true, encoding: .utf8)
        }.value

        let control = try await ensureBooted()
        let requestURL = URL(string: "http://127.0.0.1:\(control)/start?key=\(key)")!
        var request = URLRequest(url: requestURL)
        request.timeoutInterval = 150
        request.cachePolicy = .reloadIgnoringLocalCacheData

        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                let body = String(data: data, encoding: .utf8) ?? ""
                throw NSError(domain: "CatSourceNode", code: 1, userInfo: [
                    NSLocalizedDescriptionKey: "猫源服务启动失败：\(body.prefix(220))"
                ])
            }
            guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let port = obj["port"] as? Int, port > 0 else {
                throw NSError(domain: "CatSourceNode", code: 2, userInfo: [
                    NSLocalizedDescriptionKey: "猫源服务未返回监听端口"
                ])
            }
            let page = (obj["page"] as? String) ?? "/website"
            lock.lock()
            activeSource = (key, signature, port, page)
            lock.unlock()
            let tail = Self.tail(of: logURL, lines: 12)
            if !tail.isEmpty {
                for line in tail.split(separator: "\n").suffix(6) {
                    RexLog.debug(.cat, "猫源节点 › \(line)")
                }
            }
            return (key, port, page)
        } catch {
            lock.lock()
            activeSource = nil
            lock.unlock()
            let tail = Self.tail(of: logURL, lines: 20)
            if !tail.isEmpty {
                RexLog.warn(.cat, "猫源节点日志：\n\(tail)")
            }
            let message = (error as NSError).localizedDescription
            RexLog.warn(.cat, "猫源内置页启动失败 \(key)：\(message)")
            throw error
        }
    }

    // MARK: - Node 进程生命周期（NodeMobile 只能启动一次）

    private func ensureBooted() async throws -> Int {
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Int, Error>) in
            lock.lock()
            if booted, let port = controlPort {
                lock.unlock()
                continuation.resume(returning: port)
                return
            }
            if bootAttempted && !booting {
                lock.unlock()
                continuation.resume(throwing: NSError(domain: "CatSourceNode", code: 5, userInfo: [
                    NSLocalizedDescriptionKey: "猫源节点启动失败，请重启 App 后重试"
                ]))
                return
            }
            waiters.append { result in
                continuation.resume(with: result)
            }
            let shouldStart = !booting
            booting = true
            bootAttempted = true
            lock.unlock()
            if shouldStart { boot() }
        }
    }

    private func boot() {
        let root = rootDir
        let runnerPath = root.appendingPathComponent("runner.js").path
        let portFile = root.appendingPathComponent("control_port.txt")
        try? FileManager.default.removeItem(at: portFile)
        lock.lock()
        controlPort = nil
        lock.unlock()

        let thread = Thread { [weak self] in
            // Node 的 libuv 要求 argv 字符串位于连续内存中
            let rawArgs: [String] = ["node", runnerPath]
            var totalBytes = 0
            for arg in rawArgs { totalBytes += arg.utf8.count + 1 }
            let buffer = UnsafeMutablePointer<CChar>.allocate(capacity: max(totalBytes, 1))
            buffer.initialize(repeating: 0, count: max(totalBytes, 1))
            var pointers: [UnsafeMutablePointer<CChar>?] = []
            var cursor = buffer
            for arg in rawArgs {
                let bytes = Array(arg.utf8)
                for (index, byte) in bytes.enumerated() {
                    cursor[index] = CChar(bitPattern: byte)
                }
                cursor[bytes.count] = 0
                pointers.append(cursor)
                cursor = cursor.advanced(by: bytes.count + 1)
            }
            pointers.append(nil)
            _ = node_start(Int32(rawArgs.count), &pointers)
            buffer.deallocate()
            // node_start 正常不会返回；若返回说明 Node 已退出
            self?.finishBoot(result: .failure(NSError(domain: "CatSourceNode", code: 4, userInfo: [
                NSLocalizedDescriptionKey: "猫源节点已退出"
            ])))
        }
        thread.name = "CatSourceNode"
        thread.start()

        // 轮询 runner.js 写出的控制端口
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let deadline = Date().addingTimeInterval(40)
            while Date() < deadline {
                if let port = self?.readControlPort() {
                    self?.finishBoot(result: .success(port))
                    return
                }
                Thread.sleep(forTimeInterval: 0.1)
            }
            self?.finishBoot(result: .failure(NSError(domain: "CatSourceNode", code: 5, userInfo: [
                NSLocalizedDescriptionKey: "猫源节点启动超时"
            ])))
        }
    }

    private func finishBoot(result: Result<Int, Error>) {
        lock.lock()
        let pending = waiters
        waiters.removeAll()
        switch result {
        case .success(let port):
            booted = true
            booting = false
            controlPort = port
            RexLog.info(.cat, "猫源节点控制端口：\(port)")
        case .failure:
            booting = false
        }
        lock.unlock()
        pending.forEach { $0(result) }
    }

    private func readControlPort() -> Int? {
        let file = rootDir.appendingPathComponent("control_port.txt")
        guard let text = try? String(contentsOf: file, encoding: .utf8),
              let value = Int(text.trimmingCharacters(in: .whitespacesAndNewlines)),
              value > 0 else { return nil }
        return value
    }

    private static func sanitized(key: String) -> String {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-")
        let cleaned = key.unicodeScalars.filter { allowed.contains($0) }.map { String($0) }.joined()
        return cleaned.isEmpty ? "source" : cleaned
    }

    private static func tail(of url: URL, lines: Int) -> String {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return "" }
        return text.split(separator: "\n", omittingEmptySubsequences: true).suffix(lines).joined(separator: "\n")
    }

    // MARK: - 监管脚本
    //
    // 负责：
    // 1. 注入猫爪源预期的宿主 shim（catServerFactory / catDartServerPort / messageToDart）
    // 2. 启动一个本地控制服务，接受 /start?key=xxx 指令，在独立数据目录中运行源自带服务
    // 3. 同一时间只运行一个源，切换时调用源的 stop() 释放内存
    private static let runnerScript = #"""
    'use strict';
    const http = require('http');
    const fs = require('fs');
    const path = require('path');
    const net = require('net');

    const root = __dirname;
    function log() {
      const args = Array.prototype.slice.call(arguments);
      const line = '[' + new Date().toISOString() + '] ' + args.map(function (a) {
        if (typeof a === 'string') return a;
        try { return JSON.stringify(a); } catch (e) { return String(a); }
      }).join(' ');
      try { fs.appendFileSync(path.join(root, 'node.log'), line + '\n'); } catch (e) {}
      console.log(line);
    }

    global.catServerFactory = function (handler) { return http.createServer(handler); };
    global.catDartServerPort = function () { return 0; };
    global.messageToDart = async function (msg) { log('messageToDart', msg && msg.action || msg); return null; };

    process.env.NODE_ENV = 'production';

    let current = { key: null, mod: null, port: 0, page: '' };
    const loaded = new Map();

    // 串行化 /start：并发请求排队执行，后一个执行时若源已启动会直接复用（避免绑定两个端口）
    let startQueue = Promise.resolve();
    function enqueueStart(task) {
      const run = startQueue.then(task, task);
      startQueue = run.then(function () {}, function () {});
      return run;
    }

    function getFreePort() {
      return new Promise(function (resolve, reject) {
        const s = net.createServer();
        s.once('error', reject);
        s.listen(0, '127.0.0.1', function () {
          const p = s.address().port;
          s.close(function () { resolve(p); });
        });
      });
    }

    function waitPort(port, timeoutMs) {
      const deadline = Date.now() + timeoutMs;
      return new Promise(function (resolve, reject) {
        const attempt = function () {
          const sock = net.connect({ port: port, host: '127.0.0.1' });
          sock.once('connect', function () { sock.destroy(); resolve(); });
          sock.once('error', function () {
            sock.destroy();
            if (Date.now() > deadline) reject(new Error('port ' + port + ' not listening'));
            else setTimeout(attempt, 150);
          });
        };
        attempt();
      });
    }

    async function stopCurrent() {
      if (!current.key) return;
      const prev = current;
      current = { key: null, mod: null, port: 0, page: '' };
      try {
        if (prev.mod && typeof prev.mod.stop === 'function') {
          await Promise.race([
            Promise.resolve(prev.mod.stop()),
            new Promise(function (r) { setTimeout(r, 2500); })
          ]);
        }
      } catch (e) { log('stop error', e && e.message || e); }
    }

    async function startSource(key, dir) {
      if (current.key === key && current.port) {
        return { ok: true, port: current.port, page: current.page };
      }
      await stopCurrent();
      const indexFile = path.join(dir, 'index.js');
      if (!fs.existsSync(indexFile)) throw new Error('source file missing');
      try { process.chdir(dir); } catch (e) {}
      process.env.NODE_PATH = dir;
      const port = await getFreePort();
      process.env.DEV_HTTP_PORT = String(port);
      process.env.PORT = String(port);
      process.env.HOST = '127.0.0.1';
      let mod = loaded.get(key);
      if (!mod) {
        log('loading', key, 'port', port);
        mod = require(indexFile);
        loaded.set(key, mod);
      }
      if (!mod || typeof mod.start !== 'function') throw new Error('source has no start()');
      log('calling start', key);
      await mod.start();
      await waitPort(port, 90000);
      let page = '/website';
      try {
        const src = fs.readFileSync(indexFile, 'utf8');
        if (src.indexOf('/homepage') !== -1 && src.indexOf('CatPawPlay') !== -1) page = '/homepage';
      } catch (e) {}
      current = { key: key, mod: mod, port: port, page: page };
      log('started', key, 'port', port, 'page', page);
      return { ok: true, port: port, page: page };
    }

    process.on('uncaughtException', function (e) { log('uncaughtException', e && e.stack || e); });
    process.on('unhandledRejection', function (e) { log('unhandledRejection', e && e.stack || e); });

    const control = http.createServer(async function (req, res) {
      function reply(code, obj) {
        res.writeHead(code, { 'Content-Type': 'application/json; charset=utf-8' });
        res.end(JSON.stringify(obj));
      }
      try {
        const u = new URL(req.url, 'http://127.0.0.1');
        if (u.pathname === '/start') {
          const key = u.searchParams.get('key') || '';
          if (!/^[a-zA-Z0-9_-]+$/.test(key)) return reply(400, { ok: false, error: 'bad key' });
          const result = await enqueueStart(function () {
            return startSource(key, path.join(root, 'sources', key));
          });
          return reply(200, result);
        }
        if (u.pathname === '/stop') { await stopCurrent(); return reply(200, { ok: true }); }
        if (u.pathname === '/status') return reply(200, { ok: true, key: current.key, port: current.port, page: current.page });
        reply(404, { ok: false, error: 'not found' });
      } catch (e) {
        log('control error', e && e.stack || e);
        reply(500, { ok: false, error: String(e && e.message || e) });
      }
    });
    control.listen(0, '127.0.0.1', function () {
      const p = control.address().port;
      fs.writeFileSync(path.join(root, 'control_port.txt'), String(p));
      log('control listening', p);
    });
    """#
}

/// 极简异步互斥锁：用于把「启动猫源」流程串行化（不能用 DispatchSemaphore，会阻塞协作线程）。
private actor AsyncMutex {
    private var locked = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func lock() async {
        if !locked {
            locked = true
            return
        }
        await withCheckedContinuation { continuation in
            waiters.append(continuation)
        }
    }

    func unlock() {
        if waiters.isEmpty {
            locked = false
        } else {
            let next = waiters.removeFirst()
            next.resume()
        }
    }
}

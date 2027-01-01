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
    /// Node 运行时里可同时驻留多个猫源（每个源独立端口）：记录各源已启动端口，重复调用直接复用
    private var activeSources: [String: (signature: Int, port: Int, page: String)] = [:]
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
        return started.port
    }

    /// 预热内嵌 Node 控制服务（不启动具体猫源）：首次启动约 8～9 秒，提前跑掉可省去详情页等待
    func warmUp() async throws {
        _ = try await ensureBooted()
    }

    private func prepareSource(sourceKey: String, script: String) async throws -> (key: String, port: Int, page: String) {
        let key = Self.sanitized(key: sourceKey)
        let signature = script.hashValue

        // 快速路径：该源已启动且脚本未变化，直接复用端口（多源可同时在线，无需切换）
        lock.lock()
        if let active = activeSources[key], active.signature == signature {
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
        if let active = activeSources[key], active.signature == signature {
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
            // 正则属性转义兼容表（把 \p{...} 展开成显式码点区间用），随 runner 一起落到源目录
            if let propsURL = Bundle.main.url(forResource: "regex-props", withExtension: "json") {
                let propsDst = root.appendingPathComponent("regex-props.json")
                let oldProps = try? Data(contentsOf: propsDst)
                let newProps = try? Data(contentsOf: propsURL)
                if oldProps != newProps {
                    try? fm.removeItem(at: propsDst)
                    try? fm.copyItem(at: propsURL, to: propsDst)
                }
            }
        }.value

        let control = try await ensureBooted()
        let requestURL = URL(string: "http://127.0.0.1:\(control)/start?key=\(key)")!
        var request = URLRequest(url: requestURL)
        // runner 内单个源启动总限时 20 秒；这里留出余量，避免慢源无限等待拖住后面的源
        request.timeoutInterval = 25
        request.cachePolicy = .reloadIgnoringLocalCacheData

        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                let body = String(data: data, encoding: .utf8) ?? ""
                throw NSError(domain: "CatSourceNode", code: 1, userInfo: [
                    NSLocalizedDescriptionKey: "猫源服务启动失败：\(body.prefix(400))"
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
            activeSources[key] = (signature, port, page)
            lock.unlock()
            RexLog.info(.cat, "猫源资源节点 \(key)：端口 \(port)")
            let tail = Self.tail(of: logURL, lines: 12)
            if !tail.isEmpty {
                for line in tail.split(separator: "\n").suffix(6) {
                    RexLog.debug(.cat, "猫源节点 › \(line)")
                }
            }
            return (key, port, page)
        } catch {
            lock.lock()
            activeSources.removeValue(forKey: key)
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

    const factoryServers = [];
    global.catServerFactory = function (handler) { const s = http.createServer(handler); factoryServers.push(s); return s; };
    global.catDartServerPort = function () { return 0; };
    global.messageToDart = async function (msg) { log('messageToDart', msg && msg.action || msg); return null; };

    process.env.NODE_ENV = 'production';

    let current = { key: null, mod: null, port: 0, page: '' };
    // 同一 Node 进程里可以同时驻留多个猫源：每个源独立端口、独立 server，互不停止，
    // 这样详情页 / 搜索页可以并发查询多个猫源，慢源不再阻塞其他源。
    const active = new Map();
    const loaded = new Map();

    // ---- 兼容层：展开正则里的 \p{...} ----
    // 内嵌 NodeMobile 没有 ICU 属性表，脚本里 /[\s\p{P}\p{S}]+/gu 这种字面量会直接抛
    // "Invalid property name in character class"，整个 index.js 加载失败（唐三就是这种写法）。
    // 这里把 \p{...} / \P{...} 展开成等价的 \uXXXX 区间，只在运行时检测到不支持时才启用。
    const HAS_UNICODE_PROPS = (function () {
      try { new RegExp('\\p{P}', 'u'); return true; } catch (e) { return false; }
    })();
    const COMPAT_ACTIVE = !HAS_UNICODE_PROPS || process.env.REX_COMPAT_FORCE === '1';

    const GC_ALIASES = {
      Letter: 'L', Cased_Letter: 'LC', Uppercase_Letter: 'Lu', Lowercase_Letter: 'Ll', Titlecase_Letter: 'Lt',
      Modifier_Letter: 'Lm', Other_Letter: 'Lo', Mark: 'M', Spacing_Mark: 'Mc', Enclosing_Mark: 'Me',
      Nonspacing_Mark: 'Mn', Number: 'N', Decimal_Number: 'Nd', Letter_Number: 'Nl', Other_Number: 'No',
      Punctuation: 'P', Connector_Punctuation: 'Pc', Dash_Punctuation: 'Pd', Close_Punctuation: 'Pe',
      Final_Punctuation: 'Pf', Initial_Punctuation: 'Pi', Other_Punctuation: 'Po', Open_Punctuation: 'Ps',
      Symbol: 'S', Currency_Symbol: 'Sc', Modifier_Symbol: 'Sk', Math_Symbol: 'Sm', Other_Symbol: 'So',
      Separator: 'Z', Line_Separator: 'Zl', Paragraph_Separator: 'Zp', Space_Separator: 'Zs',
      Other: 'C', Control: 'Cc', Format: 'Cf', Unassigned: 'Cn', Private_Use: 'Co', Surrogate: 'Cs'
    };
    let propTable = null;
    function loadPropTable() {
      if (propTable) return propTable;
      propTable = {};
      try {
        const raw = JSON.parse(fs.readFileSync(path.join(root, 'regex-props.json'), 'utf8'));
        Object.keys(raw).forEach(function (k) {
          propTable[k] = raw[k].trim().split(/\s+/).map(function (seg) {
            const parts = seg.split('-');
            return [parseInt(parts[0], 16), parseInt(parts[1], 16)];
          });
        });
      } catch (e) {
        log('regex props table missing', e && e.message || e);
        propTable = {};
      }
      return propTable;
    }
    function cpEscape(cp) {
      if (cp <= 0xFFFF) return '\\u' + cp.toString(16).toUpperCase().padStart(4, '0');
      return '\\u{' + cp.toString(16).toUpperCase() + '}';
    }
    function rangesToSource(ranges) {
      let s = '';
      for (let i = 0; i < ranges.length; i++) {
        const a = ranges[i][0], b = ranges[i][1];
        if (a === b) s += cpEscape(a);
        else if (b === a + 1) s += cpEscape(a) + cpEscape(b);
        else s += cpEscape(a) + '-' + cpEscape(b);
      }
      return s;
    }
    function complementRanges(ranges) {
      const out = [];
      let cursor = 0;
      for (let i = 0; i < ranges.length; i++) {
        const a = ranges[i][0], b = ranges[i][1];
        if (a > cursor) out.push([cursor, a - 1]);
        cursor = Math.max(cursor, b + 1);
      }
      if (cursor <= 0x10FFFF) out.push([cursor, 0x10FFFF]);
      return out;
    }
    function lookupProperty(name) {
      let key = name.trim();
      const eq = key.indexOf('=');
      if (eq > 0) {
        const prop = key.slice(0, eq).trim();
        const val = key.slice(eq + 1).trim();
        if (!/^(gc|General_Category)$/.test(prop)) return null;
        key = val;
      }
      if (GC_ALIASES[key]) key = GC_ALIASES[key];
      return loadPropTable()[key] || null;
    }
    function expandProp(name, negate, inClass) {
      const ranges = lookupProperty(name);
      if (!ranges) return null;
      if (inClass) return rangesToSource(negate ? complementRanges(ranges) : ranges);
      return '[' + (negate ? '^' : '') + rangesToSource(ranges) + ']';
    }
    // 轻量词法扫描：跳过字符串/注释/模板，识别正则字面量，只改正则里的属性转义，其余原样拷贝
    function expandPropertyEscapes(src) {
      if (Object.keys(loadPropTable()).length === 0) return null;
      if (src.indexOf('\\p{') < 0 && src.indexOf('\\P{') < 0) return null;
      const n = src.length;
      let i = 0;
      let out = '';
      let changed = false;
      let last = 'start';
      const REGEX_OK_KEYWORDS = {
        'return': 1, 'typeof': 1, 'instanceof': 1, 'in': 1, 'of': 1, 'new': 1, 'delete': 1,
        'void': 1, 'throw': 1, 'case': 1, 'do': 1, 'else': 1, 'yield': 1, 'await': 1
      };
      function regexAllowed() {
        if (last === 'start' || last === 'kw') return true;
        if (last === 'id' || last === 'num' || last === 'str' || last === 're') return false;
        if (last === ')' || last === ']' || last === 'incdec') return false;
        return true;
      }
      const codeStack = [];
      let inTemplate = false;
      function copyString(quote) {
        let j = i + 1;
        while (j < n) {
          const ch = src[j];
          if (ch === '\\') { j += 2; continue; }
          if (ch === quote) { j++; break; }
          if (ch === '\n') break;
          j++;
        }
        out += src.slice(i, j);
        i = j;
        last = 'str';
      }
      function scanRegex(start) {
        let j = start + 1;
        let body = '';
        let inClass = false;
        while (j < n) {
          const ch = src[j];
          if (ch === '\n' || ch === '\r') return null;
          if (ch === '\\') {
            const nxt = src[j + 1];
            if ((nxt === 'p' || nxt === 'P') && src[j + 2] === '{') {
              const end = src.indexOf('}', j + 3);
              if (end > 0 && end - j <= 48) {
                const rep = expandProp(src.slice(j + 3, end), nxt === 'P', inClass);
                if (rep != null) {
                  body += rep;
                  changed = true;
                  j = end + 1;
                  continue;
                }
              }
            }
            body += ch + (src[j + 1] === undefined ? '' : src[j + 1]);
            j += 2;
            continue;
          }
          if (ch === '[' && !inClass) { inClass = true; body += ch; j++; continue; }
          if (ch === ']' && inClass) { inClass = false; body += ch; j++; continue; }
          if (ch === '/' && !inClass) {
            j++;
            let flags = '';
            while (j < n && /[a-z]/i.test(src[j])) { flags += src[j]; j++; }
            return { body: body, flags: flags, next: j };
          }
          body += ch;
          j++;
        }
        return null;
      }
      while (i < n) {
        const c = src[i];
        if (inTemplate) {
          if (c === '\\') { out += src.slice(i, i + 2); i += 2; continue; }
          if (c === '`') { out += c; i++; inTemplate = false; last = 'str'; continue; }
          if (c === '$' && src[i + 1] === '{') {
            out += '${'; i += 2; inTemplate = false; codeStack.push(1); last = 'start';
            continue;
          }
          out += c; i++;
          continue;
        }
        if (c === '/' && src[i + 1] === '/') {
          let j = src.indexOf('\n', i);
          if (j < 0) j = n;
          out += src.slice(i, j); i = j; continue;
        }
        if (c === '/' && src[i + 1] === '*') {
          let j = src.indexOf('*/', i + 2);
          j = j < 0 ? n : j + 2;
          out += src.slice(i, j); i = j; continue;
        }
        if (c === '"' || c === "'") { copyString(c); continue; }
        if (c === '`') { out += c; i++; inTemplate = true; continue; }
        if (c === '/' && regexAllowed()) {
          const r = scanRegex(i);
          if (r) {
            if (r.flags.indexOf('u') >= 0 || r.flags.indexOf('v') >= 0) out += '/' + r.body + '/' + r.flags;
            else out += src.slice(i, r.next);
            i = r.next;
            last = 're';
            continue;
          }
          out += c; i++; last = 'punct'; continue;
        }
        if (/[A-Za-z_$]/.test(c)) {
          let j = i + 1;
          while (j < n && /[A-Za-z0-9_$]/.test(src[j])) j++;
          const word = src.slice(i, j);
          out += word; i = j;
          last = REGEX_OK_KEYWORDS[word] ? 'kw' : 'id';
          continue;
        }
        if (/[0-9]/.test(c) || (c === '.' && /[0-9]/.test(src[i + 1] || ''))) {
          let j = i + 1;
          while (j < n && /[0-9a-zA-Z_.]/.test(src[j])) {
            if ((src[j] === 'e' || src[j] === 'E') && (src[j + 1] === '+' || src[j + 1] === '-')) j += 2;
            else j++;
          }
          out += src.slice(i, j); i = j; last = 'num';
          continue;
        }
        if (c === '}' && codeStack.length) {
          codeStack[codeStack.length - 1]--;
          if (codeStack[codeStack.length - 1] === 0) {
            codeStack.pop();
            out += c; i++;
            inTemplate = true;
            continue;
          }
          out += c; i++; last = 'punct';
          continue;
        }
        if (c === '{' && codeStack.length) {
          codeStack[codeStack.length - 1]++;
          out += c; i++; last = 'punct';
          continue;
        }
        if ((c === '+' && src[i + 1] === '+') || (c === '-' && src[i + 1] === '-')) {
          out += c + c; i += 2; last = 'incdec'; continue;
        }
        if (c === ' ' || c === '\n' || c === '\r' || c === '\t') { out += c; i++; continue; }
        out += c; i++;
        last = (c === ')' || c === ']') ? c : 'punct';
      }
      if (!changed) return null;
      return out;
    }
    function loadSourceModule(indexFile) {
      if (!COMPAT_ACTIVE) return require(indexFile);
      let out = null;
      try {
        out = expandPropertyEscapes(fs.readFileSync(indexFile, 'utf8'));
      } catch (e) {
        log('compat read failed', e && e.message || e);
      }
      if (!out) return require(indexFile);
      try {
        const Module = require('module');
        const m = new Module(indexFile, null);
        m.filename = indexFile;
        m.paths = Module._nodeModulePaths(path.dirname(indexFile));
        m._compile(out, indexFile);
        log('compat: expanded \\p{...} in', path.basename(path.dirname(indexFile)));
        return m.exports;
      } catch (e) {
        log('compat load failed, fallback', e && e.message || e);
        return require(indexFile);
      }
    }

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

    /// 探测源自带页面是否可用（与具体 bundle 的标记字符串无关）
    function probePath(port, pathname, timeoutMs) {
      const limit = Math.max(300, timeoutMs || 4000);
      return new Promise(function (resolve) {
        try {
          const req = http.get({ host: '127.0.0.1', port: port, path: pathname, timeout: limit }, function (res) {
            let body = '';
            res.on('data', function (c) { if (body.length < 8192) body += c; });
            res.on('end', function () {
              const code = res.statusCode || 0;
              resolve(code >= 200 && code < 400 && /<html|<!doctype|<div|root|app/i.test(body));
            });
          });
          req.on('error', function () { resolve(false); });
          req.on('timeout', function () { req.destroy(); resolve(false); });
        } catch (e) { resolve(false); }
      });
    }

    async function stopSource(key) {
      const prev = active.get(key);
      if (!prev) return;
      active.delete(key);
      if (current.key === key) current = { key: null, mod: null, port: 0, page: '' };
      try {
        if (prev.mod && typeof prev.mod.stop === 'function') {
          await Promise.race([
            Promise.resolve(prev.mod.stop()),
            new Promise(function (r) { setTimeout(r, 2500); })
          ]);
        }
      } catch (e) { log('stop error', e && e.message || e); }
    }

    async function stopCurrent() {
      const keys = Array.from(active.keys());
      for (let i = 0; i < keys.length; i++) await stopSource(keys[i]);
    }

    function serverPort(server) {
      return new Promise(function (resolve) {
        if (!server || typeof server.address !== 'function') return resolve(0);
        function current() {
          try {
            const a = server.address();
            if (a && typeof a === 'object' && a.port) return a.port;
          } catch (e) {}
          return 0;
        }
        const p0 = current();
        if (p0 > 0) return resolve(p0);
        if (typeof server.once !== 'function') return resolve(0);
        let done = false;
        const finish = function () {
          if (done) return;
          done = true;
          resolve(current());
        };
        server.once('listening', finish);
        setTimeout(finish, 4000);
      });
    }

    async function startSource(key, dir) {
      // 单个源启动总限时 20 秒：慢源直接失败跳过，把启动队列让给后面的源，避免网盘搜索被一个坏源拖住
      const deadline = Date.now() + 20000;
      const remaining = function () { return Math.max(1000, deadline - Date.now()); };
      const indexFile = path.join(dir, 'index.js');
      if (!fs.existsSync(indexFile)) throw new Error('source file missing');
      let signature = '';
      try {
        const st = fs.statSync(indexFile);
        signature = String(st.size) + ':' + String(Math.floor(st.mtimeMs));
      } catch (e) {}
      if (active.has(key)) {
        const running = active.get(key);
        if (running.signature === signature) {
          return { ok: true, port: running.port, page: running.page };
        }
        // 源脚本已更新：只重启这一个源，不影响其他正在运行的源
        await stopSource(key);
      }
      try { process.chdir(dir); } catch (e) {}
      process.env.NODE_PATH = dir;
      let port = await getFreePort();
      process.env.DEV_HTTP_PORT = String(port);
      process.env.PORT = String(port);
      process.env.HOST = '127.0.0.1';
      let entry = loaded.get(key);
      if (!entry || entry.signature !== signature) {
        log('loading', key, 'port', port);
        try { delete require.cache[require.resolve(indexFile)]; } catch (e) {}
        const mod = loadSourceModule(indexFile);
        entry = { mod: mod, signature: signature };
        loaded.set(key, entry);
      }
      const mod = entry.mod;
      if (!mod || typeof mod.start !== 'function') throw new Error('source has no start()');
      log('calling start', key);
      // 部分第三方 CatPaw bundle（如路遥）在 start(config) 里读取 config.catpaw，
      // 宿主不传配置会触发 e.config 未定义并无限重试启动，导致 /start 永远挂起。
      // 传入通用默认配置（与 CatPaw App 宿主约定兼容），不影响忽略参数的源。
      const startConfig = { catpaw: { list: [] } };
      const factoryBefore = factoryServers.length;
      const startResult = await Promise.race([
        Promise.resolve(mod.start(startConfig)),
        new Promise(function (_, reject) { setTimeout(function () { reject(new Error('source start() timed out')); }, remaining()); })
      ]);
      // 兼容自选随机端口的源（如 CatVod Node 源 server.listen(0)）：从 start() 返回的 server
      // 或本次启动期间经 catServerFactory 创建的 server 上读取实际监听端口。
      let listeningPort = port;
      const candidates = [];
      if (startResult && typeof startResult === 'object' && typeof startResult.address === 'function') candidates.push(startResult);
      for (let i = factoryBefore; i < factoryServers.length; i++) candidates.push(factoryServers[i]);
      for (let i = 0; i < candidates.length; i++) {
        const p = await serverPort(candidates[i]);
        if (p > 0) { listeningPort = p; break; }
      }
      if (listeningPort !== port) log('source listening on its own port', listeningPort, '(allocated', port + ')');
      port = listeningPort;
      await waitPort(port, remaining());
      // 默认入口：先按 bundle 特征判定（豆儿 / 彩豆这类选项页走 /homepage），
      // 再对未知第三方源做实际 HTTP 探测兜底，避免绑定某个特定 bundle 的标识字符串。
      let page = '/website';
      try {
        const src = fs.readFileSync(indexFile, 'utf8');
        if (src.indexOf('/homepage') !== -1 && src.indexOf('CatPawPlay') !== -1) page = '/homepage';
      } catch (e) {}
      if (page === '/website') {
        // 两个入口并行探测，省掉串行等待（原先最多 4 + 4 秒）
        const limit = Math.min(4000, remaining());
        const probed = await Promise.all([probePath(port, '/website', limit), probePath(port, '/homepage', limit)]);
        if (!probed[0] && probed[1]) page = '/homepage';
      }
      const started = { key: key, mod: mod, port: port, page: page, signature: signature };
      active.set(key, started);
      current = started;
      log('started', key, 'port', port, 'page', page, 'active', active.size);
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
        const msg = String(e && e.message || e);
        let tail = '';
        try {
          const lines = fs.readFileSync(path.join(root, 'node.log'), 'utf8').trim().split('\n');
          tail = lines.slice(-8).join(' | ');
        } catch (ignored) {}
        log('control error', e && e.stack || e);
        reply(500, { ok: false, error: tail ? (msg + ' · ' + tail.slice(-600)) : msg });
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

/// App 启动后的后台预热：提前启动内嵌 Node 控制服务，并预启动资源库里第一个猫源，
/// 用户进入详情页时网盘搜索直接复用已就绪的节点，不用再等 Node 冷启动与脚本 require。
enum CatSourceWarmup {
    private static var started = false

    @MainActor
    static func schedule() {
        guard !started else { return }
        started = true
        // 搜索接口预热独立并行：优先把大猫源脚本下载与采集接口提取跑起来，避免首次搜索等待。
        // 像路遥这种 14MB 的 index.js，若等到搜索时才下载会挤占整轮搜索时限。
        Task.detached(priority: .userInitiated) {
            try? await Task.sleep(nanoseconds: 600_000_000)
            let resources: [RexResource] = await MainActor.run { RexResourceStore.shared.searchableCatSources }
            for (index, resource) in resources.enumerated() {
                if index > 0 { try? await Task.sleep(nanoseconds: 250_000_000) }
                _ = await CatSourceService.shared.prepareSearchEndpoints(for: resource)
            }
        }
        // 节点预热：提前启动内嵌 Node 并预启动站源，进入详情页时不用再等冷启动与脚本 require
        Task.detached(priority: .utility) {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            do {
                try await CatSourceNodeRuntime.shared.warmUp()
            } catch {
                RexLog.warn(.cat, "猫源节点预热失败：\(error.localizedDescription)")
                return
            }
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            let resources: [RexResource] = await MainActor.run { RexResourceStore.shared.searchableCatSources }
            // 依次预热所有猫源（每个源首次启动要 3～6 秒），进入详情页时不用再等源启动
            for (index, resource) in resources.enumerated() {
                if index > 0 { try? await Task.sleep(nanoseconds: 500_000_000) }
                guard let lite = await CatSourceService.shared.liteBundle(for: resource), !lite.script.isEmpty else { continue }
                let key = CatSourceConfigStore.key(forAddress: resource.address)
                _ = try? await CatSourceNodeRuntime.shared.servicePort(sourceKey: key, script: lite.script)
                if lite.sites.isEmpty {
                    // CatVod Node 源没有静态 meta 站点表：提前读 /config 并缓存站点，首次搜索不用再等
                    _ = await CatSourceService.shared.nodeSpiderSites(for: resource)
                }
            }
        }
    }

    /// 新添加猫源后立即预热采集接口，用户第一次搜索即可命中
    static func prepare(_ resource: RexResource) {
        Task.detached(priority: .utility) {
            _ = await CatSourceService.shared.prepareSearchEndpoints(for: resource)
            if let lite = await CatSourceService.shared.liteBundle(for: resource), lite.sites.isEmpty {
                _ = await CatSourceService.shared.nodeSpiderSites(for: resource)
            }
        }
    }
}

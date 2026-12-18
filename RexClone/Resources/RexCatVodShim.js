/* RexCatVodShim.js — TVBox / CatVod JS 爬虫兼容层（依赖 RexRuntime.js） */
(function (global) {
  'use strict';

  var Widget = global.Widget;
  var runtime = global.__rex;
  if (!Widget || !runtime) return;

  function nativeCall(name) {
    var args = Array.prototype.slice.call(arguments, 1);
    var fn = global['__' + name];
    if (typeof fn !== 'function') return null;
    try { return fn.apply(null, args); } catch (e) { return null; }
  }

  function parseJSON(text, fallback) {
    try { return JSON.parse(text); } catch (e) { return fallback; }
  }

  var load = Widget.html.load;

  // 最近一次解析的文档（供 pd() 使用）
  var lastDoc = load('');

  function splitSel(selector) {
    var s = String(selector || '');
    var i = s.lastIndexOf('&&');
    if (i < 0) return [s, ''];
    return [s.slice(0, i), s.slice(i + 2)];
  }

  function extract(el, parse) {
    parse = String(parse || '').trim();
    if (!parse || parse === 'text' || parse === 'Text' || parse === 'txt') return el.text();
    if (parse === 'html' || parse === 'Html' || parse === 'innerHtml') return el.html();
    if (parse === 'outerHtml' || parse === 'outer' || parse === 'toString') return el.toString();
    var v = el.attr(parse);
    return v === undefined || v === null ? '' : v;
  }

  function pdfh(pdf, selector, parse) {
    var parts = splitSel(selector);
    var q = load(String(pdf == null ? '' : pdf));
    lastDoc = q;
    var el = q(parts[0]).eq(0);
    return extract(el, parse || parts[1]);
  }

  function pdfa(pdf, selector, parse) {
    var parts = splitSel(selector);
    var q = load(String(pdf == null ? '' : pdf));
    lastDoc = q;
    var els = q(parts[0]);
    var out = [];
    for (var i = 0; i < els.length; i++) out.push(extract(els.eq(i), parse || parts[1]));
    return out;
  }

  function pd(selector, parse) {
    var parts = splitSel(selector);
    var el = lastDoc(parts[0]).eq(0);
    return extract(el, parse || parts[1]);
  }

  function req(url, options) {
    options = options || {};
    var method = String(options.method || 'GET').toUpperCase();
    var headers = options.headers || {};
    var body = options.body !== undefined ? options.body : options.data;
    if (body !== undefined && body !== null && typeof body === 'object') {
      try { body = JSON.stringify(body); } catch (e) { body = String(body); }
    }
    var timeout = options.timeout ? Number(options.timeout) / 1000 : 20;
    if (!isFinite(timeout) || timeout <= 0) timeout = 20;
    var raw = nativeCall('nativeRequest', method, String(url || ''), JSON.stringify(headers), body == null ? '' : String(body), timeout);
    var r = parseJSON(String(raw || ''), null);
    if (!r) return '';
    if (r.error) throw new Error(String(r.error));
    if (options.result === 'json' || options.returnJson === true) {
      try { return JSON.parse(r.data); } catch (e) { return r.data; }
    }
    return r.data == null ? '' : String(r.data);
  }

  function batchFetch(urls, options) {
    var out = [];
    var list = Array.isArray(urls) ? urls : [urls];
    for (var i = 0; i < list.length; i++) {
      try { out.push(req(list[i], options || {})); } catch (e) { out.push(''); }
    }
    return out;
  }

  var base64 = {
    encode: function (s) { return runtime.base64Encode(String(s == null ? '' : s)); },
    decode: function (s) { return runtime.base64Decode(String(s == null ? '' : s)); },
    atob: function (s) { return runtime.base64Decode(String(s == null ? '' : s)); },
    btoa: function (s) { return runtime.base64Encode(String(s == null ? '' : s)); },
    encodeURI: function (s) { return encodeURIComponent(String(s == null ? '' : s)); },
    decodeURI: function (s) { return decodeURIComponent(String(s == null ? '' : s)); }
  };

  var local = {
    get: function (key, defaultValue) {
      var v = Widget.storage.get(String(key));
      return v === null || v === undefined || v === '' ? (defaultValue === undefined ? '' : defaultValue) : v;
    },
    set: function (key, value) { Widget.storage.set(String(key), String(value == null ? '' : value)); },
    delete: function (key) { Widget.storage.remove(String(key)); },
    remove: function (key) { Widget.storage.remove(String(key)); }
  };

  function getProxy() { return false; }

  // ---- 最小 AES/ECB 辅助（仅支持 CryptoJS 风格调用所需的基础能力）----
  function aesNoop() { return ''; }
  var aes = {
    encrypt: aesNoop,
    decrypt: aesNoop,
    ECBS: null,
    Pkcs7: { pad: function () { return ''; }, unpad: function () { return ''; } }
  };

  global.req = req;
  global.pdfh = pdfh;
  global.pdfa = pdfa;
  global.pd = pd;
  global.batchFetch = batchFetch;
  global.base64 = base64;
  global.md5 = runtime.md5;
  global.local = local;
  global.getProxy = getProxy;
  global.aes = aes;
  global.urljoin = function (base, url) {
    try { return new global.URL(String(url), String(base)).toString(); } catch (e) { return String(url); }
  };

  // ---- 爬虫运行 ----
  function compileSpider(src) {
    src = runtime.stripLookbehind ? runtime.stripLookbehind(src) : src;
    var wrapper = src + '\n;return { home: (typeof home === "function" ? home : null), homeVod: (typeof homeVod === "function" ? homeVod : null), category: (typeof category === "function" ? category : null), detail: (typeof detail === "function" ? detail : null), play: (typeof play === "function" ? play : null), search: (typeof search === "function" ? search : null), init: (typeof init === "function" ? init : null), rule: (typeof rule !== "undefined" ? rule : null) };';
    var factory = new Function('req', 'pdfh', 'pdfa', 'pd', 'base64', 'md5', 'local', 'batchFetch', 'getProxy', 'aes', 'RegExp', wrapper);
    return factory(req, pdfh, pdfa, pd, base64, runtime.md5, local, batchFetch, getProxy, aes, runtime.RegExpShim || RegExp);
  }

  var spider = null;
  var spiderSrc = '';

  runtime.catvod = function (src, action, argsJSON) {
    var args = argsJSON ? JSON.parse(argsJSON) : [];
    var p;
    try {
      if (src !== spiderSrc || !spider) {
        spiderSrc = src;
        spider = compileSpider(src);
      }
      var fn = spider[action];
      if (action === 'init') {
        if (typeof fn === 'function') fn.apply(null, args);
        p = Promise.resolve(true);
      } else {
        if (typeof fn !== 'function') throw new Error('catvod action not found: ' + action);
        p = Promise.resolve(fn.apply(null, args));
      }
    } catch (e) { p = Promise.reject(e); }
    runtime.track(p);
  };
})(typeof globalThis !== 'undefined' ? globalThis : this);

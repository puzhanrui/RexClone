/* RexRuntime.js — ForwardWidget 兼容的 JS 运行时（JavaScriptCore 宿主） */
(function (global) {
  'use strict';

  // ===================== base64 =====================
  var B64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
  var B64_LOOKUP = (function () {
    var m = {};
    for (var i = 0; i < B64.length; i++) m[B64[i]] = i;
    m['-'] = 62; m['_'] = 63;
    return m;
  })();

  function bytesToBase64(bytes) {
    var out = '', i = 0, n = bytes.length;
    for (; i + 2 < n; i += 3) {
      var b = (bytes[i] << 16) | (bytes[i + 1] << 8) | bytes[i + 2];
      out += B64[(b >> 18) & 63] + B64[(b >> 12) & 63] + B64[(b >> 6) & 63] + B64[b & 63];
    }
    var rem = n - i;
    if (rem === 1) {
      var b1 = bytes[i] << 16;
      out += B64[(b1 >> 18) & 63] + B64[(b1 >> 12) & 63] + '==';
    } else if (rem === 2) {
      var b2 = (bytes[i] << 16) | (bytes[i + 1] << 8);
      out += B64[(b2 >> 18) & 63] + B64[(b2 >> 12) & 63] + B64[(b2 >> 6) & 63] + '=';
    }
    return out;
  }

  function base64ToBytes(str) {
    str = String(str == null ? '' : str).replace(/[\s\r\n]/g, '');
    var pad = 0;
    if (str.charAt(str.length - 1) === '=') pad++;
    if (str.charAt(str.length - 2) === '=') pad++;
    var len = (str.length * 3) / 4 - pad;
    var out = new Uint8Array(len > 0 ? len : 0);
    var p = 0, buf = 0, bits = 0;
    for (var i = 0; i < str.length; i++) {
      var c = str.charAt(i);
      var v = B64_LOOKUP[c];
      if (v === undefined) continue;
      buf = (buf << 6) | v; bits += 6;
      if (bits >= 8) { bits -= 8; out[p++] = (buf >> bits) & 255; }
    }
    return out.subarray(0, p);
  }

  // ===================== utf8 =====================
  function utf8Encode(str) {
    str = String(str == null ? '' : str);
    var out = [], i = 0, n = str.length;
    while (i < n) {
      var c = str.charCodeAt(i++);
      if (c < 0x80) out.push(c);
      else if (c < 0x800) out.push(0xC0 | (c >> 6), 0x80 | (c & 63));
      else if (c >= 0xD800 && c <= 0xDBFF && i < n) {
        var c2 = str.charCodeAt(i++);
        if (c2 >= 0xDC00 && c2 <= 0xDFFF) {
          var cp = 0x10000 + ((c - 0xD800) << 10) + (c2 - 0xDC00);
          out.push(0xF0 | (cp >> 18), 0x80 | ((cp >> 12) & 63), 0x80 | ((cp >> 6) & 63), 0x80 | (cp & 63));
        } else { out.push(0xEF, 0xBF, 0xBD); i--; }
      } else if (c >= 0xD800 && c <= 0xDFFF) out.push(0xEF, 0xBF, 0xBD);
      else out.push(0xE0 | (c >> 12), 0x80 | ((c >> 6) & 63), 0x80 | (c & 63));
    }
    return new Uint8Array(out);
  }

  function utf8Decode(bytes) {
    if (!bytes) return '';
    var out = '', i = 0, n = bytes.length;
    while (i < n) {
      var c = bytes[i++];
      if (c < 0x80) out += String.fromCharCode(c);
      else if (c >= 0xC0 && c < 0xE0 && i < n) out += String.fromCharCode(((c & 31) << 6) | (bytes[i++] & 63));
      else if (c >= 0xE0 && c < 0xF0 && i + 1 < n) {
        var c2 = bytes[i++], c3 = bytes[i++];
        out += String.fromCharCode(((c & 15) << 12) | ((c2 & 63) << 6) | (c3 & 63));
      } else if (c >= 0xF0 && i + 2 < n) {
        var d2 = bytes[i++], d3 = bytes[i++], d4 = bytes[i++];
        var cp = ((c & 7) << 18) | ((d2 & 63) << 12) | ((d3 & 63) << 6) | (d4 & 63);
        cp -= 0x10000;
        out += String.fromCharCode(0xD800 + (cp >> 10), 0xDC00 + (cp & 1023));
      }
    }
    return out;
  }

  function hexToBytes(hex) {
    hex = String(hex || '').replace(/[^0-9a-fA-F]/g, '');
    var out = new Uint8Array(hex.length >> 1);
    for (var i = 0; i < out.length; i++) out[i] = parseInt(hex.substr(i * 2, 2), 16);
    return out;
  }

  function bytesToHex(bytes) {
    var s = '';
    for (var i = 0; i < bytes.length; i++) s += ('0' + bytes[i].toString(16)).slice(-2);
    return s;
  }

  // ===================== md5 =====================
  var MD5_S = [7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
    5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
    4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
    6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21];
  var MD5_K = (function () {
    var k = new Uint32Array(64);
    for (var i = 0; i < 64; i++) k[i] = Math.floor(Math.abs(Math.sin(i + 1)) * 4294967296) >>> 0;
    return k;
  })();

  function md5(input) {
    var bytes = typeof input === 'string' ? utf8Encode(input) : (input instanceof Uint8Array ? input : utf8Encode(String(input)));
    var len = bytes.length;
    var padded = new Uint8Array((((len + 8) >> 6) + 1) * 64);
    padded.set(bytes);
    padded[len] = 0x80;
    var dv = new DataView(padded.buffer);
    var bitLen = len * 8;
    dv.setUint32(padded.length - 8, bitLen >>> 0, true);
    dv.setUint32(padded.length - 4, Math.floor(bitLen / 4294967296) >>> 0, true);
    var a0 = 0x67452301, b0 = 0xefcdab89, c0 = 0x98badcfe, d0 = 0x10325476;
    var M = new Uint32Array(16);
    for (var off = 0; off < padded.length; off += 64) {
      for (var j = 0; j < 16; j++) M[j] = dv.getUint32(off + j * 4, true);
      var A = a0, B = b0, C = c0, D = d0;
      for (var i = 0; i < 64; i++) {
        var F, g;
        if (i < 16) { F = (B & C) | (~B & D); g = i; }
        else if (i < 32) { F = (D & B) | (~D & C); g = (5 * i + 1) % 16; }
        else if (i < 48) { F = B ^ C ^ D; g = (3 * i + 5) % 16; }
        else { F = C ^ (B | ~D); g = (7 * i) % 16; }
        var tmp = D; D = C; C = B;
        var sum = (A + F + MD5_K[i] + M[g]) >>> 0;
        var rot = MD5_S[i];
        B = (B + ((sum << rot) | (sum >>> (32 - rot)))) >>> 0;
        A = tmp;
      }
      a0 = (a0 + A) >>> 0; b0 = (b0 + B) >>> 0; c0 = (c0 + C) >>> 0; d0 = (d0 + D) >>> 0;
    }
    var out = new Uint8Array(16);
    var odv = new DataView(out.buffer);
    odv.setUint32(0, a0, true); odv.setUint32(4, b0, true);
    odv.setUint32(8, c0, true); odv.setUint32(12, d0, true);
    return bytesToHex(out);
  }

  // ===================== HTML parser =====================
  var VOID_TAGS = { area: 1, base: 1, br: 1, col: 1, embed: 1, hr: 1, img: 1, input: 1, link: 1, meta: 1, param: 1, source: 1, track: 1, wbr: 1 };
  var RAW_TAGS = { script: 1, style: 1, textarea: 1, title: 1 };
  var ENTITY_MAP = { amp: '&', lt: '<', gt: '>', quot: '"', apos: "'", nbsp: '\u00a0', copy: '\u00a9', hellip: '\u2026', mdash: '\u2014', ndash: '\u2013', ldquo: '\u201c', rdquo: '\u201d', lsquo: '\u2018', rsquo: '\u2019', middot: '\u00b7', times: '\u00d7', laquo: '\u00ab', raquo: '\u00bb', yen: '\u00a5', deg: '\u00b0' };

  function decodeEntities(s) {
    if (s == null) return '';
    return String(s).replace(/&(#x?[0-9a-fA-F]+|[a-zA-Z]+);/g, function (m, e) {
      if (e.charAt(0) === '#') {
        var n = (e.charAt(1) === 'x' || e.charAt(1) === 'X') ? parseInt(e.slice(2), 16) : parseInt(e.slice(1), 10);
        if (isNaN(n)) return m;
        try { return String.fromCodePoint(n); } catch (err) { return m; }
      }
      var v = ENTITY_MAP[e];
      return v !== undefined ? v : m;
    });
  }

  function escapeHTML(s) {
    return String(s == null ? '' : s)
      .replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;');
  }

  var nodeCounter = 0;

  function parseHTML(html) {
    html = String(html == null ? '' : html);
    var lower = html.toLowerCase();
    var root = { type: 'root', children: [], parent: null, idx: 0 };
    var stack = [root];
    var i = 0, n = html.length;
    nodeCounter = 0;

    function pushText(t) {
      if (!t) return;
      var p = stack[stack.length - 1];
      var last = p.children[p.children.length - 1];
      var txt = decodeEntities(t);
      if (last && last.type === 'text') { last.data += txt; return; }
      p.children.push({ type: 'text', data: txt, parent: p, idx: 0 });
    }

    while (i < n) {
      var lt = html.indexOf('<', i);
      if (lt < 0) { pushText(html.slice(i)); break; }
      if (lt > i) pushText(html.slice(i, lt));
      if (html.substr(lt, 4) === '<!--') {
        var cend = html.indexOf('-->', lt + 4);
        i = cend < 0 ? n : cend + 3;
        continue;
      }
      if (html.substr(lt, 9) === '<![CDATA[') {
        var dend = html.indexOf(']]>', lt + 9);
        pushText(html.slice(lt +9, dend < 0 ? n : dend));
        i = dend < 0 ? n : dend + 3;
        continue;
      }
      var nextCh = html.charAt(lt + 1);
      if (nextCh === '!' || nextCh === '?') {
        var g0 = html.indexOf('>', lt);
        i = g0 < 0 ? n : g0 + 1;
        continue;
      }
      var j = lt + 1, inQ = 0;
      while (j < n) {
        var ch = html.charAt(j);
        if (inQ) { if (ch === inQ) inQ = 0; }
        else if (ch === '"' || ch === "'") inQ = ch;
        else if (ch === '>') break;
        j++;
      }
      if (j >= n) { pushText(html.slice(lt)); break; }
      var raw = html.slice(lt + 1, j);
      i = j + 1;
      if (raw.charAt(0) === '/') {
        var closeTag = raw.slice(1).trim().toLowerCase();
        for (var k = stack.length - 1; k > 0; k--) {
          if (stack[k].name === closeTag) { stack.length = k; break; }
        }
        continue;
      }
      var selfClose = /\/\s*$/.test(raw);
      if (selfClose) raw = raw.replace(/\/\s*$/, '');
      var m = /^([a-zA-Z0-9:_-]+)/.exec(raw);
      if (!m) continue;
      var name = m[1].toLowerCase();
      var attrs = {};
      var rest = raw.slice(m[0].length);
      var re = /([^\s=/>"'`]+)(?:\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'>`]+)))?/g, am;
      while ((am = re.exec(rest))) {
        var an = am[1].toLowerCase();
        if (an === '/' || an === '') continue;
        attrs[an] = decodeEntities(am[2] !== undefined ? am[2] : (am[3] !== undefined ? am[3] : (am[4] !== undefined ? am[4] : '')));
      }
      var parent = stack[stack.length - 1];
      var node = { type: 'tag', name: name, attribs: attrs, children: [], parent: parent, idx: ++nodeCounter };
      parent.children.push(node);
      if (RAW_TAGS[name]) {
        var closeSeq = '</' + name;
        var idx = lower.indexOf(closeSeq, i);
        var inner = idx < 0 ? html.slice(i) : html.slice(i, idx);
        if (inner) node.children.push({ type: 'text', data: inner, parent: node, idx: 0 });
        if (idx < 0) { i = n; }
        else { var g = html.indexOf('>', idx); i = g < 0 ? n : g + 1; }
        continue;
      }
      if (!selfClose && !VOID_TAGS[name]) stack.push(node);
    }
    return root;
  }

  // ===================== selector engine =====================
  function splitSelector(sel) {
    var groups = [], cur = '', depth = 0, q = 0;
    for (var i = 0; i < sel.length; i++) {
      var c = sel.charAt(i);
      if (c === '[') depth++;
      else if (c === ']') depth = Math.max(0, depth - 1);
      else if (c === '"' || c === "'") { if (q === 0) q = c; else if (q === c) q = 0; }
      if (c === ',' && depth === 0 && q === 0) { groups.push(cur); cur = ''; }
      else cur += c;
    }
    groups.push(cur);
    var out = [];
    for (var g = 0; g < groups.length; g++) { var t = groups[g].trim(); if (t) out.push(t); }
    return out;
  }

  function tokenizeGroup(group) {
    var tokens = [], comb = ' ', buf = '', depth = 0, q = 0, i = 0, n = group.length;
    function flush() {
      var t = buf.trim();
      if (t) { tokens.push({ comb: comb, compound: t }); buf = ''; comb = ' '; }
    }
    while (i < n) {
      var c = group.charAt(i);
      if (depth === 0 && q === 0 && (c === ' ' || c === '\t' || c === '\n' || c === '\r' || c === '>' || c === '+' || c === '~')) {
        flush();
        var comb2 = '';
        while (i < n) {
          var c2 = group.charAt(i);
          if (c2 === '>' || c2 === '+' || c2 === '~') { comb2 = c2; i++; }
          else if (c2 === ' ' || c2 === '\t' || c2 === '\n' || c2 === '\r') i++;
          else break;
        }
        if (tokens.length) comb = comb2 || ' ';
        continue;
      }
      if (c === '[') depth++;
      else if (c === ']') depth = Math.max(0, depth - 1);
      else if (c === '"' || c === "'") { if (q === 0) q = c; else if (q === c) q = 0; }
      buf += c; i++;
    }
    flush();
    return tokens;
  }

  function parseCompound(c) {
    var parts = [], i = 0, n = c.length;
    while (i < n) {
      var ch = c.charAt(i);
      if (ch === '#') {
        var m = /^#([\w-]+)/.exec(c.slice(i));
        if (m) { parts.push({ kind: 'id', v: m[1] }); i += m[0].length; } else i++;
      } else if (ch === '.') {
        var m2 = /^\.([\w-]+)/.exec(c.slice(i));
        if (m2) { parts.push({ kind: 'class', v: m2[1] }); i += m2[0].length; } else i++;
      } else if (ch === '[') {
        var e = c.indexOf(']', i);
        if (e < 0) e = n;
        parts.push({ kind: 'attr', body: c.slice(i + 1, e) });
        i = e + 1;
      } else if (ch === ':') {
        var m3 = /^:([\w-]+)(?:\(([^)]*)\))?/.exec(c.slice(i));
        if (m3) { parts.push({ kind: 'pseudo', name: m3[1], arg: m3[2] }); i += m3[0].length; } else i++;
      } else if (ch === '*') {
        i++;
      } else {
        var m4 = /^[a-zA-Z][\w-]*/.exec(c.slice(i));
        if (m4) { parts.push({ kind: 'tag', v: m4[0].toLowerCase() }); i += m4[0].length; } else i++;
      }
    }
    return parts;
  }

  function attrMatch(node, body) {
    var m = /^\s*([^\s=^$*~|!]+)\s*(?:([\^$*~|!]?=)\s*(?:"([^"]*)"|'([^']*)'|([^\s]*)))?\s*$/.exec(body);
    if (!m) return false;
    var name = m[1].toLowerCase();
    var op = m[2];
    var val = m[3] !== undefined ? m[3] : (m[4] !== undefined ? m[4] : m[5]);
    var has = Object.prototype.hasOwnProperty.call(node.attribs || {}, name);
    if (!op) return has;
    if (!has) return false;
    var actual = String(node.attribs[name]);
    if (val === undefined) val = '';
    if (op === '=') return actual === val;
    if (op === '^=') return actual.indexOf(val) === 0;
    if (op === '$=') return actual.length >= val.length && actual.slice(actual.length - val.length) === val;
    if (op === '*=') return actual.indexOf(val) >= 0;
    if (op === '~=') return (' ' + actual + ' ').indexOf(' ' + val + ' ') >= 0;
    if (op === '|=') return actual === val || actual.indexOf(val + '-') === 0;
    if (op === '!=') return actual !== val;
    return false;
  }

  function siblingList(node) {
    var p = node.parent;
    if (!p) return [];
    var out = [];
    for (var i = 0; i < p.children.length; i++) if (p.children[i].type === 'tag') out.push(p.children[i]);
    return out;
  }

  function matchPseudo(node, name, arg) {
    switch (name) {
      case 'first-child': return siblingList(node)[0] === node;
      case 'last-child': { var s = siblingList(node); return s[s.length - 1] === node; }
      case 'empty': return !node.children || node.children.length === 0;
      case 'not': return !matchCompound(node, arg || '');
      case 'contains': return textOf(node).indexOf(arg || '') >= 0;
      default: return true;
    }
  }

  function matchCompound(node, compound) {
    if (!node || node.type !== 'tag') return false;
    var parts = parseCompound(compound);
    if (!parts.length) return false;
    for (var i = 0; i < parts.length; i++) {
      var p = parts[i];
      if (p.kind === 'tag') { if (node.name !== p.v) return false; }
      else if (p.kind === 'id') { if (node.attribs.id !== p.v) return false; }
      else if (p.kind === 'class') {
        var cls = node.attribs['class'];
        if (!cls) return false;
        if ((' ' + cls.replace(/\s+/g, ' ') + ' ').indexOf(' ' + p.v + ' ') < 0) return false;
      } else if (p.kind === 'attr') { if (!attrMatch(node, p.body)) return false; }
      else if (p.kind === 'pseudo') { if (!matchPseudo(node, p.name, p.arg)) return false; }
    }
    return true;
  }

  function collectDesc(node, out) {
    var kids = node.children;
    if (!kids) return;
    for (var i = 0; i < kids.length; i++) {
      var k = kids[i];
      if (k.type === 'tag') { out.push(k); collectDesc(k, out); }
    }
  }

  function nextElementSibling(node) {
    var p = node.parent;
    if (!p) return null;
    var seen = false;
    for (var i = 0; i < p.children.length; i++) {
      var c = p.children[i];
      if (c.type !== 'tag') continue;
      if (seen) return c;
      if (c === node) seen = true;
    }
    return null;
  }

  function prevElementSibling(node) {
    var p = node.parent;
    if (!p) return null;
    var prev = null;
    for (var i = 0; i < p.children.length; i++) {
      var c = p.children[i];
      if (c.type !== 'tag') continue;
      if (c === node) return prev;
      prev = c;
    }
    return null;
  }

  function dedupe(list) {
    var out = [];
    for (var i = 0; i < list.length; i++) if (out.indexOf(list[i]) < 0) out.push(list[i]);
    return out;
  }

  function select(root, sel) {
    var groups = splitSelector(sel);
    var out = [];
    for (var gi = 0; gi < groups.length; gi++) {
      var tokens = tokenizeGroup(groups[gi]);
      if (!tokens.length) continue;
      var current = [root];
      for (var ti = 0; ti < tokens.length; ti++) {
        var t = tokens[ti];
        var next = [];
        if (ti === 0) {
          var all = [];
          collectDesc(root, all);
          for (var a = 0; a < all.length; a++) if (matchCompound(all[a], t.compound)) next.push(all[a]);
        } else if (t.comb === '>') {
          for (var b = 0; b < current.length; b++) {
            var kids = current[b].children || [];
            for (var c = 0; c < kids.length; c++) if (kids[c].type === 'tag' && matchCompound(kids[c], t.compound)) next.push(kids[c]);
          }
        } else if (t.comb === ' ') {
          var cand = [];
          for (var d = 0; d < current.length; d++) collectDesc(current[d], cand);
          for (var e = 0; e < cand.length; e++) if (matchCompound(cand[e], t.compound)) next.push(cand[e]);
        } else if (t.comb === '+') {
          for (var f = 0; f < current.length; f++) {
            var sib = nextElementSibling(current[f]);
            if (sib && matchCompound(sib, t.compound)) next.push(sib);
          }
        } else if (t.comb === '~') {
          for (var g = 0; g < current.length; g++) {
            var s2 = nextElementSibling(current[g]);
            while (s2) { if (matchCompound(s2, t.compound)) next.push(s2); s2 = nextElementSibling(s2); }
          }
        }
        current = dedupe(next);
        if (!current.length) break;
      }
      for (var k = 0; k < current.length; k++) if (out.indexOf(current[k]) < 0) out.push(current[k]);
    }
    out.sort(function (x, y) { return (x.idx || 0) - (y.idx || 0); });
    return out;
  }

  function textOf(node) {
    if (!node) return '';
    if (node.type === 'text') return node.data || '';
    if (node.type === 'tag' && (node.name === 'script' || node.name === 'style')) return '';
    var s = '';
    var kids = node.children || [];
    for (var i = 0; i < kids.length; i++) s += textOf(kids[i]);
    return s;
  }

  function serializeChildren(node) {
    var s = '';
    var kids = node.children || [];
    for (var i = 0; i < kids.length; i++) s += serializeNode(kids[i]);
    return s;
  }

  function serializeNode(node) {
    if (!node) return '';
    if (node.type === 'text') return escapeHTML(node.data || '');
    if (node.type !== 'tag') return serializeChildren(node);
    var s = '<' + node.name;
    var a = node.attribs || {};
    for (var k in a) { if (Object.prototype.hasOwnProperty.call(a, k)) s += ' ' + k + '="' + escapeHTML(a[k]) + '"'; }
    s += '>';
    if (VOID_TAGS[node.name]) return s;
    s += serializeChildren(node);
    s += '</' + node.name + '>';
    return s;
  }

  // ===================== jQuery-like wrapper =====================
  function JQ(els, root) {
    this.els = els || [];
    this.root = root || null;
    this.length = this.els.length;
    for (var i = 0; i < this.els.length; i++) this[i] = this.els[i];
  }

  JQ.prototype.toArray = function () { return this.els.slice(); };
  JQ.prototype.get = function (i) { if (i === undefined) return this.els.slice(); return this.els[i]; };
  JQ.prototype.eq = function (i) { var n = Number(i) || 0; if (n < 0) n = this.els.length + n; return new JQ(this.els[n] ? [this.els[n]] : [], this.root); };
  JQ.prototype.first = function () { return this.eq(0); };
  JQ.prototype.last = function () { return this.eq(-1); };
  JQ.prototype.each = function (fn) {
    for (var i = 0; i < this.els.length; i++) { if (fn.call(this.els[i], i, this.els[i]) === false) break; }
    return this;
  };
  JQ.prototype.map = function (fn) {
    var out = [];
    for (var i = 0; i < this.els.length; i++) {
      var r = fn.call(this.els[i], i, this.els[i]);
      if (r === null || r === undefined) continue;
      if (Array.isArray(r)) out = out.concat(r); else out.push(r);
    }
    return new JQ(out, this.root);
  };
  JQ.prototype.join = function (sep) { return this.els.join(sep === undefined ? ',' : sep); };
  JQ.prototype.toString = function () {
    var s = '';
    for (var i = 0; i < this.els.length; i++) s += serializeNode(this.els[i]);
    return s;
  };
  JQ.prototype.text = function (v) {
    if (v === undefined) {
      var s = '';
      for (var i = 0; i < this.els.length; i++) s += textOf(this.els[i]);
      return s;
    }
    for (var k = 0; k < this.els.length; k++) {
      var el = this.els[k];
      if (el.type === 'tag') { el.children = [{ type: 'text', data: String(v), parent: el, idx: 0 }]; }
    }
    return this;
  };
  JQ.prototype.html = function (v) {
    if (v === undefined) return this.els.length ? serializeChildren(this.els[0]) : '';
    for (var i = 0; i < this.els.length; i++) {
      var el = this.els[i];
      if (el.type === 'tag') {
        var parsed = parseHTML(String(v));
        for (var c = 0; c < parsed.children.length; c++) { parsed.children[c].parent = el; }
        el.children = parsed.children;
      }
    }
    return this;
  };
  JQ.prototype.val = function (v) {
    if (v === undefined) return this.els.length ? (this.els[0].attribs && this.els[0].attribs.value) || '' : '';
    for (var i = 0; i < this.els.length; i++) if (this.els[i].attribs) this.els[i].attribs.value = String(v);
    return this;
  };
  JQ.prototype.attr = function (name, value) {
    if (name === undefined) return {};
    if (typeof name === 'object') {
      for (var k in name) if (Object.prototype.hasOwnProperty.call(name, k)) this.attr(k, name[k]);
      return this;
    }
    if (value === undefined) {
      var el = this.els[0];
      if (!el || !el.attribs) return undefined;
      return el.attribs[String(name).toLowerCase()];
    }
    for (var i = 0; i < this.els.length; i++) {
      if (this.els[i].attribs) this.els[i].attribs[String(name).toLowerCase()] = String(value);
    }
    return this;
  };
  JQ.prototype.removeAttr = function (name) {
    for (var i = 0; i < this.els.length; i++) if (this.els[i].attribs) delete this.els[i].attribs[String(name).toLowerCase()];
    return this;
  };
  JQ.prototype.prop = function (name, value) { return this.attr(name, value); };
  JQ.prototype.data = function (name) {
    if (name === undefined) {
      var out = {}, el = this.els[0];
      if (el && el.attribs) {
        for (var k in el.attribs) if (k.indexOf('data-') === 0) out[k.slice(5)] = el.attribs[k];
      }
      return out;
    }
    var key = String(name);
    var attrName = 'data-' + key.replace(/[A-Z]/g, function (m) { return '-' + m.toLowerCase(); });
    for (var i = 0; i < this.els.length; i++) {
      var a = this.els[i].attribs;
      if (!a) continue;
      if (a[attrName] !== undefined) return a[attrName];
      if (a['data-' + key] !== undefined) return a['data-' + key];
    }
    return undefined;
  };
  JQ.prototype.hasClass = function (c) {
    for (var i = 0; i < this.els.length; i++) {
      var cls = this.els[i].attribs && this.els[i].attribs['class'];
      if (cls && (' ' + cls + ' ').indexOf(' ' + c + ' ') >= 0) return true;
    }
    return false;
  };
  JQ.prototype.find = function (sel) {
    var out = [];
    if (typeof sel !== 'string') {
      var set = sel instanceof JQ ? sel.els : (Array.isArray(sel) ? sel : []);
      for (var i = 0; i < this.els.length; i++) for (var j = 0; j < set.length; j++) if (out.indexOf(set[j]) < 0) out.push(set[j]);
      return new JQ(out, this.root);
    }
    for (var k = 0; k < this.els.length; k++) {
      var found = select(this.els[k], sel);
      for (var m = 0; m < found.length; m++) if (out.indexOf(found[m]) < 0) out.push(found[m]);
    }
    return new JQ(out, this.root);
  };
  JQ.prototype.children = function (sel) {
    var out = [];
    for (var i = 0; i < this.els.length; i++) {
      var kids = this.els[i].children || [];
      for (var j = 0; j < kids.length; j++) {
        if (kids[j].type !== 'tag') continue;
        if (sel && !matchCompound(kids[j], sel)) continue;
        out.push(kids[j]);
      }
    }
    return new JQ(out, this.root);
  };
  JQ.prototype.parent = function (sel) {
    var out = [];
    for (var i = 0; i < this.els.length; i++) {
      var p = this.els[i].parent;
      if (p && p.type === 'tag' && (!sel || matchCompound(p, sel)) && out.indexOf(p) < 0) out.push(p);
    }
    return new JQ(out, this.root);
  };
  JQ.prototype.next = function (sel) {
    var out = [];
    for (var i = 0; i < this.els.length; i++) {
      var s = nextElementSibling(this.els[i]);
      if (s && (!sel || matchCompound(s, sel))) out.push(s);
    }
    return new JQ(out, this.root);
  };
  JQ.prototype.prev = function (sel) {
    var out = [];
    for (var i = 0; i < this.els.length; i++) {
      var s = prevElementSibling(this.els[i]);
      if (s && (!sel || matchCompound(s, sel))) out.push(s);
    }
    return new JQ(out, this.root);
  };
  JQ.prototype.closest = function (sel) {
    var out = [];
    for (var i = 0; i < this.els.length; i++) {
      var cur = this.els[i];
      while (cur) {
        if (cur.type === 'tag' && matchCompound(cur, sel)) { if (out.indexOf(cur) < 0) out.push(cur); break; }
        cur = cur.parent;
      }
    }
    return new JQ(out, this.root);
  };
  JQ.prototype.siblings = function (sel) {
    var out = [];
    for (var i = 0; i < this.els.length; i++) {
      var list = siblingList(this.els[i]);
      for (var j = 0; j < list.length; j++) {
        if (list[j] === this.els[i]) continue;
        if (sel && !matchCompound(list[j], sel)) continue;
        out.push(list[j]);
      }
    }
    return new JQ(out, this.root);
  };
  JQ.prototype.filter = function (sel) {
    var out = [];
    for (var i = 0; i < this.els.length; i++) {
      var el = this.els[i];
      if (typeof sel === 'function') { if (sel.call(el, i, el)) out.push(el); }
      else if (typeof sel === 'string') { if (matchCompound(el, sel)) out.push(el); }
    }
    return new JQ(out, this.root);
  };
  JQ.prototype.not = function (sel) {
    var out = [];
    for (var i = 0; i < this.els.length; i++) {
      if (typeof sel === 'string') { if (!matchCompound(this.els[i], sel)) out.push(this.els[i]); }
      else if (typeof sel === 'function') { if (!sel.call(this.els[i], i, this.els[i])) out.push(this.els[i]); }
    }
    return new JQ(out, this.root);
  };
  JQ.prototype.is = function (sel) {
    for (var i = 0; i < this.els.length; i++) {
      if (typeof sel === 'string' && matchCompound(this.els[i], sel)) return true;
      if (typeof sel === 'function' && sel.call(this.els[i], i, this.els[i])) return true;
    }
    return false;
  };
  JQ.prototype.has = function (sel) {
    var out = [];
    for (var i = 0; i < this.els.length; i++) {
      if (select(this.els[i], sel).length) out.push(this.els[i]);
    }
    return new JQ(out, this.root);
  };
  JQ.prototype.add = function (sel) {
    var out = this.els.slice();
    var add = [];
    if (typeof sel === 'string') {
      add = select(this.root || (this.els[0] && this.els[0].parent) || { children: [] }, sel);
    } else if (sel instanceof JQ) add = sel.els;
    for (var i = 0; i < add.length; i++) if (out.indexOf(add[i]) < 0) out.push(add[i]);
    return new JQ(out, this.root);
  };
  JQ.prototype.remove = function () {
    for (var i = 0; i < this.els.length; i++) {
      var el = this.els[i], p = el.parent;
      if (!p) continue;
      var idx = p.children.indexOf(el);
      if (idx >= 0) p.children.splice(idx, 1);
      el.parent = null;
    }
    return this;
  };
  JQ.prototype.empty = function () {
    for (var i = 0; i < this.els.length; i++) if (this.els[i].children) this.els[i].children = [];
    return this;
  };
  JQ.prototype.append = function (html) {
    for (var i = 0; i < this.els.length; i++) {
      var el = this.els[i];
      if (el.type !== 'tag') continue;
      var parsed = parseHTML(String(html));
      for (var j = 0; j < parsed.children.length; j++) { parsed.children[j].parent = el; el.children.push(parsed.children[j]); }
    }
    return this;
  };
  JQ.prototype.prepend = function (html) {
    for (var i = 0; i < this.els.length; i++) {
      var el = this.els[i];
      if (el.type !== 'tag') continue;
      var parsed = parseHTML(String(html));
      var kids = parsed.children.slice();
      for (var j = 0; j < kids.length; j++) kids[j].parent = el;
      el.children = kids.concat(el.children);
    }
    return this;
  };
  JQ.prototype.index = function () {
    var el = this.els[0];
    if (!el || !el.parent) return -1;
    return el.parent.children.indexOf(el);
  };
  JQ.prototype.contents = function () { return new JQ(this.els.length ? (this.els[0].children || []) : [], this.root); };
  JQ.prototype.css = function () { return this; };
  JQ.prototype.show = function () { return this; };
  JQ.prototype.hide = function () { return this; };
  JQ.prototype.ready = function (fn) { try { fn(); } catch (e) {} return this; };
  JQ.prototype.on = function () { return this; };
  JQ.prototype.off = function () { return this; };
  JQ.prototype.trigger = function () { return this; };
  JQ.prototype.clone = function () {
    function cloneNode(n) {
      var c = { type: n.type, idx: n.idx };
      if (n.type === 'text') c.data = n.data;
      else if (n.type === 'tag') { c.name = n.name; c.attribs = Object.assign({}, n.attribs); c.children = (n.children || []).map(cloneNode); }
      else c.children = (n.children || []).map(cloneNode);
      return c;
    }
    return new JQ(this.els.map(cloneNode), this.root);
  };

  function load(html) {
    var root = parseHTML(html);
    var q = function (sel) {
      if (sel === undefined || sel === null) return new JQ([root], root);
      if (typeof sel === 'string') {
        var t = sel.trim();
        if (t.charAt(0) === '<') {
          var parsed = parseHTML(t);
          var els = [];
          for (var i = 0; i < parsed.children.length; i++) if (parsed.children[i].type === 'tag') els.push(parsed.children[i]);
          return new JQ(els, root);
        }
        return new JQ(select(root, t), root);
      }
      if (sel instanceof JQ) return sel;
      if (sel.type) return new JQ([sel], root);
      if (Array.isArray(sel)) return new JQ(sel, root);
      return new JQ([], root);
    };
    q.root = root;
    q.find = function (sel) { return new JQ(select(root, sel), root); };
    q.html = function () { return serializeChildren(root); };
    q.text = function () { return textOf(root); };
    q.each = function (fn) { var list = select(root, '*'); for (var i = 0; i < list.length; i++) fn.call(list[i], i, list[i]); return q; };
    return q;
  }

  // ===================== native bridge =====================
  function nativeCall(name) {
    var args = Array.prototype.slice.call(arguments, 1);
    var fn = global['__' + name];
    if (typeof fn !== 'function') return null;
    try { return fn.apply(null, args); } catch (e) { return null; }
  }

  function parseJSON(text, fallback) {
    try { return JSON.parse(text); } catch (e) { return fallback; }
  }

  function hasHeader(headers, name) {
    if (!headers || typeof headers !== 'object') return false;
    if (typeof headers.toObject === 'function') headers = headers.toObject();
    var target = String(name).toLowerCase();
    for (var k in headers) {
      if (Object.prototype.hasOwnProperty.call(headers, k) && String(k).toLowerCase() === target) return true;
    }
    return false;
  }

  function httpRequest(opts) {
    opts = opts || {};
    var url = String(opts.url || '');
    var method = String(opts.method || 'GET').toUpperCase();
    var headers = opts.headers || {};
    var body = opts.data;
    if (body === undefined || body === null) body = opts.body;
    var jsonBody = false;
    if (body !== undefined && body !== null && typeof body === 'object' && !(body instanceof Uint8Array)) {
      try { body = JSON.stringify(body); jsonBody = true; } catch (e) { body = String(body); }
    }
    // 对象 body 被序列化成 JSON 后自动补 Content-Type，避免站点按表单解析导致「请求格式有误」
    if (jsonBody && !hasHeader(headers, 'content-type')) {
      var plainHeaders = {};
      if (headers && typeof headers.toObject === 'function') headers = headers.toObject();
      if (headers && typeof headers === 'object') {
        for (var hk in headers) {
          if (Object.prototype.hasOwnProperty.call(headers, hk)) plainHeaders[hk] = headers[hk];
        }
      }
      plainHeaders['Content-Type'] = 'application/json';
      headers = plainHeaders;
    }
    if (opts.params && typeof opts.params === 'object') {
      var qs = [];
      for (var k in opts.params) {
        if (!Object.prototype.hasOwnProperty.call(opts.params, k)) continue;
        var v = opts.params[k];
        if (v === undefined || v === null) continue;
        qs.push(encodeURIComponent(k) + '=' + encodeURIComponent(String(v)));
      }
      if (qs.length) url += (url.indexOf('?') >= 0 ? '&' : '?') + qs.join('&');
    }
    var timeout = opts.timeout != null ? Number(opts.timeout) : 20;
    if (!isFinite(timeout) || timeout <= 0) timeout = 20;
    if (timeout > 120) timeout = 120;

    return new Promise(function (resolve, reject) {
      var raw = nativeCall('nativeRequest', method, url, JSON.stringify(headers), body == null ? '' : String(body), timeout);
      if (raw === null || raw === undefined) { reject(new Error('native bridge unavailable')); return; }
      var r = parseJSON(String(raw), null);
      if (!r) { reject(new Error('bad native response')); return; }
      if (r.error) { reject(new Error(String(r.error))); return; }
      var status = Number(r.status) || 0;
      resolve({ ok: status >= 200 && status < 300, status: status, data: r.data == null ? '' : String(r.data), headers: r.headers || {} });
    });
  }

  function makeResponse(r) {
    var headers = r.headers || {};
    return {
      ok: r.ok,
      status: r.status,
      statusText: r.ok ? 'OK' : '',
      url: '',
      headers: {
        get: function (k) {
          var v = headers[k];
          if (v === undefined) {
            for (var key in headers) if (key.toLowerCase() === String(k).toLowerCase()) { v = headers[key]; break; }
          }
          return v === undefined ? null : v;
        },
        has: function (k) { return this.get(k) !== null; },
        forEach: function (fn) { for (var key in headers) fn(headers[key], key); }
      },
      text: function () { return Promise.resolve(r.data); },
      json: function () {
        return new Promise(function (resolve, reject) {
          try { resolve(JSON.parse(r.data)); } catch (e) { reject(e); }
        });
      },
      arrayBuffer: function () {
        var bytes = utf8Encode(r.data);
        return Promise.resolve(bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength));
      }
    };
  }

  function fetchShim(url, opts) {
    opts = opts || {};
    var headers = opts.headers || {};
    if (headers && typeof headers.toObject === 'function') headers = headers.toObject();
    return httpRequest({
      url: url,
      method: opts.method || 'GET',
      headers: headers,
      data: opts.body,
      timeout: opts.timeout || 30
    }).then(makeResponse);
  }

  // ===================== TextEncoder / TextDecoder / Buffer =====================
  function TextEncoder() {}
  TextEncoder.prototype.encode = function (str) { return utf8Encode(str); };
  TextEncoder.prototype.encodeInto = function (str, dest) {
    var bytes = utf8Encode(str);
    var n = Math.min(bytes.length, dest.length);
    for (var i = 0; i < n; i++) dest[i] = bytes[i];
    return { read: str.length, written: n };
  };

  function TextDecoder(label) {
    this.encoding = String(label || 'utf-8').toLowerCase();
  }
  TextDecoder.prototype.decode = function (bytes) {
    if (bytes == null) return '';
    if (typeof bytes === 'string') return bytes;
    return utf8Decode(bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes));
  };

  var BufProto = Object.create(Uint8Array.prototype);
  BufProto.toString = function (encoding) {
    encoding = String(encoding || 'utf8').toLowerCase();
    if (encoding === 'base64') return bytesToBase64(this);
    if (encoding === 'hex') return bytesToHex(this);
    return utf8Decode(this);
  };
  BufProto.write = function (str, offset) {
    var bytes = utf8Encode(str);
    for (var i = 0; i < bytes.length && (offset || 0) + i < this.length; i++) this[(offset || 0) + i] = bytes[i];
    return bytes.length;
  };
  BufProto.slice = function (a, b) { return wrapBuffer(Uint8Array.prototype.slice.call(this, a, b)); };
  BufProto.subarray = function (a, b) { return wrapBuffer(Uint8Array.prototype.subarray.call(this, a, b)); };

  function wrapBuffer(u8) {
    if (!u8) return u8;
    try { Object.setPrototypeOf(u8, BufProto); } catch (e) {}
    return u8;
  }

  function Buffer(arg, encoding) {
    if (typeof arg === 'number') return wrapBuffer(new Uint8Array(arg));
    return Buffer.from(arg, encoding);
  }
  Buffer.from = function (x, enc) {
    enc = String(enc || 'utf8').toLowerCase();
    if (typeof x === 'string') {
      if (enc === 'base64') return wrapBuffer(base64ToBytes(x));
      if (enc === 'hex') return wrapBuffer(hexToBytes(x));
      return wrapBuffer(utf8Encode(x));
    }
    if (x instanceof ArrayBuffer) return wrapBuffer(new Uint8Array(x));
    if (x && x.buffer) return wrapBuffer(new Uint8Array(x.buffer, x.byteOffset || 0, x.byteLength));
    if (Array.isArray(x)) return wrapBuffer(new Uint8Array(x));
    return wrapBuffer(new Uint8Array(x || 0));
  };
  Buffer.alloc = function (n, fill) {
    var a = new Uint8Array(n);
    if (fill !== undefined && fill !== null) {
      if (typeof fill === 'string') {
        var b = utf8Encode(fill);
        for (var i = 0; i < n; i++) a[i] = b[i % b.length];
      } else a.fill(Number(fill) || 0);
    }
    return wrapBuffer(a);
  };
  Buffer.concat = function (list, total) {
    if (total === undefined) { total = 0; for (var i = 0; i < list.length; i++) total += list[i].length; }
    var out = new Uint8Array(total), off = 0;
    for (var j = 0; j < list.length; j++) { out.set(list[j], off); off += list[j].length; }
    return wrapBuffer(out);
  };
  Buffer.isBuffer = function (x) { return x instanceof Uint8Array; };
  Buffer.byteLength = function (s, enc) { return Buffer.from(s, enc).length; };

  // ===================== URL / URLSearchParams =====================
  function URLSearchParams(init) {
    this.pairs = [];
    if (typeof init === 'string') {
      var s = init.charAt(0) === '?' ? init.slice(1) : init;
      if (s) {
        var parts = s.split('&');
        for (var i = 0; i < parts.length; i++) {
          if (!parts[i]) continue;
          var eq = parts[i].indexOf('=');
          var k = eq < 0 ? parts[i] : parts[i].slice(0, eq);
          var v = eq < 0 ? '' : parts[i].slice(eq + 1);
          this.pairs.push([decodeURIComponent(k.replace(/\+/g, ' ')), decodeURIComponent(v.replace(/\+/g, ' '))]);
        }
      }
    } else if (init && typeof init === 'object') {
      if (Array.isArray(init)) {
        for (var j = 0; j < init.length; j++) this.pairs.push([String(init[j][0]), String(init[j][1])]);
      } else {
        for (var key in init) if (Object.prototype.hasOwnProperty.call(init, key)) this.pairs.push([key, String(init[key])]);
      }
    }
  }
  URLSearchParams.prototype.append = function (k, v) { this.pairs.push([String(k), String(v)]); };
  URLSearchParams.prototype.set = function (k, v) {
    var found = false;
    for (var i = 0; i < this.pairs.length; i++) {
      if (this.pairs[i][0] === k) { if (found) { this.pairs.splice(i, 1); i--; } else { this.pairs[i][1] = String(v); found = true; } }
    }
    if (!found) this.pairs.push([String(k), String(v)]);
  };
  URLSearchParams.prototype.get = function (k) {
    for (var i = 0; i < this.pairs.length; i++) if (this.pairs[i][0] === k) return this.pairs[i][1];
    return null;
  };
  URLSearchParams.prototype.getAll = function (k) {
    var out = [];
    for (var i = 0; i < this.pairs.length; i++) if (this.pairs[i][0] === k) out.push(this.pairs[i][1]);
    return out;
  };
  URLSearchParams.prototype.has = function (k) { return this.get(k) !== null; };
  URLSearchParams.prototype.delete = function (k) {
    for (var i = 0; i < this.pairs.length; i++) if (this.pairs[i][0] === k) { this.pairs.splice(i, 1); i--; }
  };
  URLSearchParams.prototype.toString = function () {
    var out = [];
    for (var i = 0; i < this.pairs.length; i++) out.push(encodeURIComponent(this.pairs[i][0]) + '=' + encodeURIComponent(this.pairs[i][1]));
    return out.join('&');
  };
  URLSearchParams.prototype.forEach = function (fn) { for (var i = 0; i < this.pairs.length; i++) fn(this.pairs[i][1], this.pairs[i][0]); };
  URLSearchParams.prototype.entries = function () { return this.pairs.slice(); };

  function URLShim(url, base) {
    url = String(url || '');
    if (base && !/^[a-zA-Z][a-zA-Z0-9+.-]*:/.test(url)) {
      var b = new URLShim(base);
      if (url.charAt(0) === '/') url = b.origin + url;
      else if (url.indexOf('//') === 0) url = b.protocol + url;
      else url = b.origin + b.pathname.replace(/[^/]*$/, '') + url;
    }
    var m = /^([a-zA-Z][a-zA-Z0-9+.-]*:)?(\/\/)?([^\/?#]*)?([^?#]*)?(\?[^#]*)?(#.*)?$/.exec(url) || [];
    this.protocol = m[1] || 'https:';
    if (this.protocol.slice(-1) !== ':') this.protocol += ':';
    this.host = m[3] || '';
    this.pathname = m[4] || '/';
    this.search = m[5] || '';
    this.hash = m[6] || '';
    var host = this.host, port = '';
    var pm = /^(.*):(\d+)$/.exec(host);
    if (pm) { host = pm[1]; port = pm[2]; }
    this.hostname = host;
    this.port = port;
    this.origin = this.protocol + '//' + this.host;
    this.searchParams = new URLSearchParams(this.search);
    var self = this;
    this.toString = function () {
      var sp = self.searchParams.toString();
      return self.protocol + '//' + self.host + self.pathname + (sp ? '?' + sp : '') + self.hash;
    };
    this.toJSON = this.toString;
  }

  // ===================== Widget API =====================
  var Widget = {
    http: {
      get: function (url, options) { return httpRequest(Object.assign({}, options || {}, { url: url, method: 'GET' })); },
      post: function (url, data, options) { return httpRequest(Object.assign({}, options || {}, { url: url, method: 'POST', data: data })); },
      head: function (url, options) { return httpRequest(Object.assign({}, options || {}, { url: url, method: 'HEAD' })); },
      request: function (options) { return httpRequest(options || {}); }
    },
    storage: {
      get: function (key) { return nativeCall('nativeStorageGet', String(key)); },
      set: function (key, value) { nativeCall('nativeStorageSet', String(key), String(value == null ? '' : value)); },
      remove: function (key) { nativeCall('nativeStorageRemove', String(key)); }
    },
    sharedCache: {
      get: function (namespace, key) { return nativeCall('nativeSharedGet', String(namespace || ''), String(key || '')); },
      set: function (namespace, key, value) { nativeCall('nativeSharedSet', String(namespace || ''), String(key || ''), String(value == null ? '' : value)); },
      remove: function (namespace, key) { nativeCall('nativeSharedRemove', String(namespace || ''), String(key || '')); },
      keys: function (namespace) {
        var raw = nativeCall('nativeSharedKeys', String(namespace || ''));
        var arr = parseJSON(String(raw || '[]'), []);
        return Array.isArray(arr) ? arr : [];
      }
    },
    html: {
      load: load,
      parse: function (html) { return load(html); }
    },
    dom: {
      parse: function (html) { return load(html); },
      select: function (html, sel) { return load(html).find(sel); },
      text: function (el) { return el && el.text ? el.text() : ''; },
      attr: function (el, name) { return el && el.attr ? el.attr(name) : undefined; },
      remove: function (el) { if (el && el.remove) el.remove(); }
    },
    tmdb: {
      get: function (path, options) {
        var key = nativeCall('nativeTmdbKey');
        if (!key) return Promise.reject(new Error('tmdb api key not configured'));
        var p = String(path || '').replace(/^\//, '');
        var url = 'https://api.themoviedb.org/3/' + p + (p.indexOf('?') >= 0 ? '&' : '?') + 'api_key=' + encodeURIComponent(String(key));
        var opts = Object.assign({}, options || {}, { url: url, method: 'GET' });
        return httpRequest(opts).then(function (r) {
          if (!r.ok) throw new Error('tmdb http ' + r.status);
          return JSON.parse(r.data);
        });
      }
    },
    callAsync: function (method, params) {
      if (method === 'request') return httpRequest(params || {});
      if (method === 'get') return httpRequest(Object.assign({}, params || {}, { method: 'GET' }));
      if (method === 'post') return httpRequest(Object.assign({}, params || {}, { method: 'POST' }));
      return Promise.reject(new Error('unsupported callAsync: ' + method));
    }
  };

  // ===================== console =====================
  var consoleShim = {
    log: function () { nativeCall('nativeLog', Array.prototype.map.call(arguments, String).join(' ')); },
    warn: function () { nativeCall('nativeLog', Array.prototype.map.call(arguments, String).join(' ')); },
    error: function () { nativeCall('nativeLog', Array.prototype.map.call(arguments, String).join(' ')); },
    info: function () { nativeCall('nativeLog', Array.prototype.map.call(arguments, String).join(' ')); },
    debug: function () {}
  };

  // ===================== timers =====================
  var timerSeq = 1;
  function setTimeoutShim(fn, ms) {
    var args = Array.prototype.slice.call(arguments, 2);
    var id = timerSeq++;
    Promise.resolve().then(function () { if (typeof fn === 'function') fn.apply(null, args); });
    return id;
  }
  function clearTimeoutShim() {}

  // ===================== globals =====================
  global.Widget = Widget;
  global.console = consoleShim;
  global.fetch = fetchShim;
  global.TextEncoder = TextEncoder;
  global.TextDecoder = TextDecoder;
  global.Buffer = Buffer;
  global.atob = function (s) { return utf8Decode(base64ToBytes(s)); };
  global.btoa = function (s) { return bytesToBase64(utf8Encode(s)); };
  global.setTimeout = setTimeoutShim;
  global.clearTimeout = clearTimeoutShim;
  global.setInterval = function () { return 0; };
  global.clearInterval = function () {};
  global.queueMicrotask = function (fn) { Promise.resolve().then(fn); };
  if (typeof global.URL === 'undefined') global.URL = URLShim;
  if (typeof global.URLSearchParams === 'undefined') global.URLSearchParams = URLSearchParams;
  if (typeof global.window === 'undefined') global.window = global;
  if (typeof global.document === 'undefined') {
    global.document = { write: function () {}, getElementById: function () { return null; }, querySelector: function () { return null; }, createElement: function () { return {}; }, body: { appendChild: function () {} } };
  }
  if (typeof global.self === 'undefined') global.self = global;
  if (typeof global.navigator === 'undefined') global.navigator = { userAgent: 'Mozilla/5.0 (iPhone; CPU iPhone OS 16_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.0 Mobile/15E148 Safari/604.1' };

  // ===================== ES 兼容层（iOS 15 JSC） =====================
  if (!Array.prototype.at) {
    Object.defineProperty(Array.prototype, 'at', {
      value: function (n) {
        var len = this.length >>> 0;
        var k = Math.trunc(Number(n) || 0);
        if (k < 0) k = len + k;
        if (k < 0 || k >= len) return undefined;
        return this[k];
      }, writable: true, configurable: true
    });
  }
  if (!String.prototype.at) {
    Object.defineProperty(String.prototype, 'at', {
      value: function (n) {
        var s = String(this), len = s.length;
        var k = Math.trunc(Number(n) || 0);
        if (k < 0) k = len + k;
        if (k < 0 || k >= len) return undefined;
        var c = s.charCodeAt(k);
        if (c >= 0xD800 && c <= 0xDBFF && k + 1 < len) return s.substr(k, 2);
        return s.charAt(k);
      }, writable: true, configurable: true
    });
  }
  if (!Object.hasOwn) {
    Object.hasOwn = function (obj, key) { return Object.prototype.hasOwnProperty.call(Object(obj), key); };
  }

  // 去掉 JSC(15.x) 不支持的正则后行断言 (?<!...) / (?<=...)
  function stripLookbehind(pattern) {
    if (typeof pattern !== 'string' || pattern.indexOf('(?<') < 0) return pattern;
    var out = '', i = 0, n = pattern.length;
    while (i < n) {
      if (pattern.charAt(i) === '\\') { out += pattern.substr(i, 2); i += 2; continue; }
      var head = pattern.substr(i, 4);
      if (head === '(?<!' || head === '(?<=') {
        var depth = 1, j = i + 4, inClass = false;
        while (j < n && depth > 0) {
          var ch = pattern.charAt(j);
          if (ch === '\\') { j += 2; continue; }
          if (inClass) { if (ch === ']') inClass = false; }
          else if (ch === '[') inClass = true;
          else if (ch === '(') depth++;
          else if (ch === ')') depth--;
          j++;
        }
        i = j;
        continue;
      }
      out += pattern.charAt(i);
      i++;
    }
    return out;
  }
  function RegExpShim(pattern, flags) {
    if (typeof pattern === 'string') pattern = stripLookbehind(pattern);
    return new RegExp(pattern, flags);
  }
  RegExpShim.prototype = RegExp.prototype;

  // ===================== module runner =====================
  function compileModule(src) {
    src = stripLookbehind(src);
    var wrapper = src + '\n;return { meta: (typeof WidgetMetadata !== "undefined" ? WidgetMetadata : null), get: function (n) { try { return eval(n); } catch (e) { return undefined; } }, has: function (n) { try { return typeof eval(n) === "function"; } catch (e) { return false; } } };';
    var factory = new Function('Widget', 'console', 'RegExp', wrapper);
    return factory(Widget, consoleShim, RegExpShim);
  }

  var state = { done: false, result: '', error: '' };
  var trackSeq = 0;

  function track(promise) {
    var seq = ++trackSeq;
    state.done = false; state.result = ''; state.error = '';
    promise.then(function (v) {
      // 已被新一次调用取代（取消/超时后旧 promise 才回来）时丢弃，避免污染新结果
      if (seq !== trackSeq) return;
      try { state.result = JSON.stringify(v === undefined ? null : v); }
      catch (e) { state.result = JSON.stringify(String(v)); }
      state.done = true;
    }, function (e) {
      if (seq !== trackSeq) return;
      state.error = String(e && (e.stack || e.message) || e);
      state.done = true;
    });
  }

  global.__rex = {
    state: state,
    track: track,
    metadata: function (src) {
      track((function () {
        try {
          global.WidgetMetadata = {};
          var mod = compileModule(src);
          return Promise.resolve(mod.meta || {});
        } catch (e) { return Promise.reject(e); }
      })());
    },
    run: function (src, fnName, paramsJSON) {
      track((function () {
        try {
          global.WidgetMetadata = {};
          var mod = compileModule(src);
          var fn = fnName ? mod.get(fnName) : null;
          if (typeof fn !== 'function') throw new Error('module function not found: ' + fnName);
          var params = paramsJSON ? JSON.parse(paramsJSON) : {};
          return Promise.resolve(fn(params));
        } catch (e) { return Promise.reject(e); }
      })());
    },
    runArgs: function (src, fnName, argsJSON) {
      track((function () {
        try {
          global.WidgetMetadata = {};
          var mod = compileModule(src);
          var fn = fnName ? mod.get(fnName) : null;
          if (typeof fn !== 'function') throw new Error('module function not found: ' + fnName);
          var args = argsJSON ? JSON.parse(argsJSON) : [];
          return Promise.resolve(fn.apply(null, args));
        } catch (e) { return Promise.reject(e); }
      })());
    },
    evalRaw: function (code) {
      track((function () {
        try { return Promise.resolve((new Function('RegExp', stripLookbehind(code)))(RegExpShim)); }
        catch (e) { return Promise.reject(e); }
      })());
    },
    stripLookbehind: stripLookbehind,
    RegExpShim: RegExpShim,
    base64Encode: function (s) { return bytesToBase64(utf8Encode(String(s))); },
    base64Decode: function (s) { return utf8Decode(base64ToBytes(String(s))); },
    md5: md5,
    utf8Encode: utf8Encode,
    utf8Decode: utf8Decode
  };
})(typeof globalThis !== 'undefined' ? globalThis : this);

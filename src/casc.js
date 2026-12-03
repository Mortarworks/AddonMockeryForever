// Addon Mockery Forever: reads files straight out of a local WoW install's game storage (CASC, the
// Data folder next to _forever_), so the fake game can show the real art and fonts of the player's
// OWN install. Nothing read here is ever written into the app's repo: callers cache what they
// convert in gitignored folders.
//
// The path from a file to its bytes:
//   .build.info (product wowf) -> build config (Data\config) -> encoding + root keys
//   root (MFST): file data id / path hash -> content key
//   encoding: content key -> encoded key
//   Data\data\*.idx: encoded key -> data.NNN archive + offset
//   BLTE: the archive bytes, in chunks (raw, zlib, or encrypted: encrypted chunks come back empty)
//
// Usage: const casc = require('./casc').open(wowRoot, 'wowf'); casc.byPath('Fonts\\FRIZQT__.TTF')
//        casc.byId(130871) -> Buffer, or null when the install doesn't have it.
'use strict';
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');

// ---------------------------------------------------------------------------------------------
// BLTE
function blte(buf) {
  if (buf.toString('latin1', 0, 4) !== 'BLTE') throw new Error('not BLTE');
  const headerSize = buf.readUInt32BE(4);
  const chunks = [];
  if (headerSize === 0) chunks.push([buf.subarray(8)]);
  else {
    const count = buf.readUIntBE(9, 3);
    let pos = headerSize;
    for (let i = 0; i < count; i++) {
      const e = 12 + i * 24;
      const comp = buf.readUInt32BE(e), decomp = buf.readUInt32BE(e + 4);
      chunks.push([buf.subarray(pos, pos + comp), decomp]);
      pos += comp;
    }
  }
  const out = [];
  for (const [c, decomp] of chunks) {
    const mode = String.fromCharCode(c[0]);
    if (mode === 'N') out.push(c.subarray(1));
    else if (mode === 'Z') out.push(zlib.inflateSync(c.subarray(1)));
    else if (mode === 'F') out.push(blte(c.subarray(1)));
    else out.push(Buffer.alloc(decomp || 0)); // 'E': encrypted, we have no keys
  }
  return Buffer.concat(out);
}

// ---------------------------------------------------------------------------------------------
// Jenkins lookup3 hashlittle2: the root file's path hashes (upper case, backslashes).
function rot(x, k) { return ((x << k) | (x >>> (32 - k))) >>> 0; }
function hashPath(p) {
  const k = Buffer.from(p.toUpperCase().replace(/\//g, '\\'), 'latin1');
  let len = k.length;
  let a, b, c;
  a = b = c = (0xdeadbeef + len) >>> 0;
  let o = 0;
  const mix = () => {
    a = (a - c) >>> 0; a = (a ^ rot(c, 4)) >>> 0; c = (c + b) >>> 0;
    b = (b - a) >>> 0; b = (b ^ rot(a, 6)) >>> 0; a = (a + c) >>> 0;
    c = (c - b) >>> 0; c = (c ^ rot(b, 8)) >>> 0; b = (b + a) >>> 0;
    a = (a - c) >>> 0; a = (a ^ rot(c, 16)) >>> 0; c = (c + b) >>> 0;
    b = (b - a) >>> 0; b = (b ^ rot(a, 19)) >>> 0; a = (a + c) >>> 0;
    c = (c - b) >>> 0; c = (c ^ rot(b, 4)) >>> 0; b = (b + a) >>> 0;
  };
  const fin = () => {
    c = (c ^ b) >>> 0; c = (c - rot(b, 14)) >>> 0;
    a = (a ^ c) >>> 0; a = (a - rot(c, 11)) >>> 0;
    b = (b ^ a) >>> 0; b = (b - rot(a, 25)) >>> 0;
    c = (c ^ b) >>> 0; c = (c - rot(b, 16)) >>> 0;
    a = (a ^ c) >>> 0; a = (a - rot(c, 4)) >>> 0;
    b = (b ^ a) >>> 0; b = (b - rot(a, 14)) >>> 0;
    c = (c ^ b) >>> 0; c = (c - rot(b, 24)) >>> 0;
  };
  const w = i => (k[o + i] || 0) | ((k[o + i + 1] || 0) << 8) | ((k[o + i + 2] || 0) << 16) | ((k[o + i + 3] || 0) << 24);
  while (len > 12) {
    a = (a + (w(0) >>> 0)) >>> 0; b = (b + (w(4) >>> 0)) >>> 0; c = (c + (w(8) >>> 0)) >>> 0;
    mix(); len -= 12; o += 12;
  }
  if (len > 0) {
    // The tail: bytes past the end count as zero (w() does that), like the original's switch.
    const t = Buffer.alloc(12); k.copy(t, 0, o, o + len);
    a = (a + t.readUInt32LE(0)) >>> 0; b = (b + t.readUInt32LE(4)) >>> 0; c = (c + t.readUInt32LE(8)) >>> 0;
    fin();
  }
  // Root stores (c << 32) | b as a little-endian 64-bit number.
  return ((BigInt(c) << 32n) | BigInt(b)).toString(16).padStart(16, '0');
}

// ---------------------------------------------------------------------------------------------
function readBuildInfo(root, product) {
  const file = path.join(root, '.build.info');
  if (!fs.existsSync(file)) return null;
  const lines = fs.readFileSync(file, 'utf8').split(/\r?\n/).filter(Boolean);
  const head = lines[0].split('|').map(h => h.split('!')[0]);
  for (const line of lines.slice(1)) {
    const v = line.split('|'), row = {};
    head.forEach((h, i) => row[h] = v[i]);
    if (row.Product === product) return row;
  }
  return null;
}
function readConfig(root, key) {
  const file = path.join(root, 'Data', 'config', key.slice(0, 2), key.slice(2, 4), key);
  const out = {};
  for (const line of fs.readFileSync(file, 'utf8').split(/\r?\n/)) {
    const m = /^([\w-]+) = (.*)$/.exec(line);
    if (m) out[m[1]] = m[2].split(' ');
  }
  return out;
}

class Casc {
  constructor(root, product) {
    this.root = root;
    const info = readBuildInfo(root, product);
    if (!info) throw new Error(`${product} isn't in ${root}\\.build.info`);
    this.version = info.Version;
    this.config = readConfig(root, info['Build Key']);
    this.dataDir = path.join(root, 'Data', 'data');
    this.fds = new Map();
    this.loadIndexes();
    const enc = this.config.encoding;
    this.encoding = blte(this.readEKey(enc[1]));
    this.loadEncodingIndex();
    this.loadRoot(this.byCKey(this.config.root[0]));
  }

  // The newest .idx per bucket (file name = bucket byte + version), kept as buffers and searched.
  loadIndexes() {
    const newest = {};
    for (const f of fs.readdirSync(this.dataDir)) {
      const m = /^([0-9a-f]{2})([0-9a-f]{8})\.idx$/i.exec(f);
      if (!m) continue;
      const b = parseInt(m[1], 16), v = parseInt(m[2], 16);
      if (!newest[b] || newest[b].v < v) newest[b] = { v, f };
    }
    this.indexes = {};
    for (const [b, { f }] of Object.entries(newest)) {
      const buf = fs.readFileSync(path.join(this.dataDir, f));
      const headerSize = buf.readUInt32LE(0);
      // Header after the 8-byte hash prefix: u16 version, bucket, extra, size bytes, offset bytes, key bytes.
      const sizeBytes = buf[12], offBytes = buf[13], keyBytes = buf[14];
      const start = (8 + headerSize + 0x0f) & ~0x0f;
      const entriesSize = buf.readUInt32LE(start);
      const entryLen = keyBytes + offBytes + sizeBytes;
      this.indexes[b] = { buf, start: start + 8, count: Math.floor(entriesSize / entryLen), entryLen, keyBytes, offBytes };
    }
  }
  findEKey(ekeyHex) {
    const k = Buffer.from(ekeyHex, 'hex').subarray(0, 9);
    let x = 0; for (let i = 0; i < 9; i++) x ^= k[i];
    const ix = this.indexes[(x & 0x0f) ^ (x >> 4)];
    if (!ix) return null;
    let lo = 0, hi = ix.count - 1;
    while (lo <= hi) {
      const mid = (lo + hi) >> 1, at = ix.start + mid * ix.entryLen;
      const cmp = ix.buf.compare(k, 0, 9, at, at + 9);
      if (cmp === 0) {
        const hiByte = ix.buf[at + 9], rest = ix.buf.readUInt32BE(at + 10);
        const archive = (hiByte << 2) | (rest >>> 30), offset = rest & 0x3fffffff;
        const size = ix.buf.readUInt32LE(at + 9 + ix.offBytes);
        return { archive, offset, size };
      }
      if (cmp > 0) hi = mid - 1; else lo = mid + 1;
    }
    return null;
  }
  readEKey(ekeyHex) {
    const loc = this.findEKey(ekeyHex);
    if (!loc) return null;
    let fd = this.fds.get(loc.archive);
    if (fd === undefined) {
      fd = fs.openSync(path.join(this.dataDir, 'data.' + String(loc.archive).padStart(3, '0')), 'r');
      this.fds.set(loc.archive, fd);
    }
    const buf = Buffer.alloc(loc.size - 30);
    fs.readSync(fd, buf, 0, buf.length, loc.offset + 30);
    return buf;
  }

  loadEncodingIndex() {
    const e = this.encoding;
    if (e.toString('latin1', 0, 2) !== 'EN') throw new Error('bad encoding file');
    this.ckeySize = e[3]; this.ekeySize = e[4];
    this.cePageSize = e.readUInt16BE(5) * 1024;
    this.cePageCount = e.readUInt32BE(9);
    const especSize = e.readUInt32BE(18);
    this.ceIndex = 22 + especSize;
    this.cePages = this.ceIndex + this.cePageCount * (this.ckeySize + 16);
  }
  ckeyToEKey(ckey) {
    const e = this.encoding, k = Buffer.from(ckey, 'hex');
    let lo = 0, hi = this.cePageCount - 1, page = -1;
    while (lo <= hi) {
      const mid = (lo + hi) >> 1, at = this.ceIndex + mid * (this.ckeySize + 16);
      // e.compare(k, ...) compares the page's first key against k: <= 0 means first key <= k.
      if (e.compare(k, 0, 16, at, at + 16) <= 0) { page = mid; lo = mid + 1; } else hi = mid - 1;
    }
    if (page < 0) return null;
    let p = this.cePages + page * this.cePageSize;
    const end = p + this.cePageSize;
    while (p < end) {
      const n = e[p];
      if (n === 0) break;
      const ck = p + 6;
      if (e.compare(k, 0, 16, ck, ck + 16) === 0) return e.toString('hex', ck + 16, ck + 16 + this.ekeySize);
      p = ck + 16 + n * this.ekeySize;
    }
    return null;
  }
  byCKey(ckey) {
    const ekey = this.ckeyToEKey(ckey);
    const raw = ekey && this.readEKey(ekey);
    // A file the launcher hasn't downloaded yet reads back as zeros: treat it as missing.
    try { return raw ? blte(raw) : null; } catch (e) { return null; }
  }

  // Root (MFST): blocks of file data ids with their content keys and, when named, path hashes.
  loadRoot(r) {
    if (r.toString('latin1', 0, 4) !== 'TSFM') throw new Error('unknown root format');
    let pos = 4, version = 0, total, named;
    const a = r.readUInt32LE(4), b = r.readUInt32LE(8);
    if (a === 24 && b < 10) { version = b; total = r.readUInt32LE(12); named = r.readUInt32LE(16); pos = 24; }
    else { total = a; named = b; pos = 12; }
    const allNamed = total === named;
    this.byFdid = new Map(); this.byHash = new Map();
    while (pos < r.length) {
      const count = r.readUInt32LE(pos); pos += 4;
      let content, locale;
      if (version >= 2) {
        locale = r.readUInt32LE(pos);
        content = r.readUInt32LE(pos + 4) | r.readUInt32LE(pos + 8) | (r[pos + 12] << 17);
        pos += 13;
      } else { content = r.readUInt32LE(pos); locale = r.readUInt32LE(pos + 4); pos += 8; }
      const ids = pos; pos += count * 4;
      const ckeys = pos; pos += count * 16;
      let hashes = -1;
      if (allNamed || !(content & 0x10000000)) { hashes = pos; pos += count * 8; }
      // enUS (2) or every locale; skip other languages' copies.
      const wanted = (locale & 0x2) || locale === 0xffffffff || locale === 0;
      if (!wanted) continue;
      let id = -1;
      for (let i = 0; i < count; i++) {
        id += 1 + r.readInt32LE(ids + i * 4);
        const ck = ckeys + i * 16;
        if (!this.byFdid.has(id)) this.byFdid.set(id, ck);
        if (hashes >= 0) {
          const h = (BigInt(r.readUInt32LE(hashes + i * 8 + 4)) << 32n | BigInt(r.readUInt32LE(hashes + i * 8))).toString(16).padStart(16, '0');
          if (!this.byHash.has(h)) this.byHash.set(h, id);
        }
      }
    }
    this.rootBuf = r;
  }
  idOfPath(p) { const id = this.byHash.get(hashPath(p)); return id === undefined ? null : id; }
  byId(id) {
    const ck = this.byFdid.get(Number(id));
    return ck === undefined ? null : this.byCKey(this.rootBuf.toString('hex', ck, ck + 16));
  }
  byPath(p) { const id = this.idOfPath(p); return id === null ? null : this.byId(id); }
  close() { for (const fd of this.fds.values()) try { fs.closeSync(fd); } catch {} this.fds.clear(); }
}

module.exports = { open: (root, product = 'wowf') => new Casc(root, product), hashPath, blte };

if (require.main === module) {
  const t = Date.now();
  // node casc.js [wow folder] [file paths...]: no folder = the installed one apidocs.js finds.
  const root = process.argv[2] || require('./apidocs.js').gameRoot();
  if (!root) { console.log('No WoW Forever install found; pass its folder.'); process.exit(1); }
  const c = module.exports.open(root);
  console.log('version', c.version, 'files', c.byFdid.size, 'named', c.byHash.size, (Date.now() - t) + ' ms');
  for (const p of process.argv.slice(3)) {
    const id = c.idOfPath(p), b = id !== null && c.byId(id);
    console.log(p, id, b ? b.length + ' bytes, starts ' + b.toString('latin1', 0, 4) : 'missing');
  }
}

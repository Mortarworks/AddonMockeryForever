// Addon Mockery Forever: BLP2 (WoW's texture format) to RGBA pixels, and RGBA to PNG.
// Handles palettized (1/4/8-bit alpha), DXT1/3/5 and uncompressed BGRA; only the full-size mip.
'use strict';
const zlib = require('zlib');

function decode(buf) {
  if (buf.toString('latin1', 0, 4) !== 'BLP2') throw new Error('not BLP2');
  const compression = buf[8], alphaDepth = buf[9], alphaType = buf[10];
  const w = buf.readUInt32LE(12), h = buf.readUInt32LE(16);
  const off = buf.readUInt32LE(20), size = buf.readUInt32LE(84);
  const src = buf.subarray(off, off + size);
  const out = Buffer.alloc(w * h * 4);
  if (compression === 1) {
    const pal = buf.subarray(148, 148 + 1024), n = w * h;
    for (let i = 0; i < n; i++) {
      const p = src[i] * 4;
      out[i * 4] = pal[p + 2]; out[i * 4 + 1] = pal[p + 1]; out[i * 4 + 2] = pal[p]; out[i * 4 + 3] = 255;
    }
    if (alphaDepth === 8) for (let i = 0; i < n; i++) out[i * 4 + 3] = src[n + i];
    else if (alphaDepth === 4) for (let i = 0; i < n; i++) out[i * 4 + 3] = ((src[n + (i >> 1)] >> ((i & 1) * 4)) & 0xf) * 17;
    else if (alphaDepth === 1) for (let i = 0; i < n; i++) out[i * 4 + 3] = (src[n + (i >> 3)] >> (i & 7)) & 1 ? 255 : 0;
  } else if (compression === 2) {
    const kind = alphaDepth <= 1 ? 1 : alphaType === 7 ? 5 : alphaType === 1 ? 3 : alphaDepth === 8 ? 5 : 3;
    dxt(src, out, w, h, kind, alphaDepth > 0);
  } else if (compression === 3) {
    for (let i = 0; i < w * h; i++) {
      out[i * 4] = src[i * 4 + 2]; out[i * 4 + 1] = src[i * 4 + 1]; out[i * 4 + 2] = src[i * 4]; out[i * 4 + 3] = src[i * 4 + 3];
    }
  } else throw new Error('BLP compression ' + compression);
  return { width: w, height: h, rgba: out };
}

function c565(v) { return [((v >> 11) & 31) * 255 / 31 | 0, ((v >> 5) & 63) * 255 / 63 | 0, (v & 31) * 255 / 31 | 0]; }
function dxt(src, out, w, h, kind, oneBitAlpha) {
  const bw = Math.max(1, (w + 3) >> 2), bh = Math.max(1, (h + 3) >> 2), blockSize = kind === 1 ? 8 : 16;
  let p = 0;
  for (let by = 0; by < bh; by++) for (let bx = 0; bx < bw; bx++, p += blockSize) {
    if (p + blockSize > src.length) return;
    const alpha = new Uint8Array(16).fill(255);
    let cp = p;
    if (kind === 3) {
      for (let i = 0; i < 16; i++) alpha[i] = ((src[p + (i >> 1)] >> ((i & 1) * 4)) & 0xf) * 17;
      cp = p + 8;
    } else if (kind === 5) {
      const a0 = src[p], a1 = src[p + 1], a = [a0, a1];
      if (a0 > a1) for (let i = 1; i < 7; i++) a.push(((7 - i) * a0 + i * a1) / 7 | 0);
      else { for (let i = 1; i < 5; i++) a.push(((5 - i) * a0 + i * a1) / 5 | 0); a.push(0, 255); }
      let bits = 0n; for (let i = 0; i < 6; i++) bits |= BigInt(src[p + 2 + i]) << BigInt(8 * i);
      for (let i = 0; i < 16; i++) alpha[i] = a[Number((bits >> BigInt(3 * i)) & 7n)];
      cp = p + 8;
    }
    const v0 = src.readUInt16LE(cp), v1 = src.readUInt16LE(cp + 2);
    const c0 = c565(v0), c1 = c565(v1), cols = [c0, c1];
    if (kind !== 1 || v0 > v1) {
      cols.push(c0.map((x, i) => (2 * x + c1[i]) / 3 | 0), c0.map((x, i) => (x + 2 * c1[i]) / 3 | 0));
    } else cols.push(c0.map((x, i) => (x + c1[i]) / 2 | 0), [0, 0, 0]);
    const idx = src.readUInt32LE(cp + 4);
    for (let i = 0; i < 16; i++) {
      const x = bx * 4 + (i & 3), y = by * 4 + (i >> 2);
      if (x >= w || y >= h) continue;
      const ci = (idx >>> (2 * i)) & 3, o = (y * w + x) * 4;
      out[o] = cols[ci][0]; out[o + 1] = cols[ci][1]; out[o + 2] = cols[ci][2];
      out[o + 3] = kind === 1 ? (ci === 3 && v0 <= v1 && oneBitAlpha ? 0 : 255) : alpha[i];
    }
  }
}

// TGA (what addons ship their own art as): true color or gray, plain or run-length packed.
function decodeTga(buf) {
  const idLen = buf[0], type = buf[2], w = buf.readUInt16LE(12), h = buf.readUInt16LE(14), bpp = buf[16], desc = buf[17];
  if (![2, 3, 10, 11].includes(type)) throw new Error('TGA type ' + type);
  const px = bpp / 8, n = w * h, out = Buffer.alloc(n * 4);
  let p = 18 + idLen + (buf[1] ? buf.readUInt16LE(5) * Math.ceil(buf[7] / 8) : 0);
  const put = (i, at) => {
    if (px === 1) { out[i * 4] = out[i * 4 + 1] = out[i * 4 + 2] = buf[at]; out[i * 4 + 3] = 255; return; }
    out[i * 4] = buf[at + 2]; out[i * 4 + 1] = buf[at + 1]; out[i * 4 + 2] = buf[at]; out[i * 4 + 3] = px === 4 ? buf[at + 3] : 255;
  };
  if (type === 2 || type === 3) for (let i = 0; i < n; i++, p += px) put(i, p);
  else for (let i = 0; i < n;) {
    const c = buf[p++], count = (c & 0x7f) + 1;
    if (c & 0x80) { for (let k = 0; k < count && i < n; k++) put(i++, p); p += px; }
    else for (let k = 0; k < count && i < n; k++, p += px) put(i++, p);
  }
  if (!(desc & 0x20)) { // stored bottom row first: flip
    const row = w * 4, tmp = Buffer.alloc(row);
    for (let y = 0; y < h >> 1; y++) {
      const a = y * row, b = (h - 1 - y) * row;
      out.copy(tmp, 0, a, a + row); out.copy(out, a, b, b + row); tmp.copy(out, b);
    }
  }
  return { width: w, height: h, rgba: out };
}

const CRC = new Int32Array(256).map((_, n) => { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; return c; });
function crc32(b) { let c = -1; for (const x of b) c = CRC[(c ^ x) & 255] ^ (c >>> 8); return (c ^ -1) >>> 0; }
function chunk(type, data) {
  const len = Buffer.alloc(4); len.writeUInt32BE(data.length);
  const td = Buffer.concat([Buffer.from(type, 'latin1'), data]);
  const crc = Buffer.alloc(4); crc.writeUInt32BE(crc32(td));
  return Buffer.concat([len, td, crc]);
}
function png({ width, height, rgba }) {
  const raw = Buffer.alloc((width * 4 + 1) * height);
  for (let y = 0; y < height; y++) rgba.copy(raw, y * (width * 4 + 1) + 1, y * width * 4, (y + 1) * width * 4);
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(width, 0); ihdr.writeUInt32BE(height, 4); ihdr[8] = 8; ihdr[9] = 6;
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ihdr),
    chunk('IDAT', zlib.deflateSync(raw)), chunk('IEND', Buffer.alloc(0))]);
}

module.exports = { decode, decodeTga, png, toPng: buf => png(decode(buf)), tgaToPng: buf => png(decodeTga(buf)) };

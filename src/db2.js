// Addon Mockery Forever: a small reader for WoW's DB2 tables (WDC4 / WDC5), enough for the UI atlas
// tables. Returns every record as { id, values: [...], rel } where values are the raw field numbers
// (array fields as arrays), and string(rec, field) reads an inline string field.
'use strict';

function bitsAt(buf, byte, bit, n) {
  let v = 0, mul = 1;
  for (let i = 0; i < n; i++) {
    const b = bit + i;
    if ((buf[byte + (b >> 3)] >> (b & 7)) & 1) v += mul;
    mul *= 2;
  }
  return v;
}

function read(buf) {
  const magic = buf.toString('latin1', 0, 4);
  if (magic !== 'WDC5' && magic !== 'WDC4') throw new Error('not WDC4/5: ' + magic);
  let o = magic === 'WDC5' ? 136 : 4;
  const u = i => buf.readUInt32LE(o + i * 4);
  const h = {
    records: u(0), fields: u(1), recordSize: u(2), stringSize: u(3), minId: u(6), maxId: u(7),
    flags: buf.readUInt16LE(o + 36), idIndex: buf.readUInt16LE(o + 38), totalFields: u(10),
    storageSize: u(13), commonSize: u(14), palletSize: u(15), sections: u(16),
  };
  o += 17 * 4;
  const sections = [];
  for (let i = 0; i < h.sections; i++, o += 40) {
    sections.push({ tactKey: buf.readBigUInt64LE(o), fileOffset: buf.readUInt32LE(o + 8), records: buf.readUInt32LE(o + 12),
      stringSize: buf.readUInt32LE(o + 16), recordsEnd: buf.readUInt32LE(o + 20), idListSize: buf.readUInt32LE(o + 24),
      relSize: buf.readUInt32LE(o + 28), offsetMapCount: buf.readUInt32LE(o + 32), copyCount: buf.readUInt32LE(o + 36) });
  }
  o += h.totalFields * 4; // field structs (size, position): the storage info below says it all
  const info = [];
  for (let i = 0; i < h.totalFields; i++, o += 24) {
    info.push({ bitOff: buf.readUInt16LE(o), bits: buf.readUInt16LE(o + 2), extra: buf.readUInt32LE(o + 4),
      type: buf.readUInt32LE(o + 8), v1: buf.readUInt32LE(o + 12), v2: buf.readUInt32LE(o + 16), v3: buf.readUInt32LE(o + 20) });
  }
  const palletStart = o, commonStart = o + h.palletSize;
  let pp = palletStart, cp = commonStart;
  for (const f of info) {
    if (f.type === 3 || f.type === 4) { f.pallet = pp; pp += f.extra; }
    if (f.type === 2) {
      f.common = new Map();
      for (let i = 0; i < f.extra / 8; i++) f.common.set(buf.readUInt32LE(cp + i * 8), buf.readUInt32LE(cp + i * 8 + 4));
      cp += f.extra;
    }
  }
  const out = [];
  const hasOffsetMap = (h.flags & 1) !== 0, hasIdList = (h.flags & 4) !== 0;
  if (hasOffsetMap) throw new Error('offset-map DB2 tables are not supported');
  // String offsets are counted from where the strings would start after ALL records of the file
  // (every section's, encrypted ones too), so a section with fewer records than the file is off by
  // the difference; later sections also come after the earlier sections' strings.
  let earlierStrings = 0;
  for (const s of sections) {
    const shift = (h.records - s.records) * h.recordSize - earlierStrings;
    earlierStrings += s.stringSize;
    if (s.tactKey !== 0n) continue; // encrypted section
    const recStart = s.fileOffset;
    let p = recStart + s.records * h.recordSize + s.stringSize;
    const ids = [];
    for (let i = 0; i < s.idListSize / 4; i++) ids.push(buf.readUInt32LE(p + i * 4));
    p += s.idListSize;
    const copies = [];
    for (let i = 0; i < s.copyCount; i++) copies.push([buf.readUInt32LE(p + i * 8), buf.readUInt32LE(p + i * 8 + 4)]);
    p += s.copyCount * 8;
    p += s.offsetMapCount * 6;
    const rel = new Map();
    if (s.relSize) {
      const n = buf.readUInt32LE(p);
      for (let i = 0; i < n; i++) rel.set(buf.readUInt32LE(p + 12 + i * 8 + 4), buf.readUInt32LE(p + 12 + i * 8));
    }
    for (let r = 0; r < s.records; r++) {
      const base = recStart + r * h.recordSize, values = [];
      info.forEach((f, fi) => {
        let v;
        if (f.type === 0) v = bitsAt(buf, base, f.bitOff, f.bits);
        else if (f.type === 1 || f.type === 5) {
          v = bitsAt(buf, base, f.bitOff, f.v3 || f.bits);
          if (f.type === 5 && v >= 2 ** ((f.v3 || f.bits) - 1)) v -= 2 ** (f.v3 || f.bits);
        } else if (f.type === 2) v = undefined; // filled in below, needs the id
        else if (f.type === 3) v = buf.readUInt32LE(f.pallet + bitsAt(buf, base, f.bitOff, f.v3) * 4);
        else if (f.type === 4) {
          const at = f.pallet + bitsAt(buf, base, f.bitOff, f.v3) * f.v3 * 4; // v3 also = array size here
          v = []; for (let i = 0; i < f.v3; i++) v.push(buf.readUInt32LE(at + i * 4));
        }
        values[fi] = v;
      });
      const id = hasIdList ? ids[r] : values[h.idIndex];
      info.forEach((f, fi) => { if (f.type === 2) values[fi] = f.common.has(id) ? f.common.get(id) : f.v1; });
      out.push({ id, values, rel: rel.get(r), base, info, shift });
    }
    for (const [newId, from] of copies) {
      const src = out.find(x => x.id === from);
      if (src) out.push({ ...src, id: newId });
    }
  }
  return {
    header: h, info, records: out,
    // Inline strings: the field holds an offset from where that field sits in the record.
    string(rec, field) {
      const f = info[field], at = rec.base + (f.bitOff >> 3) + rec.values[field] - (rec.shift || 0);
      if (at <= 0 || at >= buf.length) return '';
      const end = buf.indexOf(0, at);
      return buf.toString('utf8', at, end < 0 ? buf.length : end);
    },
  };
}

module.exports = { read };

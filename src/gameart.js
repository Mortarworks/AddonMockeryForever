// Addon Mockery Forever: the real game art and fonts, taken from the player's OWN WoW Forever install
// while the app runs. Nothing here ships with the app: what we convert is cached in
// AddonMockeryForever\gameart (gitignored, per game build). Without an install everything returns
// null and the pages keep their plain look.
//
// Where art comes from, in order:
//   1. the install's game storage (Data folder, read by casc.js): textures by path or file id,
//      atlases from UiTextureAtlas / UiTextureAtlasMember, fonts from Fonts\.
//   2. a folder made in game with the console command "ExportInterfaceFiles art"
//      (_forever_\BlizzardInterfaceArt\Interface\...): textures by path only.
'use strict';
const fs = require('fs');
const path = require('path');

const HOME = path.join(__dirname, '..');
const CACHE = path.join(HOME, 'gameart');
const ATLAS_DB = 897470, ATLAS_MEMBER_DB = 897532; // file ids of UiTextureAtlas / UiTextureAtlasMember
// Fonts the page uses: the default UI font and the numbers / chat font.
const FONTS = { friz: 'FRIZQT__.TTF', arialn: 'ARIALN.TTF' };

class GameArt {
  constructor(addonDirs = []) {
    this.root = null; this.casc = null; this.error = null; this.build = null;
    try { this.root = require('./apidocs.js').gameRoot(addonDirs); } catch (e) {}
    this.exported = this.root && [path.join(this.root, '_forever_', 'BlizzardInterfaceArt')].find(d => fs.existsSync(path.join(d, 'Interface')));
    this.keys = new Map(); this.pngs = new Map(); this.atlases = null;
    // The loaded addons' own art (Interface\AddOns\<Name>\...), read from their folders.
    this.addons = new Map();
    for (const d of addonDirs) { try { this.addons.set(path.basename(d).toLowerCase(), fs.realpathSync(d)); } catch (e) {} }
  }
  // Interface\AddOns\Name\Media\Icon -> the file in that addon's folder (any of the usual extensions).
  addonFile(p) {
    const m = /^Interface\\AddOns\\([^\\]+)\\(.+)$/i.exec(p);
    const dir = m && this.addons.get(m[1].toLowerCase());
    if (!dir) return null;
    for (const ext of ['', '.tga', '.blp', '.png']) {
      const f = path.join(dir, m[2] + ext);
      if (/\.(tga|blp|png)$/i.test(f) && fs.existsSync(f)) return f;
    }
    return null;
  }
  // The game storage, opened on first use (well under a second).
  open() {
    if (this.casc || this.error || !this.root) return this.casc;
    try {
      this.casc = require('./casc.js').open(this.root, 'wowf');
      this.build = this.casc.version;
    } catch (e) { this.error = e.message; }
    return this.casc;
  }
  available() { return !!(this.open() || this.exported); }
  dir(...parts) { const d = path.join(CACHE, this.build || 'exported', ...parts); fs.mkdirSync(d, { recursive: true }); return d; }
  describe() {
    if (this.open()) return `Game art: from your Forever install (${this.build})`;
    if (this.exported) return 'Game art: from your ExportInterfaceFiles folder';
    return this.root ? `Game art: couldn't read your install (${this.error}); plain look` : 'Game art: no WoW Forever install found; plain look';
  }

  // A texture as the addon gave it (path with or without extension, or a file id) -> a short key
  // the page asks /tex/<key>.png for, or null when the install doesn't have it.
  key(tex) {
    if (tex === null || tex === undefined || tex === '' || typeof tex === 'object') return null;
    const k = String(tex);
    if (this.keys.has(k)) return this.keys.get(k);
    let out = null;
    const casc = this.open();
    if (/^\d+$/.test(k)) out = casc && casc.byFdid.has(Number(k)) ? k : null;
    else {
      const p = k.replace(/\//g, '\\').replace(/\.(blp|tga|png)$/i, '');
      const own = this.addonFile(k.replace(/\//g, '\\'));
      if (own) { out = 'a' + Buffer.from(own).toString('base64url'); this.keys.set(k, out); return out; }
      if (casc) for (const ext of ['.blp', '.tga', '.png', '']) { const id = casc.idOfPath(p + ext); if (id !== null) { out = String(id); break; } }
      if (!out && this.exported) {
        const f = path.join(this.exported, p + '.blp');
        if (fs.existsSync(f)) out = 'x' + Buffer.from(p.toLowerCase()).toString('base64url');
      }
    }
    this.keys.set(k, out);
    return out;
  }
  // PNG bytes for a key from key(), converted once and kept on disk.
  png(key) {
    // An addon's own file: read fresh every time (it may change while you work), never cached.
    if (key[0] === 'a') {
      try {
        const file = Buffer.from(key.slice(1), 'base64url').toString();
        if (![...this.addons.values()].some(d => file.toLowerCase().startsWith(d.toLowerCase()))) return null;
        const raw = fs.readFileSync(file), blp = require('./blp.js');
        if (/\.tga$/i.test(file)) return blp.tgaToPng(raw);
        if (/\.blp$/i.test(file)) return blp.toPng(raw);
        return raw;
      } catch (e) { return null; }
    }
    if (this.pngs.has(key)) return this.pngs.get(key);
    let buf = null;
    try {
      const file = path.join(this.dir('tex'), key + '.png');
      if (fs.existsSync(file)) buf = fs.readFileSync(file);
      else {
        let raw = null;
        if (/^\d+$/.test(key) && this.open()) raw = this.casc.byId(Number(key));
        else if (key[0] === 'x' && this.exported) raw = fs.readFileSync(path.join(this.exported, Buffer.from(key.slice(1), 'base64url').toString() + '.blp'));
        if (raw) {
          const magic = raw.toString('latin1', 0, 4);
          if (magic === 'BLP2') buf = require('./blp.js').toPng(raw);
          else if (raw[0] === 0x89 && magic.slice(1) === 'PNG') buf = raw;
        }
        if (buf) fs.writeFileSync(file, buf);
      }
    } catch (e) { buf = null; }
    this.pngs.set(key, buf);
    return buf;
  }

  // Every atlas: name (lower case) -> { key, w, h, tc: [left, right, top, bottom], tile }.
  // Built from the game's tables once per build and kept in gameart\<build>\atlases.json.
  atlasTable() {
    if (this.atlases) return this.atlases;
    this.atlases = {};
    if (!this.open()) return this.atlases;
    const file = path.join(this.dir(), 'atlases.json');
    try {
      if (fs.existsSync(file)) return (this.atlases = JSON.parse(fs.readFileSync(file, 'utf8')));
      const db2 = require('./db2.js');
      const sheets = new Map();
      for (const r of db2.read(this.casc.byId(ATLAS_DB)).records) {
        // UiTextureAtlas: ID, FileDataID, ?, AtlasWidth, AtlasHeight, UiCanvasID
        sheets.set(r.id, { fdid: r.values[1], w: r.values[3], h: r.values[4] });
      }
      const m = db2.read(this.casc.byId(ATLAS_MEMBER_DB));
      for (const r of m.records) {
        // UiTextureAtlasMember: Name, ID, UiTextureAtlasID, Width, Height, Left, Right, Top, Bottom, ...Flags
        const v = r.values, sheet = sheets.get(v[2]);
        if (!sheet || !sheet.w || !sheet.h) continue;
        const name = m.string(r, 0).toLowerCase();
        if (!name || this.atlases[name]) continue;
        this.atlases[name] = { key: String(sheet.fdid), w: v[3], h: v[4],
          tc: [v[5] / sheet.w, v[6] / sheet.w, v[7] / sheet.h, v[8] / sheet.h], flags: v[12] || 0 };
      }
      fs.writeFileSync(file, JSON.stringify(this.atlases));
    } catch (e) { this.error = 'atlases: ' + e.message; }
    return this.atlases;
  }
  atlas(name) { return name ? this.atlasTable()[String(name).toLowerCase()] || null : null; }

  // Font bytes (TTF) by our short name.
  font(name) {
    const file = FONTS[name];
    if (!file || !this.open()) return null;
    const cached = path.join(this.dir('fonts'), file);
    try {
      if (fs.existsSync(cached)) return fs.readFileSync(cached);
      const buf = this.casc.byPath('Fonts\\' + file);
      if (buf) fs.writeFileSync(cached, buf);
      return buf;
    } catch (e) { return null; }
  }
  fonts() { return this.open() ? Object.keys(FONTS).filter(n => this.font(n)) : []; }

  // Adds real-art info to the frames of a screen: f.art = texture key, f.at = atlas, backdrop keys.
  annotate(frames) {
    for (const f of frames || []) {
      if (f.atlas) { const a = this.atlas(f.atlas); if (a) f.at = a; }
      if (f.tex !== undefined && f.tex !== null && !f.at) { const k = this.key(f.tex); if (k) f.art = k; }
      if (f.bd) {
        const e = this.key(f.bd.edge), b = this.key(f.bd.bg);
        if (e) f.bd.edgeArt = e;
        if (b) f.bd.bgArt = b;
      }
    }
    return frames;
  }
  // The pieces the page draws for the standard templates (buttons, check boxes, close buttons,
  // input boxes), so they look like the game's own when the art is there.
  templateArt() {
    const t = {};
    if (!this.available()) return t;
    const want = {
      buttonUp: 'Interface\\Buttons\\UI-Panel-Button-Up', buttonDown: 'Interface\\Buttons\\UI-Panel-Button-Down',
      buttonOff: 'Interface\\Buttons\\UI-Panel-Button-Disabled', buttonHi: 'Interface\\Buttons\\UI-Panel-Button-Highlight',
      checkUp: 'Interface\\Buttons\\UI-CheckBox-Up', check: 'Interface\\Buttons\\UI-CheckBox-Check',
      closeUp: 'Interface\\Buttons\\UI-Panel-MinimizeButton-Up', input: 'Interface\\Common\\Common-Input-Border',
      dialogEdge: 'Interface\\DialogFrame\\UI-DialogBox-Border', dialogBg: 'Interface\\DialogFrame\\UI-DialogBox-Background',
      tooltipEdge: 'Interface\\Tooltips\\UI-Tooltip-Border', tooltipBg: 'Interface\\Tooltips\\UI-Tooltip-Background',
    };
    for (const [k, p] of Object.entries(want)) { const key = this.key(p); if (key) t[k] = key; }
    return t;
  }
  // For a page saved to a file: every image it needs as a data: URL, and the fonts.
  inline(scenes, extraKeys = []) {
    const keys = new Set(extraKeys);
    for (const s of scenes || []) for (const f of s.frames || []) {
      if (f.art) keys.add(f.art);
      if (f.at) keys.add(f.at.key);
      if (f.bd) { if (f.bd.edgeArt) keys.add(f.bd.edgeArt); if (f.bd.bgArt) keys.add(f.bd.bgArt); }
    }
    const images = {};
    for (const k of keys) { const b = this.png(k); if (b) images[k] = 'data:image/png;base64,' + b.toString('base64'); }
    const fonts = {};
    for (const n of this.fonts()) fonts[n] = 'data:font/ttf;base64,' + this.font(n).toString('base64');
    return { images, fonts };
  }
}

module.exports = { GameArt, CACHE };

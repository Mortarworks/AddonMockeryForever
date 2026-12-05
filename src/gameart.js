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
const LOADING_DB = 1266541;
const GLOBALSTRINGS_DB = 1394440; // GlobalStrings: BaseTag, TagText, Flags // LoadingScreens: field 4 = the 16:9 picture's file id
const GLOBALCOLOR_DB = 4328468; // GlobalColor: BaseTag, Color (ARGB as a signed number)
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
  // A Classic install in the same WoW folder (Classic Era, else Anniversary), for Classic's own
  // loading screens. null when there's none.
  classic() {
    if (this.classicCasc !== undefined) return this.classicCasc;
    this.classicCasc = null;
    if (!this.root) return null;
    for (const product of ['wow_classic_era', 'wow_anniversary']) {
      try { this.classicCasc = require('./casc.js').open(this.root, product); break; } catch (e) {}
    }
    return this.classicCasc;
  }
  // Classic's loading screens that are on this PC: [{ id, wide }] (wide ones are 16:9 art stored
  // square; the rest are 4:3), Eastern Kingdoms first.
  classicLoadingScreens() {
    if (this.classicList) return this.classicList;
    this.classicList = [];
    const c = this.classic();
    if (!c) return this.classicList;
    const has = id => { const b = c.byFdid.has(id) && c.byId(id); return !!(b && b.toString('latin1', 0, 4) === 'BLP2'); };
    // Kalimdor (the orc) first: the default background when there's no clean screenshot.
    for (const [p, name] of [['LoadScreenKalimdorWide', 'Kalimdor'], ['LoadScreenEasternKingdomWide', 'Eastern Kingdoms']]) {
      const id = c.idOfPath(`Interface\\Glues\\LoadingScreens\\${p}.blp`);
      if (id !== null && has(id)) this.classicList.push({ id, wide: true, name });
    }
    try {
      const t = require('./db2.js').read(c.byId(LOADING_DB));
      for (const r of t.records) {
        const id = r.values[0];
        if (id && id < 1000000 && !this.classicList.some(x => x.id === id) && has(id)) this.classicList.push({ id, wide: false });
      }
    } catch (e) {}
    return this.classicList;
  }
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
        // 's' + id: a big picture (loading screen) at half size, so pages stay light.
        if (/^s\d+$/.test(key) && this.open()) {
          const b = this.casc.byId(Number(key.slice(1)));
          if (b) {
            const blp = require('./blp.js'), d = blp.decode(b), w = d.width >> 1, h = d.height >> 1, half = Buffer.alloc(w * h * 4);
            for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) for (let c = 0; c < 4; c++) {
              const at = ((y * 2) * d.width + x * 2) * 4 + c;
              half[(y * w + x) * 4 + c] = (d.rgba[at] + d.rgba[at + 4] + d.rgba[at + d.width * 4] + d.rgba[at + d.width * 4 + 4]) >> 2;
            }
            buf = blp.png({ width: w, height: h, rgba: half });
          }
        }
        // 'c' + id: a file from the Classic install (its loading screens).
        if (/^c\d+$/.test(key) && this.classic()) { const b = this.classic().byId(Number(key.slice(1))); if (b) buf = require('./blp.js').toPng(b); }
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
  // By name, like the game: a name stored only as its hi-res "-2x" version gives that, at half size.
  atlas(name) {
    if (!name) return null;
    const t = this.atlasTable(), n = String(name).toLowerCase();
    if (t[n]) return t[n];
    const hi = t[n + '-2x'];
    return hi ? { ...hi, w: hi.w / 2, h: hi.h / 2 } : null;
  }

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
  // Each character's width in the font (in ems, for characters 32-255), read from the TTF's cmap
  // and hmtx tables, so the fake game measures and wraps text like the page draws it.
  fontWidths(name) {
    const buf = this.font(name);
    if (!buf) return null;
    try {
      const n = buf.readUInt16BE(4), tables = {};
      for (let i = 0; i < n; i++) { const o = 12 + i * 16; tables[buf.toString('latin1', o, o + 4)] = buf.readUInt32BE(o + 8); }
      const upem = buf.readUInt16BE(tables.head + 18), hmetrics = buf.readUInt16BE(tables.hhea + 34), hmtx = tables.hmtx;
      const cmap = tables.cmap, subs = buf.readUInt16BE(cmap + 2);
      let f4 = null;
      for (let i = 0; i < subs; i++) {
        const o = cmap + 4 + i * 8, plat = buf.readUInt16BE(o), enc = buf.readUInt16BE(o + 2), off = cmap + buf.readUInt32BE(o + 4);
        if (plat === 3 && (enc === 1 || enc === 0) && buf.readUInt16BE(off) === 4) { f4 = off; break; }
      }
      if (!f4) return null;
      const seg = buf.readUInt16BE(f4 + 6) / 2, ends = f4 + 14, starts = ends + seg * 2 + 2, deltas = starts + seg * 2, ranges = deltas + seg * 2;
      const glyph = c => {
        for (let i = 0; i < seg; i++) {
          if (buf.readUInt16BE(ends + i * 2) < c) continue;
          const st = buf.readUInt16BE(starts + i * 2);
          if (st > c) return 0;
          const ro = buf.readUInt16BE(ranges + i * 2);
          if (!ro) return (c + buf.readInt16BE(deltas + i * 2)) & 0xffff;
          const g = buf.readUInt16BE(ranges + i * 2 + ro + (c - st) * 2);
          return g ? (g + buf.readInt16BE(deltas + i * 2)) & 0xffff : 0;
        }
        return 0;
      };
      const adv = g => buf.readUInt16BE(hmtx + Math.min(g, hmetrics - 1) * 4) / upem;
      const out = [];
      for (let c = 32; c < 256; c++) out.push(Math.round(adv(glyph(c)) * 10000) / 10000);
      return out;
    } catch (e) { return null; }
  }
  // Blizzard's global strings (ITEM_CLASSES_ALLOWED = "Classes: %s"...), from the game's
  // GlobalStrings table, as Lua that sets the ones the fake game doesn't have yet. Cached per build.
  globalStringsLua() {
    if (!this.open()) return '';
    const file = path.join(this.dir(), 'globalstrings.lua');
    try {
      if (fs.existsSync(file)) return fs.readFileSync(file, 'utf8');
      const t = require('./db2.js').read(this.casc.byId(GLOBALSTRINGS_DB));
      const q = s => '"' + s.replace(/[\\"]/g, '\\$&').replace(/\n/g, '\\n').replace(/\r/g, '\\r').replace(/[\x00-\x1f]/g, c => '\\' + String(c.charCodeAt(0)).padStart(3, '0')) + '"';
      const lines = [];
      for (const r of t.records) {
        const k = t.string(r, 0), v = t.string(r, 1);
        if (/^[A-Za-z_][A-Za-z0-9_]*$/.test(k)) lines.push(`[${q(k)}]=${q(v)},`);
      }
      const lua = `-- Blizzard's global strings from this install (${this.build}); made by Addon Mockery Forever.\nlocal S = {\n${lines.join('\n')}\n}\nfor k, v in pairs(S) do if rawget(_G, k) == nil then rawset(_G, k, v) end end\nMOCK_GLOBALSTRINGS = ${lines.length}\n`;
      fs.writeFileSync(file, lua);
      return lua;
    } catch (e) { return ''; }
  }
  // Blizzard's named UI colors (TOOLTIP_DEFAULT_COLOR...), from the game's GlobalColor table, as
  // Lua that makes C_UIColor.GetColors answer them (Blizzard's Color.lua turns them into globals).
  globalColorsLua() {
    if (!this.open()) return '';
    const file = path.join(this.dir(), 'globalcolors.lua');
    try {
      if (fs.existsSync(file)) return fs.readFileSync(file, 'utf8');
      const t = require('./db2.js').read(this.casc.byId(GLOBALCOLOR_DB));
      const n = x => Math.round(x / 255 * 10000) / 10000;
      const lines = [];
      for (const r of t.records) {
        const k = t.string(r, 0), v = r.values[1] >>> 0;
        if (/^[A-Za-z_][A-Za-z0-9_]*$/.test(k)) lines.push(`{"${k}",${n((v >>> 16) & 255)},${n((v >>> 8) & 255)},${n(v & 255)},${n((v >>> 24) & 255)}},`);
      }
      const lua = `-- Blizzard's UI colors from this install (${this.build}); made by Addon Mockery Forever.
MOCK_UI_COLORS = {
${lines.join('\n')}
}
C_UIColor = rawget(_G, "C_UIColor") or {}
if rawget(C_UIColor, "GetColors") == nil then
  function C_UIColor.GetColors()
    local out = {}
    for i, c in ipairs(MOCK_UI_COLORS) do out[i] = { baseTag = c[1], color = { r = c[2], g = c[3], b = c[4], a = c[5] } } end
    return out
  end
end
`;
      fs.writeFileSync(file, lua);
      return lua;
    } catch (e) { return ''; }
  }
  // Lua for the fake game: MOCK_FONT_WIDTHS = { friz = {[32] = 0.25, ...}, arialn = {...} }.
  fontWidthsLua() {
    const parts = [];
    for (const n of this.fonts()) {
      const w = this.fontWidths(n);
      if (w) parts.push(`${n} = { ${w.map((x, i) => `[${i + 32}]=${x}`).join(',')} }`);
    }
    return parts.length ? `MOCK_FONT_WIDTHS = { ${parts.join(', ')} }` : 'MOCK_FONT_WIDTHS = nil';
  }

  // Adds real-art info to the frames of a screen: f.art = texture key, f.at = atlas, backdrop keys.
  annotate(frames) {
    for (const f of frames || []) {
      if (f.atlas) { const a = this.atlas(f.atlas); if (a) f.at = a; }
      if (f.tex !== undefined && f.tex !== null && !f.at) { const k = this.key(f.tex); if (k) f.art = k; }
      // a game window's portrait: an atlas (classicon-mage) or a texture path; "unit:..." is drawn by the page
      if (f.portraitTex && !/^unit:/.test(f.portraitTex)) { const a = this.atlas(f.portraitTex); if (a) f.portraitAt = a; else { const k = this.key(f.portraitTex); if (k) f.portraitArt = k; } }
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
  // The window frames of the game's templates (PortraitFrameTemplate, ButtonFrameTemplate...):
  // atlas pieces from Blizzard's NineSliceLayouts plus the rock background and title bar.
  frameArt() {
    const t = {};
    if (!this.available()) return t;
    const atlases = {
      portraitCorner: 'UI-Frame-PortraitMetal-CornerTopLeft', topLeft: 'UI-Frame-Metal-CornerTopLeft',
      topRight: 'UI-Frame-Metal-CornerTopRight', bottomLeft: 'UI-Frame-Metal-CornerBottomLeft',
      bottomRight: 'UI-Frame-Metal-CornerBottomRight', top: '_UI-Frame-Metal-EdgeTop', bottom: '_UI-Frame-Metal-EdgeBottom',
      left: '!UI-Frame-Metal-EdgeLeft', right: '!UI-Frame-Metal-EdgeRight', titleBg: '_UI-Frame-TitleTileBg',
      close: 'RedButton-Exit',
    };
    for (const [k, n] of Object.entries(atlases)) { const a = this.atlas(n); if (a) t[k] = a; }
    const rock = this.key('Interface\\FrameGeneral\\UI-Background-Rock');
    if (rock) t.rock = rock;
    return t;
  }
  // The classic game screen's own pieces (bars, minimap, player frame, micro menu, chat buttons).
  screenArt() {
    const t = {};
    if (!this.available()) return t;
    const want = {
      bar: 'Interface\\MainMenuBar\\UI-MainMenuBar-Dwarf', endCap: 'Interface\\MainMenuBar\\UI-MainMenuBar-EndCap-Dwarf', pageUp: 'Interface\\MainMenuBar\\UI-MainMenu-ScrollUpButton-Up',
      pageDown: 'Interface\\MainMenuBar\\UI-MainMenu-ScrollDownButton-Up', status: 'Interface\\TargetingFrame\\UI-StatusBar',
      unitFrame: 'Interface\\TargetingFrame\\UI-TargetingFrame', slot: 'Interface\\Buttons\\UI-Quickslot2', emptySlot: 'Interface\\Buttons\\UI-Quickslot',
      backpack: 'Interface\\Buttons\\Button-Backpack-Up', keyring: 'Interface\\Buttons\\UI-Button-KeyRing',
      mmBorder: 'Interface\\Minimap\\UI-Minimap-Border', zoomIn: 'Interface\\Minimap\\UI-Minimap-ZoomInButton-Up',
      zoomOut: 'Interface\\Minimap\\UI-Minimap-ZoomOutButton-Up', mmArrow: 'Interface\\Minimap\\MinimapArrow',
      chat: 'Interface\\ChatFrame\\UI-ChatIcon-Chat-Up', chatUp: 'Interface\\ChatFrame\\UI-ChatIcon-ScrollUp-Up',
      chatDown: 'Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up', chatEnd: 'Interface\\ChatFrame\\UI-ChatIcon-ScrollEnd-Up',
      microCharacter: 'Interface\\Buttons\\UI-MicroButtonCharacter-Up', microSpellbook: 'Interface\\Buttons\\UI-MicroButton-Spellbook-Up',
      microTalents: 'Interface\\Buttons\\UI-MicroButton-Talents-Up', microQuest: 'Interface\\Buttons\\UI-MicroButton-Quest-Up',
      microSocials: 'Interface\\Buttons\\UI-MicroButton-Socials-Up', microLFG: 'Interface\\Buttons\\UI-MicroButton-LFG-Up',
      microMainMenu: 'Interface\\Buttons\\UI-MicroButton-MainMenu-Up', microHelp: 'Interface\\Buttons\\UI-MicroButton-Help-Up',
    };
    for (const [k, p] of Object.entries(want)) { const key = this.key(p); if (key) t[k] = key; }
    return t;
  }
  // Forever's own wide loading screens (from the LoadingScreens table), as half-size picture keys.
  loadingScreens() {
    if (this.loading) return this.loading;
    this.loading = [];
    if (!this.open()) return this.loading;
    try {
      const t = require('./db2.js').read(this.casc.byId(LOADING_DB));
      const ids = [...new Set(t.records.map(r => r.values[4]).filter(id => id && this.casc.byFdid.has(id)))];
      // A calm, readable one first when it's there.
      ids.sort((a, b) => (b === 7950679) - (a === 7950679));
      this.loading = ids.map(id => 's' + id);
    } catch (e) {}
    return this.loading;
  }
  // The player's screenshots from every game version in this install (_forever_, _classic_era_...),
  // Forever's first, then newest first: [{ name: "flavor/file", file }].
  screenshots() {
    if (!this.root) return [];
    const out = [];
    let flavors = [];
    try { flavors = fs.readdirSync(this.root).filter(d => /^_\w+_$/.test(d)); } catch (e) {}
    for (const flavor of flavors) {
      const dir = path.join(this.root, flavor, 'Screenshots');
      try {
        for (const f of fs.readdirSync(dir)) {
          if (!/\.(jpe?g|png)$/i.test(f)) continue;
          out.push({ name: flavor.replace(/_/g, '') + '/' + f, file: path.join(dir, f), forever: flavor === '_forever_', at: fs.statSync(path.join(dir, f)).mtimeMs });
        }
      } catch (e) {}
    }
    return out.sort((a, b) => (b.forever - a.forever) || (b.at - a.at));
  }
  // The fake screen's background. Choices: "loading:<file id>" (Forever's loading-screen art),
  // "shot:<file name>" (one of your screenshots, cropped to its middle, away from your own UI), or
  // "plain". The pick is kept in settings.json (yours, not in git).
  backgrounds() {
    let n = 0;
    const out = this.classicLoadingScreens().map(x => ({ id: 'classic:' + x.id,
      label: x.name ? `Classic loading screen: ${x.name}` : `Classic loading screen ${++n}` }));
    out.push(...this.loadingScreens().map((k, i) => ({ id: 'loading:' + k.slice(1), label: `Forever loading screen ${i + 1}` })));
    for (const s of this.screenshots()) {
      const [flavor, file] = s.name.split('/');
      const m = /(\d\d)(\d\d)(\d\d)_(\d\d)(\d\d)/.exec(file);
      out.push({ id: 'shot:' + s.name, label: `Screenshot (${flavor}) ${m ? `${m[1]}/${m[2]}/${m[3]} ${m[4]}:${m[5]}` : file}` });
    }
    return out;
  }
  backgroundChoice() {
    let id = null;
    try { id = JSON.parse(fs.readFileSync(path.join(HOME, 'settings.json'), 'utf8')).background; } catch (e) {}
    const list = this.backgrounds();
    if (id === 'plain' || (id && list.some(b => b.id === id))) return id;
    return list.length ? list[0].id : 'plain';
  }
  setBackground(id) {
    const file = path.join(HOME, 'settings.json');
    let s = {};
    try { s = JSON.parse(fs.readFileSync(file, 'utf8')); } catch (e) {}
    s.background = id;
    fs.writeFileSync(file, JSON.stringify(s, null, 2));
  }
  // { url, tc } for the page; live = server URLs, else a data: URL put inside the page.
  background(live) {
    const id = this.backgroundChoice();
    if (!id || id === 'plain') return null;
    if (id.startsWith('classic:')) {
      const n = Number(id.slice(8)), key = 'c' + n, b = this.png(key);
      if (!b) return null;
      const wide = (this.classicLoadingScreens().find(x => x.id === n) || {}).wide;
      // Stored square: shown at the shape it was painted in (16:9 for the wide ones, else 4:3).
      return { id, w: wide ? 1920 : 1440, h: 1080, tc: [0, 1, 0, 1], url: live ? `/tex/${key}.png` : 'data:image/png;base64,' + b.toString('base64') };
    }
    if (id.startsWith('loading:')) {
      const key = 's' + id.slice(8), b = this.png(key);
      if (!b) return null;
      // The picture is letterboxed: keep the painted middle band.
      const size = GameArt.imageSize(b), tc = [0, 1, 0.16, 0.84];
      return { id, ...size, tc, url: live ? `/tex/${key}.png` : 'data:image/png;base64,' + b.toString('base64') };
    }
    const shot = this.screenshots().find(s => 'shot:' + s.name === id);
    if (!shot) return null;
    const buf = fs.readFileSync(shot.file), size = GameArt.imageSize(buf);
    // The middle of the shot: your own bars, chat, minimap and unit frames sit around the edges.
    const tc = [0.22, 0.78, 0.03, 0.72];
    return { id, ...size, tc, url: live ? '/bgshot/' + encodeURIComponent(shot.name) : `data:image/${/png$/i.test(shot.name) ? 'png' : 'jpeg'};base64,` + buf.toString('base64') };
  }
  // Width and height of a PNG or JPEG file's picture (read from its header).
  static imageSize(buf) {
    if (buf[0] === 0x89 && buf.toString('latin1', 1, 4) === 'PNG') return { w: buf.readUInt32BE(16), h: buf.readUInt32BE(20) };
    if (buf[0] === 0xff && buf[1] === 0xd8) {
      let p = 2;
      while (p + 9 < buf.length) {
        if (buf[p] !== 0xff) { p++; continue; }
        const m = buf[p + 1], len = buf.readUInt16BE(p + 2);
        if (m >= 0xc0 && m <= 0xcf && m !== 0xc4 && m !== 0xc8 && m !== 0xcc) return { w: buf.readUInt16BE(p + 7), h: buf.readUInt16BE(p + 5) };
        p += 2 + len;
      }
    }
    return { w: 1920, h: 1080 };
  }
  screenshotFile(name) { const s = this.screenshots().find(x => x.name === name); return s ? s.file : null; }
  // Every picture key the first screen needs: the game screen, window frames, template art,
  // the background, and whatever the given frames (already annotated) show.
  firstScreenKeys(frames) {
    const keys = new Set();
    const add = v => { if (!v) return; if (typeof v === 'string') keys.add(v); else if (v.key) keys.add(v.key); };
    for (const t of [this.templateArt(), this.screenArt(), this.frameArt()]) Object.values(t).forEach(add);
    const bg = this.backgroundChoice();
    if (bg && bg.startsWith('loading:')) keys.add('s' + bg.slice(8));
    for (const f of frames || []) { add(f.art); add(f.at); if (f.bd) { add(f.bd.edgeArt); add(f.bd.bgArt); } }
    return [...keys];
  }
  // Converts pictures into the cache a few at a time (the server stays responsive), reporting
  // progress as { done, total, label } through onStep; calls onDone at the end.
  warm(keys, onStep, onDone) {
    let i = 0;
    const step = () => {
      const t = Date.now();
      while (i < keys.length && Date.now() - t < 40) { this.png(keys[i]); i++; }
      onStep({ done: i, total: keys.length });
      if (i < keys.length) setImmediate(step); else onDone && onDone();
    };
    setImmediate(step);
  }
  // The newest screenshot in the install (for "use it as your background?").
  newestScreenshot() { const s = this.screenshots().filter(x => x.forever).sort((a, b) => b.at - a.at)[0] || this.screenshots()[0]; return s || null; }
  // For a page saved to a file: every image it needs as a data: URL, and the fonts.
  inline(scenes, extraKeys = []) {
    const keys = new Set(extraKeys);
    for (const s of scenes || []) for (const f of s.frames || []) {
      if (f.art) keys.add(f.art);
      if (f.at) keys.add(f.at.key);
      if (f.portraitArt) keys.add(f.portraitArt);
      if (f.portraitAt) keys.add(f.portraitAt.key);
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

#!/usr/bin/env node
// Addon Mockery Forever: runs a WoW addon in a fake game client (fengari Lua in node).
//
// Test run:  node addonmock.js <addon folder> <test folder> [--out preview.html] [--chat]
//            plays the scenario, prints problems, writes ui-preview.html (scenes to look at).
// Live:      node addonmock.js <addon folder> <test folder> --live [port]
//            keeps the fake game running and serves a page at http://127.0.0.1:<port>/ where you
//            click, type and run slash commands yourself; the real addon code answers.
// Code:      require('<app folder>/src/addonmock.js').run({ addon, test }) / .live({ addon, test, port })
//
// The test folder holds addonmock.json:
//   { "mocks": ["base.lua", "gear.lua"],   fake game files, run first (in order)
//     "scenario": "scenario.lua",          plays the session (default scenario.lua)
//     "live": "live.lua",                  live mode's start (log in, a few things to look at)
//     "liveEvents": [["Open bank", "BANKFRAME_OPENED"], ...],   buttons on the live page
//     "env": false,                        true: each addon file runs in ns.env (setfenv style)
//     "title": "WoWSims Gear Sync",        name on the page (default: the toc's Title)
//     "logo": "../images/logo.png" }       shown in window portraits
// Shared helpers (preview.lua) load after the mocks: Snap, ShownWindows, Problem, and the Live* calls.
const path = require('path'), fs = require('fs');

// Lua (fengari 0.1.5, MIT) comes with Addon Mockery Forever: src\node_modules (see src\package.json).
function loadFengari() {
  return require(path.join(__dirname, 'node_modules', 'fengari'));
}

// The Addons folder: addon folders linked (junctions) or copied in, like the game's Interface\AddOns.
// addons.json next to it says which test folder an addon uses ({ "MyAddon": "C:/path/to/MyAddon/test" }, see addons.example.json);
// an addon without one loads in the generic fake game.
// AddonMockeryForever\ holds what you use (Addon Mockery Forever.exe, Addons\, addons.json); this code is in AddonMockeryForever\src.
const HOME = path.join(__dirname, '..');
const ADDONS = path.join(HOME, 'Addons');
const GENERIC = path.join(__dirname, 'generic');
function addonTests() {
  try { return JSON.parse(fs.readFileSync(path.join(HOME, 'addons.json'), 'utf8')); } catch (e) { return {}; }
}
// "WowSimsGearSync" (a folder in Addons) or a path -> the folder.
function findAddon(nameOrPath) {
  if (fs.existsSync(path.join(nameOrPath, '.')) && fs.readdirSync(nameOrPath).some(f => /\.toc$/i.test(f))) return path.resolve(nameOrPath);
  const inAddons = path.join(ADDONS, nameOrPath);
  if (fs.existsSync(inAddons)) return inAddons;
  const known = listAddons().find(a => a.name.toLowerCase() === String(nameOrPath).toLowerCase());
  if (known) return known.dir;
  throw new Error(`no addon "${nameOrPath}" (not a folder with a .toc, and not in ${ADDONS})`);
}
// Every addon in the Addons folder: { name, dir, title, version, test, linked }.
function listAddons() {
  if (!fs.existsSync(ADDONS)) return [];
  const tests = addonTests();
  return fs.readdirSync(ADDONS).map(name => {
    const dir = path.join(ADDONS, name);
    let toc;
    try { toc = fs.readdirSync(dir).find(f => /\.toc$/i.test(f)); } catch (e) { return null; }
    if (!toc) return null;
    const text = fs.readFileSync(path.join(dir, toc), 'utf8');
    const meta = k => ((text.match(new RegExp('^## ' + k + ':\\s*(.+)$', 'm')) || [])[1] || '').trim();
    let linked = false;
    try { linked = fs.lstatSync(dir).isSymbolicLink() || fs.realpathSync(dir) !== dir; } catch (e) {}
    return { name, dir, title: meta('Title').replace(/\|c[0-9a-f]{8}|\|r/gi, '') || name, version: meta('Version') || '?', test: tests[name] || null, linked };
  }).filter(Boolean);
}

// Load the fake game and the addon(s). Returns what the run and live modes need.
// One addon: its test folder (from opts.test or addons.json), or the generic game. Several: the
// generic game, each addon with its own namespace, loaded in the order given.
let FONT_LUA = null;
function boot(opts) {
  const { lua, lauxlib, lualib, to_luastring } = loadFengari();
  const dirs = (opts.addons || [opts.addon]).map(findAddon);
  const single = dirs.length === 1;
  const testDir = single ? (opts.test || addonTests()[path.basename(dirs[0])] || GENERIC) : GENERIC;
  const config = Object.assign({ mocks: [], scenario: 'scenario.lua', env: false },
    JSON.parse(fs.readFileSync(path.join(testDir, 'addonmock.json'), 'utf8')), opts.config || {});
  const addons = dirs.map(dir => {
    const tocName = fs.readdirSync(dir).find(f => f.toLowerCase().endsWith('.toc'));
    if (!tocName) throw new Error('no .toc in ' + dir);
    const toc = fs.readFileSync(path.join(dir, tocName), 'utf8');
    const meta = k => ((toc.match(new RegExp('^## ' + k + ':\\s*(.+)$', 'm')) || [])[1] || '').trim();
    const name = (single && config.addon) || tocName.replace(/\.toc$/i, '');
    return { dir, toc, name, version: meta('Version') || '?', title: meta('Title').replace(/\|c[0-9a-f]{8}|\|r/gi, '') || name };
  });
  const version = single ? addons[0].version : addons.map(a => `${a.name} ${a.version}`).join(', ');
  const title = single ? (config.title || addons[0].title) : addons.map(a => a.title).join(' + ');

  const L = lauxlib.luaL_newstate(); lualib.luaL_openlibs(L);
  const exec = (code, name) => {
    const fail = () => { const msg = lua.lua_tojsstring(L, -1); lua.lua_pop(L, 1); throw new Error(msg); };
    if (lauxlib.luaL_loadbuffer(L, to_luastring(code), null, to_luastring('@' + name)) !== 0) fail();
    if (lua.lua_pcall(L, 0, 0, 0) !== 0) fail();
  };
  const setString = (name, value) => { lua.lua_pushstring(L, to_luastring(String(value))); lua.lua_setglobal(L, to_luastring(name)); };
  const getString = name => { lua.lua_getglobal(L, to_luastring(name)); const s = lua.lua_isstring(L, -1) ? lua.lua_tojsstring(L, -1) : ''; lua.lua_pop(L, 1); return s; };

  setString('TOC_VERSION', addons[0].version);
  setString('TOC_TITLE', addons[0].title);
  setString('ADDON_NAME', addons[0].name);
  exec(`LOADED_ADDONS = { ${addons.map(a => JSON.stringify(a.name)).join(', ')} }
ADDON_META = { ${addons.map(a => `[${JSON.stringify(a.name)}] = { Version = ${JSON.stringify(a.version)}, Title = ${JSON.stringify(a.title)} }`).join(', ')} }`, 'addons');
  // The generic game knows Forever's API from its docs (apidocs.js), when they've been downloaded.
  let apiBuild = null;
  if (config.learnMissing) {
    const idx = require('./apidocs.js').indexFile();
    if (idx) {
      try {
        exec(fs.readFileSync(idx, 'utf8'), 'forever-api.lua');
        exec('MOCK_API_BUILD = MOCK_API and MOCK_API.build or ""', 'build');
        apiBuild = getString('MOCK_API_BUILD') || null;
      } catch (e) { console.log('API docs not loaded: ' + e.message); }
    }
  }
  // The game fonts' real letter widths (from your install), so text measures and wraps like the
  // page draws it. Read once per run.
  if (opts.art !== false) {
    if (FONT_LUA === null) {
      try { FONT_LUA = new (require('./gameart.js').GameArt)(dirs).fontWidthsLua(); } catch (e) { FONT_LUA = 'MOCK_FONT_WIDTHS = nil'; }
    }
    exec(FONT_LUA, 'font-widths');
  }
  for (const m of config.mocks) exec(fs.readFileSync(path.join(testDir, m), 'utf8'), m);
  exec(fs.readFileSync(path.join(__dirname, 'preview.lua'), 'utf8'), 'preview.lua');

  const problems = [], files = [];
  for (const addon of addons) {
    // This addon's name and namespace: NS (and ns, ns.env for setfenv-style addons). Each addon
    // gets its own; the last one loaded stays as NS for scenarios (one addon = its own).
    setString('ADDON_NAME', addon.name);
    setString('TOC_VERSION', addon.version);
    setString('TOC_TITLE', addon.title);
    exec(single ? `NS = NS or {}; ns = NS; ns.env = ns.env or setmetatable({ ADDON = ADDON_NAME, ns = ns }, { __index = _G })`
      : `NS = {}; ns = NS; ns.env = setmetatable({ ADDON = ADDON_NAME, ns = ns }, { __index = _G }); ADDON_NS = ADDON_NS or {}; ADDON_NS[ADDON_NAME] = NS`, 'ns');
    // .lua files, and the Script files of .xml files (libraries run global), in toc order.
    const list = [];
    // An xml file: its <Script file="..."/> in order, and <Include file="..."/> xml files inside it.
    const addXml = (file, depth) => {
      if (depth > 8 || !fs.existsSync(path.join(addon.dir, file))) return;
      const xml = fs.readFileSync(path.join(addon.dir, file), 'utf8').replace(/<!--[\s\S]*?-->/g, '');
      for (const m of xml.matchAll(/<(Script|Include)\s+file="([^"]+)"/gi)) {
        const sub = path.posix.join(path.posix.dirname(file), m[2].replace(/\\/g, '/'));
        if (m[1].toLowerCase() === 'include') addXml(sub, depth + 1);
        else list.push({ file: sub, global: true });
      }
    };
    for (const line of addon.toc.split(/\r?\n/).map(s => s.trim()).filter(s => s && !s.startsWith('#'))) {
      const file = line.replace(/\\/g, '/');
      if (file.endsWith('.lua')) list.push({ file, global: false });
      else if (file.endsWith('.xml')) addXml(file, 0);
    }
    for (const { file, global } of list) {
      const label = single ? file : `${addon.name}/${file}`;
      files.push({ file: label, global });
      setString('__SRC', fs.readFileSync(path.join(addon.dir, file), 'utf8'));
      // An explicit nil env would leave the chunk with no globals at all, so plain files get none.
      const loader = global || !config.env ? `load(__SRC, "@${label}")` : `load(__SRC, "@${label}", "t", ns.env)`;
      // learnMissing: a missing game API gets stubbed and the file runs again (generic\missing.lua).
      const runIt = config.learnMissing ? `local ok, e = MockCall("${label}", fn, ADDON_NAME, NS); if not ok then error(e, 0) end` : `fn(ADDON_NAME, NS)`;
      try { exec(`local fn, err = ${loader}; if not fn then error(err, 0) end; ${runIt}`, label); }
      catch (e) { problems.push(label + ': ' + e.message); }
    }
  }
  let logo = null;
  if (config.logo) {
    const logoPath = path.resolve(testDir, config.logo);
    if (fs.existsSync(logoPath)) logo = `data:image/${/\.jpe?g$/i.test(logoPath) ? 'jpeg' : 'png'};base64,` + fs.readFileSync(logoPath).toString('base64');
  }
  const libs = files.filter(f => f.global).length;
  return { exec, setString, getString, config, files, libs, problems, title, version, logo, testDir, dirs, generic: testDir === GENERIC, apiBuild };
}

// The stand-ins, as { name, how: documented | unknown | nodocs, info }.
function missingLines(g) {
  try { g.exec('MISSING_LINES = MockMissingLines and MockMissingLines() or ""', 'missing'); } catch (e) { return []; }
  return g.getString('MISSING_LINES').split('\n').filter(Boolean).map(l => { const [name, how, info] = l.split('|'); return { name, how, info }; });
}

function page(data) {
  return fs.readFileSync(path.join(__dirname, 'preview-template.html'), 'utf8')
    .replace('/*DATA*/null', JSON.stringify(data).replace(/</g, '\\u003c'));
}

function run(opts) {
  const g = boot(opts);
  const problems = g.problems;
  try { g.exec(fs.readFileSync(path.join(g.testDir, g.config.scenario), 'utf8'), g.config.scenario); }
  catch (e) { problems.push('scenario: ' + e.message); }
  for (const p of g.getString('OUTPUT_PROBLEMS').split('\n')) if (p) problems.push(p);
  g.exec('MISSING_OUT = MockMissingText and MockMissingText() or ""', 'missing');
  const missing = g.getString('MISSING_OUT');
  g.exec('PREVIEW_OUT = PreviewJSON()', 'out');
  const out = JSON.parse(g.getString('PREVIEW_OUT') || '{"scenes":[],"problems":[]}');
  out.problems = problems.concat(out.problems || []);
  out.version = g.version; out.title = g.title; out.logo = g.logo;
  // The real game art from the player's own install, put inside the page (it's a file on their PC).
  if (opts.art !== false) {
    const art = new (require('./gameart.js').GameArt)(g.dirs);
    for (const s of out.scenes) art.annotate(s.frames);
    const tpl = art.templateArt(), screen = art.screenArt(), frame = art.frameArt();
    const frameKeys = Object.values(frame).map(v => typeof v === 'string' ? v : v.key);
    const inl = art.inline(out.scenes, [...Object.values(tpl), ...Object.values(screen), ...frameKeys]);
    if (Object.keys(inl.images).length || Object.keys(inl.fonts).length) out.art = { tpl, screen, frame, bg: art.background(false), real: art.available(), ...inl };
    console.log(art.describe());
  }

  console.log(`${g.title} ${g.version}: ${g.files.length - g.libs} files${g.libs ? ` (+${g.libs} library)` : ''}, ${out.scenes.length} scenes`);
  if (opts.chat) console.log(g.getString('OUTPUT_CHAT'));
  for (const p of out.problems) console.log('PROBLEM ' + p);
  if (missing) {
    const lines = missingLines(g);
    const unknown = lines.filter(m => m.how === 'unknown');
    const docs = lines.filter(m => m.how === 'documented').length, ui = lines.filter(m => m.how === 'ui').length;
    console.log(g.apiBuild
      ? `Stand-ins: ${lines.length} (Forever ${g.apiBuild}: ${docs} in the API docs, ${ui} from Blizzard's UI code, ${unknown.length} not in Forever)`
      : `Stand-ins: ${lines.length} (Forever's API docs aren't downloaded yet: node src/addonmock.js update-docs)`);
    for (const m of unknown) console.log(`NOT IN FOREVER'S API: ${m.name}${m.info ? ' (' + m.info + ')' : ''}`);
    out.missing = missing;
  }
  console.log(`problems: ${out.problems.length}`);
  // The generic fake game is shared, so its page goes next to the addon's name in the current folder.
  const outFile = opts.out || (!g.generic ? path.join(g.testDir, 'ui-preview.html') : path.resolve(`${g.dirs.map(d => path.basename(d)).join('+')}-preview.html`));
  if (out.scenes.length) {
    fs.writeFileSync(outFile, page(out));
    console.log('wrote ' + outFile);
  }
  return out;
}

// Live: one fake game kept running; the page sends what you do and gets the new screen back.
// Watches the addon's folder: a changed file reloads the addon (like /reload), so the page shows
// the new code within a couple of seconds. POST /reload does the same by hand.
function live(opts) {
  const http = require('http');
  let g, loadedAt = 0, reloads = 0, lastChange = '', pageStamp = Date.now(), restartSelf = () => {};
  const liveNotes = []; // shown in the page's Log
  const note = text => { liveNotes.push({ at: Date.now(), text }); if (liveNotes.length > 50) liveNotes.shift(); console.log(text); };
  const iconCache = new Map(), iconMissing = new Set();
  const ICONS = path.join(HOME, 'icons');
  const start = () => {
    g = boot(opts);
    if (g.config.live) {
      try { g.exec(fs.readFileSync(path.join(g.testDir, g.config.live), 'utf8'), g.config.live); }
      catch (e) { g.problems.push('live start: ' + e.message); }
    }
    loadedAt = Date.now();
    for (const p of g.problems) console.log('PROBLEM ' + p);
  };
  const reload = why => {
    try { start(); } catch (e) { console.log('reload failed: ' + e.message); return; }
    reloads++;
    lastChange = why || 'by hand';
    g.exec(`CHAT[#CHAT + 1] = "|cffffd100[Addon Mockery Forever]|r Reloaded (${String(lastChange).replace(/["\\]/g, '')})"`, 'note');
    console.log(`reloaded (${lastChange})`);
  };
  start();
  // Forever's API docs (generic game only): downloaded if missing, checked for updates every 6
  // hours, and right away when the installed game is a different build than the docs. A change
  // reloads the game with the new docs.
  const checkDocs = async () => {
    if (!g.generic) return;
    const ad = require('./apidocs.js');
    const st = ad.readState();
    const game = ad.gameBuild(g.dirs), docs = ad.docsVersion(st.build);
    const differs = !!(game && docs && game !== docs);
    if (differs) note(`Your Forever is ${game}, the API docs are ${docs}: looking for newer docs`);
    const due = !ad.indexFile() || !st.checkedAt || Date.now() - st.checkedAt > 6 * 3600e3 || differs;
    if (!due) { note(`API docs: Forever ${st.build}${game ? (differs ? '' : ', same as your game') : ''}`); return; }
    if (!ad.indexFile()) note('Downloading Forever\'s API docs (once, a few MB)...');
    try {
      const r = await ad.update({});
      note(`API docs: Forever ${r.build}, ${r.status}${r.changed ? ` (${r.changed} files)` : ''}${game ? (ad.docsVersion(r.build) === game ? ', same as your game' : `; your game is ${game}`) : ''}`);
      if (r.changed) reload('Forever API docs updated');
    } catch (e) { note('Could not check the API docs: ' + e.message); }
  };
  if (opts.docs !== false) setTimeout(() => checkDocs(), 500);
  // The real game art and fonts, read from the player's own install as the page asks for them.
  const art = new (require('./gameart.js').GameArt)(opts.art === false ? [] : g.dirs);
  if (opts.art === false) art.root = null;
  note(art.describe());
  const startedAt = Date.now();
  // Get the first screen's art ready before the page shows it: the game screen, frames, buttons,
  // fonts, the atlas list, the background and the open windows' textures. The page shows a
  // loading bar until it's done; the terminal says how far along it is.
  let warming = { done: 0, total: 0, ready: !art.available() };
  if (art.available()) {
    setImmediate(() => {
      let frames = [];
      try { g.exec('LIVE_OUT = LiveState()', 'state'); frames = art.annotate(JSON.parse(g.getString('LIVE_OUT') || '{"frames":[]}').frames); } catch (e) {}
      art.fonts(); art.classicLoadingScreens();
      const keys = art.firstScreenKeys(frames);
      const bg = art.backgroundChoice();
      if (bg && bg.startsWith('classic:')) keys.push('c' + bg.slice(8));
      warming = { done: 0, total: keys.length, ready: false };
      console.log(`Getting your game's art ready (${keys.length} pictures)...`);
      let shown = 0;
      art.warm(keys, p => {
        warming = { ...p, ready: false };
        if (p.done - shown >= 20) { shown = p.done; console.log(`  ${p.done} of ${p.total}`); }
      }, () => { warming = { done: keys.length, total: keys.length, ready: true }; console.log('Game art ready.'); });
    });
  }
  const state = () => {
    g.exec('LIVE_OUT = LiveState()', 'state');
    const s = JSON.parse(g.getString('LIVE_OUT') || '{"frames":[]}');
    g.exec('MISSING_OUT = MockMissingText and MockMissingText() or ""', 'missing');
    const missing = g.getString('MISSING_OUT');
    // Missing APIs aren't problems: the fake game stood in for them. The page lists them apart.
    s.problems = g.problems.concat(s.problems || []);
    s.missing = missing ? missingLines(g) : [];
    art.annotate(s.frames);
    s.notes = liveNotes; s.apiBuild = g.apiBuild;
    s.warming = warming;
    // A screenshot taken since the game started (and not the background yet): the page offers it.
    const shot = art.available() ? art.newestScreenshot() : null;
    s.newShot = shot && shot.at > startedAt && art.backgroundChoice() !== 'shot:' + shot.name ? { id: 'shot:' + shot.name, name: shot.name } : null;
    s.bgIsShot = String(art.backgroundChoice() || '').startsWith('shot:');
    s.reloads = reloads; s.loadedAt = loadedAt; s.lastChange = lastChange; s.pageStamp = pageStamp;
    return s;
  };
  const call = (fn, args) => {
    args.forEach((a, i) => g.setString('__A' + (i + 1), a == null ? '' : a));
    const list = args.map((_, i) => '__A' + (i + 1)).join(', ');
    try { g.exec(`${fn}(${list})`, fn); } catch (e) { g.problems.push(fn + ': ' + e.message); }
  };
  if (opts.watch !== false) {
    let timer = null;
    for (const dir of g.dirs) {
      try {
        // A linked addon (junction in Addons) is watched where it really is.
        fs.watch(fs.realpathSync(dir), { recursive: true }, (_, file) => {
          if (!file || !/\.(lua|xml|toc)$/i.test(file)) return;
          clearTimeout(timer);
          timer = setTimeout(() => reload(`${path.basename(dir)}/${String(file).replace(/\\/g, '/')} changed`), 300);
        });
      } catch (e) { console.log(`not watching ${dir}: ${e.message}`); }
    }
    // Addon Mockery Forever itself: a changed page makes open pages reload (pageStamp), a changed fake-game
    // Lua file (preview.lua, generic\, the test folder's mocks) restarts the game.
    let selfTimer = null;
    const watchSelf = (folder, label) => {
      try {
        fs.watch(folder, { recursive: true }, (_, file) => {
          if (!file || /node_modules|launcher/i.test(file)) return;
          const name = String(file).replace(/\\/g, '/');
          if (/\.html$/i.test(name)) { pageStamp = Date.now(); console.log(`page changed (${name}); open pages reload`); return; }
          if (!/\.(lua|json)$/i.test(name)) return;
          clearTimeout(selfTimer);
          selfTimer = setTimeout(() => reload(`${label}/${name} changed`), 300);
        });
      } catch (e) { console.log(`not watching ${folder}: ${e.message}`); }
    };
    watchSelf(__dirname, 'Addon Mockery Forever');
    if (g.testDir !== GENERIC) watchSelf(g.testDir, 'test');
  }
  const data = { live: true, title: g.title, version: g.version, logo: g.logo, events: g.config.liveEvents || [], pageStamp,
    art: { tpl: art.templateArt(), screen: art.screenArt(), frame: art.frameArt(), real: art.available(), fonts: Object.fromEntries(art.fonts().map(n => [n, `/font/${n}.ttf`])) } };
  // The background is read per page load, so picking another one shows on the next reload.
  data.mcp = { script: path.join(__dirname, 'mcp.js').replace(/\\/g, '/') };
  const pageData = () => ({ ...data, pageStamp, art: { ...data.art, bg: art.background(true), bgs: art.backgrounds(), bgId: art.backgroundChoice() } });
  const server = http.createServer((req, res) => {
    const send = (code, type, body) => { res.writeHead(code, { 'Content-Type': type, 'Cache-Control': 'no-store' }); res.end(body); };
    if (req.method === 'GET' && (req.url === '/' || req.url.startsWith('/?'))) return send(200, 'text/html; charset=utf-8', page(pageData()));
    // One of your Forever screenshots, as the fake screen's background (only files in that folder).
    const shot = req.method === 'GET' && /^\/bgshot\/([^/]+)$/.exec(req.url);
    if (shot) {
      const file = art.screenshotFile(decodeURIComponent(shot[1]));
      if (!file) return send(404, 'text/plain', 'no screenshot');
      res.writeHead(200, { 'Content-Type': /png$/i.test(file) ? 'image/png' : 'image/jpeg', 'Cache-Control': 'max-age=604800' });
      return res.end(fs.readFileSync(file));
    }
    if (req.method === 'GET' && req.url === '/state') return send(200, 'application/json', JSON.stringify(state()));
    if (req.method === 'GET' && req.url === '/text') {
      // What's on screen as text: windows, clickable [ids], text boxes, checkboxes; then chat and problems.
      g.exec('LIVE_TEXT = LiveText()', 'text');
      const s = state();
      const body = [g.title + ' ' + g.version + (reloads ? ` (reloaded ${reloads}x, last: ${lastChange})` : ''), '',
        g.getString('LIVE_TEXT') || '(no windows open)', '', 'Chat:', ...(s.chat || []).map(c => '  ' + String(c).replace(/\|c[0-9a-f]{8}|\|r|\|H[^|]*\|h|\|h|\|T[^|]*\|t/gi, '')),
        '', 'Problems: ' + ((s.problems || []).length ? '' : 'none'), ...(s.problems || []).map(p => '  ' + p),
        ...((s.missing || []).length ? ['', `Game APIs the fake game stood in for (${s.missing.length}):`, ...s.missing.map(m => `  ${m.name}${m.how === 'unknown' ? " (NOT in Forever's API)" : ''}${m.info ? ': ' + m.info : ''}`)] : []),
        ...((s.notes || []).length ? ['', 'Notes:', ...s.notes.slice(-8).map(n => '  ' + n.text)] : [])].join('\n');
      return send(200, 'text/plain; charset=utf-8', body);
    }
    // Icons through here: same origin, so the page may put them in a screenshot. Each one is
    // fetched from Wowhead's icon CDN once and kept in AddonMockeryForever\icons (then in memory), so they
    // load fast and work offline after that.
    // Real game art (from the player's install, converted and cached in AddonMockeryForever\gameart).
    const tex = req.method === 'GET' && /^\/tex\/([A-Za-z0-9_-]+)\.png$/.exec(req.url);
    if (tex) {
      const buf = art.png(tex[1]);
      if (!buf) return send(404, 'text/plain', 'no texture');
      res.writeHead(200, { 'Content-Type': 'image/png', 'Cache-Control': 'max-age=604800' }); return res.end(buf);
    }
    const font = req.method === 'GET' && /^\/font\/([a-z]+)\.ttf$/.exec(req.url);
    if (font) {
      const buf = art.font(font[1]);
      if (!buf) return send(404, 'text/plain', 'no font');
      res.writeHead(200, { 'Content-Type': 'font/ttf', 'Cache-Control': 'max-age=604800' }); return res.end(buf);
    }
    const icon = req.method === 'GET' && /^\/icon\/([a-z0-9_]+)\.jpg$/i.exec(req.url);
    if (icon) {
      const name = icon[1].toLowerCase();
      const file = path.join(ICONS, name + '.jpg');
      const serve = buf => { res.writeHead(200, { 'Content-Type': 'image/jpeg', 'Cache-Control': 'max-age=604800' }); res.end(buf); };
      if (iconCache.has(name)) return serve(iconCache.get(name));
      // The player's own install first (works offline, always this game version's icon).
      const own = art.key('Interface\\Icons\\' + name), ownPng = own && art.png(own);
      if (ownPng) { iconCache.set(name, ownPng); res.writeHead(200, { 'Content-Type': 'image/png', 'Cache-Control': 'max-age=604800' }); return res.end(ownPng); }
      if (fs.existsSync(file)) { const buf = fs.readFileSync(file); iconCache.set(name, buf); return serve(buf); }
      if (iconMissing.has(name)) return send(404, 'text/plain', 'no icon');
      fetch(`https://wow.zamimg.com/images/wow/icons/large/${name}.jpg`)
        .then(r => { if (!r.ok) throw new Error(r.status); return r.arrayBuffer(); })
        .then(b => {
          const buf = Buffer.from(b);
          iconCache.set(name, buf);
          try { fs.mkdirSync(ICONS, { recursive: true }); fs.writeFileSync(file, buf); } catch (e) {}
          serve(buf);
        })
        .catch(() => { iconMissing.add(name); send(404, 'text/plain', 'no icon'); });
      return;
    }
    if (req.method !== 'POST') return send(404, 'text/plain', 'not found');
    let body = '';
    const limit = req.url === '/shot' ? 40e6 : 1e5;
    req.on('data', c => { body += c; if (body.length > limit) req.destroy(); });
    req.on('end', () => {
      let a = {};
      try { a = JSON.parse(body || '{}'); } catch (e) {}
      // A screenshot from the page: saved as AddonMockeryForever\screenshots\<addon>-<date>-<time>.png.
      if (req.url === '/shot') {
        const m = /^data:image\/png;base64,(.+)$/.exec(a.png || '');
        if (!m) return send(400, 'application/json', JSON.stringify({ error: 'no png' }));
        const dir = path.join(HOME, 'screenshots');
        fs.mkdirSync(dir, { recursive: true });
        const d = new Date(), pad = n => String(n).padStart(2, '0');
        const stamp = `${d.getFullYear()}${pad(d.getMonth() + 1)}${pad(d.getDate())}-${pad(d.getHours())}${pad(d.getMinutes())}${pad(d.getSeconds())}`;
        const file = path.join(dir, `${g.dirs.map(x => path.basename(x)).join('+')}-${stamp}.png`);
        fs.writeFileSync(file, Buffer.from(m[1], 'base64'));
        console.log('screenshot: ' + file);
        return send(200, 'application/json', JSON.stringify({ file }));
      }
      // Pick the fake screen's background (see gameart.js backgrounds()); open pages reload.
      if (req.url === '/bg') {
        if (a.id !== 'plain' && !art.backgrounds().some(b => b.id === a.id)) return send(400, 'application/json', '{"error":"unknown background"}');
        art.setBackground(a.id); pageStamp = Date.now();
        return send(200, 'application/json', JSON.stringify({ ok: true, pageStamp }));
      }
      if (req.url === '/click') call('LiveClick', [a.id, a.button || 'LeftButton']);
      else if (req.url === '/type') call('LiveType', [a.id, a.text || '', a.enter ? '1' : '']);
      else if (req.url === '/cmd') call('LiveCommand', [a.line || '']);
      else if (req.url === '/escape') call('LiveEscape', []);
      else if (req.url === '/move') call('LiveMove', [a.id, Math.round(a.dx || 0), Math.round(a.dy || 0)]);
      else if (req.url === '/event') call('LiveEvent', [a.name || '']);
      else if (req.url === '/tick') call('LiveEvent', ['']);
      else if (req.url === '/reload') reload(a.why || 'by hand');
      else if (req.url === '/restart') { send(200, 'application/json', '{"restarting":true}'); return setTimeout(() => restartSelf(), 100); }
      else return send(404, 'text/plain', 'not found');
      send(200, 'application/json', JSON.stringify(state()));
    });
  });
  // The port: the one asked for, or (it's taken, and --strict-port isn't on) the next free one, up
  // to 20 further. The line "is running: <url>" says which; the launcher reads it.
  const first = opts.port || 8766;
  let port = first;
  const tryListen = () => server.listen(port, '127.0.0.1');
  server.on('error', e => {
    if (e.code === 'EADDRINUSE' && !opts.strictPort && port < first + 20) {
      console.log(`port ${port} is taken, trying ${port + 1}`);
      port++;
      return setTimeout(tryListen, 50);
    }
    console.log(e.code === 'EADDRINUSE' ? `port ${port} is in use (another live game running?)` : e.message);
    process.exit(1);
  });
  server.on('listening', () => {
    const url = `http://127.0.0.1:${port}/`;
    console.log(`${g.title} ${g.version} is running: ${url}  (Ctrl+C stops it)`);
    if (opts.open) openPage(url);
  });
  tryListen();

  // Always let go of the port: Ctrl+C, being stopped, the window closing, or the launcher that
  // started us going away (--parent).
  let closing = false;
  const shutdown = (why, code = 0) => {
    if (closing) return;
    closing = true;
    console.log(`stopping (${why}), freeing port ${port}`);
    server.close();
    if (server.closeAllConnections) server.closeAllConnections();
    setTimeout(() => process.exit(code), 300).unref();
  };
  // Restart Addon Mockery Forever (the page's button): exit code 75 means "start me again". Addon Mockery Forever.exe and
  // the MCP server (both pass --parent) do that. Run by hand, it starts its own replacement on the
  // same port once the port is free (without opening another browser tab).
  restartSelf = () => {
    if (closing) return;
    if (opts.parent) return shutdown('restart', 75);
    closing = true;
    console.log('restarting');
    server.close(() => {
      // its own process (detached), so it lives on after this one exits; its output goes to
      // AddonMockeryForever\addonmock-live.log
      const { spawn } = require('child_process');
      const args = process.argv.slice(1).filter(a => a !== '--open');
      const logFile = path.join(HOME, 'addonmock-live.log');
      const out = fs.openSync(logFile, 'a');
      const child = spawn(process.execPath, args, { detached: true, stdio: ['ignore', out, out], windowsHide: true });
      child.unref();
      console.log(`restarted as process ${child.pid} (its output: ${logFile})`);
      setTimeout(() => process.exit(0), 200);
    });
    if (server.closeAllConnections) server.closeAllConnections();
  };
  for (const sig of ['SIGINT', 'SIGTERM', 'SIGBREAK', 'SIGHUP']) { try { process.on(sig, () => shutdown(sig)); } catch (e) {} }
  if (opts.parent) {
    setInterval(() => {
      try { process.kill(opts.parent, 0); } catch (e) { shutdown('the launcher closed'); }
    }, 1000).unref();
  }
  server.stop = shutdown;
  return server;
}

// The page in the default browser.
function openPage(url) {
  const { spawn } = require('child_process');
  if (process.platform === 'win32') spawn('cmd', ['/c', 'start', '', url], { detached: true, stdio: 'ignore' }).unref();
  else spawn(process.platform === 'darwin' ? 'open' : 'xdg-open', [url], { detached: true, stdio: 'ignore' }).unref();
}

// Put an addon in the Addons folder: a link (directory junction) to where it is, or a copy.
// The original is never moved.
function linkAddon(from, copy) {
  const src = path.resolve(from);
  if (!fs.existsSync(src) || !fs.readdirSync(src).some(f => /\.toc$/i.test(f))) throw new Error(`${src} isn't an addon folder (no .toc)`);
  fs.mkdirSync(ADDONS, { recursive: true });
  const dest = path.join(ADDONS, path.basename(src));
  if (fs.existsSync(dest)) throw new Error(`${path.basename(src)} is already in ${ADDONS}`);
  if (copy) fs.cpSync(src, dest, { recursive: true, filter: s => !/[\\/]\.git([\\/]|$)/.test(s) });
  else fs.symlinkSync(src, dest, 'junction');
  return dest;
}

module.exports = { run, live, boot, listAddons, linkAddon, findAddon, ADDONS };

// Command line:
//   addonmock list                          the addons in the Addons folder
//   addonmock link <addon folder> [--copy]  put one in the Addons folder (a link; --copy copies it)
//   addonmock <addon...> [--test folder] [flags]
//     addons by name (in Addons) or path; several load together in the generic fake game.
//     The old form "<addon folder> <test folder>" still works.
//   --test <folder>  the addon's test folder (default: addons.json, else the generic fake game)
//   --out <file>     where the preview page goes (test run)
//   --chat           print the chat after the run
//   --live [port]    run live instead (port defaults to 8766)
//   --open           live: open the page in the browser
//   --no-watch       live: don't reload when the addon's files change
//   --parent <pid>   live: stop (and free the port) when that process is gone (the launcher passes its own)
//   --strict-port    live: fail if the port is taken instead of using the next free one
//   --no-art         don't use the game's own art and fonts from your install (plain look)
function parseArgs(argv) {
  const opts = { folders: [], chat: false, live: false, port: 8766, out: undefined, watch: true, open: false, copy: false };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--out') { opts.out = argv[++i]; if (!opts.out) throw new Error('--out needs a file name'); }
    else if (a === '--test') { opts.test = argv[++i]; if (!opts.test) throw new Error('--test needs a folder'); }
    else if (a === '--chat') opts.chat = true;
    else if (a === '--no-watch') opts.watch = false;
    else if (a === '--no-art') opts.art = false;
    else if (a === '--open') opts.open = true;
    else if (a === '--copy') opts.copy = true;
    else if (a === '--live') { opts.live = true; if (/^\d+$/.test(argv[i + 1] || '')) opts.port = Number(argv[++i]); }
    else if (a === '--parent') { opts.parent = Number(argv[++i]); if (!opts.parent) throw new Error('--parent needs a process id'); }
    else if (a === '--strict-port') opts.strictPort = true;
    else if (a === '--help' || a === '-h') opts.help = true;
    else if (a.startsWith('--')) throw new Error('unknown option ' + a);
    else opts.folders.push(a);
  }
  // "<addon> <test folder>": a second folder with addonmock.json and no .toc is a test folder.
  if (!opts.test && opts.folders.length === 2) {
    const second = opts.folders[1];
    try {
      if (fs.existsSync(path.join(second, 'addonmock.json')) && !fs.readdirSync(second).some(f => /\.toc$/i.test(f))) opts.test = opts.folders.pop();
    } catch (e) {}
  }
  return opts;
}

module.exports.parseArgs = parseArgs;

if (require.main === module) {
  const usage = [
    'usage: addonmock list',
    '       addonmock link <addon folder> [--copy]',
    '       addonmock <addon...> [--test folder] [--out page.html] [--chat] [--live [port]] [--open] [--no-watch] [--no-art]',
    '  addons by name (from the Addons folder) or by path; without a test folder the generic fake game loads',
    '  them from their .toc and lists the game APIs they were missing'].join('\n');
  let opts;
  try { opts = parseArgs(process.argv.slice(2)); } catch (e) { console.log(e.message + '\n' + usage); process.exit(2); }
  const [first, ...rest] = opts.folders;
  if (opts.help) { console.log(usage); process.exit(0); }
  if (first === 'list') {
    const list = listAddons();
    if (!list.length) console.log(`No addons in ${ADDONS} yet. Add one: addonmock link <addon folder>`);
    for (const a of list) console.log(`${a.name.padEnd(24)} ${a.title} ${a.version}${a.linked ? '  (linked)' : '  (copy)'}${a.test ? '  test: ' + a.test : '  generic'}`);
    process.exit(0);
  }
  if (first === 'update-docs') {
    // Forever's API docs: fetch what changed (or everything with --force via apidocs.js).
    const ad = require('./apidocs.js');
    ad.update({ force: process.argv.includes('--force'), log: m => process.stdout.write('\r' + m + '   ') })
      .then(r => console.log(`\nForever API docs: ${r.status} (${r.build})${r.changed ? `, ${r.changed} files` : ''}. Your game: ${ad.gameBuild(listAddons().map(a => a.dir)) || 'not found'}`))
      .catch(e => { console.log('\nCould not update the API docs: ' + e.message); process.exitCode = 1; });
    return;
  }
  if (first === 'link') {
    try { for (const f of rest) console.log('added ' + linkAddon(f, opts.copy)); } catch (e) { console.log(e.message); process.exit(1); }
    process.exit(0);
  }
  if (!first) { console.log(usage); process.exit(2); }
  let where;
  try { where = { addons: opts.folders.map(findAddon), test: opts.test && path.resolve(opts.test) }; }
  catch (e) { console.log(e.message); process.exit(2); }
  if (opts.live) live({ ...where, port: opts.port, watch: opts.watch, open: opts.open, parent: opts.parent, strictPort: opts.strictPort, art: opts.art });
  else {
    const result = run({ ...where, out: opts.out && path.resolve(opts.out), chat: opts.chat || !!process.env.SHOW_CHAT, art: opts.art });
    process.exitCode = result.problems.length ? 1 : 0;
  }
}

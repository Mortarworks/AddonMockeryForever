#!/usr/bin/env node
// Addon Mockery Forever: the third-party check. Runs other people's addons (the ones in
// third-party.json that you have installed) in the generic fake game, with the addons its "with"
// names (plug-ins, a data addon), opens the windows each one lists, and compares the problems with
// what's known. A fake-game change that breaks one of them shows up as "worse"; one that fixes
// something as "better" (lower its "known" number then).
//
//   node src/third-party.js            every installed one
//   node src/third-party.js Bagnon     just these
//   node src/third-party.js --slow     also the slow ones (BetterBags takes minutes)
const fs = require('fs');
const path = require('path');
const os = require('os');
const { execFile } = require('child_process');

const args = process.argv.slice(2);
const slow = args.includes('--slow');
const only = args.filter(a => !a.startsWith('--')).map(a => a.toLowerCase());
const list = JSON.parse(fs.readFileSync(path.join(__dirname, 'third-party.json'), 'utf8')).addons;
// Found in the app's Addons folder or your WoW Forever AddOns folder.
const installed = require('./addonmock.js').allAddons();
const dirOf = name => (installed.find(x => x.name.toLowerCase() === name.toLowerCase()) || {}).dir;
const out = fs.mkdtempSync(path.join(os.tmpdir(), 'amf-third-party-'));

const todo = list.filter(a => only.length ? only.includes(a.name.toLowerCase()) : (slow || !a.slow));
function one(a) {
  return new Promise(resolve => {
    const dir = dirOf(a.name);
    if (!dir) return resolve({ a, skip: 'not installed' });
    // "with": other installed addons loaded together with it (plug-ins, or a data addon it reads)
    const extra = (a.with || []).map(dirOf);
    if (extra.some(d => !d)) return resolve({ a, skip: 'not installed: ' + (a.with || []).filter(n => !dirOf(n)).join(', ') });
    const cli = [path.join(__dirname, 'addonmock.js'), dir, ...extra, '--out', path.join(out, a.name + '.html')];
    for (const c of a.run || []) cli.push('--run', c);
    execFile(process.execPath, [...(a.node || []), ...cli], { timeout: (a.slow ? 15 : 4) * 60000, maxBuffer: 64 << 20 }, (err, stdout) => {
      const m = /problems: (\d+)/.exec(stdout || '');
      if (!m) return resolve({ a, fail: (err && err.message) || 'no result' });
      const lines = (stdout.split(/\r?\n/).filter(l => /^(PROBLEM|NOT IN)/.test(l)));
      resolve({ a, n: Number(m[1]), lines });
    });
  });
}

(async () => {
  const results = [];
  const queue = todo.slice();
  const workers = Array.from({ length: Math.min(3, queue.length) }, async () => {
    while (queue.length) {
      const r = await one(queue.shift());
      results.push(r);
      const a = r.a, known = a.known || 0;
      let line;
      if (r.skip) line = `skip   ${a.name}: ${r.skip}`;
      else if (r.fail) line = `FAIL   ${a.name}: ${r.fail}`;
      else if (r.n > known) line = `WORSE  ${a.name}: ${r.n} problems (known ${known})`;
      else if (r.n < known) line = `better ${a.name}: ${r.n} problems (known ${known})`;
      else line = `ok     ${a.name}: ${r.n} problems`;
      console.log(line + (a.run && a.run.length ? `  [ran ${a.run.join(', ')}]` : ''));
      if ((r.fail || r.n > known) && r.lines) for (const l of r.lines.slice(0, 12)) console.log('       ' + l.trim());
    }
  });
  await Promise.all(workers);
  const bad = results.filter(r => r.fail || r.n > (r.a.known || 0)).length;
  console.log(`\n${results.filter(r => !r.skip).length} checked, ${bad} worse or failed. Pages: ${out}`);
  process.exitCode = bad ? 1 : 0;
})();

// Addon Mockery Forever: what Forever's client loads from a .toc file line, used for addons and for
// Blizzard's own tocs (apidocs.js). Forever's game type is "camelot", and its tocs show it counts
// as "mainline" too (Blizzard_AuctionHouseUI.toc: "AllowLoadGameType: mainline, cata, mists"),
// but not "classic" or "standard" ("[Game]\Blizzard_Wardrobe.lua [AllowLoadGameType camelot, standard]").
// Path tokens: [Family] is the Mainline folder, [Game] the Camelot one.
'use strict';

const GAME_TYPES = ['camelot', 'mainline'];
const list = s => s.toLowerCase().split(/[\s,]+/).filter(Boolean);

// One file line -> { file, load } (file with directives removed and tokens filled in, or null).
function tocLine(line) {
  let s = String(line).trim();
  if (!s || s.startsWith('#')) return { file: null, load: false };
  s = s.replace(/\[Family\]/gi, 'Mainline').replace(/\[Game\]/gi, 'Camelot');
  let load = true;
  for (const m of s.matchAll(/\[\s*(\w+)\s*([^\]]*)\]/g)) {
    const key = m[1].toLowerCase(), vals = list(m[2]);
    if (key === 'allowloadgametype' && !vals.some(v => GAME_TYPES.includes(v))) load = false;
    if (key === 'excludeloadgametype' && vals.some(v => GAME_TYPES.includes(v))) load = false;
    if (key === 'allowload' && vals.length && !vals.some(v => v === 'game' || v === 'both')) load = false;
  }
  const file = s.replace(/\s*\[[^\]]*\]/g, '').trim().replace(/\\/g, '/');
  return { file: file || null, load };
}

// The toc's own "## AllowLoadGameType:" / "## ExcludeLoadGameType:" lines: does Forever load it at all?
function tocLoads(text) {
  let ok = true;
  for (const raw of String(text).split(/\r?\n/)) {
    const m = /^##\s*(AllowLoadGameType|ExcludeLoadGameType)\s*:\s*(.*)$/i.exec(raw.trim());
    if (!m) continue;
    const vals = list(m[2].replace(/\[[^\]]*\]/g, ''));
    if (m[1].toLowerCase() === 'allowloadgametype' && !vals.some(v => GAME_TYPES.includes(v))) ok = false;
    if (m[1].toLowerCase() === 'excludeloadgametype' && vals.some(v => GAME_TYPES.includes(v))) ok = false;
  }
  return ok;
}

module.exports = { GAME_TYPES, tocLine, tocLoads };

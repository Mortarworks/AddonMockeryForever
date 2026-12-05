// Addon Mockery Forever: an addon's .xml files, the way the game reads them. A small XML parser
// (elements, attributes, text, CDATA, entities) and a converter to a Lua table literal, which
// generic\xml.lua turns into frames, textures, font strings, fonts and templates.
'use strict';

const ENT = { lt: '<', gt: '>', amp: '&', quot: '"', apos: "'" };
const decode = s => s.replace(/&(#x[0-9a-f]+|#\d+|\w+);/gi, (m, e) => {
  if (e[0] === '#') return String.fromCodePoint(e[1].toLowerCase() === 'x' ? parseInt(e.slice(2), 16) : parseInt(e.slice(1), 10));
  return ENT[e] !== undefined ? ENT[e] : m;
});

// { t: tag, a: {attrs}, c: [children], x: text, line } ; the root is the <Ui> element (or a fake one).
function parseXml(text) {
  text = text.replace(/^﻿/, '');
  const root = { t: '#root', a: {}, c: [], x: '' };
  const stack = [root];
  const re = /<!--[\s\S]*?-->|<\?[\s\S]*?\?>|<!\[CDATA\[([\s\S]*?)\]\]>|<!DOCTYPE[^>]*>|<\/\s*([\w:.-]+)\s*>|<([\w:.-]+)((?:\s+[\w:.-]+\s*=\s*(?:"[^"]*"|'[^']*'))*)\s*(\/?)>|([^<]+)|</g;
  let m, line = 1, last = 0;
  while ((m = re.exec(text))) {
    for (let i = last; i < m.index; i++) if (text.charCodeAt(i) === 10) line++;
    last = m.index;
    const top = stack[stack.length - 1];
    if (m[1] !== undefined) top.x += m[1];
    else if (m[2]) { if (stack.length > 1) stack.pop(); }
    else if (m[3]) {
      const node = { t: m[3].replace(/^\w+:/, ''), a: {}, c: [], x: '', line };
      for (const am of m[4].matchAll(/([\w:.-]+)\s*=\s*(?:"([^"]*)"|'([^']*)')/g)) node.a[am[1]] = decode(am[2] !== undefined ? am[2] : am[3]);
      top.c.push(node);
      if (!m[5]) stack.push(node);
    } else if (m[6] !== undefined) top.x += decode(m[6]);
    else if (m[0] === '<') top.x += '<'; // a stray "<" in a script body (the game lets it pass)
  }
  const ui = root.c.find(n => n.t === 'Ui');
  return ui || root;
}

const luaStr = s => '"' + String(s).replace(/[\\"\x00-\x1f]/g, ch => ch === '\\' ? '\\\\' : ch === '"' ? '\\"' : '\\' + ch.charCodeAt(0)) + '"';
function toLua(n) {
  const a = Object.entries(n.a || {}).map(([k, v]) => `[${luaStr(k)}]=${luaStr(v)}`).join(',');
  const x = n.x && n.x.trim() ? `,x=${luaStr(n.x)}` : '';
  return `{t=${luaStr(n.t)},a={${a}},c={${(n.c || []).map(toLua).join(',')}}${x},line=${n.line || 0}}`;
}

module.exports = { parseXml, toLua };

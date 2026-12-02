/* Checks appstore/metadata.md against App Store Connect's character limits.
   Run: node appstore/check-metadata.mjs */
import { readFileSync } from 'node:fs';

const md = readFileSync(new URL('metadata.md', import.meta.url), 'utf8');
const field = (name) => {
  const m = md.match(new RegExp(`<!-- field:${name} -->\\n([\\s\\S]*?)\\n<!-- /field -->`));
  if (!m) throw new Error(`metadata.md has no ${name} field`);
  return m[1];
};
const cell = (label) => {
  const m = md.match(new RegExp(`^\\| ${label} \\(\\d+\\) \\| (.+?) \\|$`, 'm'));
  if (!m) throw new Error(`metadata.md has no ${label} row`);
  return m[1];
};

const checks = [
  ['Name', cell('Name'), 30],
  ['Subtitle', cell('Subtitle'), 30],
  ['Promotional text', field('promo'), 170],
  ['Description', field('description'), 4000],
  ['Keywords', field('keywords'), 100],
];

let failed = false;
for (const [label, text, limit] of checks) {
  const n = [...text].length;
  const ok = n <= limit;
  failed ||= !ok;
  console.log(`${ok ? 'ok  ' : 'OVER'} ${label}: ${n}/${limit}`);
}
const keywords = field('keywords');
if (/\s/.test(keywords)) { failed = true; console.log('Keywords contain spaces'); }
const words = keywords.split(',');
if (new Set(words).size !== words.length) { failed = true; console.log('Keywords repeat'); }
process.exit(failed ? 1 : 0);

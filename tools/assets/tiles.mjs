// Renders the tile textures from the SVG artwork of the web version:
//   node tiles.mjs <path to ronin-mahjong> <output folder>
// Every face comes in ivory and black, plain and with the golden dora gloss.
import { createRequire } from 'node:module';
import { mkdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';

const [web, out] = process.argv.slice(2);
const { chromium } = createRequire(import.meta.url)('playwright');
const W = 240;
const H = 320;
const suits = ['Man', 'Pin', 'Sou'].flatMap((s) => [...Array.from({ length: 9 }, (_, i) => `${s}${i + 1}`), `${s}5-Dora`]);
const FACES = [...suits, 'Ton', 'Nan', 'Shaa', 'Pei', 'Haku', 'Hatsu', 'Chun'];
const svg = (style, name) => `data:image/svg+xml;base64,${readFileSync(join(web, 'src/assets/tiles', style, `${name}.svg`)).toString('base64')}`;

function gloss(black) {
  const gold = black ? '255,190,70' : '255,176,20';
  return `<div class="gloss" style="background:linear-gradient(135deg, rgba(255,255,255,${black ? 0.38 : 0.85}) 0%, rgba(255,255,255,${black ? 0.14 : 0.35}) 34%, transparent 34.5%), linear-gradient(135deg, rgba(${gold},.16), rgba(${gold},.58)); box-shadow: inset 7px 7px 7px rgba(255,255,255,${black ? 0.6 : 0.95}), inset -10px -10px 12px rgba(${black ? gold : '176,104,0'},.65)"></div>`;
}
const face = (style, name, dora) =>
  `<img class="full" src="${svg(style, 'Front')}">${dora ? gloss(style === 'black') : ''}<img class="art" src="${svg(style, name)}">`;

const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: W, height: H } });
const css = `<style>*{margin:0}body{width:${W}px;height:${H}px;position:relative;overflow:hidden;background:transparent}
.full{position:absolute;inset:0;width:100%;height:100%}.art{position:absolute;left:10%;top:10%;width:80%;height:80%}
.gloss{position:absolute;inset:0;border-radius:31px}</style>`;
async function shot(name, html, w = W, h = H) {
  await page.setViewportSize({ width: w, height: h });
  await page.setContent(css.replace(`${W}px;height:${H}px`, `${w}px;height:${h}px`) + html);
  await page.screenshot({ path: join(out, `${name}.png`), omitBackground: true });
}
mkdirSync(out, { recursive: true });
for (const [style, tag] of [['regular', 'ivory'], ['black', 'black']])
  for (const name of FACES)
    for (const dora of [false, true]) await shot(`tile_${tag}_${name.toLowerCase().replace('-dora', 'r')}${dora ? '_gold' : ''}`, face(style, name, dora));
// Hidden tiles of both sets show the same back: rose with a cherry blossom.
const petals = (r) => [0, 72, 144, 216, 288].map((a) => `<path d="M0 0C${-r * 0.35} ${-r * 0.12} ${-r * 0.6} ${-r * 0.55} ${-r * 0.4} ${-r * 0.88}C${-r * 0.3} ${-r} ${-r * 0.1} ${-r} 0 ${-r * 0.86}C${r * 0.1} ${-r} ${r * 0.3} ${-r} ${r * 0.4} ${-r * 0.88}C${r * 0.6} ${-r * 0.55} ${r * 0.35} ${-r * 0.12} 0 0Z" transform="rotate(${a})"/>`).join('');
await shot('tile_back', `<svg class="full" viewBox="0 0 240 320"><defs><linearGradient id="b" x1="0" y1="0" x2=".5" y2="1"><stop offset="0" stop-color="#ff7fa9"/><stop offset=".5" stop-color="#ee4a80"/><stop offset="1" stop-color="#cf2f68"/></linearGradient></defs>
  <rect width="240" height="320" rx="31" fill="url(#b)"/><rect x="17" y="17" width="206" height="286" rx="20" fill="none" stroke="#ffd0df" stroke-opacity=".75" stroke-width="5"/>
  <g fill="#ffe3ec"><g transform="translate(120 160)" opacity=".92">${petals(62)}<circle r="8" fill="#ee4a80"/></g>${[[54, 58], [186, 58], [54, 262], [186, 262]].map(([x, y]) => `<g transform="translate(${x} ${y})" opacity=".6">${petals(20)}</g>`).join('')}</g></svg>`);

// Edges of a lying tile, seen from the side: the body on top, the coloured back underneath.
const edge = (body, shade) =>
  `<div style="position:absolute;inset:0;background:linear-gradient(${body} 0 58%, ${shade} 60%, #e0447a 62%, #b52a5e 100%)"></div>
   <div style="position:absolute;inset:0;background:linear-gradient(90deg, rgba(0,0,0,.16), transparent 7% 93%, rgba(0,0,0,.16))"></div>`;
for (const [tag, body, shade] of [['ivory', '#f0e6d2', '#cfc0a2'], ['black', '#3d3d42', '#26262a']]) await shot(`tile_edge_${tag}`, edge(body, shade), 128, 96);
await shot('tile_shadow', `<div style="position:absolute;left:32px;top:32px;right:32px;bottom:32px;border-radius:22px;background:rgba(70,18,40,.62);filter:blur(13px)"></div>`, 184, 224);
await browser.close();
console.log(`${FACES.length * 4 + 4} textures in ${out}`);

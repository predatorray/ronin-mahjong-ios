// Draws the home page scenery, the petals, the wordmarks and the app icon:
//   node art.mjs <ronin-mahjong> <fonts: a folder with @fontsource packages in node_modules> <Resources> <AppIcon.appiconset>
// The scenery is white and translucent, so that the app can tint it with the colours of the character.
import { createRequire } from 'node:module';
import { mkdirSync, readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';

const [web, fonts, res, iconset, only = ''] = process.argv.slice(2);
const { chromium } = createRequire(import.meta.url)('playwright');
const out = join(res, 'Art');
mkdirSync(out, { recursive: true });
mkdirSync(iconset, { recursive: true });

let seed = 7;
const rnd = (a = 0, b = 1) => {
  seed = (seed * 1664525 + 1013904223) >>> 0;
  return a + (seed / 2 ** 32) * (b - a);
};
const P = (r, deg) => [r * Math.cos((deg * Math.PI) / 180), r * Math.sin((deg * Math.PI) / 180)].map((v) => +v.toFixed(2)).join(' ');
const data = (mime, file) => `data:${mime};base64,${readFileSync(file).toString('base64')}`;

// --- cherry blossoms ---------------------------------------------------------------------------
/** One petal pointing up from the origin, with the notch of a cherry petal. */
const petal = (l, w) =>
  `M0 0 C ${-w * 0.35} ${-l * 0.12}, ${-w * 0.62} ${-l * 0.55}, ${-w * 0.4} ${-l * 0.88} C ${-w * 0.3} ${-l * 1.02}, ${-w * 0.1} ${-l}, 0 ${-l * 0.86} C ${w * 0.1} ${-l}, ${w * 0.3} ${-l * 1.02}, ${w * 0.4} ${-l * 0.88} C ${w * 0.62} ${-l * 0.55}, ${w * 0.35} ${-l * 0.12}, 0 0 Z`;
const defs = `<defs>
  <radialGradient id="p" gradientUnits="userSpaceOnUse" cx="0" cy="0" r="52"><stop offset="0" stop-color="#f0588d"/><stop offset=".3" stop-color="#ff9cc0"/><stop offset="1" stop-color="#ffe9f1"/></radialGradient>
  <radialGradient id="q" gradientUnits="userSpaceOnUse" cx="0" cy="0" r="52"><stop offset="0" stop-color="#e84a83"/><stop offset=".35" stop-color="#ff86b0"/><stop offset="1" stop-color="#ffd3e2"/></radialGradient>
  <linearGradient id="bark" x1="0" x2="1"><stop offset="0" stop-color="#6d3f47"/><stop offset="1" stop-color="#a5666b"/></linearGradient>
  <filter id="soft" x="-20%" y="-20%" width="140%" height="140%"><feDropShadow dx="0" dy="5" stdDeviation="5" flood-color="#a83264" flood-opacity=".28"/></filter>
</defs>`;
function flower(x, y, r, rot, squash = 1, fill = 'p') {
  const s = r / 50;
  let g = '';
  for (let i = 0; i < 5; i++) g += `<path d="${petal(50, 48)}" transform="rotate(${i * 72})" fill="url(#${fill})" stroke="#f58cb2" stroke-width="1"/>`;
  for (let i = 0; i < 10; i++) {
    const l = i % 2 ? 17 : 22;
    g += `<path d="M0 0 L${P(l, i * 36 + 18)}" stroke="#d63f78" stroke-width="1.3"/><circle cx="${P(l, i * 36 + 18).split(' ')[0]}" cy="${P(l, i * 36 + 18).split(' ')[1]}" r="2.3" fill="#ffd257"/>`;
  }
  return `<g transform="translate(${x} ${y}) rotate(${rot}) scale(${s} ${s * squash})">${g}<circle r="3.6" fill="#c92f69"/></g>`;
}
const bud = (x, y, r, rot) =>
  `<g transform="translate(${x} ${y}) rotate(${rot}) scale(${r / 20})"><path d="M0 4 C-11 -4 -9 -24 0 -28 C9 -24 11 -4 0 4Z" fill="url(#q)"/><path d="M0 -28 C-3 -18 -2 -8 0 4" stroke="#f0689a" stroke-width="1.4" fill="none"/><path d="M-6 3 C-5 -5 5 -5 6 3 C3 8 -3 8 -6 3Z" fill="#8c3f52"/></g>`;

/** A blossoming branch that grows out of the top-left corner. */
function branch() {
  const wood = [];
  const blossoms = [];
  const limb = (x, y, ang, len, thick, depth) => {
    let px = x, py = y, a = ang;
    const steps = Math.max(4, Math.round(len / 60));
    const left = [], right = [];
    for (let i = 0; i <= steps; i++) {
      const t = i / steps;
      const w = thick * (1 - t * 0.82);
      const nx = Math.cos(a + Math.PI / 2), ny = Math.sin(a + Math.PI / 2);
      left.push([px + nx * w, py + ny * w]);
      right.unshift([px - nx * w, py - ny * w]);
      if (depth < 2 && i > 1 && i < steps - 1 && i % (depth ? 3 : 2) === 0) limb(px, py, a + (i % 4 ? 1 : -0.8) * rnd(0.45, 0.8), len * rnd(0.2, 0.3) * (1.1 - t * 0.5), w * 0.6, depth + 1);
      if (i === steps || (i > 2 && rnd() < (depth ? 0.3 : 0.4))) {
        const n = i === steps ? 3 : 2;
        for (let k = 0; k < n; k++) blossoms.push([px + rnd(-26, 26), py + rnd(-22, 26), rnd(20, 36)]);
        blossoms.push([px + Math.cos(a) * 34 + rnd(-10, 10), py + rnd(14, 34), -rnd(11, 15)]);
      }
      px += Math.cos(a) * (len / steps);
      py += Math.sin(a) * (len / steps);
      a += rnd(-0.14, 0.14) - a * 0.06 + ang * 0.05;
    }
    const pts = [...left, ...right];
    wood.push(`<path d="M${pts.map((p) => p.map((v) => v.toFixed(1)).join(' ')).join(' L')}Z" fill="url(#bark)" stroke="#6d3f47" stroke-width="2" stroke-linejoin="round"/>`);
  };
  limb(-40, 60, 0.12, 1180, 19, 0);
  limb(-40, 150, 0.62, 430, 12, 1);
  blossoms.sort((a, b) => a[1] - b[1]);
  const f = blossoms.map(([x, y, r], i) => (r < 0 ? bud(x, y, -r, rnd(60, 200)) : flower(x, y, r, rnd(0, 72), rnd(0.72, 1), i % 4 === 0 ? 'q' : 'p'))).join('');
  return `<svg xmlns="http://www.w3.org/2000/svg" width="1500" height="760" viewBox="0 0 1500 760">${defs}<g filter="url(#soft)">${wood.reverse().join('')}</g><g filter="url(#soft)">${f}</g></svg>`;
}

// --- translucent white scenery -------------------------------------------------------------------
function rays() {
  let g = '';
  for (let i = 0; i < 24; i++) g += `<path d="M0 0 L${P(1000, i * 15 - 3.75)} L${P(1000, i * 15 + 3.75)}Z" fill="#fff"/>`;
  return `<svg xmlns="http://www.w3.org/2000/svg" width="1400" height="1400" viewBox="-700 -700 1400 1400"><defs><radialGradient id="m" gradientUnits="userSpaceOnUse" cx="0" cy="0" r="700"><stop offset=".1" stop-color="#fff" stop-opacity="1"/><stop offset=".55" stop-color="#fff" stop-opacity=".55"/><stop offset="1" stop-color="#fff" stop-opacity="0"/></radialGradient><mask id="k"><rect x="-700" y="-700" width="1400" height="1400" fill="url(#m)"/></mask></defs><g mask="url(#k)">${g}</g></svg>`;
}
/** A round emblem: blossoms, scallops and rings. */
function emblem() {
  let g = '';
  const ring = (r, w, extra = '') => `<circle r="${r}" fill="none" stroke="#fff" stroke-width="${w}" ${extra}/>`;
  g += ring(588, 5) + ring(566, 2) + ring(440, 3) + ring(424, 10, 'stroke-dasharray="1 25.6" stroke-linecap="round"');
  for (let i = 0; i < 36; i++) {
    const a = i * 10;
    g += `<g transform="rotate(${a}) translate(0 -566)">${[46, 32, 18].map((r, k) => `<path d="M${-r} 0 A${r} ${r} 0 0 1 ${r} 0" transform="translate(0 -2)" fill="none" stroke="#fff" stroke-width="${4 - k}" />`).join('')}</g>`;
  }
  for (let i = 0; i < 10; i++) {
    const big = i % 2 === 0;
    g += `<g transform="rotate(${i * 36}) translate(0 -503)">${Array.from({ length: 5 }, (_, k) => `<path d="${petal(big ? 50 : 30, big ? 48 : 30)}" transform="rotate(${k * 72})" fill="#fff" fill-opacity="${big ? 0.9 : 0.6}"/>`).join('')}<circle r="${big ? 7 : 5}" fill="#fff" fill-opacity=".3"/></g>`;
  }
  return `<svg xmlns="http://www.w3.org/2000/svg" width="1280" height="1280" viewBox="-640 -640 1280 1280">${g}</svg>`;
}
/** Far mountains with a snow-capped peak, a pagoda and a torii. */
function hills() {
  const W = 2400, H = 760;
  const ridge = (y, amp, n, op) => {
    let d = `M0 ${H} L0 ${y}`;
    for (let i = 1; i <= n; i++) {
      const x0 = ((i - 1) * W) / n, x1 = (i * W) / n, h = amp * (0.5 + rnd(0, 0.9));
      d += ` C${x0 + W / n / 3} ${y - h}, ${x1 - W / n / 3} ${y - h}, ${x1} ${y + rnd(-14, 14)}`;
    }
    return `<path d="${d} L${W} ${H}Z" fill="url(#h)" fill-opacity="${op}"/>`;
  };
  const roof = (y, w, h) => `<path d="M${-w} ${y} Q${-w * 0.55} ${y - 5} ${-w * 0.34} ${y - h} L${w * 0.34} ${y - h} Q${w * 0.55} ${y - 5} ${w} ${y} L${w * 0.9} ${y + 6} L${-w * 0.9} ${y + 6}Z"/>`;
  let pagoda = '';
  for (let i = 0; i < 5; i++) pagoda += roof(-i * 46, 74 - i * 8, 22) + `<rect x="${-(34 - i * 4)}" y="${-i * 46 + 4}" width="${68 - i * 8}" height="24"/>`;
  pagoda += '<rect x="-3" y="-262" width="6" height="60"/><circle cx="0" cy="-266" r="6"/>';
  const torii = '<path d="M-92 -120 Q0 -104 92 -120 L88 -103 Q0 -88 -88 -103Z"/><rect x="-74" y="-80" width="148" height="11"/><path d="M-58 -100 L-46 -100 L-52 20 L-68 20Z M58 -100 L46 -100 L52 20 L68 20Z"/><rect x="-6" y="-98" width="12" height="20"/>';
  return `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}"><defs>
    <linearGradient id="h" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff"/><stop offset="1" stop-color="#fff" stop-opacity=".25"/></linearGradient>
    <linearGradient id="fuji" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff" stop-opacity=".55"/><stop offset="1" stop-color="#fff" stop-opacity=".12"/></linearGradient></defs>
    <path d="M900 700 C1200 560 1360 330 1475 172 Q1500 150 1525 158 Q1560 148 1590 160 Q1622 150 1645 174 C1760 330 1930 560 2240 700Z" fill="url(#fuji)"/>
    <path d="M1475 172 Q1500 150 1525 158 Q1560 148 1590 160 Q1622 150 1645 174 C1680 224 1716 276 1754 330 C1728 318 1716 346 1694 326 C1672 306 1660 356 1632 330 C1606 304 1590 372 1562 336 C1540 308 1520 356 1494 326 C1472 304 1452 346 1424 318 C1404 304 1390 330 1366 334 C1404 280 1440 226 1475 172Z" fill="#fff" fill-opacity=".85"/>
    ${ridge(560, 90, 7, 0.3)}<g fill="#fff" fill-opacity=".62"><g transform="translate(2080 566)">${pagoda}</g></g>
    ${ridge(630, 80, 9, 0.42)}<g fill="#fff" fill-opacity=".7"><g transform="translate(1130 626) scale(.92)">${torii}</g></g>
    ${ridge(690, 60, 6, 0.55)}</svg>`;
}
/** Bands of cloud with a wave pattern, as on old Japanese screens. */
function clouds() {
  const W = 2400, H = 560;
  let waves = '';
  for (let row = 0; row < 12; row++)
    for (let i = -1; i < 24; i++) {
      const x = i * 104 + (row % 2 ? 52 : 0), y = 90 + row * 27;
      waves += `<g transform="translate(${x} ${y + 52})">${[50, 36, 22, 9].map((r) => `<circle r="${r}" fill="${r === 50 ? '#fff' : 'none'}" fill-opacity=".16" stroke="#fff" stroke-width="3" stroke-opacity=".7"/>`).join('')}</g>`;
    }
  const bar = (x, y, w, h, o) => `<rect x="${x}" y="${y}" width="${w}" height="${h}" rx="${h / 2}" fill="#fff" fill-opacity="${o}"/>`;
  return `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}"><defs>
    <linearGradient id="w" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff" stop-opacity="0"/><stop offset=".55" stop-color="#fff" stop-opacity=".5"/><stop offset="1" stop-color="#fff" stop-opacity=".75"/></linearGradient>
    <mask id="wm"><rect width="${W}" height="${H}" fill="url(#w)"/></mask></defs>
    <g mask="url(#wm)">${waves}</g>
    ${bar(-80, 330, 760, 74, 0.5)}${bar(120, 280, 420, 60, 0.38)}${bar(1500, 300, 1000, 78, 0.5)}${bar(1780, 246, 460, 62, 0.36)}${bar(760, 420, 880, 70, 0.45)}${bar(-60, 440, 900, 90, 0.55)}${bar(1360, 430, 1100, 96, 0.55)}
    <rect y="500" width="${W}" height="60" fill="#fff" fill-opacity=".6"/></svg>`;
}

// --- wordmarks -------------------------------------------------------------------------------------
const face = (family, pkg, re) =>
  readdirSync(join(fonts, 'node_modules/@fontsource', pkg, 'files'))
    .filter((f) => re.test(f))
    .map((f) => {
      const n = f.match(/-(\d+)-\d+-normal/)?.[1];
      const range = n ? unicodeRange(pkg, n) : '';
      return `@font-face{font-family:'${family}';src:url(${data('font/woff2', join(fonts, 'node_modules/@fontsource', pkg, 'files', f))});${range}}`;
    })
    .join('\n');
function unicodeRange(pkg, n) {
  const css = readFileSync(join(fonts, 'node_modules/@fontsource', pkg, 'index.css'), 'utf8');
  const m = css.match(new RegExp(`-${n}-\\d+-normal\\.woff2[^}]*?unicode-range:\\s*([^;]+);`));
  return m ? `unicode-range:${m[1]};` : '';
}
const wordFonts = () =>
  [face('mochiy', 'mochiy-pop-one', /400-normal\.woff2$/), face('kuaile', 'zcool-kuaile', /400-normal\.woff2$/), face('cherry', 'cherry-bomb-one', /latin-400-normal\.woff2$/)].join('\n');

/** Bubbly letters: white rim, plum outline, candy gradient and a gloss. */
function word(text, font, size, opts = {}) {
  const { stroke = 0.2, spacing = 0, wobble = 5, from = '#ff9ac0', to = '#f0407e' } = opts;
  const chars = [...text].map((c, i) => (c === ' ' ? '<i class="sp"></i>' : `<b style="--r:${(i % 2 ? 1 : -1) * wobble}deg;--y:${(i % 2 ? 1 : -1) * size * 0.025}px" data-c="${c}"><u>${c}</u></b>`)).join('');
  const layer = (cls) => `<div class="word ${cls}" style="font:400 ${size}px '${font}';letter-spacing:${spacing}px;--s:${size * stroke}px;--from:${from};--to:${to}">${chars}</div>`;
  return `<div class="layers">${['line', 'rim', 'fill'].map(layer).join('')}</div>`;
}
const wordCss = `
.word{position:relative;display:flex;line-height:1.12;white-space:pre}
.word .sp{width:.28em}
.word b{position:relative;display:block;font-weight:400;transform:translateY(var(--y)) rotate(var(--r))}
.word{transform-style:flat;isolation:isolate}
.word u{position:relative;z-index:3;display:block;text-decoration:none;background:linear-gradient(180deg,#fff6fa 8%,var(--from) 36%,var(--to) 80%);-webkit-background-clip:text;color:transparent}
.word b::before,.word b::after{content:attr(data-c);position:absolute;left:0;top:0;z-index:2;-webkit-text-stroke:var(--s) #fff;color:#fff;paint-order:stroke}
.word b::after{z-index:1;-webkit-text-stroke:calc(var(--s)*1.55) #a8265f;color:#a8265f;filter:drop-shadow(0 calc(var(--s)*.35) 0 #7d1647)}
.layers{position:relative;display:inline-block}
.layers .word+.word{position:absolute;inset:0}
.line u,.rim u,.fill b::before,.fill b::after,.rim b::after,.line b::before{visibility:hidden}
.stack{display:inline-flex;flex-direction:column;align-items:center;padding:34px 40px 40px;position:relative}
.tag{font:400 34px mochiy;letter-spacing:.34em;text-indent:.34em;color:#fff;background:linear-gradient(180deg,#ff8fb8,#e23f7c);border:5px solid #fff;border-radius:40px;padding:5px 22px 8px;margin-top:-4px;box-shadow:0 5px 0 #a8265f, 0 0 0 4px #a8265f;position:relative;z-index:3}
.bloom{position:absolute;z-index:4}`;
const bloom = (x, y, s, r = 0) => `<svg class="bloom" style="left:${x}px;top:${y}px" width="${s}" height="${s}" viewBox="-54 -54 108 108">${defs}${flower(0, 0, 50, r)}</svg>`;
const LOGOS = {
  en: () => `<div class="stack">${word('Ronin', 'cherry', 176, { wobble: 4 })}<div style="margin-top:-46px">${word('Mahjong', 'cherry', 176, { wobble: 4, from: '#ffc27d', to: '#ff6a5c' })}</div>${bloom(20, 34, 84, 12)}${bloom(596, 60, 60, 30)}</div>`,
  ja: () => `<div class="stack">${word('浪人麻雀', 'mochiy', 178, { stroke: 0.16 })}<div class="tag" style="font-family:cherry;letter-spacing:.08em;text-indent:.08em;font-size:44px;padding:0 24px 4px">Ronin Mahjong</div>${bloom(8, 14, 84, 12)}${bloom(724, 150, 58, 30)}</div>`,
  'zh-Hans': () => `<div class="stack">${word('浪人麻将', 'kuaile', 196, { stroke: 0.15 })}<div class="tag" style="font-family:cherry;letter-spacing:.08em;text-indent:.08em;font-size:44px;padding:0 24px 4px">Ronin Mahjong</div>${bloom(4, 14, 84, 12)}${bloom(780, 170, 58, 30)}</div>`,
  'zh-Hant': () => `<div class="stack">${word('浪人麻將', 'mochiy', 178, { stroke: 0.16 })}<div class="tag" style="font-family:cherry;letter-spacing:.08em;text-indent:.08em;font-size:44px;padding:0 24px 4px">Ronin Mahjong</div>${bloom(8, 14, 84, 12)}${bloom(724, 150, 58, 30)}</div>`,
};

// --- app icon ----------------------------------------------------------------------------------------
const icon = () => `<div style="position:relative;width:1024px;height:1024px;overflow:hidden;background:radial-gradient(circle at 42% 40%, #fff3f7 0%, #ffc4d8 42%, #f36c9d 100%)">
  <div style="position:absolute;inset:-180px;opacity:.5">${rays().replace('width="1400" height="1400"', 'width="1384" height="1384"')}</div>
  <img src="${data('image/webp', join(res, 'Characters/char_sakura_bust.webp'))}" style="position:absolute;height:1370px;left:-92px;top:-10px;-webkit-mask-image:none">
  <div style="position:absolute;right:22px;bottom:-14px;width:276px;height:368px;transform:rotate(10deg);border-radius:44px;box-shadow:-10px 14px 0 #d8385f, 0 22px 40px rgba(120,10,60,.5)"><img style="width:100%;height:100%" src="${data('image/png', join(res, 'Tiles/tile_ivory_chun.png'))}"></div>
</div>`;

// --- the table -----------------------------------------------------------------------------------------
/** The mat: felt with a woven pattern of blossoms, in a padded rim with golden piping. */
function mat() {
  const N = 1024, rim = 46;
  const outline = (r) => `<g fill="none" stroke-linejoin="round">${[0, 1, 2, 3, 4].map((i) => `<path d="${petal(r, r * 0.96)}" transform="rotate(${i * 72})"/>`).join('')}<circle r="${r * 0.1}"/></g>`;
  let weave = '';
  for (let y = 0; y <= 8; y++) for (let x = 0; x <= 8; x++) weave += `<g transform="translate(${64 + x * 112 + (y % 2 ? 56 : 0)} ${64 + y * 112}) rotate(${(x * 31 + y * 17) % 72})">${outline(30)}</g>`;
  const corner = [0, 90, 180, 270].map((a) => `<g transform="translate(512 512) rotate(${a}) translate(-512 -512)">
    <g transform="translate(138 138)">${flower(0, 0, 42, 10)}${flower(66, -20, 24, 40, 1, 'q')}${flower(-20, 66, 24, 5, 1, 'q')}${flower(110, -34, 13, 20)}${flower(-34, 110, 13, 50)}</g></g>`).join('');
  return `<svg xmlns="http://www.w3.org/2000/svg" width="${N}" height="${N}" viewBox="0 0 ${N} ${N}">${defs}<defs>
    <radialGradient id="felt" cx=".5" cy=".5" r=".72"><stop offset="0" stop-color="#3fbfa9"/><stop offset=".6" stop-color="#279b8c"/><stop offset="1" stop-color="#16756f"/></radialGradient>
    <linearGradient id="gold" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#fff0c4"/><stop offset=".5" stop-color="#e9b04c"/><stop offset="1" stop-color="#ffe6a8"/></linearGradient>
    <linearGradient id="pad" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ff9dbf"/><stop offset="1" stop-color="#f26a9b"/></linearGradient>
    <filter id="grain"><feTurbulence type="fractalNoise" baseFrequency=".85" numOctaves="2" seed="4"/><feColorMatrix values="0 0 0 0 1  0 0 0 0 1  0 0 0 0 1  .28 0 0 0 -.06"/></filter>
    <clipPath id="inner"><rect x="${rim}" y="${rim}" width="${N - 2 * rim}" height="${N - 2 * rim}" rx="30"/></clipPath></defs>
    <rect width="${N}" height="${N}" rx="62" fill="url(#pad)"/>
    <rect x="7" y="7" width="${N - 14}" height="${N - 14}" rx="56" fill="none" stroke="#ffc6da" stroke-width="7"/>
    <g clip-path="url(#inner)"><rect width="${N}" height="${N}" fill="url(#felt)"/>
      <g stroke="#d9fff4" stroke-opacity=".13" stroke-width="2.4">${weave}</g>
      <rect width="${N}" height="${N}" filter="url(#grain)" opacity=".5"/>
      <rect x="${rim + 26}" y="${rim + 26}" width="${N - 2 * rim - 52}" height="${N - 2 * rim - 52}" rx="20" fill="none" stroke="#fff0c4" stroke-opacity=".5" stroke-width="3"/>
      <g opacity=".5">${corner}</g>
      <rect x="${rim}" y="${rim}" width="${N - 2 * rim}" height="${N - 2 * rim}" rx="30" fill="none" stroke="#0a4a47" stroke-opacity=".45" stroke-width="22"/></g>
    <rect x="${rim}" y="${rim}" width="${N - 2 * rim}" height="${N - 2 * rim}" rx="30" fill="none" stroke="url(#gold)" stroke-width="9"/></svg>`;
}
/** A counting stick: one red dot for riichi, eight small ones for repeats. */
function stick(dots) {
  return `<svg xmlns="http://www.w3.org/2000/svg" width="528" height="36" viewBox="0 0 528 36"><defs><linearGradient id="s" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff"/><stop offset=".6" stop-color="#fbf4e8"/><stop offset="1" stop-color="#d9c7ae"/></linearGradient></defs>
    <rect x="1" y="1" width="526" height="34" rx="9" fill="url(#s)" stroke="#bda98c" stroke-width="2"/>${dots}</svg>`;
}

// --- render --------------------------------------------------------------------------------------------
const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 2400, height: 1400 } });
async function shot(name, html, { dir = out, scale = 1, sel = 'body > *', css = '', opaque = false } = {}) {
  if (only && !name.includes(only)) return;
  await page.setContent(`<style>*{margin:0;box-sizing:content-box}body{background:transparent;display:inline-block;zoom:${scale}}${css}</style>${html}`);
  await page.evaluate(() => document.fonts.ready.then(() => Promise.all([...document.images].map((i) => i.decode()))));
  await page.locator(sel).first().screenshot({ path: join(dir, `${name}.png`), omitBackground: !opaque });
}
await shot('art_branch', branch());
await shot('art_rays', rays());
await shot('art_emblem', emblem());
await shot('art_hills', hills());
await shot('art_clouds', clouds());
for (const [i, fill] of ['p', 'q'].entries())
  await shot(`art_petal${i + 1}`, `<svg xmlns="http://www.w3.org/2000/svg" width="96" height="96" viewBox="-32 -58 64 64">${defs}<path d="${petal(50, 48)}" fill="url(#${fill})" transform="rotate(${i ? 14 : -10} 0 -25) scale(1 ${i ? 0.8 : 1})"/></svg>`);
await shot('art_blossom', `<svg xmlns="http://www.w3.org/2000/svg" width="240" height="240" viewBox="-54 -54 108 108">${defs}${flower(0, 0, 50, 0)}</svg>`);
await shot('table_mat', mat());
await shot('table_stick', stick('<circle cx="264" cy="18" r="11" fill="#e8283f"/>'));
await shot('table_honba', stick([0, 1, 2, 3].map((i) => `<circle cx="${225 + i * 26}" cy="11" r="5" fill="#2c2530"/><circle cx="${225 + i * 26}" cy="25" r="5" fill="#2c2530"/>`).join('')));
if (!only || 'logo'.includes(only) || only.startsWith('logo')) {
  const css = wordFonts() + wordCss;
  for (const [lang, html] of Object.entries(LOGOS)) await shot(`logo_${lang}`, html(), { css });
}
await shot('AppIcon', icon(), { dir: iconset, opaque: true });
await browser.close();

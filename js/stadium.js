// Stadion-Hintergründe: Rasen, Linien, Tribünen, Banden, Flutlicht – einmal vorgerendert.
export const S = 14, K = .27, Q = .55, ZS = .95;          // Pixel pro Meter, Scherung, Tiefe, Höhe
export const PL = 105, PW = 68;
const XMIN = -24, XMAX = 129, YMIN = -26, YMAX = 80;
export const WOX = Math.ceil(-XMIN * S + YMAX * S * K) + 4;
export const WOY = Math.ceil(-YMIN * S * Q + 16 * S * ZS);
const WW = Math.ceil(WOX + XMAX * S - YMIN * S * K) + 4;
const WH = Math.ceil(WOY + YMAX * S * Q) + 4;
export const Pw = (x, y, z = 0) => [WOX + x * S - y * S * K, WOY + y * S * Q - z * S * ZS];

// 3x5-Pixelschrift
const FONT = {
  A: '010101111101101', B: '110101110101110', C: '011100100100011', D: '110101101101110', E: '111100110100111', F: '111100110100100',
  G: '011100101101011', H: '101101111101101', I: '111010010010111', J: '001001001101010', K: '101101110101101', L: '100100100100111',
  M: '101111111101101', N: '110101101101101', O: '010101101101010', P: '110101110100100', Q: '010101101110011', R: '110101110101101',
  S: '011100010001110', T: '111010010010010', U: '101101101101111', V: '101101101101010', W: '101101111111101', X: '101101010101101',
  Y: '101101010010010', Z: '111001010100111', 0: '111101101101111', 1: '010110010010111', 2: '110001010100111', 3: '110001010001110',
  4: '101101111001001', 5: '111100110001110', 6: '011100111101111', 7: '111001010010010', 8: '111101111101111', 9: '111101111001110',
  '!': '010010010000010', '-': '000000111000000', '.': '000000000000010', ' ': '000000000000000',
};
export function pixText(ctx, txt, x, y, col, sc = 1) {
  ctx.fillStyle = col;
  const t = txt.toUpperCase().normalize('NFD').replace(/[̀-ͯ]/g, '').replace(/ß/g, 'SS');
  for (let i = 0; i < t.length; i++) {
    const g = FONT[t[i]] || FONT[' '];
    for (let k = 0; k < 15; k++) if (g[k] === '1') ctx.fillRect(x + (i * 4 + k % 3) * sc, y + Math.floor(k / 3) * sc, sc, sc);
  }
}
export const textW = (t, sc = 1) => t.length * 4 * sc - sc;

// deterministischer Zufall
function rng(seed) { let s = seed >>> 0 || 1; return () => { s ^= s << 13; s >>>= 0; s ^= s >> 17; s ^= s << 5; s >>>= 0; return s / 4294967296; }; }
const h2 = (x, y) => { let n = x * 374761393 + y * 668265263; n = (n ^ (n >> 13)) * 1274126177; return ((n ^ (n >> 16)) >>> 0) / 4294967296; };
function vnoise(x, y) {
  const xi = Math.floor(x), yi = Math.floor(y), xf = x - xi, yf = y - yi;
  const s = t => t * t * (3 - 2 * t);
  const a = h2(xi, yi), b = h2(xi + 1, yi), c = h2(xi, yi + 1), d = h2(xi + 1, yi + 1);
  return a + (b - a) * s(xf) + (c - a) * s(yf) + (a - b - c + d) * s(xf) * s(yf);
}

export const STADIUM_NAMES = ['Dorfplatz', 'Sportpark', 'Stadion', 'Arena'];
const cache = new Map();

// type 0..3, night bool, kit {shirt,trim}, name
export function buildStadium({ type = 2, night = false, kit = { shirt: '#d4202c', trim: '#ffffff' }, name = 'PIXEL', seed = 1 }) {
  const key = [type, night, kit.shirt, kit.trim, name].join('|');
  if (cache.has(key)) return cache.get(key);
  const cv = document.createElement('canvas'); cv.width = WW; cv.height = WH;
  const ctx = cv.getContext('2d');
  const R = rng(seed * 7919 + type * 31 + (night ? 5 : 0));

  // ── Boden (pixelweise)
  const img = ctx.createImageData(WW, WH), d = img.data;
  const g1 = night ? [44, 112, 50] : [62, 150, 48], g2 = night ? [38, 100, 44] : [52, 134, 40];
  const out = type === 0 ? (night ? [40, 92, 40] : [70, 140, 52]) : (night ? [34, 84, 40] : [48, 122, 40]);
  const lineC = night ? [215, 228, 215] : [236, 242, 228];
  const sky = night ? [12, 16, 40] : [132, 190, 240];
  const yStand = type === 0 ? -40 : -5.2;
  const rowsT = [0, 7, 11, 17][type], xSkyL = type >= 2 ? -6.5 - (rowsT - 2) * .72 - .2 : -1e9, xSkyR = type >= 2 ? PL + 6.5 + (rowsT - 2) * .72 + .2 : 1e9;
  for (let py = 0; py < WH; py++) {
    const y = (py - WOY) / (S * Q);
    for (let px = 0; px < WW; px++) {
      const x = (px - WOX + y * S * K) / S;
      const i = (py * WW + px) * 4;
      let c;
      if (y < yStand - (type >= 1 ? rowsT * .72 + 1 : 0) || x < xSkyL || x > xSkyR) { c = sky; }
      else {
        const inP = x >= -1.5 && x <= PL + 1.5 && y >= -1.5 && y <= PW + 1.5;
        c = inP ? (x >= 0 && x <= PL && Math.floor(x / 5.25) % 2 ? g1 : g2) : out;
        if (inP && (x < 0 || x > PL)) c = g2;
        const n = vnoise(x / 7, y / 5) * .5 + vnoise(x / 2.2, y / 1.6) * .3;
        const f = .86 + n * .27 + (h2(px, py) - .5) * .08;
        c = [c[0] * f, c[1] * f, c[2] * f];
        // Linien
        const lx = .075, ly = .14, onX = X => Math.abs(x - X) < lx, onY = Y => Math.abs(y - Y) < ly;
        let L = false;
        if (x >= -lx && x <= PL + lx && (onY(0) || onY(PW))) L = true;
        if (y >= 0 && y <= PW && (onX(0) || onX(PL) || onX(PL / 2))) L = true;
        for (const side of [0, 1]) {
          const X = v => side ? PL - v : v, xa = Math.min(X(0), X(16.5)), xb = Math.max(X(0), X(16.5)), xc = Math.min(X(0), X(5.5)), xd = Math.max(X(0), X(5.5));
          if (y >= 13.84 && y <= 54.16 && onX(X(16.5))) L = true;
          if (x >= xa && x <= xb && (onY(13.84) || onY(54.16))) L = true;
          if (y >= 24.84 && y <= 43.16 && onX(X(5.5))) L = true;
          if (x >= xc && x <= xd && (onY(24.84) || onY(43.16))) L = true;
          const dx = x - X(11), dy = y - PW / 2, dd = Math.hypot(dx, dy * .82);
          if (Math.abs(Math.hypot(dx, dy) - 9.15) < .11 && (side ? x < PL - 16.5 : x > 16.5)) L = true;
          if (dd < .22) L = true;
        }
        const cd = Math.hypot(x - PL / 2, y - PW / 2);
        if (Math.abs(cd - 9.15) < .11 || cd < .24) L = true;
        for (const [cx, cy] of [[0, 0], [PL, 0], [0, PW], [PL, PW]]) { const r = Math.hypot(x - cx, y - cy); if (Math.abs(r - 1) < .1 && x >= 0 && x <= PL && y >= 0 && y <= PW) L = true; }
        if (L) c = [c[0] * .12 + lineC[0] * .88, c[1] * .12 + lineC[1] * .88, c[2] * .12 + lineC[2] * .88];
      }
      d[i] = c[0]; d[i + 1] = c[1]; d[i + 2] = c[2]; d[i + 3] = 255;
    }
  }
  ctx.putImageData(img, 0, 0);

  const poly = (pts, col) => { ctx.beginPath(); pts.forEach(([x, y], i) => i ? ctx.lineTo(Math.round(x), Math.round(y)) : ctx.moveTo(Math.round(x), Math.round(y))); ctx.closePath(); ctx.fillStyle = col; ctx.fill(); };
  const quad = (a, b, c2, d2, col) => poly([a, b, c2, d2], col);
  const dim = (hexc, f) => { const v = [1, 3, 5].map(i => Math.round(parseInt(hexc.slice(i, i + 2), 16) * f)); return `rgb(${v})`; };
  const N = night ? .62 : 1;
  const crowdCols = [kit.shirt, kit.shirt, kit.shirt, kit.trim, kit.trim, '#e8e2d0', '#2a2a2a', '#4a6ad0', '#c83a3a', '#f0c030', '#7a7a7a', '#3a7a3a'];
  const SKINS = ['#f1c9a5', '#e0ac82', '#c68a5d', '#8d5a3b', '#5c3a24'];
  function person(x, y, z, density, standing = false) {
    if (R() > density) return;
    const [sx, sy] = Pw(x + (R() - .5) * .25, y, z);
    const c = crowdCols[Math.floor(R() * crowdCols.length)], h = standing ? 9 : 5;
    ctx.fillStyle = dim(c.length === 7 ? c : '#888888', N * (.8 + R() * .3));
    ctx.fillRect(Math.round(sx) - 2, Math.round(sy) - h, 4, h - (standing ? 3 : 0));
    if (standing) { ctx.fillStyle = dim('#2a2a40', N); ctx.fillRect(Math.round(sx) - 2, Math.round(sy) - 3, 1, 3); ctx.fillRect(Math.round(sx) + 1, Math.round(sy) - 3, 1, 3); }
    ctx.fillStyle = dim(SKINS[Math.floor(R() * SKINS.length)], N);
    ctx.fillRect(Math.round(sx) - 1, Math.round(sy) - h - 3, 3, 3);
    if (R() < .12) { ctx.fillStyle = dim(c, N); ctx.fillRect(Math.round(sx) - 3, Math.round(sy) - h - 4, 1, 3); ctx.fillRect(Math.round(sx) + 2, Math.round(sy) - h - 4, 1, 3); }
  }
  // Himmel
  const top = Pw(0, yStand)[1];
  const grad = ctx.createLinearGradient(0, 0, 0, top);
  if (night) { grad.addColorStop(0, '#05071a'); grad.addColorStop(1, '#141a44'); } else { grad.addColorStop(0, '#5a9ae0'); grad.addColorStop(1, '#b4dcf6'); }

  const stars = () => { if (!night) return; ctx.fillStyle = '#fff'; for (let i = 0; i < 300; i++) ctx.fillRect(Math.floor(R() * WW), Math.floor(R() * top), 1, 1); };

  // Bande mit Werbung
  const ADS = [name.toUpperCase(), 'PIXEL KICKER', 'SPORTBLATT', 'BIER', 'TOTO', 'ENERGIE', 'AUTOHAUS', 'BANK', 'RADIO', 'VERSICHERUNG'];
  const ADC = [[kit.shirt, kit.trim], ['#1c3d9a', '#ffffff'], ['#f0f0f0', '#c81e28'], ['#ffd23f', '#1a1a1a'], ['#1a8a3c', '#ffffff'], ['#e86a1a', '#ffffff'], ['#1a1a1a', '#ffd23f'], ['#c81e28', '#ffffff']];
  function boardsTop(y, h = .9) {
    let i = 0;
    for (let x = -6; x < PL + 6; x += 8, i++) {
      const a = Pw(x, y, 0), b = Pw(x + 8, y, 0), c = Pw(x + 8, y, h), e = Pw(x, y, h);
      const [bg, fg] = ADC[i % ADC.length];
      quad(a, b, c, e, dim(bg, N));
      ctx.fillStyle = dim('#000000', 1); ctx.fillRect(Math.round(e[0]), Math.round(e[1]), Math.round(b[0] - a[0]), 1);
      const t = ADS[(i * 3 + 1) % ADS.length].slice(0, 13), w = textW(t);
      pixText(ctx, t, Math.round((a[0] + b[0]) / 2 - w / 2), Math.round((a[1] + e[1]) / 2 - 2), night ? dim(fg, 1) : fg);
    }
  }
  function boardsSide(x, h = .9) {
    let i = 0;
    for (let y = -4; y < PW + 4; y += 6, i++) {
      const [bg] = ADC[(i + 3) % ADC.length];
      quad(Pw(x, y, 0), Pw(x, y + 6, 0), Pw(x, y + 6, h), Pw(x, y, h), dim(bg, N * .9));
    }
  }
  // Tribünen
  function standTop(rows, roof, density) {
    const y0 = -5.2, dy = .72, dz = .52;
    const yb = y0 - rows * dy, zb = rows * dz;
    // Rückwand / Dach
    quad(Pw(-30, yb, 0), Pw(135, yb, 0), Pw(135, yb, zb + 4.2), Pw(-30, yb, zb + 4.2), dim('#3a3d52', N));
    for (let r = rows - 1; r >= 0; r--) {
      const y1 = y0 - r * dy, y2 = y1 - dy, z = r * dz;
      const seat = r % 2 ? dim(kit.shirt, N * .55) : dim(kit.shirt, N * .48);
      quad(Pw(-30, y2, z + dz), Pw(135, y2, z + dz), Pw(135, y1, z + dz), Pw(-30, y1, z + dz), seat);
      quad(Pw(-30, y1, z), Pw(135, y1, z), Pw(135, y1, z + dz), Pw(-30, y1, z + dz), dim('#8a8a96', N * .8));
      for (let x = -30; x < 135; x += .5) person(x, (y1 + y2) / 2 + .1, z + dz, density);
      if (rows > 11 && r === Math.floor(rows / 2)) { // Oberrang-Kante
        quad(Pw(-30, y1, z + dz), Pw(135, y1, z + dz), Pw(135, y1, z + dz + .7), Pw(-30, y1, z + dz + .7), dim('#d8d8e0', N));
        const t = name.toUpperCase(); pixText(ctx, t, Math.round(Pw(PL / 2, y1, z + dz + .7)[0] - textW(t, 2) / 2), Math.round(Pw(PL / 2, y1, z + dz + .65)[1]), dim(kit.shirt, N), 2);
      }
    }
    // Stirnwand vorne
    quad(Pw(-30, y0, 0), Pw(135, y0, 0), Pw(135, y0, .6), Pw(-30, y0, .6), dim('#5a5a6a', N));
    if (roof) {
      const zr = zb + 4, yr = yb + 3.5;
      quad(Pw(-30, yb, zr + .3), Pw(135, yb, zr + .3), Pw(135, yr, zr), Pw(-30, yr, zr), dim('#2a2c3a', N));
      quad(Pw(-30, yr, zr), Pw(135, yr, zr), Pw(135, yr, zr - .45), Pw(-30, yr, zr - .45), dim('#d0d4dc', N));
      if (night) for (let x = -20; x < 125; x += 4) { const [lx, ly] = Pw(x, yr, zr - .5); ctx.fillStyle = '#fff8d8'; ctx.fillRect(Math.round(lx), Math.round(ly), 2, 1); }
      ctx.fillStyle = dim('#c8ccd6', N);
      for (let x = -10; x < 120; x += 22) { const a = Pw(x, yr - .2, zr - .4), b = Pw(x, yr - .2, 0.6); ctx.fillRect(Math.round(a[0]), Math.round(a[1]), 2, Math.round(b[1] - a[1])); }
    }
  }
  function standSide(sideX, dir, rows, density, roof) {
    // dir -1 = links (x < 0), +1 = rechts
    const x0 = sideX, dx = .72, dz = .52;
    const yA = -5.2, yB = PW + 14;
    const xb = x0 + dir * rows * dx, zb = rows * dz;
    quad(Pw(xb, yA, 0), Pw(xb, yB, 0), Pw(xb, yB, zb + 4.2), Pw(xb, yA, zb + 4.2), dim('#34374a', N));
    for (let r = rows - 1; r >= 0; r--) {
      const x1 = x0 + dir * r * dx, x2 = x1 + dir * dx, z = r * dz;
      quad(Pw(x2, yA, z + dz), Pw(x2, yB, z + dz), Pw(x1, yB, z + dz), Pw(x1, yA, z + dz), dim(kit.shirt, N * (r % 2 ? .55 : .48)));
      quad(Pw(x1, yA, z), Pw(x1, yB, z), Pw(x1, yB, z + dz), Pw(x1, yA, z + dz), dim('#8a8a96', N * .8));
      for (let y = yA; y < yB; y += .5) person((x1 + x2) / 2, y, z + dz, density);
    }
    quad(Pw(x0, yA, 0), Pw(x0, yB, 0), Pw(x0, yB, .6), Pw(x0, yA, .6), dim('#5a5a6a', N));
    if (roof) { const zr = zb + 4, xr = xb - dir * 3.5; quad(Pw(xb, yA, zr + .3), Pw(xb, yB, zr + .3), Pw(xr, yB, zr), Pw(xr, yA, zr), dim('#2a2c3a', N)); quad(Pw(xr, yA, zr), Pw(xr, yB, zr), Pw(xr, yB, zr - .45), Pw(xr, yA, zr - .45), dim('#d0d4dc', N)); }
  }
  function floodlight(x, y, h) {
    const base = Pw(x, y, 0), topP = Pw(x, y, h);
    ctx.fillStyle = dim('#8c94a4', N); ctx.fillRect(Math.round(base[0]) - 1, Math.round(topP[1]), 3, Math.round(base[1] - topP[1]));
    ctx.fillStyle = dim('#3a3f4e', 1); ctx.fillRect(Math.round(topP[0]) - 12, Math.round(topP[1]) - 14, 26, 16);
    for (let i = 0; i < 4; i++) for (let j = 0; j < 3; j++) { ctx.fillStyle = night ? '#fffbe2' : '#d8dee8'; ctx.fillRect(Math.round(topP[0]) - 10 + i * 6, Math.round(topP[1]) - 12 + j * 5, 4, 3); }
    if (night) { const gr = ctx.createRadialGradient(topP[0], topP[1] - 6, 2, topP[0], topP[1] - 6, 60); gr.addColorStop(0, '#fff6c890'); gr.addColorStop(1, '#fff6c800'); ctx.fillStyle = gr; ctx.fillRect(topP[0] - 60, topP[1] - 66, 120, 120); }
  }
  function tree(x, y, s) {
    const b = Pw(x, y, 0), t = Pw(x, y, 3 * s);
    ctx.fillStyle = dim('#5a3a20', N); ctx.fillRect(Math.round(b[0]) - 1, Math.round(t[1]), 3, Math.round(b[1] - t[1]));
    const [cx, cy] = Pw(x, y, 4.6 * s), r = 2.6 * s * S;
    for (let yy = -r; yy <= r; yy++) for (let xx = -r; xx <= r; xx++) {
      const q = (xx * xx) / (r * r) + (yy * yy) / (r * r * .8);
      if (q > 1 - h2(Math.round(cx + xx), Math.round(cy + yy)) * .15) continue;
      const sh = yy < -r * .3 && xx > -r * .2 ? 1.15 : yy > r * .35 ? .7 : .92;
      const nn = h2(Math.round(cx + xx) >> 1, Math.round(cy + yy) >> 1) < .3 ? .85 : 1;
      ctx.fillStyle = dim('#2f7a2a', N * sh * nn); ctx.fillRect(Math.round(cx + xx), Math.round(cy + yy), 1, 1);
    }
  }

  if (type === 0) {
    // Dorfplatz: Bäume, Vereinsheim, Zaun, Zuschauer
    ctx.fillStyle = grad; ctx.fillRect(0, 0, WW, Pw(0, -36)[1] + 2); stars();
    for (let i = 0; i < 26; i++) tree(-28 + i * 6.4 + R() * 3, -16 - R() * 14, .9 + R() * .7);
    // Vereinsheim
    const hx = 40, hy = -12;
    quad(Pw(hx, hy, 0), Pw(hx + 16, hy, 0), Pw(hx + 16, hy, 3.4), Pw(hx, hy, 3.4), dim('#d8c8a8', N));
    poly([Pw(hx - .6, hy, 3.4), Pw(hx + 16.6, hy, 3.4), Pw(hx + 15.5, hy - 3, 5.2), Pw(hx + .5, hy - 3, 5.2)], dim('#a8402e', N));
    for (let i = 0; i < 4; i++) { const w = Pw(hx + 2 + i * 3.6, hy, 2.6); ctx.fillStyle = night ? '#ffe28a' : '#6a8ab0'; ctx.fillRect(Math.round(w[0]), Math.round(w[1]), 14, 9); }
    const sign = name.toUpperCase().slice(0, 14); const sp = Pw(hx + 8, hy, 3.3);
    pixText(ctx, sign, Math.round(sp[0] - textW(sign) / 2), Math.round(sp[1]), '#1a1a1a');
    for (let x = -20; x < 125; x += .9) for (let k = 0; k < 2; k++) person(x, -5.2 - k * .8 - R() * .4, 0, .28, true);
    // Zaun
    for (let x = -6; x <= PL + 6; x += 2.5) { const a = Pw(x, -3.6, 0), b = Pw(x, -3.6, 1.1); ctx.fillStyle = dim('#d8d8d8', N); ctx.fillRect(Math.round(a[0]), Math.round(b[1]), 1, Math.round(a[1] - b[1])); }
    for (const z of [.55, 1.05]) { const a = Pw(-6, -3.6, z), b = Pw(PL + 6, -3.6, z); ctx.fillRect(Math.round(a[0]), Math.round(a[1]), Math.round(b[0] - a[0]), 1); }
    for (let y = -3.6; y <= PW + 6; y += 2.5) { const a = Pw(-4, y, 0), b = Pw(-4, y, 1.1); ctx.fillRect(Math.round(a[0]), Math.round(b[1]), 1, Math.round(a[1] - b[1])); }
    for (let i = 0; i < 8; i++) tree(-12 - R() * 10, 2 + i * 9 + R() * 4, .9 + R() * .5);
    for (let i = 0; i < 8; i++) tree(117 + R() * 10, 2 + i * 9 + R() * 4, .9 + R() * .5);
    floodlight(-5, -6, 12); floodlight(PL / 2, -6, 12); floodlight(PL + 5, -6, 12);
  } else {
    ctx.fillStyle = grad; ctx.fillRect(0, 0, WW, top + 2); stars();
    const rows = [0, 7, 11, 17][type], dens = [0, .55, .8, .93][type];
    standTop(rows, type >= 2, dens);
    if (type >= 2) { standSide(-6.5, -1, rows - 2, dens, type === 3); standSide(PL + 6.5, 1, rows - 2, dens, type === 3); }
    else {
      // offene Kurven mit Rasenwall & Bäumen
      for (let i = 0; i < 9; i++) tree(-14 - R() * 6, -3 + i * 9, 1 + R() * .4);
      for (let i = 0; i < 9; i++) tree(PL + 14 + R() * 6, -3 + i * 9, 1 + R() * .4);
    }
    if (type >= 1) boardsTop(-3.3);
    if (type >= 2) { boardsSide(-3.6); boardsSide(PL + 3.6); }
    if (type <= 2) { floodlight(-9, -8 - rows * .72, 16 + rows * .4); floodlight(PL + 9, -8 - rows * .72, 16 + rows * .4); }
  }
  if (type === 0) boardsTopSimple();
  function boardsTopSimple() { /* Dorfplatz: keine Werbebanden */ }

  const res = { canvas: cv, type, night, name: STADIUM_NAMES[type] };
  cache.set(key, res);
  return res;
}

export function stadiumTypeFor(team, isMine, g) {
  const base = team.div === 0 ? (team.str >= 74 ? 3 : 2) : team.div === 1 ? 2 : team.div === 2 ? 1 : (team.str >= 46 ? 1 : 0);
  if (isMine && g) { const l = g.upgrades.stadium; return Math.max(0, Math.min(3, base - 1 + Math.floor(l / 2))); }
  return base;
}

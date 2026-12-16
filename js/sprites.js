// Prozedurale Pixel-Spieler: Skelett + dicke Pixel-Gliedmaßen, Trikotmuster, Schattierung, Kontur.
import { appearance } from './portrait.js';

export const SC = 1.22;                              // Skalierung des Skeletts (mehr Pixel = mehr Details)
export const SW = 54, SH = 51, OX = 27, OY = 48;    // Spritegröße, Bodenpunkt (Füße)
const cache = new Map();

const hex = c => [parseInt(c.slice(1, 3), 16), parseInt(c.slice(3, 5), 16), parseInt(c.slice(5, 7), 16)];
const shade = (c, f) => c.map(v => Math.max(0, Math.min(255, Math.round(v * f))));
const lum = c => c[0] * .3 + c[1] * .59 + c[2] * .11;

// Aussehen eines Spielers in einem Trikot
export function makeLook(p, kit, gk = false, gkShirt = '#2fc49a') {
  const a = appearance(p);
  const k = gk ? { shirt: gkShirt, trim: '#111111', pat: 'g', shorts: '#1a1a1a', socks: gkShirt } : kit;
  return {
    id: [k.shirt, k.trim, k.pat, k.shorts, k.socks, a.skin, a.hair, a.style, a.beard ? 1 : 0, a.boots, gk ? 1 : 0].join(','),
    shirt: hex(k.shirt), trim: hex(k.trim), pat: k.pat, shorts: hex(k.shorts), socks: hex(k.socks),
    skin: hex(a.skin), hair: hex(a.hair), style: a.style, beard: a.beard, boots: hex(a.boots), gk,
    glove: hex(gk ? '#f2f2f2' : '#000000'),
  };
}

// ── Posen: Gelenke relativ zum Bodenpunkt (x nach vorne, y nach oben negativ)
const legA = (hip, a, bend) => {
  const knee = [hip[0] + 5.8 * Math.sin(a), hip[1] + 5.8 * Math.cos(a)];
  const s = a - bend;
  const ankle = [knee[0] + 5.8 * Math.sin(s), knee[1] + 5.8 * Math.cos(s)];
  const toe = [ankle[0] + 2.6 * Math.cos(s * .8), ankle[1] - 2.6 * Math.sin(s * .8) * .6];
  return { knee, ankle, toe };
};
const armA = (sh, u, bend) => {
  const elbow = [sh[0] + 4.2 * Math.sin(u), sh[1] + 4.2 * Math.cos(u)];
  const f = u + bend;
  return { elbow, hand: [elbow[0] + 3.8 * Math.sin(f), elbow[1] + 3.8 * Math.cos(f)] };
};
function body(hip, neck, headOff = [1, -3.6]) { return { hip, neck, head: [neck[0] + headOff[0], neck[1] + headOff[1]], sh: [neck[0], neck[1] + 1.4] }; }

function pose(name, f) {
  let J;
  if (name === 'run' || name === 'sprint') {
    const amp = name === 'sprint' ? 1.2 : 1, ph = f / 8 * Math.PI * 2;
    const fl = Math.abs(Math.sin(ph)) * .9;
    J = body([0, -11.2 - fl], [1.8 * amp, -19 - fl]);
    J.nl = legA(J.hip, Math.sin(ph) * .72 * amp, .25 + 1.45 * Math.max(0, Math.cos(ph)) * amp);
    J.fl = legA(J.hip, Math.sin(ph + Math.PI) * .72 * amp, .25 + 1.45 * Math.max(0, Math.cos(ph + Math.PI)) * amp);
    J.na = armA(J.sh, -Math.sin(ph) * .95 * amp, 1.45);
    J.fa = armA(J.sh, Math.sin(ph) * .95 * amp, 1.45);
  } else if (name === 'idle') {
    const b = f % 2 ? .4 : 0;
    J = body([0, -11.4], [.5, -19.3 + b]);
    J.nl = legA(J.hip, .14, .12); J.fl = legA(J.hip, -.12, .1);
    J.na = armA(J.sh, .18, .45); J.fa = armA(J.sh, -.12, .5);
  } else if (name === 'gk') {
    J = body([0, -9.6], [1.6, -17.4], [1.1, -3.4]);
    J.nl = legA(J.hip, .55, 1.05); J.fl = legA(J.hip, -.25, .95);
    J.na = armA(J.sh, 1.25, .5); J.fa = armA(J.sh, .95, .6);
  } else if (name === 'kick') {
    if (f === 0) { J = body([0, -11.4], [2.2, -19]); J.nl = legA(J.hip, -.95, 1.55); J.fl = legA(J.hip, .18, .25); J.na = armA(J.sh, .9, .6); J.fa = armA(J.sh, -1, .5); }
    else if (f === 1) { J = body([0, -11.4], [-1, -19.3]); J.nl = legA(J.hip, 1.1, .12); J.fl = legA(J.hip, -.08, .2); J.na = armA(J.sh, -1, .5); J.fa = armA(J.sh, 1.3, .3); }
    else { J = body([0, -11.6], [-2, -19]); J.nl = legA(J.hip, 1.55, .05); J.fl = legA(J.hip, -.2, .3); J.na = armA(J.sh, -1.4, .4); J.fa = armA(J.sh, 1.6, .2); }
  } else if (name === 'jump') {
    J = body([0, -12], [2.4, -19.6], [1.9, -3.2]);
    J.nl = legA(J.hip, .45, 1.75); J.fl = legA(J.hip, -.25, 1.5);
    J.na = armA(J.sh, 2.2, .3); J.fa = armA(J.sh, -2.3, -.3);
  } else if (name === 'slide') {
    J = body([-1, -3.6], [-6.4, -8.6], [-1.6, -2.6]);
    J.nl = { knee: [4.5, -2.6], ankle: [10, -1.6], toe: [12.4, -2.4] };
    J.fl = { knee: [2, -6], ankle: [4.2, -1.6], toe: [6.6, -1.4] };
    J.na = { elbow: [-3.4, -11], hand: [-.4, -13] };
    J.fa = { elbow: [-8.6, -5], hand: [-9.4, -1.4] };
  } else if (name === 'dive') {
    J = body([-3, -6], [4.6, -8.4], [3.4, -1.2]);
    J.nl = { knee: [-8.2, -5.4], ankle: [-13.6, -4.6], toe: [-15.6, -5.8] };
    J.fl = { knee: [-8.6, -7.6], ankle: [-13.8, -8.4], toe: [-15.8, -9.6] };
    J.na = { elbow: [8.6, -10.6], hand: [12.6, -11.6] };
    J.fa = { elbow: [8.2, -7.8], hand: [12.4, -8.2] };
  } else if (name === 'down') {
    J = body([-2, -2.2], [6, -2.6], [3.4, -.6]);
    J.nl = { knee: [-7, -2.2], ankle: [-12.4, -1.6], toe: [-13.4, -4] };
    J.fl = { knee: [-6.4, -4.6], ankle: [-11.4, -3.4], toe: [-12.2, -5.8] };
    J.na = { elbow: [5, -6.4], hand: [2.6, -8.4] };
    J.fa = { elbow: [7.6, -1], hand: [10.6, -1] };
  } else if (name === 'cheer') {
    const b = f % 2 ? 1 : 0;
    J = body([0, -11.6 - b], [.4, -19.6 - b]);
    J.nl = legA(J.hip, .2, .2); J.fl = legA(J.hip, -.2, .3);
    J.na = armA(J.sh, 2.75, .2); J.fa = armA(J.sh, -2.75, -.2);
  }
  return J;
}

// ── Rendern
function render(look, name, f) {
  const W = SW, H = SH, buf = new Uint8ClampedArray(W * H * 4);
  const put = (x, y, c) => { if (x < 0 || y < 0 || x >= W || y >= H) return; const i = (y * W + x) * 4; buf[i] = c[0]; buf[i + 1] = c[1]; buf[i + 2] = c[2]; buf[i + 3] = 255; };
  const P = j => [OX + j[0] * SC, OY + j[1] * SC];
  const seg = (a, b, w, col) => {
    a = P(a); b = P(b);
    const x0 = Math.floor(Math.min(a[0], b[0]) - w), x1 = Math.ceil(Math.max(a[0], b[0]) + w);
    const y0 = Math.floor(Math.min(a[1], b[1]) - w), y1 = Math.ceil(Math.max(a[1], b[1]) + w);
    w *= SC;
    const dx = b[0] - a[0], dy = b[1] - a[1], L2 = dx * dx + dy * dy || 1, L = Math.sqrt(L2), r = w / 2;
    for (let y = y0; y <= y1; y++) for (let x = x0; x <= x1; x++) {
      const px = x + .5 - a[0], py = y + .5 - a[1];
      const t = Math.max(0, Math.min(1, (px * dx + py * dy) / L2));
      const cx = px - t * dx, cy = py - t * dy;
      if (cx * cx + cy * cy <= r * r) { const c = col(t, (px * dy - py * dx) / L / SC); if (c) put(x, y, c); }
    }
  };
  const J = pose(name, f);
  const L = look, dk = .72;
  const shirtD = shade(L.shirt, .78), skinD = shade(L.skin, .8);

  const arm = (A, far) => {
    const sl = far ? shirtD : L.shirt, sk = far ? skinD : L.skin;
    const cuff = far ? shade(L.trim, dk) : L.trim;
    seg(J.sh, A.elbow, 2.6, (t, u) => L.gk ? (u > .6 ? shade(sl, 1.1) : sl) : t < .52 ? (u > .7 && !far ? shade(sl, 1.12) : sl) : t < .64 ? cuff : sk);
    seg(A.elbow, A.hand, 2.1, t => L.gk ? (t > .62 ? (far ? shade(L.glove, .85) : L.glove) : sl) : sk);
    if (L.gk) seg(A.hand, A.hand, 3, () => far ? shade(L.glove, .85) : L.glove);
  };
  const leg = (G, far) => {
    const f2 = far ? dk : 1;
    seg(J.hip, G.knee, 3.1, (t, u) => t < .42 ? shade(L.shorts, f2 * (u > .8 ? 1.06 : .95)) : shade(L.skin, (far ? .8 : 1) * (u < -.7 ? .9 : 1)));
    seg(G.knee, G.ankle, 2.5, (t, u) => t < .1 ? shade(L.skin, far ? .8 : 1) : t > .84 ? shade(L.boots, f2) : t < .24 ? shade(L.trim, f2 * .95) : shade(L.socks, f2 * (u < -.6 ? .86 : 1)));
    seg(G.ankle, G.toe, 2.2, (t, u) => u > .5 && t > .3 ? shade(L.boots, f2 * 1.35 + .1) : shade(L.boots, f2));
  };
  const torso = (t, u) => {
    const tr = L.trim, back = u < -1.7;
    let c = L.shirt;
    switch (L.pat) {
      case 's': c = (Math.floor((u + 10) / 1.7) % 2 === 0) ? tr : L.shirt; break;
      case 'h': c = Math.floor(t * 6) % 2 ? tr : L.shirt; break;
      case 'v': c = u < 0 ? tr : L.shirt; break;
      case 'x': c = Math.abs(t * 5.6 - (u + 2.8)) < 1 ? tr : L.shirt; break;
      case 'c': c = t < .13 ? tr : L.shirt; break;
      case 'g': c = t < .13 ? tr : L.shirt; break;
      default: c = t < .1 ? tr : L.shirt;
    }
    if (t > .9) c = shade(c, .82);                                   // Saum
    return back ? shade(c, .78) : u > 1.9 ? shade(c, 1.12) : u > .9 ? shade(c, 1.04) : c;
  };

  arm(J.fa, true);
  leg(J.fl, true);
  // Hose
  const down = [J.hip[0] + (J.hip[0] - J.neck[0]) * .28, J.hip[1] + (J.hip[1] - J.neck[1]) * .28];
  seg(J.hip, down, 5.6, (t, u) => u < -1.8 ? shade(L.shorts, .8) : L.shorts);
  // Oberkörper
  seg(J.neck, J.hip, 6.4, torso);
  leg(J.nl, false);
  // Hals
  seg(J.neck, [J.neck[0] + (J.head[0] - J.neck[0]) * .5, J.neck[1] + (J.head[1] - J.neck[1]) * .5], 2.2, () => skinD);
  arm(J.na, false);
  // Kopf
  const [hx, hy] = P(J.head);
  const st = L.style;
  for (let y = Math.floor(hy - 7); y <= hy + 6; y++) for (let x = Math.floor(hx - 7); x <= hx + 7; x++) {
    const dx = (x + .5 - hx) / SC, dy = (y + .5 - hy) / SC;
    const inHead = (dx * dx) / 7.3 + (dy * dy) / 9.6 <= 1;
    let hairPx = false;
    if (st === 3) hairPx = (dx * dx) / 12 + ((dy + .8) * (dy + .8)) / 11 <= 1 && (dy < -.6 || dx < -.9);
    else if (inHead) {
      if (st === 0) hairPx = dy < -1.4 || (dx < -1.3 && dy < .6);
      if (st === 1) hairPx = dy < -1.2 || (dx < -.9 && dy < 2.6);
      if (st === 2) hairPx = dy < -2.3;
      if (st === 4) hairPx = (dy < -1.6 && Math.abs(dx) < 1.2) || (dx < -1.8 && dy < 0);
      if (st === 5) hairPx = dy < -1.1 || (dx < -1.2 && dy < 1) || (dy < -.4 && dx > 1.2);
    }
    if (st === 4 && dy < -2.6 && dy > -4 && Math.abs(dx) < .9) hairPx = true;
    if (hairPx) put(x, y, dy < -2.6 && dx > -.4 && dx < 1.4 ? shade(L.hair, 1.35) : dx < -1.6 ? shade(L.hair, .8) : L.hair);
    else if (inHead) {
      let c = L.skin;
      if (dx < -1.4) c = skinD;
      if (L.beard && dy > 1.1 && dx > -1.2) c = L.hair;
      put(x, y, c);
    }
  }
  // Auge & Ohr
  const ex = Math.round(hx + 1.3 * SC), ey = Math.round(hy - .4 * SC);
  put(ex, ey, [25, 20, 20]); put(ex - 1, ey, [235, 235, 235]);                 // Auge
  if (st !== 2 || L.beard) put(ex, ey - 1, shade(L.hair, .9)); else put(ex, ey - 1, skinD); // Braue
  put(Math.round(hx - .7 * SC), Math.round(hy + .2 * SC), skinD); put(Math.round(hx - .7 * SC), Math.round(hy + .2 * SC) + 1, skinD); // Ohr
  put(Math.round(hx + 2.3 * SC), Math.round(hy + .5 * SC), shade(L.skin, .82));  // Nase
  if (!L.beard) put(Math.round(hx + 1.5 * SC), Math.round(hy + 1.9 * SC), shade(L.skin, .7));  // Mund

  // Kontur
  const out = new Uint8ClampedArray(buf);
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    const i = (y * W + x) * 4;
    if (buf[i + 3]) continue;
    let n = false;
    for (const [ox, oy] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) { const xx = x + ox, yy = y + oy; if (xx >= 0 && yy >= 0 && xx < W && yy < H && buf[(yy * W + xx) * 4 + 3]) { n = true; break; } }
    if (n) { out[i] = 14; out[i + 1] = 16; out[i + 2] = 22; out[i + 3] = 235; }
  }
  const cv = document.createElement('canvas'); cv.width = W; cv.height = H;
  cv.getContext('2d').putImageData(new ImageData(out, W, H), 0, 0);
  return cv;
}

export function getSprite(look, name, f = 0, flip = false) {
  const key = look.id + '|' + name + '|' + f + '|' + (flip ? 1 : 0);
  let c = cache.get(key);
  if (c) return c;
  if (flip) {
    const src = getSprite(look, name, f, false);
    c = document.createElement('canvas'); c.width = SW; c.height = SH;
    const x = c.getContext('2d'); x.translate(SW, 0); x.scale(-1, 1); x.drawImage(src, 0, 0);
  } else c = render(look, name, f);
  if (cache.size > 3000) cache.clear();
  cache.set(key, c);
  return c;
}

// Für Menüs: hochskaliertes Bild als Data-URL
const urlCache = new Map();
export function spriteURL(look, name = 'idle', f = 0, flip = false) {
  const key = look.id + name + f + flip;
  if (urlCache.has(key)) return urlCache.get(key);
  const s = getSprite(look, name, f, flip), sc = 4;
  const c = document.createElement('canvas'); c.width = SW * sc; c.height = SH * sc;
  const x = c.getContext('2d'); x.imageSmoothingEnabled = false; x.drawImage(s, 0, 0, SW * sc, SH * sc);
  const u = c.toDataURL(); urlCache.set(key, u); return u;
}

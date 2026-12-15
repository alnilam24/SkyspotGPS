// Aussehen der Spieler (deterministisch aus p.face) + Pixel-Porträt
const SKIN = ['#f3d0b0', '#e8b896', '#d29a6e', '#a8704a', '#7a4b2e', '#5a3620'];
const HAIR = ['#1b120b', '#3a2414', '#6b3e1c', '#a86b2d', '#e3c26a', '#c8c8c8', '#8a2a14'];
const BOOTS = ['#151515', '#151515', '#151515', '#f4f4f4', '#7cff4a', '#ff4fd8', '#ff8a1f', '#2fa8ff', '#ffe14a'];

function rng(seed) { let s = Math.abs(Math.floor(seed)) % 233280; return () => ((s = (s * 9301 + 49297) % 233280) / 233280); }

const appCache = new Map();
export function appearance(p) {
  const key = (p.face ?? 1) + ':' + (p.age >= 33 ? 1 : 0);
  if (appCache.has(key)) return appCache.get(key);
  const r = rng((p.face ?? 1) + 7);
  const skinI = Math.floor(r() * SKIN.length);
  let hair = HAIR[Math.floor(r() * HAIR.length)];
  if (p.age >= 33 && r() < .5) hair = '#9a9a9a';
  const style = Math.floor(r() * 6), beard = r() < .3, mous = !beard && r() < .15, brow = r() < .5;
  const boots = BOOTS[Math.floor(r() * BOOTS.length)];
  const a = { skin: SKIN[skinI], skinI, hair, style, beard, mous, brow, boots };
  appCache.set(key, a);
  return a;
}

export function faceSVG(p, kit, size = 48) {
  const { skin, hair, style, beard, mous, brow } = appearance(p);
  const shirt = kit?.shirt || '#4466aa', trim = kit?.trim || '#ffffff';
  const R = [];
  const px = (x, y, w, h, c) => R.push(`<rect x="${x}" y="${y}" width="${w}" height="${h}" fill="${c}"/>`);
  px(0, 0, 16, 16, '#2a3f7a'); px(0, 12, 16, 4, '#22356a');
  px(6, 11, 4, 2, skin); px(2, 13, 12, 3, shirt); px(6, 13, 4, 1, trim); px(7, 13, 2, 1, skin);
  px(4, 3, 8, 8, skin); px(3, 6, 1, 2, skin); px(12, 6, 1, 2, skin);
  if (style === 0) { px(4, 2, 8, 2, hair); px(4, 4, 1, 2, hair); px(11, 4, 1, 2, hair); }
  if (style === 1) { px(4, 2, 8, 2, hair); px(3, 3, 1, 5, hair); px(12, 3, 1, 5, hair); }
  if (style === 2) { px(5, 2, 6, 1, hair); }
  if (style === 3) { px(3, 1, 10, 3, hair); px(3, 4, 1, 3, hair); px(12, 4, 1, 3, hair); }
  if (style === 4) { px(7, 1, 2, 3, hair); px(4, 3, 8, 1, hair); }
  if (style === 5) { px(4, 2, 8, 2, hair); px(4, 4, 3, 1, hair); }
  if (brow) { px(5, 5, 2, 1, hair); px(9, 5, 2, 1, hair); }
  px(5, 6, 2, 1, '#ffffff'); px(9, 6, 2, 1, '#ffffff'); px(6, 6, 1, 1, '#1a1a1a'); px(9, 6, 1, 1, '#1a1a1a');
  px(7, 7, 2, 2, '#00000022');
  if (beard) { px(4, 8, 1, 2, hair); px(11, 8, 1, 2, hair); px(5, 9, 6, 2, hair); px(7, 9, 2, 1, '#8a3a2a'); }
  else { px(6, 9, 4, 1, '#8a3a2a'); if (mous) px(6, 8, 4, 1, hair); }
  return `<svg width="${size}" height="${size}" viewBox="0 0 16 16" shape-rendering="crispEdges" style="flex:none;image-rendering:pixelated">${R.join('')}</svg>`;
}

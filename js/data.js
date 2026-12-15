// Fahrzeugkatalog: wird beim Start aus data/vehicles.json geladen (über 3.000 Automodelle + Motorräder, LKW, Busse).
// Format: [id, Marke, Modell, Typ, Seltenheit 0-4, PS, km/h, 0-100 s, ccm, kg, Nm, Baujahr von, Baujahr bis]
// Werte: ungefähre Angaben einer typischen Motorisierung. Seltenheit: geschätzt aus Marke, Leistung und Alter.
export const VEHICLES = [];
export const BY_ID = {};
export async function loadVehicles() {
  const raw = await (await fetch('data/vehicles.json')).json();
  for (const [id, brand, model, type, rarity, ps, vmax, acc, ccm, kg, nm, y0, y1] of raw) {
    const v = { id, brand, model, type, rarity, ps, vmax, acc, ccm, kg, nm, y0, y1 };
    VEHICLES.push(v); BY_ID[id] = v;
  }
}
export const yearsText = v => !v.y0 ? '' : v.y1 >= 2025 ? `seit ${v.y0}` : v.y0 === v.y1 ? `${v.y0}` : `${v.y0}–${v.y1}`;

// Alte Karten-IDs (erste Spielversion) → neue IDs
export const MIGRATE = {"golf": "vw-golf", "polo": "vw-polo", "passat": "vw-passat", "tiguan": "vw-tiguan", "troc": "vw-t-roc", "corsa": "opel-corsa", "astra": "opel-astra", "fiesta": "ford-fiesta", "focus": "ford-focus", "octavia": "skoda-octavia", "fabia": "skoda-fabia", "bmw3": "bmw-3er", "cklasse": "mercedes-c-klasse", "a4": "audi-a4", "a3": "audi-a3", "leon": "seat-leon", "ibiza": "seat-ibiza", "clio": "renault-clio", "yaris": "toyota-yaris", "i30": "hyundai-i30", "f500": "fiat-500", "sandero": "dacia-sandero", "bmw1": "bmw-1er", "bmw5": "bmw-5er", "x1": "bmw-x1", "x3": "bmw-x3", "aklasse": "mercedes-a-klasse", "eklasse": "mercedes-e-klasse", "glc": "mercedes-glc", "a6": "audi-a6", "q3": "audi-q3", "q5": "audi-q5", "model3": "tesla-model-3", "modely": "tesla-model-y", "id3": "vw-id-3", "id4": "vw-id-4", "sportage": "kia-sportage", "corolla": "toyota-corolla", "kodiaq": "skoda-kodiaq", "superb": "skoda-superb", "p208": "peugeot-208", "p3008": "peugeot-3008", "cx5": "mazda-cx-5", "xc60": "volvo-xc60", "mini": "mini-cooper", "smart": "smart-fortwo", "qashqai": "nissan-qashqai", "tucson": "hyundai-tucson", "formentor": "cupra-formentor", "duster": "dacia-duster", "c3": "citroen-c3", "golfgti": "vw-golf-gti", "golfr": "vw-golf-r", "m3": "bmw-m3", "c63": "mercedes-amg-c-63", "rs6": "audi-rs6", "macan": "porsche-macan", "cayenne": "porsche-cayenne", "gklasse": "mercedes-g-klasse", "defender": "land-rover-defender-110", "rangerover": "land-rover-range-rover", "models": "tesla-model-s", "x5": "bmw-x5", "sklasse": "mercedes-s-klasse", "mustang": "ford-mustang", "wrangler": "jeep-wrangler", "taycan": "porsche-taycan", "a110": "alpine-a110", "gryaris": "toyota-gr-yaris", "mx5": "mazda-mx-5", "abarth": "fiat-595-abarth", "polestar2": "polestar-2", "p911": "porsche-911", "gt3rs": "porsche-911-gt3-rs", "r8": "audi-r8", "amggt": "mercedes-amg-gt", "gtr": "nissan-gt-r", "corvette": "chevrolet-corvette", "urus": "lamborghini-urus", "contgt": "bentley-continental-gt", "vantage": "aston-martin-vantage", "mc20": "maserati-mc20", "emira": "lotus-emira", "cybertruck": "tesla-cybertruck", "cullinan": "rolls-royce-cullinan", "f296": "ferrari-296-gtb", "sf90": "ferrari-sf90-stradale", "huracan": "lamborghini-huracan-evo", "revuelto": "lamborghini-revuelto", "mcl720": "mclaren-720s", "phantom": "rolls-royce-phantom", "chiron": "bugatti-chiron", "huayra": "pagani-huayra", "jesko": "koenigsegg-jesko"};

export const TYPES = {
  car:   { name: 'Autos',      icon: '🚗' },
  moto:  { name: 'Motorräder', icon: '🏍️' },
  truck: { name: 'LKW & Transporter', icon: '🚚' },
  bus:   { name: 'Busse',      icon: '🚌' },
};
// COCO-SSD-Klasse → Spieltyp
export const COCO_TO_TYPE = { car: 'car', motorcycle: 'moto', truck: 'truck', bus: 'bus' };

export const RARITIES = [
  { name: 'Häufig',     color: '#9aa7b8', xp: 10 },
  { name: 'Gewöhnlich', color: '#3ddc84', xp: 25 },
  { name: 'Selten',     color: '#3b9bff', xp: 60 },
  { name: 'Episch',     color: '#b265ff', xp: 150 },
  { name: 'Legendär',   color: '#ffb627', xp: 400 },
];

// Quartett-Kategorien. better: 1 = höher gewinnt, -1 = niedriger gewinnt
export const CATEGORIES = [
  { key: 'ps',     name: 'Leistung',        unit: 'PS',   better: 1,  lvl: 0.04 },
  { key: 'vmax',   name: 'Höchstgeschw.',   unit: 'km/h', better: 1,  lvl: 0.02 },
  { key: 'acc',    name: '0–100 km/h',      unit: 's',    better: -1, lvl: -0.02, dec: 1 },
  { key: 'nm',     name: 'Drehmoment',      unit: 'Nm',   better: 1,  lvl: 0.04 },
  { key: 'ccm',    name: 'Hubraum',         unit: 'ccm',  better: 1,  lvl: 0 },
  { key: 'kg',     name: 'Gewicht',         unit: 'kg',   better: 1,  lvl: 0 },
  { key: 'rarity', name: 'Seltenheit',      unit: '',     better: 1,  lvl: 0 },
];

// Kartenlevel nach Anzahl Fotos
export const LEVEL_AT = [1, 2, 4, 7, 11, 16, 22, 30, 40, 50];
export const cardLevel = count => LEVEL_AT.filter(n => count >= n).length || 1;
export const nextLevelAt = count => LEVEL_AT.find(n => n > count) ?? null;

// Wert einer Karte in einer Kategorie inkl. Level-Bonus
export function statValue(id, lvl, cat) {
  const v = BY_ID[id];
  if (cat.key === 'rarity') return v.rarity;
  const raw = v[cat.key];
  const val = raw * (1 + cat.lvl * (lvl - 1));
  return cat.dec ? Math.round(val * 10) / 10 : Math.round(val);
}
export function statText(id, lvl, cat) {
  if (cat.key === 'rarity') return RARITIES[BY_ID[id].rarity].name;
  const n = statValue(id, lvl, cat);
  return (cat.dec ? n.toFixed(1).replace('.', ',') : n.toLocaleString('de-DE')) + (cat.unit ? ' ' + cat.unit : '');
}

// Spielerlevel aus XP
export const playerLevel = xp => Math.floor(Math.sqrt(xp / 50)) + 1;
export const xpForLevel = lvl => 50 * (lvl - 1) ** 2;

// Gleiches Modell erst nach dieser Pause wieder fotografieren (gegen Spam)
export const COOLDOWN_MS = 3 * 60 * 1000;
export const STARTER_IDS = ['vw-golf', 'opel-corsa', 'ford-fiesta', 'skoda-octavia', 'cb500'];

// Deterministischer Zufall (für Kategorien in Online-Duellen)
export function seededRandom(seedStr) {
  let h = 1779033703 ^ seedStr.length;
  for (let i = 0; i < seedStr.length; i++) { h = Math.imul(h ^ seedStr.charCodeAt(i), 3432918353); h = (h << 13) | (h >>> 19); }
  return () => { h = Math.imul(h ^ (h >>> 16), 2246822507); h = Math.imul(h ^ (h >>> 13), 3266489909); return ((h ^= h >>> 16) >>> 0) / 4294967296; };
}
export function roundCategory(seed, round) {
  return CATEGORIES[Math.floor(seededRandom(seed + ':' + round)() * CATEGORIES.length)];
}

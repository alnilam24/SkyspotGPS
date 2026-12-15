// Fahrzeugkatalog. Werte sind ungefähre Angaben einer typischen Version.
// [id, Marke, Modell, Typ, Seltenheit 0-4, PS, km/h, 0-100 s, ccm, kg, Nm]
const RAW = [
  // ── Autos: häufig
  ['golf','VW','Golf','car',0,150,224,8.5,1498,1350,250],
  ['polo','VW','Polo','car',0,95,187,10.8,999,1150,175],
  ['passat','VW','Passat','car',0,150,220,8.9,1498,1550,250],
  ['tiguan','VW','Tiguan','car',0,150,205,9.4,1498,1600,250],
  ['troc','VW','T-Roc','car',0,150,212,8.5,1498,1400,250],
  ['corsa','Opel','Corsa','car',0,100,194,9.9,1199,1150,205],
  ['astra','Opel','Astra','car',0,130,210,9.6,1199,1350,230],
  ['fiesta','Ford','Fiesta','car',0,100,183,10.5,999,1150,170],
  ['focus','Ford','Focus','car',0,125,206,9.9,999,1350,210],
  ['octavia','Skoda','Octavia','car',0,150,230,8.5,1498,1400,250],
  ['fabia','Skoda','Fabia','car',0,95,195,10.6,999,1150,175],
  ['bmw3','BMW','3er','car',0,184,235,7.1,1998,1550,300],
  ['cklasse','Mercedes','C-Klasse','car',0,204,246,7.3,1999,1650,300],
  ['a4','Audi','A4','car',0,150,225,8.9,1984,1500,270],
  ['a3','Audi','A3','car',0,150,232,8.4,1498,1350,250],
  ['leon','Seat','Leon','car',0,150,220,8.4,1498,1350,250],
  ['ibiza','Seat','Ibiza','car',0,95,193,10.9,999,1150,175],
  ['clio','Renault','Clio','car',0,90,180,12.2,999,1100,160],
  ['yaris','Toyota','Yaris','car',0,116,175,9.7,1490,1100,120],
  ['i30','Hyundai','i30','car',0,140,210,8.9,1482,1350,253],
  ['f500','Fiat','500','car',0,70,167,13.8,999,900,92],
  ['sandero','Dacia','Sandero','car',0,90,177,11.7,999,1100,160],
  // ── Autos: gewöhnlich
  ['bmw1','BMW','1er','car',1,136,213,8.5,1499,1400,230],
  ['bmw5','BMW','5er','car',1,208,238,7.5,1998,1800,400],
  ['x1','BMW','X1','car',1,170,218,8.0,1499,1650,280],
  ['x3','BMW','X3','car',1,208,215,7.8,1998,1850,330],
  ['aklasse','Mercedes','A-Klasse','car',1,163,230,8.0,1332,1400,270],
  ['eklasse','Mercedes','E-Klasse','car',1,204,240,7.5,1999,1800,320],
  ['glc','Mercedes','GLC','car',1,204,219,7.9,1999,1900,320],
  ['a6','Audi','A6','car',1,204,241,7.6,1984,1750,340],
  ['q3','Audi','Q3','car',1,150,207,9.2,1498,1550,250],
  ['q5','Audi','Q5','car',1,204,222,7.6,1984,1850,340],
  ['model3','Tesla','Model 3','car',1,283,201,6.1,0,1760,420],
  ['modely','Tesla','Model Y','car',1,299,217,5.9,0,1900,420],
  ['id3','VW','ID.3','car',1,204,160,7.3,0,1800,310],
  ['id4','VW','ID.4','car',1,286,180,6.7,0,2100,460],
  ['sportage','Kia','Sportage','car',1,150,191,9.9,1598,1600,250],
  ['corolla','Toyota','Corolla','car',1,140,180,9.1,1798,1400,185],
  ['kodiaq','Skoda','Kodiaq','car',1,150,207,9.7,1498,1700,250],
  ['superb','Skoda','Superb','car',1,204,238,7.4,1984,1600,320],
  ['p208','Peugeot','208','car',1,100,188,9.9,1199,1150,205],
  ['p3008','Peugeot','3008','car',1,136,188,10.2,1199,1600,230],
  ['cx5','Mazda','CX-5','car',1,165,201,9.9,2488,1550,213],
  ['xc60','Volvo','XC60','car',1,250,180,6.9,1969,1900,350],
  ['mini','Mini','Cooper','car',1,136,210,7.9,1499,1250,220],
  ['smart','Smart','fortwo','car',1,82,130,11.6,0,1100,160],
  ['qashqai','Nissan','Qashqai','car',1,158,199,9.2,1332,1450,260],
  ['tucson','Hyundai','Tucson','car',1,160,191,9.6,1598,1600,265],
  ['formentor','Cupra','Formentor','car',1,150,204,8.9,1498,1450,250],
  ['duster','Dacia','Duster','car',1,130,187,10.2,1199,1300,230],
  ['c3','Citroën','C3','car',1,110,188,10.3,1199,1150,205],
  // ── Autos: selten
  ['golfgti','VW','Golf GTI','car',2,265,250,5.9,1984,1450,370],
  ['golfr','VW','Golf R','car',2,333,250,4.6,1984,1550,420],
  ['m3','BMW','M3','car',2,510,250,3.9,2993,1730,650],
  ['c63','Mercedes-AMG','C 63','car',2,680,280,3.4,1991,2100,1020],
  ['rs6','Audi','RS 6','car',2,630,305,3.4,3996,2100,850],
  ['macan','Porsche','Macan','car',2,265,232,6.4,1984,1850,400],
  ['cayenne','Porsche','Cayenne','car',2,353,248,6.0,2995,2050,500],
  ['gklasse','Mercedes','G-Klasse','car',2,449,210,5.4,2999,2550,560],
  ['defender','Land Rover','Defender','car',2,300,191,7.0,2996,2350,650],
  ['rangerover','Land Rover','Range Rover','car',2,400,242,5.8,2996,2500,550],
  ['models','Tesla','Model S','car',2,670,250,3.2,0,2100,900],
  ['x5','BMW','X5','car',2,381,250,5.5,2998,2200,520],
  ['sklasse','Mercedes','S-Klasse','car',2,367,250,5.4,2999,2100,500],
  ['mustang','Ford','Mustang','car',2,446,250,4.9,5038,1800,540],
  ['wrangler','Jeep','Wrangler','car',2,272,177,7.6,1995,2000,400],
  ['taycan','Porsche','Taycan','car',2,408,230,4.8,0,2200,345],
  ['a110','Alpine','A110','car',2,252,250,4.5,1798,1100,320],
  ['gryaris','Toyota','GR Yaris','car',2,280,230,5.5,1618,1280,390],
  ['mx5','Mazda','MX-5','car',2,184,219,6.5,1998,1050,205],
  ['abarth','Abarth','595','car',2,165,218,6.7,1368,1100,230],
  ['polestar2','Polestar','2','car',2,421,205,4.5,0,2100,740],
  // ── Autos: episch
  ['p911','Porsche','911','car',3,394,294,4.1,2981,1550,450],
  ['gt3rs','Porsche','911 GT3 RS','car',3,525,296,3.2,3996,1450,465],
  ['r8','Audi','R8','car',3,620,331,3.1,5204,1600,580],
  ['amggt','Mercedes-AMG','GT','car',3,585,315,3.2,3982,1900,800],
  ['gtr','Nissan','GT-R','car',3,570,315,2.8,3799,1750,637],
  ['corvette','Chevrolet','Corvette','car',3,482,296,3.5,6162,1650,613],
  ['urus','Lamborghini','Urus','car',3,666,306,3.3,3996,2200,850],
  ['contgt','Bentley','Continental GT','car',3,659,335,3.6,5950,2250,900],
  ['vantage','Aston Martin','Vantage','car',3,665,325,3.5,3982,1600,800],
  ['mc20','Maserati','MC20','car',3,630,325,2.9,3000,1500,730],
  ['emira','Lotus','Emira','car',3,406,290,4.3,3456,1400,420],
  ['cybertruck','Tesla','Cybertruck','car',3,600,209,4.1,0,3100,1000],
  ['cullinan','Rolls-Royce','Cullinan','car',3,571,250,5.2,6749,2750,850],
  // ── Autos: legendär
  ['f296','Ferrari','296 GTB','car',4,830,330,2.9,2992,1470,740],
  ['sf90','Ferrari','SF90 Stradale','car',4,1000,340,2.5,3990,1570,800],
  ['huracan','Lamborghini','Huracán','car',4,640,325,2.9,5204,1420,600],
  ['revuelto','Lamborghini','Revuelto','car',4,1015,350,2.5,6498,1770,725],
  ['mcl720','McLaren','720S','car',4,720,341,2.9,3994,1420,770],
  ['phantom','Rolls-Royce','Phantom','car',4,571,250,5.4,6749,2600,900],
  ['chiron','Bugatti','Chiron','car',4,1500,420,2.4,7993,1995,1600],
  ['huayra','Pagani','Huayra','car',4,800,383,2.8,5980,1350,1100],
  ['jesko','Koenigsegg','Jesko','car',4,1600,480,2.5,5065,1420,1500],
  // ── Motorräder
  ['cb500','Honda','CB500F','moto',0,48,190,4.9,471,190,43],
  ['mt07','Yamaha','MT-07','moto',0,73,214,3.9,689,184,67],
  ['z650','Kawasaki','Z650','moto',0,68,206,4.0,649,187,64],
  ['vespa','Vespa','GTS 300','moto',0,24,129,9.0,278,160,26],
  ['duke390','KTM','390 Duke','moto',0,45,167,5.0,399,165,39],
  ['gs1300','BMW','R 1300 GS','moto',1,145,225,3.4,1300,237,149],
  ['mt09','Yamaha','MT-09','moto',1,119,230,3.2,890,193,93],
  ['z900','Kawasaki','Z900','moto',1,125,240,3.1,948,212,98],
  ['striple','Triumph','Street Triple','moto',1,120,240,3.3,765,189,80],
  ['sportster','Harley-Davidson','Sportster S','moto',1,121,210,3.6,1252,228,125],
  ['africa','Honda','Africa Twin','moto',1,102,200,3.9,1084,231,112],
  ['monster','Ducati','Monster','moto',1,111,230,3.4,937,188,93],
  ['s1000rr','BMW','S 1000 RR','moto',2,210,303,2.9,999,197,113],
  ['fatboy','Harley-Davidson','Fat Boy','moto',2,103,180,4.5,1868,317,155],
  ['r18','BMW','R 18','moto',2,91,180,4.8,1802,345,158],
  ['hayabusa','Suzuki','Hayabusa','moto',2,190,299,2.9,1340,264,150],
  ['goldwing','Honda','Gold Wing','moto',2,126,200,5.0,1833,390,170],
  ['panigale','Ducati','Panigale V4','moto',3,215,299,2.6,1103,191,123],
  ['h2','Kawasaki','Ninja H2','moto',4,231,337,2.5,998,238,141],
  // ── LKW, Transporter & Pickups
  ['sprinter','Mercedes','Sprinter','truck',0,150,160,12.0,1950,2500,400],
  ['transporter','VW','Transporter','truck',0,150,180,10.5,1968,2000,340],
  ['transit','Ford','Transit','truck',0,170,170,11.5,1995,2300,405],
  ['actros','Mercedes','Actros','truck',0,530,90,35,12800,8000,2600],
  ['tgx','MAN','TGX','truck',0,510,90,35,12400,8000,2500],
  ['volvofh','Volvo','FH','truck',0,500,90,35,12800,8200,2500],
  ['dafxf','DAF','XF','truck',0,480,90,36,12900,7900,2500],
  ['crafter','VW','Crafter','truck',1,177,170,11.0,1968,2400,410],
  ['scaniar','Scania','R-Serie','truck',1,500,90,35,12700,8100,2550],
  ['sway','Iveco','S-Way','truck',1,490,90,36,12900,8000,2300],
  ['hilux','Toyota','Hilux','truck',1,204,175,10.0,2755,2200,500],
  ['unimog','Mercedes','Unimog','truck',2,299,90,30,7700,7500,1200],
  ['ram','RAM','1500','truck',2,401,180,6.3,5654,2500,556],
  ['scania770','Scania','770 S V8','truck',3,770,90,28,16400,8800,3700],
  ['semi','Tesla','Semi','truck',4,1000,105,20,0,10000,4000],
  // ── Busse
  ['citaro','Mercedes','Citaro','bus',0,299,80,30,7700,12000,1200],
  ['lionscity','MAN',"Lion's City",'bus',1,330,80,30,9000,12000,1550],
  ['volvo9700','Volvo','9700','bus',1,460,100,30,12800,16000,2400],
  ['setra','Setra','TopClass','bus',2,476,100,30,12800,18000,2500],
];

export const VEHICLES = RAW.map(([id, brand, model, type, rarity, ps, vmax, acc, ccm, kg, nm]) =>
  ({ id, brand, model, type, rarity, ps, vmax, acc, ccm, kg, nm }));
export const BY_ID = Object.fromEntries(VEHICLES.map(v => [v.id, v]));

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
export const STARTER_IDS = ['golf', 'corsa', 'fiesta', 'octavia', 'cb500'];

// Deterministischer Zufall (für Kategorien in Online-Duellen)
export function seededRandom(seedStr) {
  let h = 1779033703 ^ seedStr.length;
  for (let i = 0; i < seedStr.length; i++) { h = Math.imul(h ^ seedStr.charCodeAt(i), 3432918353); h = (h << 13) | (h >>> 19); }
  return () => { h = Math.imul(h ^ (h >>> 16), 2246822507); h = Math.imul(h ^ (h >>> 13), 3266489909); return ((h ^= h >>> 16) >>> 0) / 4294967296; };
}
export function roundCategory(seed, round) {
  return CATEGORIES[Math.floor(seededRandom(seed + ':' + round)() * CATEGORIES.length)];
}

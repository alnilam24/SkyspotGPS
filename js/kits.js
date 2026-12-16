// Vereinsfarben nach Stadt (traditionelle Farben, Retro-Stil).
// Format: [Trikot, Zweitfarbe, Muster, Hose, Stutzen]  Muster: p=einfarbig, s=Streifen, h=Ringel, v=halbe/halbe, x=Schärpe, c=Kragen/Ärmel
const K = {
  // Deutschland
  'München':['#d4202c','#ffffff','c','#d4202c','#d4202c'], 'Dortmund':['#ffd600','#111111','c','#111111','#ffd600'],
  'Berlin':['#1f4ea8','#ffffff','v','#ffffff','#1f4ea8'], 'Hamburg':['#ffffff','#1a3d8f','c','#d4202c','#1a3d8f'],
  'Leverkusen':['#e3001b','#111111','c','#111111','#e3001b'], 'Leipzig':['#ffffff','#d4202c','c','#ffffff','#ffffff'],
  'Frankfurt':['#111111','#e3001b','c','#ffffff','#111111'], 'Stuttgart':['#ffffff','#d4202c','x','#ffffff','#ffffff'],
  'Köln':['#ffffff','#d4202c','c','#ffffff','#ffffff'], 'Gladbach':['#ffffff','#111111','c','#ffffff','#ffffff'],
  'Bremen':['#1e8a3c','#ffffff','c','#1e8a3c','#1e8a3c'], 'Wolfsburg':['#65b32e','#ffffff','c','#ffffff','#65b32e'],
  'Freiburg':['#d4202c','#111111','c','#111111','#d4202c'], 'Hoffenheim':['#1a5bb5','#ffffff','c','#1a5bb5','#1a5bb5'],
  'Mainz':['#d4202c','#ffffff','c','#ffffff','#d4202c'], 'Augsburg':['#ffffff','#d4202c','h','#ffffff','#1e8a3c'],
  'Bochum':['#1c4da1','#ffffff','c','#1c4da1','#1c4da1'], 'Schalke':['#0b4da2','#ffffff','c','#ffffff','#0b4da2'],
  'Hannover':['#1e8a3c','#111111','c','#111111','#1e8a3c'], 'Nürnberg':['#a3192e','#111111','c','#111111','#a3192e'],
  'Kaiserslautern':['#d4202c','#ffffff','c','#d4202c','#d4202c'], 'Düsseldorf':['#d4202c','#ffffff','c','#ffffff','#d4202c'],
  'Karlsruhe':['#1c4da1','#ffffff','c','#ffffff','#1c4da1'], 'Bielefeld':['#1c4da1','#111111','c','#111111','#ffffff'],
  'Kiel':['#1c4da1','#ffffff','c','#ffffff','#d4202c'], 'Darmstadt':['#1c4da1','#ffffff','c','#ffffff','#1c4da1'],
  'Paderborn':['#1c4da1','#111111','c','#111111','#1c4da1'], 'Fürth':['#1e8a3c','#ffffff','c','#ffffff','#1e8a3c'],
  'Braunschweig':['#ffd600','#1c4da1','c','#1c4da1','#ffd600'], 'Rostock':['#ffffff','#1c4da1','c','#1c4da1','#ffffff'],
  'Magdeburg':['#1c4da1','#ffffff','c','#ffffff','#1c4da1'], 'Dresden':['#ffd600','#111111','c','#111111','#ffd600'],
  'Heidenheim':['#d4202c','#1c4da1','c','#d4202c','#d4202c'], 'Elversberg':['#ffffff','#111111','c','#111111','#ffffff'],
  'Münster':['#1e8a3c','#ffffff','c','#111111','#1e8a3c'], 'Osnabrück':['#6b2c91','#ffffff','c','#ffffff','#6b2c91'],
  'Aachen':['#ffd600','#111111','c','#111111','#ffd600'], 'Essen':['#d4202c','#ffffff','c','#ffffff','#d4202c'],
  'Duisburg':['#1c4da1','#ffffff','h','#ffffff','#1c4da1'], 'Ulm':['#ffffff','#111111','c','#111111','#ffffff'],
  // England
  'Manchester':['#d4202c','#ffffff','c','#ffffff','#111111'], 'Liverpool':['#c8102e','#ffffff','c','#c8102e','#c8102e'],
  'London':['#ef0107','#ffffff','c','#ffffff','#ef0107'], 'Birmingham':['#7a1e3c','#8ac6ec','c','#ffffff','#8ac6ec'],
  'Newcastle':['#ffffff','#111111','s','#111111','#111111'], 'Leeds':['#ffffff','#1c4da1','c','#ffffff','#ffffff'],
  'Sheffield':['#d4202c','#ffffff','s','#111111','#d4202c'], 'Nottingham':['#d4202c','#ffffff','c','#ffffff','#d4202c'],
  'Leicester':['#003090','#ffffff','c','#ffffff','#003090'], 'Southampton':['#d4202c','#ffffff','s','#111111','#ffffff'],
  'Brighton':['#0057b8','#ffffff','s','#0057b8','#ffffff'], 'Wolverhampton':['#fdb913','#111111','c','#111111','#fdb913'],
  'Bournemouth':['#d4202c','#111111','s','#111111','#111111'], 'Brentford':['#d4202c','#ffffff','s','#111111','#d4202c'],
  'Burnley':['#6c1d45','#99d6ea','c','#ffffff','#6c1d45'], 'Everton':['#003399','#ffffff','c','#ffffff','#ffffff'],
  'Fulham':['#ffffff','#111111','c','#111111','#ffffff'], 'Ipswich':['#1c4da1','#ffffff','c','#ffffff','#1c4da1'],
  'Norwich':['#fff200','#00a650','c','#00a650','#fff200'], 'Middlesbrough':['#d4202c','#ffffff','c','#ffffff','#d4202c'],
  'Sunderland':['#d4202c','#ffffff','s','#111111','#111111'], 'Stoke':['#d4202c','#ffffff','s','#ffffff','#ffffff'],
  'Derby':['#ffffff','#111111','c','#111111','#ffffff'], 'Coventry':['#87ceeb','#ffffff','c','#ffffff','#87ceeb'],
  'Bristol':['#d4202c','#ffffff','c','#ffffff','#d4202c'], 'Cardiff':['#0070b5','#ffffff','c','#ffffff','#0070b5'],
  'Swansea':['#ffffff','#111111','c','#ffffff','#ffffff'], 'Hull':['#f5a12d','#111111','s','#111111','#f5a12d'],
  'Blackburn':['#1c4da1','#ffffff','v','#ffffff','#1c4da1'], 'Preston':['#ffffff','#1c2d5a','c','#1c2d5a','#ffffff'],
  'Watford':['#fbee23','#d4202c','c','#d4202c','#fbee23'], 'Reading':['#1c4da1','#ffffff','h','#ffffff','#1c4da1'],
  'Portsmouth':['#1c4da1','#ffffff','c','#ffffff','#d4202c'], 'Plymouth':['#00664b','#ffffff','c','#ffffff','#00664b'],
  'Luton':['#f78f1e','#1c2d5a','c','#ffffff','#f78f1e'], 'Millwall':['#1c2d5a','#ffffff','c','#ffffff','#1c2d5a'],
  'Oxford':['#ffd600','#1c2d5a','c','#1c2d5a','#ffd600'], 'Bolton':['#ffffff','#1c2d5a','c','#1c2d5a','#ffffff'],
  'Wigan':['#1c4da1','#ffffff','s','#1c4da1','#ffffff'], 'Barnsley':['#d4202c','#ffffff','c','#ffffff','#d4202c'],
  // Spanien
  'Madrid':['#ffffff','#5c2d91','c','#ffffff','#ffffff'], 'Barcelona':['#a50044','#004d98','s','#004d98','#004d98'],
  'Sevilla':['#ffffff','#d4202c','c','#ffffff','#ffffff'], 'Valencia':['#ffffff','#111111','c','#111111','#ffffff'],
  'Bilbao':['#d4202c','#ffffff','s','#111111','#111111'], 'San Sebastián':['#1c4da1','#ffffff','s','#ffffff','#1c4da1'],
  'Villarreal':['#fff200','#1c4da1','c','#fff200','#fff200'], 'Vigo':['#8ac6ec','#ffffff','c','#ffffff','#8ac6ec'],
  'Málaga':['#1c4da1','#ffffff','s','#1c4da1','#1c4da1'], 'Getafe':['#1c4da1','#ffffff','c','#1c4da1','#1c4da1'],
  'Pamplona':['#d4202c','#1c2d5a','c','#1c2d5a','#1c2d5a'], 'Girona':['#d4202c','#ffffff','s','#ffffff','#d4202c'],
  'Palma':['#d4202c','#111111','c','#111111','#111111'], 'Las Palmas':['#ffe600','#1c4da1','c','#1c4da1','#ffe600'],
  'Cádiz':['#ffe600','#1c4da1','c','#1c4da1','#ffe600'], 'Granada':['#d4202c','#ffffff','h','#1c4da1','#ffffff'],
  'Valladolid':['#6b2c91','#ffffff','s','#ffffff','#6b2c91'], 'Almería':['#d4202c','#ffffff','s','#ffffff','#d4202c'],
  'Vitoria':['#1c4da1','#ffffff','s','#ffffff','#1c4da1'], 'Gijón':['#d4202c','#ffffff','s','#1c4da1','#1c4da1'],
  'Oviedo':['#1c4da1','#ffffff','c','#ffffff','#1c4da1'], 'Zaragoza':['#ffffff','#1c4da1','c','#1c4da1','#ffffff'],
  'Santander':['#1e8a3c','#ffffff','c','#ffffff','#1e8a3c'], 'La Coruña':['#1c4da1','#ffffff','s','#1c4da1','#ffffff'],
  'Elche':['#ffffff','#1e8a3c','x','#ffffff','#ffffff'], 'Alicante':['#1c4da1','#ffffff','s','#1c4da1','#1c4da1'],
  'Tenerife':['#ffffff','#1c4da1','c','#1c4da1','#ffffff'], 'Huesca':['#1c4da1','#a3192e','s','#1c4da1','#1c4da1'],
  'Leganés':['#1c4da1','#ffffff','s','#1c4da1','#1c4da1'], 'Burgos':['#ffffff','#111111','c','#111111','#ffffff'],
  'Córdoba':['#1e8a3c','#ffffff','s','#ffffff','#1e8a3c'], 'Murcia':['#d4202c','#ffffff','c','#1c4da1','#d4202c'],
  'Albacete':['#ffffff','#111111','c','#111111','#ffffff'], 'Eibar':['#1c4da1','#a3192e','s','#1c4da1','#1c4da1'],
  'Ferrol':['#ffffff','#6b2c91','c','#111111','#ffffff'], 'Mirandés':['#d4202c','#111111','c','#111111','#d4202c'],
  'Castellón':['#111111','#ffffff','s','#111111','#111111'], 'Huelva':['#ffffff','#1c4da1','s','#1c4da1','#ffffff'],
  'Salamanca':['#ffffff','#111111','c','#111111','#ffffff'], 'Badajoz':['#ffffff','#111111','c','#111111','#ffffff'],
  // Italien
  'Mailand':['#d4202c','#111111','s','#ffffff','#111111'], 'Turin':['#ffffff','#111111','s','#ffffff','#ffffff'],
  'Rom':['#8e1f2f','#f0bc42','c','#ffffff','#111111'], 'Neapel':['#12a0d7','#ffffff','c','#ffffff','#12a0d7'],
  'Bergamo':['#1c4da1','#111111','s','#111111','#111111'], 'Florenz':['#6b2c91','#ffffff','c','#ffffff','#6b2c91'],
  'Bologna':['#a3192e','#1c2d5a','s','#ffffff','#1c2d5a'], 'Genua':['#a3192e','#1c4da1','v','#ffffff','#1c4da1'],
  'Udine':['#ffffff','#111111','s','#111111','#ffffff'], 'Verona':['#ffd600','#1c4da1','c','#1c4da1','#1c4da1'],
  'Lecce':['#ffd600','#d4202c','s','#1c4da1','#d4202c'], 'Empoli':['#1c4da1','#ffffff','c','#1c4da1','#1c4da1'],
  'Monza':['#d4202c','#ffffff','c','#ffffff','#d4202c'], 'Cagliari':['#a3192e','#1c4da1','v','#ffffff','#1c4da1'],
  'Parma':['#ffffff','#111111','x','#ffffff','#ffffff'], 'Como':['#1c4da1','#ffffff','c','#ffffff','#1c4da1'],
  'Venedig':['#111111','#f78f1e','c','#111111','#111111'], 'Sassuolo':['#1e8a3c','#111111','s','#111111','#111111'],
  'Salerno':['#8e1f2f','#ffffff','c','#8e1f2f','#8e1f2f'], 'Frosinone':['#ffd600','#1c4da1','c','#1c4da1','#ffd600'],
  'Bari':['#ffffff','#d4202c','c','#ffffff','#ffffff'], 'Palermo':['#f5a7c4','#111111','c','#111111','#111111'],
  'Cremona':['#d4202c','#888888','s','#ffffff','#d4202c'], 'Brescia':['#1c4da1','#ffffff','c','#ffffff','#1c4da1'],
  'Pisa':['#111111','#1c4da1','s','#111111','#111111'], 'Modena':['#ffd600','#1c4da1','c','#1c4da1','#ffd600'],
  'Catanzaro':['#ffd600','#d4202c','v','#d4202c','#ffd600'], 'Spezia':['#ffffff','#111111','c','#111111','#ffffff'],
  'Reggio':['#8e1f2f','#ffffff','c','#ffffff','#8e1f2f'], 'Cosenza':['#d4202c','#1c4da1','s','#1c4da1','#d4202c'],
  'Ferrara':['#ffffff','#1c4da1','s','#1c4da1','#ffffff'], 'Perugia':['#d4202c','#ffffff','c','#ffffff','#d4202c'],
  'Ascoli':['#111111','#ffffff','s','#111111','#111111'], 'Pescara':['#ffffff','#1c4da1','s','#ffffff','#ffffff'],
  'Triest':['#d4202c','#ffffff','c','#ffffff','#d4202c'], 'Vicenza':['#d4202c','#ffffff','s','#ffffff','#d4202c'],
  'Padua':['#ffffff','#d4202c','c','#ffffff','#ffffff'], 'Catania':['#d4202c','#1c4da1','s','#1c4da1','#1c4da1'],
  'Livorno':['#8e1f2f','#ffffff','c','#8e1f2f','#8e1f2f'], 'Ancona':['#d4202c','#ffffff','c','#d4202c','#d4202c'],
  // Frankreich
  'Paris':['#ffd600','#1c2d5a','c','#1c2d5a','#ffd600'], 'Marseille':['#ffffff','#2fa8e0','c','#ffffff','#ffffff'],
  'Lyon':['#ffffff','#1c4da1','c','#ffffff','#ffffff'], 'Monaco':['#d4202c','#ffffff','v','#ffffff','#d4202c'],
  'Lille':['#d4202c','#1c2d5a','c','#1c2d5a','#d4202c'], 'Nizza':['#d4202c','#111111','s','#111111','#111111'],
  'Rennes':['#d4202c','#111111','c','#111111','#111111'], 'Lens':['#ffd600','#d4202c','c','#111111','#d4202c'],
  'Nantes':['#ffd600','#1e8a3c','c','#ffd600','#ffd600'], 'Straßburg':['#1c4da1','#ffffff','c','#ffffff','#1c4da1'],
  'Montpellier':['#1c2d5a','#f78f1e','c','#1c2d5a','#1c2d5a'], 'Toulouse':['#6b2c91','#ffffff','c','#6b2c91','#6b2c91'],
  'Reims':['#d4202c','#ffffff','c','#ffffff','#d4202c'], 'Brest':['#d4202c','#ffffff','c','#ffffff','#d4202c'],
  'Lorient':['#f78f1e','#111111','c','#111111','#f78f1e'], 'Metz':['#8e1f2f','#ffffff','c','#8e1f2f','#8e1f2f'],
  'Le Havre':['#8ac6ec','#1c2d5a','v','#1c2d5a','#8ac6ec'], 'Auxerre':['#ffffff','#1c4da1','c','#ffffff','#ffffff'],
  'Angers':['#111111','#ffffff','s','#111111','#111111'], 'Saint-Étienne':['#1e8a3c','#ffffff','c','#ffffff','#1e8a3c'],
  'Bordeaux':['#1c2d5a','#ffffff','c','#ffffff','#1c2d5a'], 'Caen':['#1c4da1','#d4202c','s','#1c4da1','#d4202c'],
  'Guingamp':['#d4202c','#111111','c','#111111','#d4202c'], 'Grenoble':['#1c4da1','#ffffff','c','#ffffff','#1c4da1'],
  'Amiens':['#ffffff','#111111','c','#111111','#ffffff'], 'Ajaccio':['#d4202c','#ffffff','c','#ffffff','#d4202c'],
  'Bastia':['#1c4da1','#ffffff','c','#ffffff','#1c4da1'], 'Troyes':['#1c4da1','#ffffff','c','#ffffff','#1c4da1'],
  'Dijon':['#d4202c','#ffffff','c','#ffffff','#d4202c'], 'Nîmes':['#d4202c','#ffffff','c','#ffffff','#d4202c'],
  'Valenciennes':['#d4202c','#ffffff','c','#ffffff','#d4202c'], 'Rodez':['#d4202c','#ffd600','c','#d4202c','#d4202c'],
  'Pau':['#ffd600','#1c4da1','c','#1c4da1','#ffd600'], 'Laval':['#f78f1e','#111111','c','#111111','#f78f1e'],
  'Quevilly':['#d4202c','#ffd600','c','#d4202c','#d4202c'], 'Annecy':['#d4202c','#ffffff','c','#ffffff','#d4202c'],
  'Dunkerque':['#1c4da1','#ffffff','c','#ffffff','#1c4da1'], 'Sochaux':['#ffd600','#1c4da1','c','#1c4da1','#ffd600'],
  'Nancy':['#d4202c','#ffffff','x','#ffffff','#d4202c'], 'Le Mans':['#d4202c','#ffd600','c','#d4202c','#d4202c'],
};
const ALT = ['#ffffff', '#111111', '#ffd600', '#1c4da1', '#ff7a1a', '#6a2a9a', '#13a35a', '#9ad8ff'];
export function kitFor(city) {
  const k = K[city] || ['#888888', '#ffffff', 'c', '#ffffff', '#888888'];
  return { shirt: k[0], trim: k[1], pat: k[2], shorts: k[3], socks: k[4] };
}
// Ausweichtrikot, falls sich Farben zu ähnlich sind
// Farben, die ein Trikot auf dem Platz prägen (Muster zählen mit)
const dominant = k => ['s', 'h', 'v', 'x'].includes(k.pat) ? [k.shirt, k.trim] : [k.shirt];
const clash = (a, b) => dominant(a).some(x => dominant(b).some(y => colorDist(x, y) < 150));
export function awayKit(kit, avoid = null) {
  // Farbe mit dem größten Abstand zu allem, was verwechselt werden könnte
  const others = [kit.shirt, ...(avoid ? dominant(avoid) : [])];
  const score = c => Math.min(...others.map(x => colorDist(x, c)));
  const alt = ALT.reduce((a, c) => score(c) > score(a) ? c : a, ALT[0]);
  const trim = colorDist(alt, kit.shirt) > 120 ? kit.shirt : '#111111';
  return { shirt: alt, trim, pat: 'c', shorts: alt === '#111111' ? '#111111' : trim, socks: alt };
}
export function colorDist(a, b) {
  const h = c => [1, 3, 5].map(i => parseInt(c.slice(i, i + 2), 16)), x = h(a), y = h(b);
  return Math.hypot(x[0] - y[0], x[1] - y[1], x[2] - y[2]);
}
export function kitsForMatch(home, away) {
  const b = clash(home, away) ? awayKit(away, home) : away;
  return [home, b];
}
// Vereinswappen als kleines SVG (Schild in Vereinsfarben)
export function crestSVG(kit, size = 32, letter = '') {
  const pat = kit.pat === 's' ? `<rect x="5" y="3" width="3" height="11" fill="${kit.trim}"/><rect x="11" y="3" width="3" height="11" fill="${kit.trim}"/>`
    : kit.pat === 'h' ? `<rect x="2" y="6" width="15" height="3" fill="${kit.trim}"/>`
    : kit.pat === 'v' ? `<rect x="9" y="2" width="8" height="13" fill="${kit.trim}"/>`
    : kit.pat === 'x' ? `<path d="M3 4 L14 15 L16 13 L5 2 Z" fill="${kit.trim}"/>` : `<path d="M3 3 H16 V12 Q16 15.5 9.5 18 Q3 15.5 3 12 Z" fill="none" stroke="${kit.trim}" stroke-width="1"/>`;
  return `<svg width="${size}" height="${Math.round(size * 1.1)}" viewBox="0 0 19 21" shape-rendering="crispEdges" style="flex:none">
    <path d="M1 1 H18 V12 Q18 17 9.5 20 Q1 17 1 12 Z" fill="#111" />
    <path d="M2 2 H17 V12 Q17 16 9.5 19 Q2 16 2 12 Z" fill="${kit.shirt}"/>
    <clipPath id="c${size}${kit.shirt.slice(1)}"><path d="M2 2 H17 V12 Q17 16 9.5 19 Q2 16 2 12 Z"/></clipPath>
    <g clip-path="url(#c${size}${kit.shirt.slice(1)})">${pat}</g>
    ${letter ? `<text x="9.5" y="13" font-size="7" text-anchor="middle" font-family="monospace" font-weight="bold" fill="${colorDist(kit.shirt, '#ffffff') < 200 ? '#111' : '#fff'}">${letter}</text>` : ''}
  </svg>`;
}

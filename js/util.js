// Kleine Helfer
export const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
export const rand = (a, b) => a + Math.random() * (b - a);
export const randInt = (a, b) => Math.floor(rand(a, b + 1));
export const pick = arr => arr[Math.floor(Math.random() * arr.length)];
export const chance = p => Math.random() < p;
export const shuffle = arr => { const a = [...arr]; for (let i = a.length - 1; i > 0; i--) { const j = Math.floor(Math.random() * (i + 1)); [a[i], a[j]] = [a[j], a[i]]; } return a; };
export function poisson(lambda) { let L = Math.exp(-lambda), k = 0, p = 1; do { k++; p *= Math.random(); } while (p > L); return k - 1; }
export function gauss() { let u = 0, v = 0; while (!u) u = Math.random(); while (!v) v = Math.random(); return Math.sqrt(-2 * Math.log(u)) * Math.cos(2 * Math.PI * v); }
export const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
export const fmt = n => Math.round(n).toLocaleString('de-DE');
let uid = Date.now() % 100000;
export const newId = () => (++uid).toString(36);

// Namen (frei erfunden)
const FIRST = ['Lukas','Jonas','Leon','Finn','Elias','Noah','Paul','Ben','Felix','Luca','Max','Tim','Jan','Nico','Tom','Moritz','Erik','Jannik','Kai','Lars',
  'Marco','Luis','Mateo','Diego','Rafael','Andrés','Pablo','Sergio','Tiago','Bruno','Enzo','Hugo','Théo','Lucas','Malik','Yusuf','Emre','Deniz','Arda','Omar',
  'Kofi','Samuel','Ibrahim','Jamal','Oscar','Liam','Oliver','Harry','Jack','Sven','Mats','Nils','Aleksander','Piotr','Milan','Luka','Ivan','Dario','Stefan','Kenji'];
const LAST = ['Becker','Schulz','Krüger','Wolf','Hoffmann','Brandt','Lehmann','Vogel','Keller','Seidel','Franke','Albrecht','Kühn','Ziegler','Busch','Pohl','Graf',
  'Hartmann','Winter','Sommer','Neumann','Roth','Jäger','Fuchs','Haas','Lorenz','Moser','Brenner','Kraft','Engel','Silva','Costa','Moreno','Rossi','Bianchi','Dubois',
  'Lefèvre','Yilmaz','Demir','Kaya','Nowak','Kowalski','Horvat','Novak','Jensen','Larsen','Berg','Diallo','Mensah','Okafor','Santos','Ferreira','Ruiz','Navarro',
  'Petrović','Marić','Kovač','Tanaka','Walsh','Murphy','Carter','Hughes'];
export const playerName = () => `${pick(FIRST)} ${pick(LAST)}`;

// Ligen nach Ländern: Teams heißen wie ihre Stadt (40 Städte je Land, grob nach Größe/Tradition sortiert)
export const COUNTRIES = {
  de: { name: 'Deutschland', flag: '🇩🇪', cities: ['München','Dortmund','Berlin','Hamburg','Leverkusen','Leipzig','Frankfurt','Stuttgart','Köln','Gladbach',
    'Bremen','Wolfsburg','Freiburg','Hoffenheim','Mainz','Augsburg','Bochum','Schalke','Hannover','Nürnberg','Kaiserslautern','Düsseldorf','Karlsruhe','Bielefeld',
    'Kiel','Darmstadt','Paderborn','Fürth','Braunschweig','Rostock','Magdeburg','Dresden','Heidenheim','Elversberg','Münster','Osnabrück','Aachen','Essen','Duisburg','Ulm'] },
  en: { name: 'England', flag: '🏴', cities: ['Manchester','Liverpool','London','Birmingham','Newcastle','Leeds','Sheffield','Nottingham','Leicester','Southampton',
    'Brighton','Wolverhampton','Bournemouth','Brentford','Burnley','Everton','Fulham','Ipswich','Norwich','Middlesbrough','Sunderland','Stoke','Derby','Coventry',
    'Bristol','Cardiff','Swansea','Hull','Blackburn','Preston','Watford','Reading','Portsmouth','Plymouth','Luton','Millwall','Oxford','Bolton','Wigan','Barnsley'] },
  es: { name: 'Spanien', flag: '🇪🇸', cities: ['Madrid','Barcelona','Sevilla','Valencia','Bilbao','San Sebastián','Villarreal','Vigo','Málaga','Getafe',
    'Pamplona','Girona','Palma','Las Palmas','Cádiz','Granada','Valladolid','Almería','Vitoria','Gijón','Oviedo','Zaragoza','Santander','La Coruña','Elche',
    'Alicante','Tenerife','Huesca','Leganés','Burgos','Córdoba','Murcia','Albacete','Eibar','Ferrol','Mirandés','Castellón','Huelva','Salamanca','Badajoz'] },
  it: { name: 'Italien', flag: '🇮🇹', cities: ['Mailand','Turin','Rom','Neapel','Bergamo','Florenz','Bologna','Genua','Udine','Verona',
    'Lecce','Empoli','Monza','Cagliari','Parma','Como','Venedig','Sassuolo','Salerno','Frosinone','Bari','Palermo','Cremona','Brescia','Pisa','Modena',
    'Catanzaro','Spezia','Reggio','Cosenza','Ferrara','Perugia','Ascoli','Pescara','Triest','Vicenza','Padua','Catania','Livorno','Ancona'] },
  fr: { name: 'Frankreich', flag: '🇫🇷', cities: ['Paris','Marseille','Lyon','Monaco','Lille','Nizza','Rennes','Lens','Nantes','Straßburg',
    'Montpellier','Toulouse','Reims','Brest','Lorient','Metz','Le Havre','Auxerre','Angers','Saint-Étienne','Bordeaux','Caen','Guingamp','Grenoble','Amiens',
    'Ajaccio','Bastia','Troyes','Dijon','Nîmes','Valenciennes','Rodez','Pau','Laval','Quevilly','Annecy','Dunkerque','Sochaux','Nancy','Le Mans'] },
};
export const shortCode = name => name.normalize('NFD').replace(/[^A-Za-z]/g, '').slice(0, 3).toUpperCase();

export const COLORS = [
  ['#d62d2d','#ffffff'],['#2d5bd6','#ffffff'],['#f2c12e','#1a1a1a'],['#1f9e4a','#ffffff'],['#ffffff','#d62d2d'],['#1a1a1a','#f2c12e'],['#7b2fd1','#ffffff'],
  ['#ff7f1f','#1a1a1a'],['#5fc8ff','#ffffff'],['#8a1c2b','#f2c12e'],['#ffffff','#2d5bd6'],['#2a2a7a','#ff7f1f'],['#c4e04a','#1a1a1a'],['#d94f9c','#ffffff'],
  ['#3a3a3a','#ffffff'],['#0f6b6b','#f2c12e'],['#b8b8b8','#2a2a7a'],['#ffd8a8','#8a1c2b'],['#e04a4a','#1a1a1a'],['#4a7ae0','#f2c12e']];

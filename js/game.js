// Spiellogik: Vereine, Spieler, Liga, Finanzen, Saisonverlauf, Speichern.
import { clamp, rand, randInt, pick, chance, shuffle, poisson, gauss, playerName, COUNTRIES, shortCode, COLORS, newId } from './util.js';

export const DIVS = ['1. Liga', '2. Liga', '3. Liga', '4. Liga'];
export const TEAMS_PER_DIV = 10;
export const DIV_STRENGTH = [74, 64, 54, 44];       // Durchschnittsstärke je Liga
export const POS = { TW: 'Torwart', AB: 'Abwehr', MF: 'Mittelfeld', ST: 'Sturm' };

// Aufstellungen: Positionen (x 0..1 von links, d = Tiefe 0 eigenes Tor .. 1 gegnerisches Tor)
export const FORMATIONS = {
  '4-4-2': { att: 0, def: 0, slots: [['TW',.5,.03],['AB',.15,.25],['AB',.38,.22],['AB',.62,.22],['AB',.85,.25],['MF',.15,.5],['MF',.38,.47],['MF',.62,.47],['MF',.85,.5],['ST',.38,.75],['ST',.62,.75]] },
  '4-3-3': { att: 3, def: -2, slots: [['TW',.5,.03],['AB',.15,.25],['AB',.38,.22],['AB',.62,.22],['AB',.85,.25],['MF',.3,.47],['MF',.5,.44],['MF',.7,.47],['ST',.18,.75],['ST',.5,.8],['ST',.82,.75]] },
  '3-5-2': { att: 1, def: -1, slots: [['TW',.5,.03],['AB',.28,.22],['AB',.5,.2],['AB',.72,.22],['MF',.1,.5],['MF',.32,.46],['MF',.5,.42],['MF',.68,.46],['MF',.9,.5],['ST',.38,.76],['ST',.62,.76]] },
  '5-3-2': { att: -3, def: 4, slots: [['TW',.5,.03],['AB',.1,.3],['AB',.3,.22],['AB',.5,.2],['AB',.7,.22],['AB',.9,.3],['MF',.3,.48],['MF',.5,.45],['MF',.7,.48],['ST',.38,.74],['ST',.62,.74]] },
  '4-2-3-1': { att: 1, def: 1, slots: [['TW',.5,.03],['AB',.15,.25],['AB',.38,.22],['AB',.62,.22],['AB',.85,.25],['MF',.38,.4],['MF',.62,.4],['MF',.18,.6],['MF',.5,.6],['MF',.82,.6],['ST',.5,.8]] },
};

export const UPGRADES = {
  stadium:  { name: 'Stadion',       icon: '🏟️', desc: 'Mehr Zuschauer, mehr Einnahmen pro Heimspiel' },
  training: { name: 'Trainingsplatz', icon: '🏋️', desc: 'Spieler verbessern sich schneller' },
  medical:  { name: 'Medizin',        icon: '🩺', desc: 'Weniger Verletzungen, schnellere Heilung, mehr Erholung' },
  scouting: { name: 'Scouting',       icon: '🔭', desc: 'Bessere Spieler auf dem Transfermarkt' },
  youth:    { name: 'Jugend',         icon: '🌱', desc: 'Talentiertere Nachwuchsspieler jede Saison' },
};
export const upgradeCost = lvl => 400 * lvl * lvl + 300 * lvl;   // Kosten für Stufe lvl -> lvl+1
export const MAX_UPGRADE = 5;
export const SQUAD_MIN = 14, SQUAD_MAX = 20;

// ───────── Spieler ─────────
export function overall(p) {
  if (p.pos === 'TW') return p.tw;
  if (p.pos === 'AB') return Math.round(p.abw * .55 + p.tmp * .25 + p.pas * .2);
  if (p.pos === 'MF') return Math.round(p.pas * .45 + p.tmp * .2 + p.sch * .15 + p.abw * .2);
  return Math.round(p.sch * .5 + p.tmp * .3 + p.pas * .2);
}
export const stars = ovr => ovr >= 80 ? 5 : ovr >= 70 ? 4 : ovr >= 60 ? 3 : ovr >= 50 ? 2 : 1;
export function value(p) {
  const o = overall(p), age = p.age < 24 ? 1.3 : p.age < 29 ? 1 : p.age < 32 ? .6 : .3;
  const potBonus = p.age < 24 ? 1 + Math.max(0, p.pot - o) / 40 : 1;
  return Math.round(Math.pow(2, (o - 40) / 7) * 60 * age * potBonus / 10) * 10 + 50;
}
export const salaryFor = p => Math.max(5, Math.round(Math.pow(2, (overall(p) - 40) / 8) * 6));

const TRAITS = [
  { key: 'speed', name: 'Sprinter', desc: '+10 % Tempo in Spielszenen' },
  { key: 'sniper', name: 'Scharfschütze', desc: 'Präzisere Schüsse' },
  { key: 'maestro', name: 'Spielmacher', desc: 'Präzisere Pässe' },
  { key: 'wall', name: 'Bollwerk', desc: 'Gewinnt mehr Zweikämpfe' },
  { key: 'leader', name: 'Anführer', desc: 'Team steigert Stärke um 1' },
  { key: 'iron', name: 'Eisern', desc: 'Kaum verletzt, erholt sich schneller' },
  { key: 'cat', name: 'Katze', desc: 'Torwart: hält mehr' },
];
export const traitInfo = k => TRAITS.find(t => t.key === k);

export function makePlayer(pos, level, opts = {}) {
  const age = opts.age ?? randInt(18, 33);
  const b = () => clamp(Math.round(level + gauss() * 6), 25, 95);
  const low = () => clamp(Math.round(level - 18 + gauss() * 6), 15, 80);
  const p = { id: newId(), name: playerName(), pos, age, tmp: b(), sch: low(), pas: b(), abw: low(), tw: 20, xp: 0, cond: 100, inj: 0, goals: 0, apps: 0 };
  if (pos === 'TW') { p.tw = b(); p.tmp = low(); p.sch = low(); p.pas = low(); p.abw = low(); }
  if (pos === 'AB') { p.abw = b(); p.tmp = b(); }
  if (pos === 'ST') { p.sch = b(); p.tmp = b(); p.abw = low(); }
  if (pos === 'MF') { p.sch = clamp(level - 6 + Math.round(gauss() * 6), 20, 90); p.abw = clamp(level - 8 + Math.round(gauss() * 6), 20, 90); }
  const o = overall(p);
  const growth = age < 21 ? randInt(8, 22) : age < 24 ? randInt(4, 14) : age < 27 ? randInt(0, 6) : 0;
  p.pot = clamp(o + growth + (opts.potBonus || 0), o, 95);
  if (chance(opts.traitChance ?? .25)) {
    const pool = TRAITS.filter(t => pos === 'TW' ? ['cat', 'leader', 'iron'].includes(t.key) : t.key !== 'cat');
    p.trait = pick(pool).key;
  }
  p.salary = salaryFor(p);
  return p;
}

// ───────── Neues Spiel ─────────
export function newWorld(country = 'de') {
  const cities = COUNTRIES[country].cities;
  const cols = shuffle([...COLORS, ...COLORS]);
  const teams = cities.map((name, i) => {
    const div = Math.floor(i / TEAMS_PER_DIV);
    return { id: 't' + i, name, short: shortCode(name), colors: cols[i % cols.length], div,
      str: clamp(Math.round(DIV_STRENGTH[div] + 3 - (i % TEAMS_PER_DIV) * .7 + gauss() * 2.5), 30, 92) };
  });
  return { country, teams };
}

export function newGame(world, teamId, manager) {
  const team = world.teams.find(t => t.id === teamId);
  const level = team.str - 2;
  const squad = [];
  const plan = ['TW', 'TW', 'AB', 'AB', 'AB', 'AB', 'AB', 'AB', 'MF', 'MF', 'MF', 'MF', 'MF', 'MF', 'ST', 'ST', 'ST'];
  for (const pos of plan) squad.push(makePlayer(pos, level + randInt(-6, 3)));
  const g = {
    version: 1, manager, teamId, country: world.country, teams: world.teams, season: 1, week: 0,
    squad, formation: '4-4-2', lineup: [],
    credits: 1500 + (3 - team.div) * 1500,
    fans: 50, board: 60,
    upgrades: { stadium: 1, training: 1, medical: 1, scouting: 1, youth: 1 },
    market: [], news: [], history: [],
    stats: { wins: 0, draws: 0, losses: 0, gf: 0, ga: 0, titles: 0, promotions: 0 },
  };
  setupSeason(g);
  autoLineup(g);
  refreshMarket(g);
  addNews(g, `Willkommen bei ${team.name}! Ziel des Vorstands: ${boardGoal(g).text}.`);
  return g;
}

export const myTeam = g => g.teams.find(t => t.id === g.teamId);
export const divTeams = (g, div) => g.teams.filter(t => t.div === div);

// Rundenturnier (Hin- und Rückrunde)
function roundRobin(ids) {
  const n = ids.length, arr = [...ids], rounds = [];
  for (let r = 0; r < n - 1; r++) {
    const m = [];
    for (let i = 0; i < n / 2; i++) { const a = arr[i], b = arr[n - 1 - i]; m.push(r % 2 ? [b, a] : [a, b]); }
    rounds.push(m);
    arr.splice(1, 0, arr.pop());
  }
  return [...rounds, ...rounds.map(rd => rd.map(([a, b]) => [b, a]))];
}

export function setupSeason(g) {
  g.week = 0;
  g.fixtures = {}; g.tables = {}; g.results = {};
  for (let d = 0; d < DIVS.length; d++) {
    const ids = shuffle(divTeams(g, d).map(t => t.id));
    g.fixtures[d] = roundRobin(ids);
    g.tables[d] = Object.fromEntries(ids.map(id => [id, { p: 0, w: 0, d: 0, l: 0, gf: 0, ga: 0, pts: 0 }]));
    g.results[d] = [];
  }
  g.weeks = g.fixtures[0].length;
}

export function table(g, div) {
  return Object.entries(g.tables[div]).map(([id, r]) => ({ id, team: g.teams.find(t => t.id === id), ...r }))
    .sort((a, b) => b.pts - a.pts || (b.gf - b.ga) - (a.gf - a.ga) || b.gf - a.gf || a.team.name.localeCompare(b.team.name));
}
export const position = g => table(g, myTeam(g).div).findIndex(r => r.id === g.teamId) + 1;

export function nextFixture(g) {
  if (g.week >= g.weeks) return null;
  const m = g.fixtures[myTeam(g).div][g.week].find(f => f.includes(g.teamId));
  return { home: m[0] === g.teamId, opp: g.teams.find(t => t.id === (m[0] === g.teamId ? m[1] : m[0])) };
}

// ───────── Aufstellung & Teamstärke ─────────
export function eff(p) {   // aktuelle Stärke inkl. Kondition
  return Math.round(overall(p) * (0.75 + 0.25 * p.cond / 100));
}
export function autoLineup(g) {
  const slots = FORMATIONS[g.formation].slots;
  const free = g.squad.filter(p => !p.inj);
  const lineup = [];
  for (const [pos] of slots) {
    let best = null, bestScore = -1;
    for (const p of free) {
      if (lineup.includes(p.id)) continue;
      const fit = p.pos === pos ? 1 : (pos !== 'TW' && p.pos !== 'TW') ? 0.8 : 0.3;
      const s = eff(p) * fit;
      if (s > bestScore) { bestScore = s; best = p; }
    }
    lineup.push(best ? best.id : null);
  }
  g.lineup = lineup;
}
export function validLineup(g) {
  if (g.lineup.length !== 11) return false;
  return g.lineup.every(id => { const p = g.squad.find(x => x.id === id); return p && !p.inj; });
}
export function lineupPlayers(g) { return g.lineup.map(id => g.squad.find(p => p.id === id)); }

export function teamRating(g) {
  const f = FORMATIONS[g.formation], ps = lineupPlayers(g), slots = f.slots;
  let att = 0, def = 0, gk = 50, na = 0, nd = 0;
  ps.forEach((p, i) => {
    if (!p) return;
    const pos = slots[i][0], fit = p.pos === pos ? 1 : pos !== 'TW' && p.pos !== 'TW' ? .85 : .5;
    const e = eff(p) * fit;
    if (pos === 'TW') gk = e;
    if (pos === 'ST') { att += e * 1.3; na += 1.3; }
    if (pos === 'MF') { att += e * .7; na += .7; def += e * .6; nd += .6; }
    if (pos === 'AB') { def += e * 1.2; nd += 1.2; }
  });
  const lead = ps.some(p => p?.trait === 'leader') ? 1 : 0;
  return { att: att / (na || 1) + f.att + lead, def: def / (nd || 1) + f.def + lead, gk, ovr: Math.round((att / (na || 1) + def / (nd || 1) + gk * .5) / 2.5) };
}

// Gegnerstärke (KI-Team): aus str abgeleitet
export function aiRating(t) { return { att: t.str + 1, def: t.str, gk: t.str, ovr: t.str }; }

// ───────── Spieltag ─────────
function simGoals(a, b, home) {
  const la = clamp(1.3 * Math.exp((a.att - b.def) / 14) + (home ? .25 : 0), .2, 4.5);
  return poisson(la);
}

// Plant die Ereignisse des eigenen Spiels: eigene Chancen (spielbar) + Gegentore (simuliert)
export function planMatch(g) {
  const fx = nextFixture(g), me = teamRating(g), op = aiRating(fx.opp);
  const myChances = clamp(Math.round(4 + (me.att - op.def) / 6 + (fx.home ? .5 : 0) + rand(-1, 1)), 2, 8);
  const theirChances = clamp(Math.round(3.5 + (op.att - me.def) / 6 + (fx.home ? 0 : .5) + rand(-1, 1)), 1, 7);
  const conv = clamp(.25 + (op.att - me.gk) / 110, .08, .5);
  const events = [];
  const mins = n => Array.from({ length: n }, () => randInt(2, 89));
  mins(myChances).forEach(m => events.push({ min: m, type: 'chance' }));
  mins(theirChances).forEach(m => events.push({ min: m, type: chance(conv) ? 'oppgoal' : 'oppmiss' }));
  events.sort((a, b) => a.min - b.min);
  return { fx, me, op, events };
}

// Wahrscheinlichkeit für automatisch simulierte eigene Chance
export const autoChanceProb = (me, op) => clamp(.3 + (me.att - op.gk) / 120, .1, .55);

// Spiel abschließen: Tabelle, andere Spiele, Finanzen, Spieler
export function finishWeek(g, myGoals, oppGoals, scorers = []) {
  const team = myTeam(g), fx = nextFixture(g), report = { lines: [] };
  const div = team.div;
  for (let d = 0; d < DIVS.length; d++) {
    for (const [h, a] of g.fixtures[d][g.week]) {
      let gh, ga;
      if (h === g.teamId || a === g.teamId) { gh = h === g.teamId ? myGoals : oppGoals; ga = h === g.teamId ? oppGoals : myGoals; }
      else { const th = g.teams.find(t => t.id === h), ta = g.teams.find(t => t.id === a); gh = simGoals(aiRating(th), aiRating(ta), true); ga = simGoals(aiRating(ta), aiRating(th), false); }
      addResult(g.tables[d], h, a, gh, ga);
      g.results[d].push({ week: g.week, h, a, gh, ga });
    }
  }
  const won = myGoals > oppGoals, draw = myGoals === oppGoals;
  if (won) g.stats.wins++; else if (draw) g.stats.draws++; else g.stats.losses++;
  g.stats.gf += myGoals; g.stats.ga += oppGoals;

  // Finanzen
  const ticket = fx.home ? Math.round((120 + g.upgrades.stadium * 90) * (0.5 + g.fans / 100) * (1 + (3 - div) * .45)) : 0;
  const bonus = won ? 60 * (4 - div) + 40 : draw ? 20 * (4 - div) : 0;
  const tv = 100 + (3 - div) * 80;
  const wages = g.squad.reduce((s, p) => s + p.salary, 0);
  g.credits += ticket + bonus + tv - wages;
  report.money = { ticket, bonus, tv, wages };

  // Fans & Vorstand
  const expectPos = boardGoal(g).pos;
  g.fans = clamp(g.fans + (won ? 3 : draw ? 0 : -3), 5, 100);
  g.board = clamp(g.board + (won ? 5 : draw ? 0 : -6) + (position(g) <= expectPos ? 1 : -1) + (g.credits < 0 ? -4 : 0), 0, 100);

  // Spieler: Einsätze, Kondition, Training, Verletzungen
  const starters = new Set(g.lineup);
  const med = g.upgrades.medical, train = g.upgrades.training;
  for (const p of g.squad) {
    if (p.inj > 0) { p.inj = Math.max(0, p.inj - (1 + (med >= 4 ? 1 : 0))); if (!p.inj) report.lines.push(`🩹 ${p.name} ist wieder fit.`); continue; }
    if (starters.has(p.id)) {
      p.apps++;
      p.cond = clamp(p.cond - randInt(22, 32) + (p.trait === 'iron' ? 8 : 0), 0, 100);
      p.xp += 10 * (1 + (train - 1) * .3) * (p.age < 23 ? 1.5 : p.age < 28 ? 1 : .5) + (won ? 3 : 0);
      const injRisk = (.04 + (100 - p.cond) / 1200) * (1 - (med - 1) * .12) * (p.trait === 'iron' ? .3 : 1);
      if (chance(injRisk)) { p.inj = randInt(1, 5) - (med >= 3 ? 1 : 0); p.inj = Math.max(1, p.inj); report.lines.push(`🚑 ${p.name} hat sich verletzt (${p.inj} Spiel${p.inj > 1 ? 'e' : ''}).`); }
    } else {
      p.xp += 4 * (1 + (train - 1) * .3) * (p.age < 23 ? 1.5 : 1);
    }
    p.cond = clamp(p.cond + 18 + med * 3 + (p.trait === 'iron' ? 6 : 0), 0, 100);
    while (p.xp >= 100) {
      p.xp -= 100;
      if (overall(p) < p.pot && p.age <= 31) { improve(p); report.lines.push(`⬆️ ${p.name} hat sich verbessert (${overall(p)}).`); }
    }
  }
  for (const id of scorers) { const p = g.squad.find(x => x.id === id); if (p) p.goals++; }
  g.lineup = g.lineup.map(id => { const p = g.squad.find(x => x.id === id); return p && !p.inj ? id : null; });
  if (!validLineup(g)) autoLineup(g);

  g.week++;
  if (g.week % 2 === 0) refreshMarket(g);
  report.result = { myGoals, oppGoals, opp: fx.opp.name, home: fx.home };
  g.history.push({ season: g.season, week: g.week, opp: fx.opp.id, home: fx.home, my: myGoals, their: oppGoals });
  return report;
}

function addResult(tab, h, a, gh, ga) {
  const H = tab[h], A = tab[a];
  H.p++; A.p++; H.gf += gh; H.ga += ga; A.gf += ga; A.ga += gh;
  if (gh > ga) { H.w++; A.l++; H.pts += 3; } else if (gh < ga) { A.w++; H.l++; A.pts += 3; } else { H.d++; A.d++; H.pts++; A.pts++; }
}

function improve(p) {
  const keys = p.pos === 'TW' ? ['tw', 'tw', 'tw', 'pas'] : p.pos === 'AB' ? ['abw', 'abw', 'tmp', 'pas'] : p.pos === 'MF' ? ['pas', 'pas', 'tmp', 'sch', 'abw'] : ['sch', 'sch', 'tmp', 'pas'];
  const before = overall(p);
  let guard = 0;
  while (overall(p) === before && guard++ < 10) { const k = pick(keys); p[k] = Math.min(95, p[k] + 1); }
  p.salary = Math.max(p.salary, salaryFor(p));
}

// Vorstandsziel je Liga
export function boardGoal(g) {
  const div = myTeam(g).div;
  if (div === 0) return { pos: 6, text: 'Klassenerhalt (Platz 1–8), am besten obere Tabellenhälfte' };
  if (div === 3) return { pos: 4, text: 'Oben mitspielen, Aufstieg (Platz 1–2) wäre ein Traum' };
  return { pos: 5, text: 'Mittelfeld, kein Abstieg (Platz 1–8)' };
}

// ───────── Saisonende ─────────
export function endSeason(g) {
  const my = myTeam(g), out = { lines: [] };
  const oldDiv = my.div, pos = position(g);
  const moves = [];
  for (let d = 0; d < DIVS.length; d++) {
    const t = table(g, d);
    if (d > 0) t.slice(0, 2).forEach(r => moves.push([r.team, d - 1]));
    if (d < DIVS.length - 1) t.slice(-2).forEach(r => moves.push([r.team, d + 1]));
  }
  moves.forEach(([team, d]) => team.div = d);
  const prize = Math.round((TEAMS_PER_DIV + 1 - pos) * 100 * (4 - oldDiv));
  g.credits += prize;
  out.lines.push(`💰 Preisgeld für Platz ${pos}: ${prize} ₵`);
  if (pos === 1) { g.stats.titles++; out.lines.push(`🏆 MEISTER der ${DIVS[oldDiv]}!`); }
  if (my.div < oldDiv) { g.stats.promotions++; out.lines.push(`⬆️ Aufstieg in die ${DIVS[my.div]}!`); g.board = clamp(g.board + 25, 0, 100); g.fans = clamp(g.fans + 15, 0, 100); }
  else if (my.div > oldDiv) { out.lines.push(`⬇️ Abstieg in die ${DIVS[my.div]}.`); g.board = clamp(g.board - 30, 0, 100); g.fans = clamp(g.fans - 15, 5, 100); }
  else { const goal = { 0: 8, 1: 8, 2: 8, 3: 6 }[oldDiv]; g.board = clamp(g.board + (pos <= goal ? 10 : -10), 0, 100); }

  // KI-Teams entwickeln sich, Liga-Stärke angleichen
  for (const t of g.teams) if (t.id !== g.teamId) t.str = clamp(Math.round(t.str * .7 + DIV_STRENGTH[t.div] * .3 + gauss() * 2), 30, 92);

  // Alter, Abbau, Karriereende
  for (const p of [...g.squad]) {
    p.age++;
    if (p.age >= 31) { for (const k of ['tmp', 'sch', 'pas', 'abw', 'tw']) if (p[k] > 25) p[k] -= randInt(0, p.age >= 33 ? 4 : 2); }
    p.cond = 100; p.inj = 0;
    if (p.age >= 35 && chance(.5 + (p.age - 35) * .2)) { g.squad.splice(g.squad.indexOf(p), 1); out.lines.push(`👋 ${p.name} beendet mit ${p.age} seine Karriere.`); }
  }
  // Nachwuchs
  const youthLvl = g.upgrades.youth;
  const yp = makePlayer(pick(['AB', 'MF', 'ST', 'MF', 'ST', 'TW']), DIV_STRENGTH[my.div] - 14 + youthLvl * 2, { age: randInt(16, 18), potBonus: youthLvl * 3, traitChance: .2 + youthLvl * .06 });
  yp.salary = Math.max(5, Math.round(yp.salary / 2));
  if (g.squad.length < SQUAD_MAX) { g.squad.push(yp); out.lines.push(`🌱 Nachwuchstalent ${yp.name} (${POS[yp.pos]}, Potenzial ${yp.pot}) rückt in den Kader.`); }

  g.history.push({ season: g.season, final: pos, div: oldDiv });
  g.season++;
  setupSeason(g);
  refreshMarket(g);
  g.lineup = g.lineup.map(id => g.squad.some(p => p.id === id) ? id : null);
  if (!validLineup(g)) autoLineup(g);
  out.goal = boardGoal(g).text;
  return out;
}

export const isFired = g => g.board <= 0;
export const seasonOver = g => g.week >= g.weeks;

// ───────── Transfers ─────────
export function refreshMarket(g) {
  const div = myTeam(g).div, sc = g.upgrades.scouting;
  const n = 6 + sc;
  g.market = Array.from({ length: n }, () => {
    const pos = pick(['TW', 'AB', 'AB', 'MF', 'MF', 'MF', 'ST', 'ST']);
    const lvl = DIV_STRENGTH[div] - 6 + sc * 2.5 + gauss() * 6;
    const p = makePlayer(pos, lvl, { traitChance: .15 + sc * .05 });
    p.price = Math.round(value(p) * rand(.9, 1.25) / 10) * 10;
    return p;
  });
}
export function buy(g, id) {
  const p = g.market.find(x => x.id === id);
  if (!p) return 'Spieler nicht mehr verfügbar';
  if (g.squad.length >= SQUAD_MAX) return `Kader voll (max. ${SQUAD_MAX})`;
  if (g.credits < p.price) return 'Nicht genug Credits';
  g.credits -= p.price;
  g.market = g.market.filter(x => x !== p);
  delete p.price; p.cond = 100;
  g.squad.push(p);
  addNews(g, `✍️ ${p.name} unterschreibt!`);
  return null;
}
export function sell(g, id) {
  if (g.squad.length <= SQUAD_MIN) return `Mindestens ${SQUAD_MIN} Spieler nötig`;
  const p = g.squad.find(x => x.id === id);
  if (p.pos === 'TW' && g.squad.filter(x => x.pos === 'TW').length <= 1) return 'Du brauchst mindestens einen Torwart';
  const price = Math.round(value(p) * .7 / 10) * 10;
  g.credits += price;
  g.squad = g.squad.filter(x => x !== p);
  g.lineup = g.lineup.map(x => x === id ? null : x);
  if (!validLineup(g)) autoLineup(g);
  return null;
}
export const sellPrice = p => Math.round(value(p) * .7 / 10) * 10;

export function upgrade(g, key) {
  const lvl = g.upgrades[key];
  if (lvl >= MAX_UPGRADE) return 'Maximale Stufe erreicht';
  const cost = upgradeCost(lvl);
  if (g.credits < cost) return 'Nicht genug Credits';
  g.credits -= cost; g.upgrades[key]++;
  return null;
}

export function addNews(g, txt) { g.news.unshift({ s: g.season, w: g.week, txt }); g.news = g.news.slice(0, 30); }

// ───────── Speichern ─────────
const KEY = 'pixelkicker.save';
export const save = g => localStorage.setItem(KEY, JSON.stringify(g));
export const load = () => { try { return JSON.parse(localStorage.getItem(KEY)); } catch { return null; } };
export const wipe = () => localStorage.removeItem(KEY);

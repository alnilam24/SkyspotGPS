// Spiellogik: Vereine, Spieler, Liga, Finanzen, Saisonverlauf, Speichern.
import { clamp, rand, randInt, pick, chance, shuffle, poisson, gauss, playerName, COUNTRIES, shortCode, newId } from './util.js';
import { kitFor } from './kits.js';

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
// Werte: Feldspieler spd (Tempo), tck (Tackling), tec (Technik), drb (Dribbling)
//        Torwart    spd (Lauftempo), agi (Agilität), ref (Reflexe), han (Handling)
export const ATTRS = { field: [['spd', 'Tempo'], ['tck', 'Tackling'], ['tec', 'Technik'], ['drb', 'Dribbling']], gk: [['spd', 'Tempo'], ['agi', 'Agilität'], ['ref', 'Reflexe'], ['han', 'Handling']] };
export const attrsOf = p => p.pos === 'TW' ? ATTRS.gk : ATTRS.field;
export function overall(p) {
  if (p.pos === 'TW') return Math.round(p.ref * .4 + p.han * .3 + p.agi * .22 + p.spd * .08);
  if (p.pos === 'AB') return Math.round(p.tck * .5 + p.spd * .25 + p.tec * .15 + p.drb * .1);
  if (p.pos === 'MF') return Math.round(p.tec * .38 + p.drb * .22 + p.tck * .2 + p.spd * .2);
  return Math.round(p.tec * .36 + p.drb * .28 + p.spd * .3 + p.tck * .06);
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
  { key: 'sniper', name: 'Scharfschütze', desc: 'Präzisere Schüsse aufs Tor' },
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
  const mid = d => clamp(Math.round(level - d + gauss() * 6), 20, 90);
  const p = { id: newId(), name: playerName(), pos, age, xp: 0, cond: 100, inj: 0, goals: 0, apps: 0, lvl: 1, face: randInt(0, 99999) };
  resetSeasonStats(p);
  if (pos === 'TW') { p.spd = low(); p.agi = b(); p.ref = b(); p.han = b(); }
  if (pos === 'AB') { p.spd = b(); p.tck = b(); p.tec = mid(10); p.drb = low(); }
  if (pos === 'MF') { p.spd = mid(4); p.tck = mid(8); p.tec = b(); p.drb = b(); }
  if (pos === 'ST') { p.spd = b(); p.tck = low(); p.tec = b(); p.drb = b(); }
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

export function resetSeasonStats(p) { p.s = { apps: 0, gls: 0, ast: 0, tac: 0, sav: 0, rsum: 0 }; }
export const rating = p => p.s && p.s.apps ? (p.s.rsum / p.s.apps).toFixed(1) : '–';

// ───────── Neues Spiel ─────────
export function newWorld(country = 'de') {
  const cities = COUNTRIES[country].cities;
  const teams = cities.map((name, i) => {
    const div = Math.floor(i / TEAMS_PER_DIV);
    return { id: 't' + i, name, short: shortCode(name), kit: kitFor(name), div,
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
    version: 2, manager, teamId, country: world.country, teams: world.teams, season: 1, week: 0,
    squad, formation: '4-4-2', lineup: [],
    credits: 1500 + (3 - team.div) * 1500,
    fans: 50, board: 60, morale: 60,
    staff: { coach: 0, gkcoach: 0, fitness: 0, scout: 0 },
    cup: newCup(),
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
    if (pos === 'TW') gk = e + (g.staff?.gkcoach ? 2 : 0);
    if (pos === 'ST') { att += e * 1.3; na += 1.3; }
    if (pos === 'MF') { att += e * .7; na += .7; def += e * .6; nd += .6; }
    if (pos === 'AB') { def += e * 1.2; nd += 1.2; }
  });
  const lead = (ps.some(p => p?.trait === 'leader') ? 1 : 0) + Math.round(((g.morale ?? 60) - 50) / 20);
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
  const fx = nextMatch(g), me = teamRating(g), op = aiRating(fx.opp);
  const myChances = clamp(Math.round(3.5 + (me.att - op.def) / 7 + (fx.home ? .5 : 0) + rand(-1, 1)), 2, 7);
  const theirChances = clamp(Math.round(3.5 + (op.att - me.def) / 6 + (fx.home ? 0 : .5) + rand(-1, 1)), 1, 7);
  const conv = clamp(.24 + (op.att - (me.def * .4 + me.gk * .6)) / 110, .08, .5);
  const events = [];
  const mins = n => Array.from({ length: n }, () => randInt(2, 89));
  mins(myChances).forEach(m => events.push({ min: m, type: 'chance' }));
  mins(theirChances).forEach(m => events.push({ min: m, type: chance(conv) ? 'oppgoal' : 'oppmiss' }));
  events.sort((a, b) => a.min - b.min);
  return { fx, me, op, events };
}

// Wahrscheinlichkeit für automatisch simulierte eigene Chance
export const autoChanceProb = (me, op) => clamp(.3 + (me.att - op.gk) / 120, .1, .55);

// ───────── Pokal ─────────
export const CUP_WEEKS = [2, 5, 8, 11, 14];
export const CUP_ROUNDS = ['1. Runde', 'Achtelfinale', 'Viertelfinale', 'Halbfinale', 'Finale'];
export const CUP_PRIZE = [150, 300, 500, 900, 1800];
export function newCup() { return { round: 0, alive: true, played: -1, opp: null, home: true, winner: null, path: [] }; }
function cupPending(g) { const c = g.cup; return c && c.alive && c.round < CUP_ROUNDS.length && CUP_WEEKS[c.round] === g.week && c.played !== g.week; }
function drawCupOpp(g) {
  const c = g.cup, others = g.teams.filter(t => t.id !== g.teamId && !c.path.some(x => x.opp === t.id)).sort((a, b) => b.str - a.str);
  const pool = others.slice(0, Math.max(6, others.length - c.round * 7));
  c.opp = pick(pool).id; c.home = c.round === 4 ? false : chance(.5);
}

// Nächstes eigenes Spiel (Pokal oder Liga)
export function nextMatch(g) {
  if (cupPending(g)) {
    if (!g.cup.opp) drawCupOpp(g);
    return { type: 'cup', round: CUP_ROUNDS[g.cup.round], home: g.cup.home, neutral: g.cup.round === 4, opp: g.teams.find(t => t.id === g.cup.opp) };
  }
  const f = nextFixture(g);
  return f && { type: 'league', round: `${g.week + 1}. Spieltag`, ...f };
}

// Kalender für die Zeitleiste im Hub
export function calendar(g) {
  const out = [], div = myTeam(g).div;
  for (let w = 0; w < g.weeks; w++) {
    const ci = CUP_WEEKS.indexOf(w);
    if (ci >= 0) {
      const done = g.cup.path.find(x => x.round === ci);
      if (done) out.push({ type: 'cup', round: CUP_ROUNDS[ci], opp: g.teams.find(t => t.id === done.opp), home: done.home, res: [done.my, done.their], pens: done.pens, won: done.won });
      else if (g.cup.alive && g.cup.round === ci) out.push({ type: 'cup', round: CUP_ROUNDS[ci], opp: g.cup.opp ? g.teams.find(t => t.id === g.cup.opp) : null, home: g.cup.home, next: cupPending(g) });
    }
    const m = g.fixtures[div][w].find(f => f.includes(g.teamId));
    const home = m[0] === g.teamId, opp = g.teams.find(t => t.id === (home ? m[1] : m[0]));
    const r = g.results[div].find(x => x.week === w && (x.h === g.teamId || x.a === g.teamId));
    out.push({ type: 'league', round: `${w + 1}. Spieltag`, opp, home, res: r ? (home ? [r.gh, r.ga] : [r.ga, r.gh]) : null, next: !r && w === g.week && !cupPending(g) });
  }
  return out;
}

// ───────── Mitarbeiter ─────────
export const STAFF = {
  coach:   { name: 'Co-Trainer',      icon: '📋', cost: 600, wage: 25, desc: '+30 % Erfahrung für alle Spieler' },
  gkcoach: { name: 'Torwarttrainer',  icon: '🧤', cost: 450, wage: 18, desc: 'Torwart hält besser (+2)' },
  fitness: { name: 'Fitnesstrainer', icon: '💪', cost: 500, wage: 20, desc: 'Schnellere Erholung, weniger Verletzungen' },
  scout:   { name: 'Chefscout',       icon: '🔎', cost: 550, wage: 22, desc: 'Mehr und bessere Spieler auf dem Markt' },
};
export function hire(g, key) {
  if (g.staff[key]) { g.staff[key] = 0; return null; }
  if (g.credits < STAFF[key].cost) return 'Nicht genug Credits';
  g.credits -= STAFF[key].cost; g.staff[key] = 1; return null;
}
const staffWages = g => Object.keys(STAFF).reduce((s, k) => s + (g.staff[k] ? STAFF[k].wage : 0), 0);

// ───────── Spiel abschließen ─────────
// info: { scorers:[id], assists:[id], tackles:{id:n}, saves:n, shootout? }
export function finishMatch(g, myGoals, oppGoals, info = {}) {
  const fx = nextMatch(g), team = myTeam(g), div = team.div, report = { lines: [], type: fx.type, round: fx.round };
  let won = myGoals > oppGoals, draw = myGoals === oppGoals;

  if (fx.type === 'cup') {
    const c = g.cup;
    if (draw) {
      const me = teamRating(g), op = aiRating(fx.opp);
      const pWin = clamp(.5 + (me.gk - op.att) / 160 + (me.att - op.gk) / 200, .2, .8);
      const iWin = chance(pWin), a = randInt(3, 5), b = iWin ? a - randInt(1, 2) : a + randInt(1, 2);
      report.pens = iWin ? [a, Math.max(0, b)] : [Math.max(0, a - 2 + randInt(0, 1)), a];
      if (iWin && report.pens[0] <= report.pens[1]) report.pens = [report.pens[1] + 1, report.pens[1]];
      if (!iWin && report.pens[0] >= report.pens[1]) report.pens = [report.pens[0], report.pens[0] + 1];
      won = iWin; draw = false;
    }
    c.path.push({ round: c.round, opp: fx.opp.id, home: fx.home, my: myGoals, their: oppGoals, pens: report.pens, won });
    c.played = g.week;
    if (won) {
      const prize = CUP_PRIZE[c.round]; g.credits += prize;
      report.lines.push(`🏆 ${CUP_ROUNDS[c.round]} gewonnen! Prämie ${prize} ₵`);
      c.round++; c.opp = null;
      if (c.round >= CUP_ROUNDS.length) { c.alive = false; c.winner = g.teamId; g.stats.cups = (g.stats.cups || 0) + 1; report.lines.push('🥇 POKALSIEGER!'); addNews(g, `🥇 ${team.name} gewinnt den Pokal!`); g.fans = clamp(g.fans + 15, 0, 100); g.board = clamp(g.board + 20, 0, 100); }
    } else {
      c.alive = false; c.winner = pick(g.teams.filter(t => t.id !== g.teamId && t.div === 0)).id;
      report.lines.push(`Aus im ${CUP_ROUNDS[c.round]}.`);
    }
  } else {
    for (let d = 0; d < DIVS.length; d++) {
      for (const [h, a] of g.fixtures[d][g.week]) {
        let gh, ga;
        if (h === g.teamId || a === g.teamId) { gh = h === g.teamId ? myGoals : oppGoals; ga = h === g.teamId ? oppGoals : myGoals; }
        else { const th = g.teams.find(t => t.id === h), ta = g.teams.find(t => t.id === a); gh = simGoals(aiRating(th), aiRating(ta), true); ga = simGoals(aiRating(ta), aiRating(th), false); }
        addResult(g.tables[d], h, a, gh, ga);
        g.results[d].push({ week: g.week, h, a, gh, ga });
      }
    }
  }
  if (won) g.stats.wins++; else if (draw) g.stats.draws++; else g.stats.losses++;
  g.stats.gf += myGoals; g.stats.ga += oppGoals;

  // Finanzen
  const cupF = fx.type === 'cup' ? 1.4 : 1;
  const att = fx.home ? Math.round((2000 + g.upgrades.stadium * 2600) * (0.45 + g.fans / 110) * (1 + (3 - div) * .5) * cupF * rand(.92, 1.05)) : 0;
  const ticket = Math.round(att * .05);
  const merch = Math.round((20 + g.fans * .9) * (1 + (3 - div) * .3));
  const bonus = won ? 60 * (4 - div) + 40 : draw ? 20 * (4 - div) : 0;
  const tv = fx.type === 'league' ? 100 + (3 - div) * 80 : 60;
  const wages = g.squad.reduce((s, p) => s + p.salary, 0) + staffWages(g);
  g.credits += ticket + merch + bonus + tv - wages;
  report.money = { att, ticket, merch, bonus, tv, wages };

  // Fans, Moral & Vorstand
  const expectPos = boardGoal(g).pos;
  const dF = won ? 3 : draw ? 0 : -3, dM = won ? 8 : draw ? 0 : -8;
  g.fans = clamp(g.fans + dF, 5, 100);
  g.morale = clamp((g.morale ?? 60) + dM, 5, 100);
  const dB = (won ? 5 : draw ? 0 : -6) + (fx.type === 'league' ? (position(g) <= expectPos ? 1 : -1) : 0) + (g.credits < 0 ? -4 : 0);
  g.board = clamp(g.board + dB, 0, 100);
  report.delta = { fans: dF, morale: dM, board: dB };

  // Spieler
  const starters = new Set(g.lineup);
  const med = g.upgrades.medical + (g.staff.fitness ? 1 : 0), train = g.upgrades.training;
  const xpMul = (1 + (train - 1) * .3) * (g.staff.coach ? 1.3 : 1);
  const cnt = (arr, id) => (arr || []).filter(x => x === id).length;
  report.ratings = [];
  for (const p of g.squad) {
    if (!p.s) resetSeasonStats(p);
    if (p.inj > 0) { p.inj = Math.max(0, p.inj - (1 + (med >= 4 ? 1 : 0))); if (!p.inj) report.lines.push(`🩹 ${p.name} ist wieder fit.`); continue; }
    if (starters.has(p.id)) {
      p.apps++; p.s.apps++;
      const gl = cnt(info.scorers, p.id), as = cnt(info.assists, p.id), tk = info.tackles?.[p.id] || 0, sv = p.pos === 'TW' && g.lineup[0] === p.id ? (info.saves || 0) : 0;
      p.s.gls += gl; p.s.ast += as; p.s.tac += tk; p.s.sav += sv; p.goals += gl;
      let r = 6 + gl * 1.1 + as * .6 + tk * .25 + sv * .3 + (won ? .5 : draw ? 0 : -.4) + gauss() * .35;
      if (p.pos === 'TW' || p.pos === 'AB') r -= oppGoals * .3; if (!oppGoals && (p.pos === 'TW' || p.pos === 'AB')) r += .5;
      r = Math.round(clamp(r, 3, 10) * 10) / 10; p.s.rsum += r;
      report.ratings.push({ id: p.id, name: p.name, pos: p.pos, r, gl, as });
      p.cond = clamp(p.cond - randInt(22, 32) + (p.trait === 'iron' ? 8 : 0), 0, 100);
      p.xp += 10 * xpMul * (p.age < 23 ? 1.5 : p.age < 28 ? 1 : .5) + (won ? 3 : 0) + gl * 4;
      const injRisk = (.04 + (100 - p.cond) / 1200) * (1 - (med - 1) * .12) * (p.trait === 'iron' ? .3 : 1);
      if (chance(injRisk)) { p.inj = Math.max(1, randInt(1, 5) - (med >= 3 ? 1 : 0)); report.lines.push(`🚑 ${p.name} hat sich verletzt (${p.inj} Spiel${p.inj > 1 ? 'e' : ''}).`); }
    } else {
      p.xp += 4 * xpMul * (p.age < 23 ? 1.5 : 1);
    }
    p.cond = clamp(p.cond + 18 + med * 3 + (p.trait === 'iron' ? 6 : 0), 0, 100);
    while (p.xp >= 100) {
      p.xp -= 100;
      if (overall(p) < p.pot && p.age <= 31) { improve(p); p.lvl = (p.lvl || 1) + 1; report.lines.push(`⬆️ ${p.name} steigt auf Level ${p.lvl} (${overall(p)}).`); }
    }
  }
  report.ratings.sort((a, b) => b.r - a.r);
  report.motm = report.ratings[0];
  g.lineup = g.lineup.map(id => { const p = g.squad.find(x => x.id === id); return p && !p.inj ? id : null; });
  if (!validLineup(g)) autoLineup(g);

  if (fx.type === 'league') { g.week++; if (g.week % 2 === 0) refreshMarket(g); }
  report.result = { myGoals, oppGoals, opp: fx.opp, home: fx.home, won, draw };
  g.history.push({ season: g.season, week: g.week, type: fx.type, opp: fx.opp.id, home: fx.home, my: myGoals, their: oppGoals });
  g.lastReport = { type: fx.type, my: myGoals, their: oppGoals, opp: fx.opp.id, won, draw };
  return report;
}

// ───────── Pressekonferenz ─────────
export function pressQuestion(g, rep) {
  const r = rep.result, motm = rep.motm;
  if (r.won && r.myGoals - r.oppGoals >= 3) return { q: `Ein Kantersieg gegen ${r.opp.name}! Wem gebührt der Dank?`, a: [
    { t: 'Den Fans – sie haben uns getragen!', fx: { fans: 6, morale: 2 } }, { t: 'Der Mannschaft. Sie war heute brillant.', fx: { morale: 7 } }, { t: 'Dem Vorstand für die Unterstützung.', fx: { board: 6 } }] };
  if (r.won) return { q: `Sieg gegen ${r.opp.name}. Was war der Schlüssel?`, a: [
    { t: motm ? `${motm.name} – überragend!` : 'Ein Spieler hat herausgeragt.', fx: { morale: 4, star: motm?.id } }, { t: 'Disziplin und harte Arbeit.', fx: { morale: 3, board: 2 } }, { t: 'Das Publikum hat den Unterschied gemacht.', fx: { fans: 5 } }] };
  if (r.draw) return { q: `Nur ein Unentschieden. Zufrieden?`, a: [
    { t: 'Ein Punkt ist ein Punkt. Wir bleiben ruhig.', fx: { morale: 3 } }, { t: 'Nein. Das war zu wenig, ich erwarte mehr!', fx: { morale: -4, board: 4 } }, { t: 'Die Fans hätten mehr verdient.', fx: { fans: 4, morale: -1 } }] };
  return { q: `Niederlage gegen ${r.opp.name}. Ihre Erklärung?`, a: [
    { t: 'Ich übernehme die volle Verantwortung.', fx: { morale: 5, board: -3 } }, { t: 'Einige Spieler haben nicht ihr Niveau erreicht.', fx: { morale: -6, board: 4 } }, { t: 'Der Schiedsrichter hat uns benachteiligt.', fx: { fans: 4, board: -2 } }] };
}
export function applyFx(g, fx) {
  if (fx.fans) g.fans = clamp(g.fans + fx.fans, 5, 100);
  if (fx.morale) g.morale = clamp(g.morale + fx.morale, 5, 100);
  if (fx.board) g.board = clamp(g.board + fx.board, 0, 100);
  if (fx.credits) g.credits += fx.credits;
  if (fx.star) { const p = g.squad.find(x => x.id === fx.star); if (p) p.xp += 15; }
  if (fx.cond) for (const p of g.squad) p.cond = clamp(p.cond + fx.cond, 0, 100);
  if (fx.xp) for (const p of g.squad) p.xp += fx.xp;
}
export const fxText = fx => [['fans', 'Fans'], ['morale', 'Moral'], ['board', 'Vorstand'], ['credits', '₵'], ['cond', 'Kondition'], ['xp', 'XP']]
  .filter(([k]) => fx[k]).map(([k, n]) => `${fx[k] > 0 ? '+' : ''}${fx[k]} ${n}`).join(' · ');

// ───────── Ereignisse (Dilemmas) ─────────
const DILEMMAS = [
  g => ({ title: 'Sponsor-Angebot', txt: 'Ein Wettanbieter will auf die Trikotbrust. Die Fans sind skeptisch.', a: [
    { t: 'Annehmen', fx: { credits: 400 + myTeam(g).div * -60 + 180, fans: -6 } }, { t: 'Ablehnen', fx: { fans: 4 } }] }),
  g => ({ title: 'Trainingslager', txt: 'Der Co-Trainer schlägt ein hartes Extra-Training vor.', a: [
    { t: 'Volles Programm', fx: { xp: 18, cond: -15 } }, { t: 'Lieber regenerieren', fx: { cond: 12, morale: 2 } }] }),
  g => { const p = pick(g.squad); return { title: 'Ärger in der Kabine', txt: `${p.name} beschwert sich öffentlich über zu wenig Einsatzzeit.`, a: [
    { t: 'Strafe aufbrummen', fx: { morale: -3, board: 3, credits: 40 } }, { t: 'Unter vier Augen klären', fx: { morale: 3 } }] }; },
  g => ({ title: 'Fan-Aktion', txt: 'Der Fanclub fragt, ob das Team zum Sommerfest kommt.', a: [
    { t: 'Natürlich!', fx: { fans: 7, cond: -5 } }, { t: 'Keine Zeit, Fokus aufs Spiel', fx: { fans: -3, morale: 2 } }] }),
  g => ({ title: 'Stadion-Catering', txt: 'Die Bratwurstpreise erhöhen?', a: [
    { t: 'Ja, +20 %', fx: { credits: 150, fans: -4 } }, { t: 'Preise bleiben', fx: { fans: 2 } }] }),
  g => ({ title: 'Vorstandssitzung', txt: 'Der Vorstand wünscht sich mehr Jugendspieler im Kader.', a: [
    { t: 'Versprechen', fx: { board: 6, morale: -2 } }, { t: 'Ich entscheide selbst', fx: { board: -5, morale: 3 } }] }),
  g => ({ title: 'TV-Interview', txt: 'Ein Sender bietet Geld für eine Doku hinter den Kulissen.', a: [
    { t: 'Kameras rein!', fx: { credits: 250, morale: -4, fans: 3 } }, { t: 'Kabine bleibt privat', fx: { morale: 3 } }] }),
];
export function drawDilemma(g) {
  if (g.lastDilemma === `${g.season}-${g.week}` || !chance(.3)) return null;
  g.lastDilemma = `${g.season}-${g.week}`;
  return pick(DILEMMAS)(g);
}

// Altstände migrieren
export function migrate(g) {
  if (!g) return g;
  for (const t of g.teams) if (!t.kit) t.kit = kitFor(t.name);
  g.morale ??= 60; g.staff ??= { coach: 0, gkcoach: 0, fitness: 0, scout: 0 }; g.cup ??= newCup();
  for (const p of [...g.squad, ...(g.market || [])]) {
    if (!p.s) resetSeasonStats(p); p.lvl ??= 1; p.face ??= randInt(0, 99999);
    if (p.spd == null) {
      if (p.pos === 'TW') { p.spd = p.tmp; p.agi = p.tw - 2; p.ref = p.tw + 1; p.han = p.tw; }
      else { p.spd = p.tmp; p.tck = p.abw; p.tec = Math.round((p.sch + p.pas) / 2); p.drb = Math.round((p.tmp + p.pas + p.sch) / 3); }
      for (const k of ['tmp', 'sch', 'pas', 'abw', 'tw']) delete p[k];
    }
  }
  g.version = 2;
  return g;
}

function addResult(tab, h, a, gh, ga) {
  const H = tab[h], A = tab[a];
  H.p++; A.p++; H.gf += gh; H.ga += ga; A.gf += ga; A.ga += gh;
  if (gh > ga) { H.w++; A.l++; H.pts += 3; } else if (gh < ga) { A.w++; H.l++; A.pts += 3; } else { H.d++; A.d++; H.pts++; A.pts++; }
}

function improve(p) {
  const keys = p.pos === 'TW' ? ['ref', 'han', 'agi', 'ref', 'spd'] : p.pos === 'AB' ? ['tck', 'tck', 'spd', 'tec'] : p.pos === 'MF' ? ['tec', 'drb', 'tck', 'spd', 'tec'] : ['tec', 'drb', 'spd', 'tec'];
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
    if (p.age >= 31) { for (const k of ['spd', 'tck', 'tec', 'drb', 'agi', 'ref', 'han']) if (p[k] > 25) p[k] -= randInt(0, p.age >= 33 ? 4 : 2); }
    p.cond = 100; p.inj = 0;
    if (p.age >= 35 && chance(.5 + (p.age - 35) * .2)) { g.squad.splice(g.squad.indexOf(p), 1); out.lines.push(`👋 ${p.name} beendet mit ${p.age} seine Karriere.`); }
  }
  // Nachwuchs
  const youthLvl = g.upgrades.youth;
  const yp = makePlayer(pick(['AB', 'MF', 'ST', 'MF', 'ST', 'TW']), DIV_STRENGTH[my.div] - 14 + youthLvl * 2, { age: randInt(16, 18), potBonus: youthLvl * 3, traitChance: .2 + youthLvl * .06 });
  yp.salary = Math.max(5, Math.round(yp.salary / 2));
  if (g.squad.length < SQUAD_MAX) { g.squad.push(yp); out.lines.push(`🌱 Nachwuchstalent ${yp.name} (${POS[yp.pos]}, Potenzial ${yp.pot}) rückt in den Kader.`); }

  for (const p of g.squad) resetSeasonStats(p);
  g.history.push({ season: g.season, final: pos, div: oldDiv, cup: g.cup.winner === g.teamId ? 'Sieger' : CUP_ROUNDS[Math.min(g.cup.round, 4)] });
  g.cup = newCup();
  g.season++;
  setupSeason(g);
  refreshMarket(g);
  g.lineup = g.lineup.map(id => g.squad.some(p => p.id === id) ? id : null);
  if (!validLineup(g)) autoLineup(g);
  out.goal = boardGoal(g).text;
  return out;
}

export const isFired = g => g.board <= 0;
export const seasonOver = g => g.week >= g.weeks && !cupPending(g);

// ───────── Transfers ─────────
export function refreshMarket(g) {
  const div = myTeam(g).div, sc = g.upgrades.scouting + (g.staff?.scout ? 1 : 0);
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
export const load = () => { try { return migrate(JSON.parse(localStorage.getItem(KEY))); } catch { return null; } };
export const wipe = () => localStorage.removeItem(KEY);

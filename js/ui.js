import { esc, fmt, clamp, randInt, COUNTRIES } from './util.js';
import * as G from './game.js';
import { playChance } from './match.js';
import { sfx, unlockAudio, toggleMute, isMuted } from './audio.js';

let g = G.load();
let tab = 'hub';
let selSlot = null;     // Kader: ausgewählter Platz zum Tauschen
const $ = s => document.querySelector(s);
const app = $('#app');

function toast(msg, ms = 2400) { const t = $('#toast'); t.innerHTML = msg; t.classList.add('on'); clearTimeout(toast.t); toast.t = setTimeout(() => t.classList.remove('on'), ms); }
function modal(html) { const m = $('#modal'); m.querySelector('.inner').innerHTML = html; m.classList.remove('hidden'); m.scrollTop = 0; return m; }
function closeModal() { $('#modal').classList.add('hidden'); }
const save = () => G.save(g);
const starsHtml = o => `<span class="stars">${'★'.repeat(G.stars(o))}<span style="opacity:.25">${'★'.repeat(5 - G.stars(o))}</span></span>`;
const badge = (t, size = 34) => `<span class="badge" style="background:${t.colors[0]};--b2:${t.colors[1]};width:${size}px;height:${size}px;display:inline-block"></span>`;
const condBar = c => `<div class="bar cond"><i style="width:${c}%;background:${c > 70 ? 'var(--grn)' : c > 40 ? 'var(--yel)' : 'var(--red)'}"></i></div>`;
document.addEventListener('pointerdown', unlockAudio, { once: false });

// ───────── Titel & neues Spiel ─────────
function title() {
  $('#tabs').classList.add('hidden');
  app.innerHTML = `<div class="title">
    <div class="logo">PIXEL<br>KICKER</div>
    <p class="muted">Retro-Fußball · Manager & Action</p>
    <div style="display:flex;flex-direction:column;gap:12px;margin:40px auto;max-width:300px">
      ${g ? `<button class="btn go" id="cont">Weiter: ${esc(G.myTeam(g).name)}</button>` : ''}
      <button class="btn ${g ? '' : 'go'}" id="newg">Neues Spiel</button>
      <button class="btn" id="mute">${isMuted() ? '🔇 Ton aus' : '🔊 Ton an'}</button>
    </div>
    <p class="pix blink" style="color:var(--yel)">PRESS START</p></div>`;
  $('#cont')?.addEventListener('click', () => { sfx('click'); go('hub'); });
  $('#newg').onclick = () => { if (g && !confirm('Neues Spiel starten? Der aktuelle Spielstand wird überschrieben.')) return; sfx('click'); chooseCountry(); };
  $('#mute').onclick = () => { toggleMute(); title(); };
}

function chooseCountry() {
  app.innerHTML = `<h1 style="margin:10px 0 16px">Land wählen</h1>
    ${Object.entries(COUNTRIES).map(([k, c]) => `<button class="btn block" data-c="${k}" style="margin-bottom:10px;justify-content:flex-start;font-size:12px">
      <span style="font-size:26px;font-family:system-ui">${c.flag}</span> ${c.name}</button>`).join('')}
    <button class="btn block" id="back" style="margin-top:10px">Zurück</button>`;
  app.querySelectorAll('[data-c]').forEach(b => b.onclick = () => chooseTeam(G.newWorld(b.dataset.c)));
  $('#back').onclick = title;
}

function chooseTeam(world, div = 3) {
  const teams = world.teams.filter(t => t.div === div).sort((a, b) => b.str - a.str);
  app.innerHTML = `<h1 style="margin:10px 0 6px">Verein wählen</h1>
    <p class="muted">Starte unten und arbeite dich hoch – oder übernimm direkt ein Top-Team.</p>
    <div class="chips" style="margin:10px 0">${G.DIVS.map((n, i) => `<button class="chip ${i === div ? 'on' : ''}" data-d="${i}">${n}</button>`).join('')}</div>
    <div class="box list">${teams.map(t => `<button class="it" data-t="${t.id}" style="width:100%;text-align:left">${badge(t)}
      <span class="nm">${esc(t.name)}</span>${starsHtml(t.str + 2)}</button>`).join('')}</div>
    <input class="field" id="mgr" placeholder="Dein Name (Trainer)" maxlength="18" value="${esc(localStorage.getItem('pixelkicker.mgr') || '')}">
    <button class="btn block" id="back" style="margin-top:12px">Zurück</button>`;
  app.querySelectorAll('[data-d]').forEach(b => b.onclick = () => chooseTeam(world, +b.dataset.d));
  app.querySelectorAll('[data-t]').forEach(b => b.onclick = () => {
    const mgr = $('#mgr').value.trim() || 'Trainer';
    localStorage.setItem('pixelkicker.mgr', mgr);
    g = G.newGame(world, b.dataset.t, mgr); save(); sfx('win');
    const t = G.myTeam(g);
    modal(`<div style="text-align:center;padding-top:6vh">${badge(t, 80)}
      <h1 style="margin:16px 0">${esc(t.name)}</h1>
      <p>Willkommen, Trainer ${esc(mgr)}!</p><div class="box" style="text-align:left"><h3 style="margin-bottom:6px">Ziel des Vorstands</h3>${G.boardGoal(g).text}</div>
      <button class="btn go block" id="ok">Los geht's</button></div>`);
    $('#ok').onclick = () => { closeModal(); go('hub'); };
  });
  $('#back').onclick = chooseCountry;
}

// ───────── Navigation ─────────
function go(t) {
  tab = t; selSlot = null;
  $('#tabs').classList.remove('hidden');
  document.querySelectorAll('#tabs button').forEach(b => b.classList.toggle('on', b.dataset.t === t));
  ({ hub, squad, market, club, league })[t]();
  window.scrollTo(0, 0);
}
document.querySelectorAll('#tabs button').forEach(b => b.onclick = () => { sfx('click'); go(b.dataset.t); });

function header() {
  const t = G.myTeam(g);
  return `<div class="between" style="margin-bottom:12px">
    <div class="row">${badge(t)}<div><h2>${esc(t.name)}</h2><div class="muted">${G.DIVS[t.div]} · Saison ${g.season} · Spieltag ${Math.min(g.week + 1, g.weeks)}/${g.weeks}</div></div></div>
    <div style="text-align:right"><div class="pix" style="color:var(--yel)">${fmt(g.credits)} ₵</div><button class="muted" id="menu" style="font-size:18px">☰ Menü</button></div></div>`;
}
function bindHeader() { $('#menu').onclick = menu; }

// ───────── Start / Übersicht ─────────
function hub() {
  const t = G.myTeam(g), fx = G.nextFixture(g), me = G.teamRating(g);
  const pos = G.position(g);
  let next;
  if (fx) {
    const op = G.aiRating(fx.opp);
    const home = fx.home ? t : fx.opp, away = fx.home ? fx.opp : t;
    next = `<div class="box">
      <h3 class="muted" style="margin-bottom:10px">Nächstes Spiel · ${fx.home ? 'Heim' : 'Auswärts'}</h3>
      <div class="between"><div class="row">${badge(home)}<b>${esc(home.name)}</b></div><span class="pix">VS</span><div class="row"><b>${esc(away.name)}</b>${badge(away)}</div></div>
      <div class="statrow" style="margin-top:10px"><span>Deine Stärke ${starsHtml(me.ovr)} ${me.ovr}</span><span>${op.ovr} ${starsHtml(op.ovr)}</span></div>
      <button class="btn go block" id="play" style="margin-top:12px">⚽ Anpfiff</button></div>`;
  } else {
    next = `<div class="box" style="text-align:center"><h2 style="margin-bottom:10px">Saison beendet!</h2><button class="btn yel block" id="endS">Saisonabschluss</button></div>`;
  }
  const lastRes = g.history.filter(h => h.week).slice(-5);
  app.innerHTML = header() + next + `
    <div class="box">
      <div class="statrow"><span>Tabellenplatz</span><b class="pix">${pos}.</b></div>
      <div class="statrow"><span>Vorstand</span><span style="width:55%">${barBig(g.board)}</span></div>
      <div class="statrow"><span>Fans</span><span style="width:55%">${barBig(g.fans)}</span></div>
      <div class="statrow"><span>Form</span><span>${lastRes.map(h => `<b style="color:${h.my > h.their ? 'var(--grn)' : h.my < h.their ? 'var(--red)' : 'var(--yel)'}">${h.my > h.their ? 'S' : h.my < h.their ? 'N' : 'U'}</b>`).join(' ') || '–'}</span></div>
      <p class="muted" style="margin:8px 0 0">🎯 ${G.boardGoal(g).text}</p>
    </div>
    <div class="box"><h3 style="margin-bottom:6px">News</h3>${g.news.slice(0, 6).map(n => `<div class="muted">· ${esc(n.txt)}</div>`).join('') || '<div class="muted">–</div>'}</div>`;
  bindHeader();
  $('#play')?.addEventListener('click', preMatch);
  $('#endS')?.addEventListener('click', seasonEnd);
}
const barBig = v => `<div class="bar" style="height:14px"><i style="width:${v}%;background:${v > 60 ? 'var(--grn)' : v > 30 ? 'var(--yel)' : 'var(--red)'}"></i></div>`;

// ───────── Kader ─────────
function squad() {
  const f = G.FORMATIONS[g.formation].slots, lu = G.lineupPlayers(g);
  const bench = g.squad.filter(p => !g.lineup.includes(p.id)).sort((a, b) => 'TWABMFST'.indexOf(a.pos) - 'TWABMFST'.indexOf(b.pos) || G.overall(b) - G.overall(a));
  const row = (p, slotIdx, label) => {
    if (!p) return `<div class="it ${selSlot === slotIdx ? 'sel' : ''}" data-s="${slotIdx}"><span class="pos ${label}">${label}</span><span class="nm muted">– leer –</span></div>`;
    const o = G.overall(p);
    const misfit = label && label !== p.pos ? ' <span style="color:var(--red)">!</span>' : '';
    return `<div class="it ${selSlot === (slotIdx ?? p.id) ? 'sel' : ''}" data-s="${slotIdx ?? ''}" data-p="${p.id}">
      <span class="pos ${label || p.pos}">${label || p.pos}</span>
      <span class="nm">${esc(p.name)}${misfit}${p.inj ? ' 🚑' + p.inj : ''}${p.trait ? ' ✦' : ''}<br><span class="muted" style="font-size:17px">${p.age} J. · ${starsHtml(o)}</span></span>
      ${condBar(p.cond)}<span class="ovr">${o}</span><button class="muted" data-info="${p.id}" style="padding:0 4px">ⓘ</button></div>`;
  };
  const r = G.teamRating(g);
  app.innerHTML = header() + `
    <div class="box"><div class="between"><h3>Taktik</h3><button class="chip" id="auto">Auto-Aufstellung</button></div>
      <div class="chips" style="margin-top:10px">${Object.keys(G.FORMATIONS).map(k => `<button class="chip ${k === g.formation ? 'on' : ''}" data-f="${k}">${k}</button>`).join('')}</div>
      <div class="statrow" style="margin-top:10px"><span>Angriff <b>${Math.round(r.att)}</b></span><span>Abwehr <b>${Math.round(r.def)}</b></span><span>Tor <b>${Math.round(r.gk)}</b></span></div></div>
    <p class="muted" style="margin:0 0 8px">Tippe zwei Spieler an, um sie zu tauschen. ⓘ = Details</p>
    <div class="box list"><h3 style="margin-bottom:6px">Startelf</h3>${f.map(([pos], i) => row(lu[i], i, pos)).join('')}</div>
    <div class="box list"><h3 style="margin-bottom:6px">Bank (${bench.length})</h3>${bench.map(p => row(p, null, null)).join('') || '<div class="muted">–</div>'}</div>
    <p class="muted">Kader: ${g.squad.length}/${G.SQUAD_MAX} · Gehälter: ${fmt(g.squad.reduce((s, p) => s + p.salary, 0))} ₵ pro Spiel</p>`;
  bindHeader();
  app.querySelectorAll('[data-f]').forEach(b => b.onclick = () => { g.formation = b.dataset.f; G.autoLineup(g); save(); squad(); });
  $('#auto').onclick = () => { G.autoLineup(g); save(); toast('Beste Elf aufgestellt'); squad(); };
  app.querySelectorAll('[data-info]').forEach(b => b.onclick = e => { e.stopPropagation(); playerInfo(b.dataset.info); });
  app.querySelectorAll('.it').forEach(el => el.onclick = () => {
    const key = el.dataset.s !== '' ? +el.dataset.s : el.dataset.p;
    if (selSlot === null) { selSlot = key; sfx('click'); return squad(); }
    swap(selSlot, key); selSlot = null; save(); squad();
  });
}
function swap(a, b) {
  if (a === b) return;
  const isSlot = k => typeof k === 'number';
  if (isSlot(a) && isSlot(b)) { [g.lineup[a], g.lineup[b]] = [g.lineup[b], g.lineup[a]]; return; }
  const slot = isSlot(a) ? a : isSlot(b) ? b : null, pid = isSlot(a) ? b : a;
  if (slot === null) return;
  const p = g.squad.find(x => x.id === pid);
  if (p?.inj) return toast('Verletzt – kann nicht spielen');
  g.lineup[slot] = pid; sfx('click');
}

function playerInfo(id, fromMarket = false) {
  const p = (fromMarket ? g.market : g.squad).find(x => x.id === id); if (!p) return;
  const o = G.overall(p), tr = p.trait ? G.traitInfo(p.trait) : null;
  const attr = (n, v) => `<div class="attr"><span>${n}</span><div class="bar"><i style="width:${v}%;background:${v > 75 ? 'var(--grn)' : v > 55 ? 'var(--yel)' : 'var(--red)'}"></i></div><b>${v}</b></div>`;
  const m = modal(`<div class="between"><h1>${esc(p.name)}</h1><button class="btn" id="x">✕</button></div>
    <div class="row" style="margin:10px 0"><span class="pos ${p.pos}">${p.pos}</span><span>${G.POS[p.pos]} · ${p.age} Jahre</span></div>
    <div class="box"><div class="between"><span>Stärke</span><span>${starsHtml(o)} <b class="pix">${o}</b></span></div>
      <div class="between"><span>Potenzial</span><b>${p.pot}</b></div>
      ${!fromMarket ? `<div class="between"><span>Training</span><div class="bar" style="width:50%"><i style="width:${p.xp}%;background:var(--blu)"></i></div></div>
      <div class="between"><span>Kondition</span><div style="width:50%">${condBar(p.cond)}</div></div>` : ''}
      ${tr ? `<div style="margin-top:8px;color:var(--yel)">✦ ${tr.name}: <span class="muted">${tr.desc}</span></div>` : ''}</div>
    <div class="box">${p.pos === 'TW' ? attr('Torwart', p.tw) : ''}${attr('Tempo', p.tmp)}${attr('Schuss', p.sch)}${attr('Pass', p.pas)}${attr('Abwehr', p.abw)}</div>
    <div class="box"><div class="between"><span>Gehalt</span><b>${p.salary} ₵/Spiel</b></div>
      ${!fromMarket ? `<div class="between"><span>Einsätze / Tore</span><b>${p.apps} / ${p.goals}</b></div><div class="between"><span>Verkaufswert</span><b>${fmt(G.sellPrice(p))} ₵</b></div>` :
        `<div class="between"><span>Ablöse</span><b style="color:var(--yel)">${fmt(p.price)} ₵</b></div>`}</div>
    ${fromMarket ? `<button class="btn go block" id="buy">Verpflichten für ${fmt(p.price)} ₵</button>` : `<button class="btn red block" id="sell">Verkaufen für ${fmt(G.sellPrice(p))} ₵</button>`}`);
  $('#x').onclick = closeModal;
  $('#sell')?.addEventListener('click', () => {
    if (!confirm(`${p.name} wirklich verkaufen?`)) return;
    const err = G.sell(g, id); if (err) return toast(err);
    save(); closeModal(); toast(`${esc(p.name)} verkauft`); sfx('click'); go(tab);
  });
  $('#buy')?.addEventListener('click', () => { const err = G.buy(g, id); if (err) return toast(err); save(); closeModal(); sfx('win'); toast(`✍️ ${esc(p.name)} verpflichtet!`); go(tab); });
}

// ───────── Transfermarkt ─────────
function market() {
  app.innerHTML = header() + `<div class="box"><h3>Transfermarkt</h3><p class="muted" style="margin:6px 0 0">Neue Spieler alle 2 Spieltage. Besseres Scouting = bessere Spieler.</p></div>
    <div class="box list">${g.market.map(p => { const o = G.overall(p); return `<div class="it" data-m="${p.id}"><span class="pos ${p.pos}">${p.pos}</span>
      <span class="nm">${esc(p.name)}${p.trait ? ' ✦' : ''}<br><span class="muted" style="font-size:17px">${p.age} J. · Pot. ${p.pot} · ${starsHtml(o)}</span></span>
      <span style="text-align:right"><span class="ovr">${o}</span><br><span style="color:var(--yel);font-size:18px">${fmt(p.price)} ₵</span></span></div>`; }).join('') || '<div class="muted">Keine Spieler verfügbar.</div>'}</div>`;
  bindHeader();
  app.querySelectorAll('[data-m]').forEach(el => el.onclick = () => playerInfo(el.dataset.m, true));
}

// ───────── Verein ─────────
function club() {
  const s = g.stats;
  app.innerHTML = header() + `<div class="box"><h3 style="margin-bottom:8px">Anlagen</h3>
    ${Object.entries(G.UPGRADES).map(([k, u]) => { const lvl = g.upgrades[k], max = lvl >= G.MAX_UPGRADE, cost = G.upgradeCost(lvl);
      return `<div class="between" style="padding:8px 0;border-bottom:2px dashed #ffffff14"><div><b>${u.icon} ${u.name}</b> <span class="pix" style="color:var(--yel)">${'▮'.repeat(lvl)}<span style="opacity:.25">${'▮'.repeat(G.MAX_UPGRADE - lvl)}</span></span>
      <div class="muted" style="font-size:18px">${u.desc}</div></div>
      <button class="btn ${max ? '' : 'yel'}" data-u="${k}" ${max ? 'disabled' : ''} style="padding:10px 8px;font-size:9px">${max ? 'MAX' : fmt(cost) + ' ₵'}</button></div>`; }).join('')}</div>
    <div class="box"><h3 style="margin-bottom:8px">Bilanz</h3>
      <div class="statrow"><span>Siege / Remis / Niederlagen</span><b>${s.wins} / ${s.draws} / ${s.losses}</b></div>
      <div class="statrow"><span>Tore</span><b>${s.gf} : ${s.ga}</b></div>
      <div class="statrow"><span>Titel / Aufstiege</span><b>${s.titles} / ${s.promotions}</b></div>
      <div class="statrow"><span>Gehälter pro Spiel</span><b>${fmt(g.squad.reduce((a, p) => a + p.salary, 0))} ₵</b></div></div>
    <div class="box"><h3 style="margin-bottom:8px">Torjäger</h3>${[...g.squad].sort((a, b) => b.goals - a.goals).slice(0, 5).map(p => `<div class="statrow"><span>${esc(p.name)}</span><b>${p.goals}</b></div>`).join('')}</div>`;
  bindHeader();
  app.querySelectorAll('[data-u]').forEach(b => b.onclick = () => {
    const k = b.dataset.u;
    if (!confirm(`${G.UPGRADES[k].name} ausbauen für ${fmt(G.upgradeCost(g.upgrades[k]))} ₵?`)) return;
    const err = G.upgrade(g, k); if (err) return toast(err);
    save(); sfx('win'); toast(`${G.UPGRADES[k].icon} ${G.UPGRADES[k].name} ausgebaut!`); club();
  });
}

// ───────── Liga ─────────
let leagueDiv = null;
function league() {
  const my = G.myTeam(g), d = leagueDiv ?? my.div;
  const t = G.table(g, d);
  const last = g.results[d].filter(r => r.week === g.week - 1);
  const name = id => g.teams.find(x => x.id === id).name;
  app.innerHTML = header() + `<div class="chips" style="margin-bottom:10px">${G.DIVS.map((n, i) => `<button class="chip ${i === d ? 'on' : ''}" data-d="${i}">${n}</button>`).join('')}</div>
    <div class="box"><table><tr><th>#</th><th>Team</th><th>Sp</th><th>Diff</th><th>Pkt</th></tr>
    ${t.map((r, i) => `<tr class="${r.id === g.teamId ? 'me' : ''} ${d > 0 && i < 2 ? 'up' : ''} ${d < G.DIVS.length - 1 && i >= t.length - 2 ? 'down' : ''}">
      <td>${i + 1}</td><td>${esc(r.team.name)}</td><td>${r.p}</td><td>${r.gf - r.ga > 0 ? '+' : ''}${r.gf - r.ga}</td><td><b>${r.pts}</b></td></tr>`).join('')}</table>
    <p class="muted" style="margin:8px 0 0;font-size:17px">Grün = Aufstieg · Rot = Abstieg</p></div>
    ${last.length ? `<div class="box"><h3 style="margin-bottom:6px">Letzter Spieltag</h3>${last.map(r => `<div class="statrow"><span>${esc(name(r.h))} – ${esc(name(r.a))}</span><b>${r.gh}:${r.ga}</b></div>`).join('')}</div>` : ''}`;
  bindHeader();
  app.querySelectorAll('[data-d]').forEach(b => b.onclick = () => { leagueDiv = +b.dataset.d; league(); });
}

// ───────── Spieltag ─────────
function preMatch() {
  if (!G.validLineup(g)) { G.autoLineup(g); if (!G.validLineup(g)) return toast('Keine gültige Aufstellung – zu viele Verletzte?'); }
  const tired = G.lineupPlayers(g).filter(p => p.cond < 50);
  if (tired.length && !confirm(`${tired.length} Spieler in der Startelf sind erschöpft (unter 50 % Kondition). Trotzdem spielen?`)) return go('squad');
  matchDay();
}

async function matchDay() {
  $('#tabs').classList.add('hidden');
  const plan = G.planMatch(g), t = G.myTeam(g), opp = plan.fx.opp;
  const home = plan.fx.home;
  let my = 0, their = 0; const scorers = [];
  app.innerHTML = `<div class="scoreboard">
      <div class="tn">${badge(home ? t : opp)}<br>${esc((home ? t : opp).name)}</div>
      <div><div class="sc" id="sc">0 : 0</div><div class="pix" id="min" style="margin-top:6px">0'</div></div>
      <div class="tn">${badge(home ? opp : t)}<br>${esc((home ? opp : t).name)}</div></div>
    <div id="stage"></div><div class="ticker" id="tick"></div>
    <div class="row" style="margin-top:10px"><button class="btn" id="speed">⏩ Schnell</button><button class="btn" id="simall">Rest simulieren</button></div>`;
  let fast = false, simAll = false;
  $('#speed').onclick = () => { fast = !fast; $('#speed').classList.toggle('yel', fast); };
  $('#simall').onclick = () => { simAll = true; fast = true; };
  const tick = (txt, cls = '') => { const el = $('#tick'); el.insertAdjacentHTML('afterbegin', `<div class="${cls}">${txt}</div>`); };
  const score = () => $('#sc').textContent = home ? `${my} : ${their}` : `${their} : ${my}`;
  const wait = ms => new Promise(r => setTimeout(r, fast ? ms / 5 : ms));
  const slots = G.FORMATIONS[g.formation].slots, lineup = G.lineupPlayers(g);
  sfx('whistle'); tick("0' Anpfiff!");
  let minute = 0;
  for (const ev of [...plan.events, { min: 90, type: 'end' }]) {
    while (minute < ev.min) { minute = Math.min(ev.min, minute + randInt(2, 6)); $('#min').textContent = minute + "'"; await wait(120); }
    if (ev.type === 'end') break;
    if (ev.type === 'chance') {
      tick(`${ev.min}' ⚡ Chance für ${esc(t.name)}!`);
      let res;
      if (simAll) res = { goal: Math.random() < G.autoChanceProb(plan.me, plan.op), scorer: null };
      else {
        const choice = await askPlay(ev.min);
        if (choice === 'auto') res = { goal: Math.random() < G.autoChanceProb(plan.me, plan.op), scorer: null };
        else {
          $('#stage').scrollIntoView({ block: 'start', behavior: 'smooth' });
          res = await playChance($('#stage'), { players: lineup.map((p, i) => ({ p, slot: slots[i] })), colors: t.colors, opp: { str: opp.str, colors: opp.colors }, minute: ev.min, score: home ? [my, their] : [their, my] });
          $('#stage').innerHTML = '';
        }
      }
      if (res.goal) {
        my++;
        const sc = res.scorer || pickScorer(lineup);
        scorers.push(sc);
        const p = g.squad.find(x => x.id === sc);
        tick(`${ev.min}' ⚽ TOR! ${esc(p?.name || '')}`, 'g'); if (simAll || !res.how) sfx('goal');
      } else tick(`${ev.min}' ✗ Chance vergeben`, 'muted');
      score();
    } else if (ev.type === 'oppgoal') {
      their++; score(); sfx('oppgoal'); tick(`${ev.min}' ⚽ Tor für ${esc(opp.name)}`, 'b'); await wait(900);
    } else {
      tick(`${ev.min}' ${esc(opp.name)} vergibt`, 'muted'); await wait(400);
    }
  }
  $('#min').textContent = "90'"; sfx('whistle'); tick("90' Abpfiff!");
  await wait(800);
  const report = G.finishWeek(g, my, their, scorers);
  save();
  postMatch(report);
}

function pickScorer(lineup) {
  const w = lineup.map((p, i) => { const pos = G.FORMATIONS[g.formation].slots[i][0]; return pos === 'ST' ? 5 : pos === 'MF' ? 2 : pos === 'AB' ? .5 : 0; });
  let r = Math.random() * w.reduce((a, b) => a + b, 0);
  for (let i = 0; i < w.length; i++) { r -= w[i]; if (r <= 0) return lineup[i].id; }
  return lineup[10].id;
}

function askPlay(min) {
  return new Promise(res => {
    $('#stage').innerHTML = `<div class="box" style="margin-top:10px;text-align:center"><h2 style="margin-bottom:12px;color:var(--yel)">${min}' CHANCE!</h2>
      <div class="row" style="justify-content:center"><button class="btn go" id="pl">▶ Selbst spielen</button><button class="btn" id="au">Auto</button></div></div>`;
    $('#pl').onclick = () => res('play'); $('#au').onclick = () => { $('#stage').innerHTML = ''; res('auto'); };
  });
}

function postMatch(rep) {
  const r = rep.result, won = r.myGoals > r.oppGoals, draw = r.myGoals === r.oppGoals;
  if (won) sfx('win');
  const m = rep.money;
  modal(`<div style="text-align:center;padding-top:4vh"><h1 style="font-size:24px;color:${won ? 'var(--grn)' : draw ? 'var(--yel)' : 'var(--red)'}">${won ? 'SIEG!' : draw ? 'REMIS' : 'NIEDERLAGE'}</h1>
    <p class="pix" style="font-size:20px;margin:14px 0">${r.myGoals} : ${r.oppGoals}</p><p class="muted">gegen ${esc(r.opp)} (${r.home ? 'Heim' : 'Auswärts'})</p></div>
    <div class="box"><h3 style="margin-bottom:6px">Finanzen</h3>
      ${m.ticket ? `<div class="statrow"><span>Zuschauer</span><b style="color:var(--grn)">+${fmt(m.ticket)}</b></div>` : ''}
      <div class="statrow"><span>TV-Geld</span><b style="color:var(--grn)">+${fmt(m.tv)}</b></div>
      ${m.bonus ? `<div class="statrow"><span>Prämie</span><b style="color:var(--grn)">+${fmt(m.bonus)}</b></div>` : ''}
      <div class="statrow"><span>Gehälter</span><b style="color:var(--red)">−${fmt(m.wages)}</b></div>
      <div class="statrow"><span>Kontostand</span><b style="color:var(--yel)">${fmt(g.credits)} ₵</b></div></div>
    ${rep.lines.length ? `<div class="box">${rep.lines.map(l => `<div>${esc(l)}</div>`).join('')}</div>` : ''}
    <button class="btn go block" id="ok">Weiter</button>`);
  $('#ok').onclick = () => {
    closeModal();
    if (G.isFired(g)) return fired();
    if (g.credits < 0) toast('⚠️ Konto im Minus! Der Vorstand wird unruhig.', 3500);
    go('hub');
  };
}

function seasonEnd() {
  const pos = G.position(g), div = G.myTeam(g).div;
  const out = G.endSeason(g); save();
  sfx('win');
  modal(`<div style="text-align:center;padding-top:4vh"><h1>Saison ${g.season - 1} beendet</h1><p class="pix" style="margin:14px 0;color:var(--yel)">Platz ${pos} · ${G.DIVS[div]}</p></div>
    <div class="box">${out.lines.map(l => `<div style="margin:4px 0">${esc(l)}</div>`).join('')}</div>
    <div class="box"><h3 style="margin-bottom:6px">Neues Ziel</h3>${esc(out.goal)}</div>
    <button class="btn go block" id="ok">Neue Saison</button>`);
  $('#ok').onclick = () => { closeModal(); if (G.isFired(g)) return fired(); go('hub'); };
}

function fired() {
  sfx('oppgoal');
  modal(`<div style="text-align:center;padding-top:10vh"><div style="font-size:60px">📉</div><h1 style="color:var(--red);margin:16px 0">ENTLASSEN!</h1>
    <p>Der Vorstand hat das Vertrauen verloren.</p><p class="muted">Bilanz: ${g.stats.wins} Siege, ${g.stats.titles} Titel, ${g.stats.promotions} Aufstiege</p>
    <button class="btn go block" id="ok" style="margin-top:20px">Neuen Verein suchen</button></div>`);
  $('#ok').onclick = () => { closeModal(); G.wipe(); g = null; chooseCountry(); };
}

function menu() {
  modal(`<div class="between"><h1>Menü</h1><button class="btn" id="x">✕</button></div>
    <div style="display:flex;flex-direction:column;gap:10px;margin-top:16px">
      <button class="btn block" id="mute">${isMuted() ? '🔇 Ton ist aus' : '🔊 Ton ist an'}</button>
      <button class="btn block" id="help">❓ Anleitung</button>
      <button class="btn block" id="title">🏠 Titelbildschirm</button>
      <button class="btn red block" id="reset">Spielstand löschen</button></div>`);
  $('#x').onclick = closeModal;
  $('#mute').onclick = () => { toggleMute(); menu(); };
  $('#title').onclick = () => { closeModal(); title(); };
  $('#reset').onclick = () => { if (!confirm('Spielstand wirklich löschen?')) return; G.wipe(); g = null; closeModal(); title(); };
  $('#help').onclick = () => modal(`<div class="between"><h1>Anleitung</h1><button class="btn" id="x">✕</button></div>
    <div class="box" style="margin-top:12px">
      <p><b>Spielszenen:</b> Dein Spieler mit dem gelben Pfeil läuft automatisch Richtung Tor. Wische über das Spielfeld, um zu passen oder zu schießen: Richtung = Wischrichtung, Länge = Kraft. Während du wischst, läuft das Spiel in Zeitlupe.</p>
      <p><b>Schuss:</b> Nah am Tor (ca. 35 m) und grob aufs Tor gewischt = Schuss. Sonst Pass – Pässe werden leicht zum nächsten Mitspieler gelenkt.</p>
      <p><b>Kondition:</b> Wer spielt, wird müde. Rotiere, sonst sinkt die Stärke und das Verletzungsrisiko steigt.</p>
      <p><b>Training:</b> Spieler sammeln Erfahrung und verbessern sich bis zu ihrem Potenzial – junge Spieler schneller.</p>
      <p><b>Vorstand:</b> Verlieren kostet Vertrauen. Fällt der Balken auf null, bist du entlassen.</p></div>`) && ($('#x').onclick = closeModal);
}

// Start
title();

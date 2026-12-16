import { esc, fmt, clamp, pick, chance, COUNTRIES } from './util.js';
import * as G from './game.js';
import { playAttack } from './match.js';
import { createOverview } from './sim.js';
import { crestSVG, kitsForMatch } from './kits.js';
import { faceSVG } from './portrait.js';
import { makeLook, spriteURL } from './sprites.js';
import { buildStadium, stadiumTypeFor, Pw, STADIUM_NAMES } from './stadium.js';
import { sfx, unlockAudio, toggleMute, isMuted } from './audio.js';

let g = G.load();
const $ = s => document.querySelector(s);
const app = $('#app');
let leagueTab = 'table', leagueDiv = null;

function toast(msg, ms = 2400) { const t = $('#toast'); t.innerHTML = msg; t.classList.add('on'); clearTimeout(toast.t); toast.t = setTimeout(() => t.classList.remove('on'), ms); }
function modal(html) { const m = $('#modal'); m.classList.remove('narrow'); m.querySelector('.inner').innerHTML = html; m.classList.remove('hidden'); m.querySelector('.inner').scrollTop = 0; return m; }
function closeModal() { $('#modal').classList.add('hidden'); }
function confirmBox(txt, yes = 'Ja', no = 'Nein') {
  return new Promise(res => {
    modal(`<p style="font-size:26px;margin:4px 0 18px">${txt}</p><div class="between"><button class="btn blue big" id="cn">${no}</button><button class="btn big" id="cy">${yes}</button></div>`);
    $('#cn').onclick = () => { closeModal(); res(false); }; $('#cy').onclick = () => { closeModal(); res(true); };
  });
}
const save = () => G.save(g);
const starsHtml = o => { const s = G.stars(o); return `<span class="stars">${'★'.repeat(s)}<s>${'★'.repeat(5 - s)}</s></span>`; };
const crest = (t, size = 28) => `<span class="crest">${crestSVG(t.kit, size, t.short?.[0] || '')}</span>`;
const valCol = v => v >= 75 ? 'var(--grn)' : v >= 58 ? 'var(--yel)' : v >= 45 ? 'var(--org)' : '#ff6a70';
const bar = (v, col) => `<div class="bar"><i style="width:${clamp(v, 0, 100)}%;background:${col || (v > 65 ? 'var(--grn)' : v > 35 ? 'var(--yel)' : '#ff6a70')}"></i></div>`;
const sign = v => v > 0 ? `<span class="plus">+${fmt(v)}</span>` : v < 0 ? `<span class="minus">−${fmt(-v)}</span>` : '<span class="muted">±0</span>';
const teamById = id => g.teams.find(t => t.id === id);
const short = n => n.split(' ').pop();
const lookOf = (p, kit) => makeLook(p, kit || G.myTeam(g).kit, p.pos === 'TW');
const ABBR = { spd: 'TEM', tck: 'TCK', tec: 'TEC', drb: 'DRI', agi: 'AGI', ref: 'REF', han: 'HAN' };
const av4 = p => `<div class="av4">${G.attrsOf(p).map(([k]) => `<span>${ABBR[k]}<b style="color:${valCol(p[k])}">${p[k]}</b></span>`).join('')}</div>`;
document.addEventListener('pointerdown', unlockAudio);
// iOS: Pinch-Zoom und Kontextmenü unterbinden, beim Verlassen speichern
['gesturestart', 'gesturechange'].forEach(t => document.addEventListener(t, e => e.preventDefault(), { passive: false }));
document.addEventListener('contextmenu', e => e.preventDefault());
addEventListener('pagehide', () => { if (g) G.save(g); });
document.addEventListener('visibilitychange', () => { if (document.hidden && g) G.save(g); });
$('#modal').addEventListener('click', e => { if (e.target.id === 'modal' && !$('#modal').dataset.lock) closeModal(); });

// Stadion als Menü-Hintergrund
function setBackdrop(team) {
  setTimeout(() => {
    try {
      const st = buildStadium({ type: team ? stadiumTypeFor(team, true, g) : 3, kit: team?.kit || { shirt: '#d9323b', trim: '#ffffff' }, name: team?.name || 'Pixel Kicker' });
      const c = document.createElement('canvas'); c.width = 480; c.height = 270;
      const [x, y] = Pw(30, 6);
      c.getContext('2d').drawImage(st.canvas, x - 240, y - 175, 480, 270, 0, 0, 480, 270);
      app.style.setProperty('--bgimg', `url(${c.toDataURL()})`);
    } catch (e) { console.warn(e); }
  }, 30);
}

// ───────── Titel & neues Spiel ─────────
const standalone = matchMedia('(display-mode: standalone)').matches || navigator.standalone === true;
// Android/Desktop: beim ersten Tippen in den Vollbildmodus (iOS kann das im Browser nicht)
document.addEventListener('pointerdown', () => { if (!standalone && document.documentElement.requestFullscreen && !document.fullscreenElement && matchMedia('(pointer:coarse)').matches) document.documentElement.requestFullscreen().catch(() => {}); }, { once: true });
function title() {
  closeModal();
  const k1 = g ? G.myTeam(g).kit : { shirt: '#d9323b', trim: '#ffffff', pat: 's', shorts: '#ffffff', socks: '#d9323b' };
  const k2 = { shirt: '#1d4fb8', trim: '#ffffff', pat: 'c', shorts: '#ffffff', socks: '#1d4fb8' };
  app.innerHTML = `<div class="title">
    <img class="hero l" src="${spriteURL(makeLook({ face: 4242 }, k1), 'kick', 1)}" alt="">
    <img class="hero r" src="${spriteURL(makeLook({ face: 777 }, k2), 'slide', 0, true)}" alt="">
    <div class="logo">PIXEL KICKER</div>
    <p style="font-size:26px;text-shadow:2px 2px 0 #000">Retro-Fußball · Manager & Action</p>
    <div class="row" style="margin-top:22px;flex-wrap:wrap;justify-content:center">
      ${g ? `<button class="btn big" id="cont">▶ Weiter: ${esc(G.myTeam(g).name)}</button>` : ''}
      <button class="btn ${g ? 'blue' : ''} big" id="newg">Neues Spiel</button>
      <button class="btn blue big ico" id="hlp" aria-label="Steuerung">❓</button>
      <button class="btn blue big ico" id="mute" aria-label="Ton">${isMuted() ? '🔇' : '🔊'}</button>
    </div>
    <p class="pix blink" style="color:var(--yel);margin-top:20px;text-shadow:2px 2px 0 #000">PRESS START</p>
    ${standalone ? '' : `<p class="a2hs">📲 Tipp: ${/iPhone|iPad/.test(navigator.userAgent) ? 'Teilen → „Zum Home-Bildschirm“' : 'Menü → „Zum Startbildschirm hinzufügen“'} – dann läuft Pixel Kicker im Vollbild.</p>`}</div>`;
  $('#cont')?.addEventListener('click', () => { sfx('click'); hub(); });
  $('#newg').onclick = async () => { if (g && !(await confirmBox('Neues Spiel starten? Der aktuelle Spielstand wird überschrieben.'))) return; sfx('click'); chooseCountry(); };
  $('#mute').onclick = () => { toggleMute(); title(); };
  $('#hlp').onclick = help;
}

function shell(titleTxt, body, { back, cont, contLabel = 'Weiter', center = '', top = '' } = {}) {
  app.innerHTML = `<div class="scr">
    <div class="top"><div class="club">${top}</div><div class="ribbon">${titleTxt}</div><div class="right" id="topR"></div></div>
    <main class="body">${body}</main>
    <div class="bottom"><div class="l">${back ? '<button class="btn blue big" id="back"><span class="ar">◀</span><span class="lbl-n">Zurück</span></button>' : ''}</div><div class="c">${center}</div>
      <div class="r">${cont ? `<button class="btn big cont" id="cont">${contLabel} <span class="arr">▶</span></button>` : ''}</div></div></div>`;
  if (back) $('#back').onclick = () => { sfx('click'); back(); };
  if (cont) $('#cont').onclick = () => { sfx('click'); cont(); };
}

function chooseCountry() {
  shell('Land wählen', `<div class="cards" style="grid-template-columns:repeat(auto-fill,minmax(220px,1fr));align-content:center;height:100%">${Object.entries(COUNTRIES).map(([k, c]) => `<button class="btn big" data-c="${k}" style="height:84px;font-size:14px">
      <span style="font-size:34px;font-family:system-ui;text-shadow:none">${c.flag}</span> ${c.name}</button>`).join('')}</div>`, { back: title });
  app.querySelectorAll('[data-c]').forEach(b => b.onclick = () => chooseTeam(G.newWorld(b.dataset.c)));
}

function chooseTeam(world, div = 3) {
  const teams = world.teams.filter(t => t.div === div).sort((a, b) => b.str - a.str);
  shell('Verein wählen', `<div class="col" style="height:100%">
      <div class="between"><div class="chips">${G.DIVS.map((n, i) => `<button class="chip ${i === div ? 'on' : ''}" data-d="${i}">${n}</button>`).join('')}</div>
      <label class="row" style="gap:8px"><span class="pix" style="font-size:9px;color:var(--mute)">TRAINER</span><input class="field" id="mgr" placeholder="Dein Name" maxlength="18" style="width:220px" enterkeyhint="done" value="${esc(localStorage.getItem('pixelkicker.mgr') || '')}"></label></div>
      <div class="cards scroll" style="grid-template-columns:repeat(auto-fill,minmax(250px,1fr))">${teams.map(t => `<button class="pcard" data-t="${t.id}" style="cursor:pointer">${crestSVG(t.kit, 40, t.short[0])}
      <span style="min-width:0;flex:1"><span class="nm" style="display:block">${esc(t.name)}</span>${starsHtml(t.str + 2)}</span>
      <img src="${spriteURL(makeLook({ face: t.name.length * 977 }, t.kit))}" style="width:48px;height:45px;image-rendering:pixelated"></button>`).join('')}</div></div>`, { back: chooseCountry });
  app.querySelectorAll('[data-d]').forEach(b => b.onclick = () => chooseTeam(world, +b.dataset.d));
  app.querySelectorAll('[data-t]').forEach(b => b.onclick = () => {
    const mgr = $('#mgr').value.trim() || 'Trainer';
    localStorage.setItem('pixelkicker.mgr', mgr);
    g = G.newGame(world, b.dataset.t, mgr); save(); sfx('win');
    const t = G.myTeam(g);
    setBackdrop(t);
    modal(`<div class="row" style="gap:18px">${crestSVG(t.kit, 100, t.short[0])}<div style="flex:1"><h1>${esc(t.name)}</h1>
      <p style="font-size:24px">Willkommen${mgr === 'Trainer' ? ', Trainer' : `, Trainer ${esc(mgr)}`}!</p><div class="box"><h3>Ziel des Vorstands</h3>${G.boardGoal(g).text}</div>
      <div style="text-align:right;margin-top:12px"><button class="btn big" id="ok">Los geht's ▶</button></div></div></div>`);
    $('#ok').onclick = () => { closeModal(); hub(); };
  });
}
const kitIcon = (k, s = 22) => `<svg width="${s}" height="${s}" viewBox="0 0 12 12" shape-rendering="crispEdges" style="flex:none">
  <path d="M3 1h2l1 1 1-1h2l3 3-2 2-1-1v6H3V5L2 6 0 4z" fill="#000"/><path d="M3.3 1.6h1.5l1.2 1 1.2-1h1.5l2.4 2.4-1.2 1.2-1.1-1.1v6.3H3.2V4.1L2.1 5.2.9 4z" fill="${k.shirt}"/>
  ${k.pat === 's' ? `<rect x="5" y="2" width="1" height="8" fill="${k.trim}"/><rect x="7" y="2" width="1" height="8" fill="${k.trim}"/>` : k.pat === 'h' ? `<rect x="3" y="5" width="6" height="1" fill="${k.trim}"/><rect x="3" y="7" width="6" height="1" fill="${k.trim}"/>` : k.pat === 'v' ? `<rect x="6" y="2" width="3" height="8" fill="${k.trim}"/>` : k.pat === 'x' ? `<path d="M3 3h1l5 6v1H8z" fill="${k.trim}"/>` : `<rect x="5" y="2" width="2" height="1" fill="${k.trim}"/>`}</svg>`;

// ───────── Manager-Rahmen ─────────
function frame(active, titleTxt, body) {
  const t = G.myTeam(g), nx = G.nextMatch(g);
  const navs = [['office', '🏢', 'Büro'], ['team', '👕', 'Team'], ['market', '🛒', 'Transfer'], ['league', '🏆', 'Liga']];
  if (active === 'market') g.marketSeen = g.week;
  const lu = G.lineupPlayers(g), probs = lu.filter(p => !p || p.inj || p.cond < 50).length;
  const badge = { team: active !== 'team' && probs ? '!' : '', market: active !== 'market' && g.market.length && g.marketSeen !== g.week ? 'NEU' : '' };
  shell(titleTxt, body, {
    back: active === 'hub' ? title : hub,
    cont: () => nx ? beforeMatch() : seasonEnd(), contLabel: nx ? 'Weiter' : 'Saisonende',
    center: navs.map(([k, i, n]) => `<button class="btn nav ${active === k ? 'on' : 'dark'}" data-go="${k}"><b>${i}</b>${n}${badge[k] ? `<span class="badge">${badge[k]}</span>` : ''}</button>`).join(''),
    top: `${crest(t, 34)}<div style="min-width:0"><div class="tn">${esc(t.name)}</div><div class="sub">${G.DIVS[t.div]} · ${nx ? nx.round : 'Saisonende'}</div></div>`,
  });
  $('#topR').innerHTML = `<span class="pill y">₵ ${fmt(g.credits)}</span><button class="btn dark menubtn" id="menu"><span class="hb"><i></i><i></i><i></i></span><span class="mt">Menü</span></button>`;
  app.querySelectorAll('[data-go]').forEach(b => b.onclick = () => { sfx('click'); SCREENS[b.dataset.go](); });
  $('#menu').onclick = menu;
  // eigene Tabellenzeile sichtbar machen
  requestAnimationFrame(() => app.querySelectorAll('tr.me').forEach(r => { const sc = r.closest('.scroll'); if (sc) sc.scrollTop = Math.max(0, r.offsetTop - sc.clientHeight / 2); }));
}

// ───────── Hub ─────────
function lineStats() {
  const slots = G.FORMATIONS[g.formation].slots, ps = G.lineupPlayers(g);
  const avg = pos => { const a = ps.filter((p, i) => p && slots[i][0] === pos).map(G.eff); return a.length ? a.reduce((x, y) => x + y, 0) / a.length : 40; };
  const cond = ps.filter(Boolean).reduce((s, p) => s + p.cond, 0) / 11;
  return { def: (avg('AB') * 3 + avg('TW')) / 4, mid: avg('MF'), att: avg('ST'), cond };
}
function hub() {
  closeModal();
  const t = G.myTeam(g), cal = G.calendar(g);
  let ni = cal.findIndex(c => c.next); if (ni < 0) ni = cal.length;
  const prev = cal.slice(Math.max(0, ni - 1), ni), next = cal[ni], after = cal.slice(ni + 1, ni + 3);
  const tl = (c, big = false) => {
    if (!c) return '';
    const res = c.res ? `<span class="res" style="color:${c.res[0] > c.res[1] || c.won ? 'var(--grn)' : c.res[0] < c.res[1] || c.won === false ? '#ff6a70' : 'var(--yel)'}">${c.res[0]}:${c.res[1]}${c.pens ? '*' : ''}</span>` : `<span class="pix muted">${c.home ? 'HEIM' : 'AUSW.'}</span>`;
    return `<div class="tl ${big ? 'next' : ''} ${c.type}">${c.opp ? crest(c.opp, big ? 44 : 26) : '<span class="pix">?</span>'}
      <div><div class="lbl">${c.type === 'cup' ? '🏆 POKAL · ' : ''}${c.round}</div><div style="font-size:${big ? 28 : 22}px;text-shadow:2px 2px 0 #000">${c.opp ? esc(c.opp.name) : 'Auslosung folgt'}</div></div>${res}</div>`;
  };
  const tab = G.table(g, t.div), st = lineStats(), last5 = g.history.filter(h => h.my != null).slice(-5);
  frame('hub', 'Übersicht', `<div class="grid3">
    <div class="box col"><h3>Spielplan</h3>${prev.map(c => tl(c)).join('')}${next ? tl(next, true) : '<div class="tl next"><span></span><b>Saison beendet</b><span></span></div>'}${after.map(c => tl(c)).join('')}</div>
    <div class="box scroll"><h3>${G.DIVS[t.div]}</h3><table><thead><tr><th>#</th><th class="l">Verein</th><th>Sp</th><th>+/-</th><th>Pkt</th></tr></thead><tbody>
      ${tab.map((r, i) => `<tr class="${r.id === g.teamId ? 'me' : ''} ${t.div > 0 && i < 2 ? 'up' : ''} ${t.div < 3 && i >= tab.length - 2 ? 'down' : ''}"><td>${i + 1}</td><td class="l">${crestSVG(r.team.kit, 14)} ${esc(r.team.name)}</td><td>${r.p}</td><td>${r.gf - r.ga}</td><td><b>${r.pts}</b></td></tr>`).join('')}</tbody></table></div>
    <div class="col scroll">
      <div class="box"><h3>Verein</h3>
        <div class="statrow"><span>Fans</span><span style="width:55%">${bar(g.fans, 'var(--blu)')}</span></div>
        <div class="statrow"><span>Moral</span><span style="width:55%">${bar(g.morale)}</span></div>
        <div class="statrow"><span>Kondition</span><span style="width:55%">${bar(st.cond)}</span></div>
        <div class="statrow"><span>Vorstand</span><span style="width:55%">${bar(g.board)}</span></div></div>
      <div class="box"><h3>Mannschaft</h3>
        <div class="statrow"><span>Abwehr</span>${starsHtml(st.def)}</div>
        <div class="statrow"><span>Mittelfeld</span>${starsHtml(st.mid)}</div>
        <div class="statrow"><span>Angriff</span>${starsHtml(st.att)}</div>
        <div class="statrow"><span>Form</span><span class="pix">${last5.map(h => `<b style="color:${h.my > h.their ? 'var(--grn)' : h.my < h.their ? '#ff6a70' : 'var(--yel)'}">${h.my > h.their ? 'S' : h.my < h.their ? 'N' : 'U'}</b>`).join(' ') || '–'}</span></div></div>
      <div class="box"><h3>News</h3>${g.news.slice(0, 3).map(n => `<div style="font-size:19px">· ${esc(n.txt)}</div>`).join('') || '–'}</div>
    </div></div>`);
}

// ───────── Büro ─────────
function office() {
  const s = g.stats, rep = g.lastMoney;
  frame('office', 'Büro', `<div class="grid3">
    <div class="col scroll">
      <div class="box"><h3>Saison ${g.season}</h3><div class="statrow"><span>Fortschritt</span><span>${g.week}/${g.weeks}</span></div>${bar(g.week / g.weeks * 100, 'var(--blu)')}
        <div class="statrow" style="margin-top:8px"><span>Vorstand</span><span style="width:55%">${bar(g.board)}</span></div>
        <div style="font-size:19px;margin-top:6px">🎯 ${G.boardGoal(g).text}</div></div>
      <div class="box"><h3>Finanzen</h3>${rep ? `
        ${rep.att ? `<div class="statrow"><span>Zuschauer</span><span>${fmt(rep.att)}</span></div>` : ''}
        <div class="statrow"><span>Tickets</span>${sign(rep.ticket)}</div><div class="statrow"><span>Fanartikel</span>${sign(rep.merch)}</div>
        <div class="statrow"><span>TV-Gelder</span>${sign(rep.tv)}</div><div class="statrow"><span>Prämie</span>${sign(rep.bonus)}</div>
        <div class="statrow"><span>Gehälter</span>${sign(-rep.wages)}</div>` : '<span class="muted">Noch kein Spiel.</span>'}</div>
      <div class="box"><h3>Bilanz</h3>
        <div class="statrow"><span>S / U / N</span><b>${s.wins} / ${s.draws} / ${s.losses}</b></div><div class="statrow"><span>Tore</span><b>${s.gf}:${s.ga}</b></div>
        <div class="statrow"><span>Titel / Aufstiege / Pokale</span><b>${s.titles} / ${s.promotions} / ${s.cups || 0}</b></div>
        ${g.history.filter(h => h.final).map(h => `<div class="statrow muted"><span>Saison ${h.season}</span><span>${h.final}. ${G.DIVS[h.div]} · Pokal: ${h.cup || '–'}</span></div>`).join('')}</div>
    </div>
    <div class="box scroll"><h3>Anlagen</h3>${Object.entries(G.UPGRADES).map(([k, u]) => { const lvl = g.upgrades[k], max = lvl >= G.MAX_UPGRADE;
      return `<div class="between" style="padding:7px 0;border-bottom:2px dashed #ffffff22"><div><b>${u.icon} ${u.name}</b> <span class="pix" style="color:var(--yel)">${'▮'.repeat(lvl)}<span style="opacity:.25">${'▮'.repeat(G.MAX_UPGRADE - lvl)}</span></span>
      <div class="muted" style="font-size:18px">${k === 'stadium' ? `${STADIUM_NAMES[stadiumTypeFor(G.myTeam(g), true, g)]} · ` : ''}${u.desc}</div></div><button class="btn ${max ? 'dark' : ''}" data-u="${k}" ${max ? 'disabled' : ''}>${max ? 'MAX' : fmt(G.upgradeCost(lvl)) + ' ₵'}</button></div>`; }).join('')}</div>
    <div class="box scroll"><h3>Mitarbeiter</h3>${Object.entries(G.STAFF).map(([k, st]) => `<div class="between" style="padding:7px 0;border-bottom:2px dashed #ffffff22">
      <div><b>${st.icon} ${st.name}</b><div class="muted" style="font-size:18px">${st.desc}<br>Gehalt ${st.wage} ₵/Spiel</div></div>
      <button class="btn ${g.staff[k] ? 'blue' : 'go'}" data-s="${k}">${g.staff[k] ? 'Entlassen' : fmt(st.cost) + ' ₵'}</button></div>`).join('')}</div>
  </div>`);
  app.querySelectorAll('[data-u]').forEach(b => b.onclick = async () => {
    const k = b.dataset.u;
    if (!(await confirmBox(`${G.UPGRADES[k].name} ausbauen für ${fmt(G.upgradeCost(g.upgrades[k]))} ₵?`))) return;
    const err = G.upgrade(g, k); if (err) return toast(err);
    save(); sfx('win'); toast(`${G.UPGRADES[k].icon} ${G.UPGRADES[k].name} ausgebaut!`); if (k === 'stadium') setBackdrop(G.myTeam(g)); office();
  });
  app.querySelectorAll('[data-s]').forEach(b => b.onclick = async () => {
    const k = b.dataset.s, st = G.STAFF[k];
    if (!(await confirmBox(g.staff[k] ? `${st.name} entlassen?` : `${st.name} einstellen für ${fmt(st.cost)} ₵ (plus ${st.wage} ₵ Gehalt pro Spiel)?`))) return;
    const err = G.hire(g, k); if (err) return toast(err);
    save(); sfx('click'); office();
  });
}

// ───────── Team (Drag & Drop) ─────────
function team() {
  dndSel = null;
  const f = G.FORMATIONS[g.formation].slots, lu = G.lineupPlayers(g), kit = G.myTeam(g).kit;
  const xi = new Map(g.lineup.map((id, i) => [id, i]));
  const order = p => 'TWABMFST'.indexOf(p.pos);
  const all = [...g.squad].sort((a, b) => (xi.has(a.id) ? xi.get(a.id) : 99) - (xi.has(b.id) ? xi.get(b.id) : 99) || order(a) - order(b) || G.overall(b) - G.overall(a));
  const slots = f.map(([pos, x, d], i) => {
    const p = lu[i];
    const left = 7 + d * 86, top = 15 + x * 76;
    if (!p) return `<div class="pslot empty" data-drop="s:${i}" style="left:${left}%;top:${top}%"><span class="nm">${pos} frei</span></div>`;
    const mis = p.pos !== pos;
    return `<div class="pslot" data-drag="s:${i}" data-drop="s:${i}" style="left:${left}%;top:${top}%">
      <img src="${spriteURL(lookOf(p, kit), p.pos === 'TW' ? 'gk' : 'idle')}" alt="">
      <span class="nm">${esc(short(p.name))}${mis ? ' <span class="warn">!</span>' : ''}${p.inj ? ' 🚑' : ''}</span>
      <span class="cb"><i style="width:${p.cond}%;background:${p.cond > 70 ? 'var(--grn)' : p.cond > 45 ? 'var(--yel)' : '#ff6a70'}"></i></span></div>`;
  }).join('');
  const card = p => `<div class="pcard ${xi.has(p.id) ? 'xi' : ''}" data-drag="p:${p.id}" data-drop="p:${p.id}">
      <span class="av" style="width:40px;height:auto">${faceSVG(p, kit, 40)}<span class="bar" style="height:6px;margin-top:3px;display:block"><i style="width:${p.cond}%;background:${p.cond > 70 ? 'var(--grn)' : p.cond > 45 ? 'var(--yel)' : '#ff6a70'}"></i></span></span>
      <div style="min-width:0;flex:1"><div class="row" style="gap:6px"><span class="pos ${p.pos}">${p.pos}</span><span class="nm" style="font-size:19px">${esc(short(p.name))}</span></div>${av4(p)}</div>
      ${xi.has(p.id) ? `<span class="tag">${f[xi.get(p.id)][0]}</span>` : p.inj ? '<span class="tag">🚑</span>' : ''}${p.trait ? '<span class="tag" style="top:auto;bottom:5px">✦</span>' : ''}</div>`;
  frame('team', 'Aufstellung', `<div class="grid2" style="grid-template-columns:minmax(0,1fr) minmax(0,1.15fr)">
    <div class="col"><div class="row" style="gap:6px"><button class="btn" id="form" style="min-height:38px">Formation ${g.formation} ▾</button><button class="btn blue" id="auto" style="min-height:38px">Auto</button><span class="muted" style="font-size:18px;margin-left:auto">Stärke ${starsHtml(G.teamRating(g).ovr)}</span></div>
    <div class="pitchbox" style="flex:1">
      <div class="ln" style="left:50%;top:0;bottom:0;border-width:0 0 0 2px"></div>
      <div class="ln" style="left:50%;top:50%;width:18%;aspect-ratio:1;border-radius:50%;transform:translate(-50%,-50%)"></div>
      <div class="ln" style="left:0;top:22%;bottom:22%;width:15%;border-left:0"></div>
      <div class="ln" style="right:0;top:22%;bottom:22%;width:15%;border-right:0"></div>
      ${slots}
    </div></div>
    <div class="box col" style="padding-bottom:8px"><h3>Kader ${g.squad.length}/${G.SQUAD_MAX} <span style="float:right;opacity:.85">Ziehen = tauschen</span></h3>
      <div class="cards scroll" data-drop="bench" style="grid-template-columns:repeat(auto-fill,minmax(180px,1fr));gap:6px">${all.map(card).join('')}</div></div>
  </div>`);
  $('#form').onclick = () => {
    modal(`<div class="between"><h1>Formation</h1><button class="btn blue xbtn" id="x" aria-label="Schließen">✕</button></div><div class="chips" style="margin-top:14px;gap:10px">${Object.keys(G.FORMATIONS).map(k => `<button class="btn big ${k === g.formation ? 'yel' : ''}" data-f="${k}">${k}</button>`).join('')}</div>`);
    $('#x').onclick = closeModal;
    $('#modal').querySelectorAll('[data-f]').forEach(b => b.onclick = () => { g.formation = b.dataset.f; G.autoLineup(g); save(); closeModal(); team(); });
  };
  $('#auto').onclick = () => { G.autoLineup(g); save(); toast('Beste Elf aufgestellt'); team(); };
  dnd(app, (src, dst) => {
    const [st, sv] = src.split(':'), [dt, dv] = dst.split(':');
    if (st === 's' && dt === 's') { const a = +sv, b = +dv; [g.lineup[a], g.lineup[b]] = [g.lineup[b], g.lineup[a]]; }
    else if (st === 'p' && dt === 's') putIn(sv, +dv);
    else if (st === 's' && dt === 'p') { if (!xi.has(dv)) putIn(dv, +sv); else { const a = +sv, b = xi.get(dv); [g.lineup[a], g.lineup[b]] = [g.lineup[b], g.lineup[a]]; } }
    else if (st === 'p' && dt === 'p') { const ia = xi.get(sv), ib = xi.get(dv); if (ia != null && ib == null) putIn(dv, ia); else if (ib != null && ia == null) putIn(sv, ib); else if (ia != null && ib != null) [g.lineup[ia], g.lineup[ib]] = [g.lineup[ib], g.lineup[ia]]; }
    else return;
    sfx('click'); save(); team();
  }, src => { const [t, v] = src.split(':'); const id = t === 's' ? g.lineup[+v] : v; if (id) playerCard(id); });
}
function putIn(pid, slot) {
  const p = g.squad.find(x => x.id === pid);
  if (p?.inj) return toast('Verletzt – kann nicht spielen');
  const cur = g.lineup.indexOf(pid);
  if (cur >= 0) [g.lineup[cur], g.lineup[slot]] = [g.lineup[slot], g.lineup[cur]];
  else g.lineup[slot] = pid;
}
// Ziehen & Ablegen mit Pointer-Events (Maus und Touch).
// Karten in der scrollbaren Liste: seitlich ziehen oder kurz halten = Ziehen, hoch/runter = Liste scrollen.
// Antippen = auswählen, zweiten Spieler antippen = tauschen, ausgewählten nochmal antippen = Spielerkarte.
let dndSel = null;
function dnd(root, onDrop, onTap) {
  const mark = () => root.querySelectorAll('[data-drag]').forEach(x => x.classList.toggle('sel', x.dataset.drag === dndSel));
  mark();
  root.querySelectorAll('[data-drag]').forEach(el => {
    el.style.touchAction = 'none';
    el.addEventListener('pointerdown', ev => {
      if (ev.button > 0) return;
      ev.preventDefault();
      const sx = ev.clientX, sy = ev.clientY, isCard = el.classList.contains('pcard');
      const scroller = isCard ? el.closest('.scroll') : null, st0 = scroller ? scroller.scrollTop : 0;
      let ghost = null, hi = null, mode = null, lx = sx, ly = sy;
      const startDrag = () => {
        mode = 'drag';
        ghost = el.cloneNode(true); ghost.classList.add('ghost'); ghost.classList.remove('sel'); ghost.style.width = el.offsetWidth + 'px';
        ghost.style.left = lx + 'px'; ghost.style.top = ly + 'px';
        document.body.appendChild(ghost); el.classList.add('dragging');
        try { navigator.vibrate?.(15); } catch {}
      };
      const hold = isCard ? setTimeout(() => { if (!mode) startDrag(); }, 230) : null;
      const move = e => {
        lx = e.clientX; ly = e.clientY;
        const dx = lx - sx, dy = ly - sy;
        if (!mode) {
          if (Math.hypot(dx, dy) < 8) return;
          clearTimeout(hold);
          if (isCard && scroller && Math.abs(dy) > Math.abs(dx)) mode = 'scroll'; else startDrag();
        }
        if (mode === 'scroll') { scroller.scrollTop = st0 - dy; return; }
        ghost.style.left = lx + 'px'; ghost.style.top = ly + 'px';
        const t = document.elementFromPoint(lx, ly)?.closest('[data-drop]');
        if (t !== hi) { hi?.classList.remove('drop-hi'); hi = t && t !== el ? t : null; hi?.classList.add('drop-hi'); }
        // Liste beim Ziehen am Rand automatisch scrollen
        const sc = document.elementFromPoint(lx, ly)?.closest('.scroll');
        if (sc) { const r = sc.getBoundingClientRect(); if (ly < r.top + 30) sc.scrollTop -= 8; else if (ly > r.bottom - 30) sc.scrollTop += 8; }
      };
      const up = e => {
        clearTimeout(hold);
        window.removeEventListener('pointermove', move); window.removeEventListener('pointerup', up); window.removeEventListener('pointercancel', up);
        hi?.classList.remove('drop-hi');
        if (mode === 'drag') {
          ghost.remove(); el.classList.remove('dragging');
          const moved = Math.hypot(e.clientX - sx, e.clientY - sy) > 12;
          const t = document.elementFromPoint(e.clientX, e.clientY)?.closest('[data-drop]');
          if (t && t !== el && e.type === 'pointerup') { dndSel = null; return onDrop(el.dataset.drag, t.dataset.drop); }
          if (moved) return;
        }
        if (mode === 'scroll' || e.type !== 'pointerup') return;
        // Antippen
        const me = el.dataset.drag;
        if (dndSel === me) { dndSel = null; mark(); return onTap(me); }
        if (dndSel && root.querySelector(`[data-drop="${dndSel}"]`)) { const a = dndSel; dndSel = null; return onDrop(a, el.dataset.drop || me); }
        dndSel = me; mark(); sfx('click');
      };
      window.addEventListener('pointermove', move); window.addEventListener('pointerup', up); window.addEventListener('pointercancel', up);
    });
  });
}

function playerCard(id, fromMarket = false) {
  const p = (fromMarket ? g.market : g.squad).find(x => x.id === id); if (!p) return;
  const o = G.overall(p), tr = p.trait ? G.traitInfo(p.trait) : null, kit = G.myTeam(g).kit;
  const attr = (n, v) => `<div class="attr"><span style="font-size:22px">${n}</span>${bar(v, valCol(v))}<b class="pix" style="font-size:12px;color:${valCol(v)}">${v}</b></div>`;
  modal(`<div class="row" style="align-items:stretch;gap:14px">
    <div class="box flat" style="text-align:center;display:flex;flex-direction:column;align-items:center;justify-content:center;min-width:150px">
      <img src="${spriteURL(lookOf(p, kit), p.pos === 'TW' ? 'gk' : 'idle')}" style="width:150px;height:142px;image-rendering:pixelated;margin:-24px 0 -6px">
      <div><span class="pos ${p.pos}">${p.pos}</span></div><div style="margin-top:6px">${starsHtml(o)}</div><div class="pix muted" style="margin-top:4px">LEVEL ${p.lvl}</div></div>
    <div style="flex:1;min-width:0">
      <div class="between"><div class="row">${faceSVG(p, kit, 48)}<div><h1>${esc(p.name)}</h1><div class="muted">${G.POS[p.pos]} · ${p.age} Jahre · Potenzial ${starsHtml(p.pot)}</div></div></div><button class="btn blue xbtn" id="x" aria-label="Schließen">✕</button></div>
      ${tr ? `<div style="color:var(--yel);margin-top:4px">✦ ${tr.name}: <span class="muted">${tr.desc}</span></div>` : ''}
      <div class="grid2" style="margin-top:8px;height:auto">
        <div class="box">${G.attrsOf(p).map(([k, n]) => attr(n, p[k])).join('')}</div>
        <div class="box">${!fromMarket ? `<div class="statrow"><span>XP</span><span style="width:55%">${bar(p.xp, 'var(--blu)')}</span></div>
          <div class="statrow"><span>Kondition</span><span style="width:55%">${bar(p.cond)}</span></div>
          <div class="statrow"><span>Saison</span><span style="font-size:19px;white-space:nowrap">${p.s.apps} Sp · ${p.s.gls} T · ${p.s.ast} V${p.s.apps ? ` · Ø ${G.rating(p)}` : ''}</span></div>
          <div class="statrow"><span>Karriere</span><span>${p.apps} Sp · ${p.goals} Tore</span></div>` : ''}
          <div class="statrow"><span>Gehalt</span><b>${p.salary} ₵/Spiel</b></div>
          ${fromMarket ? `<div class="statrow"><span>Ablöse</span><b style="color:var(--yel)">${fmt(p.price)} ₵</b></div>` : `<div class="statrow"><span>Marktwert</span><b>${fmt(G.sellPrice(p))} ₵</b></div>`}</div>
      </div>
      <div class="row" style="justify-content:flex-end;margin-top:10px">${fromMarket ? `<button class="btn go big" id="buy">Verpflichten · ${fmt(p.price)} ₵</button>` : `<button class="btn big" id="sell">Verkaufen · ${fmt(G.sellPrice(p))} ₵</button>`}</div>
    </div></div>`);
  $('#x').onclick = closeModal;
  $('#sell')?.addEventListener('click', async () => {
    if (!(await confirmBox(`${esc(p.name)} wirklich für ${fmt(G.sellPrice(p))} ₵ verkaufen?`))) return;
    const err = G.sell(g, id); if (err) return toast(err);
    save(); toast(`${esc(p.name)} verkauft`); sfx('click'); team();
  });
  $('#buy')?.addEventListener('click', () => { const err = G.buy(g, id); if (err) return toast(err); save(); closeModal(); sfx('win'); toast(`✍️ ${esc(p.name)} verpflichtet!`); market(); });
}

// ───────── Transfers ─────────
function market() {
  const kit = G.myTeam(g).kit;
  frame('market', 'Transfermarkt', `<div class="box col" style="height:100%"><h3>Transferliste · Kader ${g.squad.length}/${G.SQUAD_MAX} · neue Spieler alle 2 Spieltage</h3>
    <div class="cards scroll" style="grid-template-columns:repeat(auto-fill,minmax(270px,1fr))">${g.market.map(p => `<button class="pcard" data-m="${p.id}" style="cursor:pointer">
      <span class="av" style="width:52px;height:auto">${faceSVG(p, kit, 52)}</span>
      <span style="min-width:0;flex:1"><span class="row" style="gap:6px"><span class="pos ${p.pos}">${p.pos}</span><span class="nm">${esc(p.name)}${p.trait ? ' ✦' : ''}</span></span>
      ${av4(p)}<span class="between" style="margin-top:2px"><span class="muted">${p.age} J. ${starsHtml(G.overall(p))}</span><b style="color:var(--yel)">${fmt(p.price)} ₵</b></span></span></button>`).join('') || '<div class="muted">Keine Spieler verfügbar.</div>'}</div></div>`);
  app.querySelectorAll('[data-m]').forEach(el => el.onclick = () => playerCard(el.dataset.m, true));
}

// ───────── Liga ─────────
function league() {
  const my = G.myTeam(g), d = leagueDiv ?? my.div;
  const tabs = [['table', 'Tabelle'], ['plan', 'Spielplan'], ['cup', 'Pokal'], ['stats', 'Statistik']];
  let body = '';
  if (leagueTab === 'table') {
    const t = G.table(g, d), lastW = g.results[d].filter(r => r.week === g.week - 1);
    body = `<div class="grid2" style="grid-template-columns:minmax(0,1.5fr) minmax(0,1fr)"><div class="box scroll"><h3>${G.DIVS[d]}</h3><div class="chips" style="margin-bottom:6px">${G.DIVS.map((n, i) => `<button class="chip ${i === d ? 'on' : ''}" data-d="${i}">${n}</button>`).join('')}</div>
      <table><thead><tr><th>#</th><th class="l">Verein</th><th>Sp</th><th>S</th><th>U</th><th>N</th><th>Tore</th><th>Pkt</th></tr></thead><tbody>
      ${t.map((r, i) => `<tr class="${r.id === g.teamId ? 'me' : ''} ${d > 0 && i < 2 ? 'up' : ''} ${d < 3 && i >= t.length - 2 ? 'down' : ''}"><td>${i + 1}</td><td class="l">${crestSVG(r.team.kit, 15)} ${esc(r.team.name)}</td><td>${r.p}</td><td>${r.w}</td><td>${r.d}</td><td>${r.l}</td><td>${r.gf}:${r.ga}</td><td><b>${r.pts}</b></td></tr>`).join('')}</tbody></table></div>
      <div class="box scroll"><h3>Letzter Spieltag</h3>${lastW.map(r => `<div class="statrow"><span>${esc(teamById(r.h).name)} – ${esc(teamById(r.a).name)}</span><b>${r.gh}:${r.ga}</b></div>`).join('') || '<span class="muted">Noch keine Spiele in dieser Saison.</span>'}</div></div>`;
  } else if (leagueTab === 'plan') {
    body = `<div class="box scroll" style="height:100%"><h3>Spielplan</h3><div class="timeline">${G.calendar(g).map(c => `<div class="tl ${c.type} ${c.next ? 'next' : ''}">${c.opp ? crest(c.opp, 22) : '?'}
      <div><span class="lbl">${c.type === 'cup' ? '🏆 POKAL · ' : ''}${c.round} · ${c.home ? 'HEIM' : 'AUSWÄRTS'}</span> ${c.opp ? esc(c.opp.name) : 'Auslosung folgt'}</div>
      <span class="res">${c.res ? `${c.res[0]}:${c.res[1]}${c.pens ? ` (i.E. ${c.pens[0]}:${c.pens[1]})` : ''}` : '–'}</span></div>`).join('')}</div></div>`;
  } else if (leagueTab === 'cup') {
    const c = g.cup;
    body = `<div class="grid2"><div class="box"><h3>Pokalweg</h3>${G.CUP_ROUNDS.map((r, i) => { const x = c.path.find(p => p.round === i);
      return `<div class="tl ${!x && c.alive && c.round === i ? 'next' : ''}" style="margin-bottom:5px"><span class="pix" style="color:var(--org)">${i + 1}</span><div><span class="lbl">${r}</span> ${x ? esc(teamById(x.opp).name) : !c.alive ? '<span class="muted">–</span>' : c.round === i && c.opp ? esc(teamById(c.opp).name) : '<span class="muted">offen</span>'}</div>
      <span class="res" style="color:${x ? (x.won ? 'var(--grn)' : '#ff6a70') : ''}">${x ? `${x.my}:${x.their}${x.pens ? '*' : ''}` : ''}</span></div>`; }).join('')}</div>
      <div class="box"><h3>Info</h3><p>K.-o.-System. Bei Unentschieden entscheidet das Elfmeterschießen (*).</p>
      <p>Prämien: ${G.CUP_ROUNDS.map((r, i) => `${r} ${G.CUP_PRIZE[i]} ₵`).join(' · ')}</p>
      <p>${c.winner ? (c.winner === g.teamId ? '<b style="color:var(--yel)">🥇 Du hast den Pokal gewonnen!</b>' : `Ausgeschieden. Pokalsieger: ${esc(teamById(c.winner).name)}`) : c.alive ? '<b class="plus">Noch im Wettbewerb!</b>' : ''}</p></div></div>`;
  } else {
    const top = k => [...g.squad].filter(p => p.s[k] > 0).sort((a, b) => b.s[k] - a.s[k]).slice(0, 6).map(p => `<div class="statrow"><span>${esc(p.name)}</span><b>${p.s[k]}</b></div>`).join('');
    const none = '<span class="muted">Noch keine Einträge.</span>';
    const rt = [...g.squad].filter(p => p.s.apps).sort((a, b) => b.s.rsum / b.s.apps - a.s.rsum / a.s.apps).slice(0, 6).map(p => `<div class="statrow"><span>${esc(p.name)}</span><b>${G.rating(p)}</b></div>`).join('');
    body = `<div class="grid3" style="grid-template-columns:repeat(3,minmax(0,1fr))"><div class="box"><h3>Tore</h3>${top('gls') || none}</div><div class="box"><h3>Vorlagen</h3>${top('ast') || none}</div><div class="box"><h3>Ø Note</h3>${rt || none}</div></div>`;
  }
  frame('league', 'Liga & Pokal', `<div class="col" style="height:100%"><div class="chips" style="justify-content:center">${tabs.map(([k, n]) => `<button class="btn ${leagueTab === k ? 'yel' : 'dark'}" data-lt="${k}" style="min-height:38px">${n}</button>`).join('')}</div><div style="flex:1;min-height:0">${body}</div></div>`);
  app.querySelectorAll('[data-lt]').forEach(b => b.onclick = () => { leagueTab = b.dataset.lt; league(); });
  app.querySelectorAll('[data-d]').forEach(b => b.onclick = () => { leagueDiv = +b.dataset.d; league(); });
}
const SCREENS = { hub, office, team, market, league };

// ───────── Vor dem Spiel ─────────
async function beforeMatch() {
  const dl = G.drawDilemma(g);
  if (dl) {
    save();
    const choice = await new Promise(res => {
      modal(`<div class="box"><h3>Ereignis</h3><h1 style="margin:2px 0 10px">${esc(dl.title)}</h1><p style="font-size:24px">${esc(dl.txt)}</p>
        <div class="col">${dl.a.map((a, i) => `<button class="btn big block" data-a="${i}" style="justify-content:space-between;font-size:11px">${esc(a.t)} <span style="font-family:VT323;font-size:19px;text-transform:none">${G.fxText(a.fx)}</span></button>`).join('')}</div></div>`);
      $('#modal').dataset.lock = 1;
      document.querySelectorAll('[data-a]').forEach(b => b.onclick = () => res(dl.a[+b.dataset.a]));
    });
    delete $('#modal').dataset.lock;
    G.applyFx(g, choice.fx); save(); closeModal(); toast(G.fxText(choice.fx) || 'OK');
  }
  preMatch();
}

function matchSetup() {
  const fx = G.nextMatch(g), t = G.myTeam(g), opp = fx.opp;
  const H = fx.home ? t : opp, A = fx.home ? opp : t;
  if (!g.matchSetup || g.matchSetup.key !== `${g.season}-${g.week}-${fx.type}`) {
    g.matchSetup = { key: `${g.season}-${g.week}-${fx.type}`, night: chance(.35) };
  }
  const type = fx.neutral ? 3 : stadiumTypeFor(H, H === t, g);
  return { fx, H, A, stadium: { type, night: g.matchSetup.night, kit: H.kit, name: fx.neutral ? 'Pokalfinale' : H.name, seed: H.name.length } };
}

function preMatch() {
  if (!G.validLineup(g)) { G.autoLineup(g); if (!G.validLineup(g)) return toast('Keine gültige Aufstellung – zu viele Verletzte?'); }
  const { fx, H, A, stadium } = matchSetup(), t = G.myTeam(g);
  const me = G.teamRating(g), op = G.aiRating(fx.opp);
  const [hk, ak] = kitsForMatch(H.kit, A.kit);
  const tired = G.lineupPlayers(g).filter(p => p.cond < 50).length;
  const ha = fx.home ? me : op, aa = fx.home ? op : me;
  const cmp = (n, a, b) => `<div class="statrow"><span style="width:32%">${starsHtml(a)}</span><span class="pix" style="font-size:9px">${n}</span><span style="width:32%;text-align:right">${starsHtml(b)}</span></div>`;
  const side = (T, k) => `<div style="text-align:center">${crestSVG(T.kit, 96, T.short[0])}<h2 style="margin-top:8px">${esc(T.name)}</h2>
    <img src="${spriteURL(makeLook({ face: T.name.length * 977 }, k), 'idle', 0, T === A)}" style="width:108px;height:102px;image-rendering:pixelated;margin:-8px 0 -10px"><div class="muted">${T === t ? 'Dein Team' : G.DIVS[T.div]}</div></div>`;
  shell(`${fx.type === 'cup' ? '🏆 ' : ''}${fx.round}`, `<div style="display:grid;grid-template-columns:minmax(0,1fr) minmax(0,1.3fr) minmax(0,1fr);gap:10px;align-items:center;height:100%">
      ${side(H, hk)}
      <div class="box"><h3>${esc(stadium.name)} · ${STADIUM_NAMES[stadium.type]}${stadium.night ? ' · Flutlicht' : ''}</h3>${cmp('ABWEHR', ha.def, aa.def)}${cmp('ANGRIFF', ha.att, aa.att)}${cmp('TORWART', ha.gk, aa.gk)}${cmp('GESAMT', ha.ovr, aa.ovr)}
        <div class="statrow" style="margin-top:8px"><span>Moral</span><span style="width:55%">${bar(g.morale)}</span></div>
        ${tired ? `<p class="minus" style="margin:6px 0 0">⚠ ${tired} Spieler mit wenig Kondition in der Startelf</p>` : ''}
        <button class="btn ${g.autoAttacks ? 'yel' : 'dark'} block" id="auto" style="margin-top:8px;min-height:38px;font-size:9px"><span class="cbx ${g.autoAttacks ? 'on' : ''}"></span> Angriffe simulieren</button></div>
      ${side(A, ak)}</div>`,
    { back: hub, cont: () => { sfx('whistle'); matchDay(); }, contLabel: 'Anpfiff', center: '<button class="btn dark nav" id="lu"><b>👕</b>Team</button>' });
  $('#lu').onclick = team;
  $('#auto').onclick = () => { g.autoAttacks = !g.autoAttacks; save(); sfx('click'); preMatch(); };
}

// ───────── Spiel ─────────
async function matchDay() {
  const plan = G.planMatch(g), t = G.myTeam(g), opp = plan.fx.opp, home = plan.fx.home;
  const { H, A, stadium } = matchSetup();
  const [hk, ak] = kitsForMatch(H.kit, A.kit);
  const myKit = home ? hk : ak, oppKit = home ? ak : hk;
  const slots = G.FORMATIONS[g.formation].slots, lineup = G.lineupPlayers(g);
  app.innerHTML = `<div class="stagewrap"><div id="ov" style="width:100%;height:100%;display:flex;align-items:center;justify-content:center"></div><div id="atk" class="hidden" style="width:100%;height:100%;display:flex;align-items:center;justify-content:center;position:absolute;inset:0"></div></div>`;
  const ov = createOverview($('#ov'), {
    homeName: esc(H.short), awayName: esc(A.short), homeCrest: crestSVG(H.kit, 18), awayCrest: crestSVG(A.kit, 18),
    myKit, oppKit, mySlots: slots, myNames: lineup.map(p => short(p.name)), oppName: opp.name,
    oppNames: Array.from({ length: 11 }, () => pick(['Meyer', 'Klein', 'Ricci', 'Lopez', 'Martin', 'Smith', 'Novak', 'Berg', 'Costa', 'Dumas', 'Weber', 'Russo', 'Garcia', 'Brown'])),
  });
  let my = 0, their = 0;
  const info = { scorers: [], assists: [], tackles: {}, saves: 0 };
  const showScore = () => ov.setScore(home ? my : their, home ? their : my);
  const atk = $('#atk');
  setTimeout(() => { try { buildStadium(stadium); } catch {} }, 60);   // Stadion vorab rendern, damit der Angriff sofort startet
  if (localStorage.getItem('pixelkicker.fast') === '1') ov.setFast(true);
  ov.onFast = on => localStorage.setItem('pixelkicker.fast', on ? '1' : '0');
  ov.say(`Anpfiff! ${esc(H.name)} gegen ${esc(A.name)}.`);
  await ov.big('ANPFIFF', '', 1000);
  let minute = 0, half = false;
  for (const ev of [...plan.events, { min: 90, type: 'end' }]) {
    if (!half && ev.min > 45) { await ov.passTime(minute, 45); minute = 45; half = true; sfx('whistle'); ov.say(`Halbzeit. Stand ${home ? my : their}:${home ? their : my}.`); await ov.big('HALBZEIT', '', 1400); ov.resetBall(); }
    await ov.passTime(minute, ev.min); minute = ev.min;
    if (ev.type === 'end') break;
    if (ev.type === 'chance') {
      await ov.buildUp();
      const play = !g.autoAttacks && await new Promise(r => {
        const p = ov.prompt(`<h1 style="color:var(--yel);font-size:clamp(13px,2.2vw,20px)">${ev.min}' ANGRIFF!</h1><button class="btn blue" id="au">Simulieren</button><button class="btn big cont" id="pl">Spielen <span class="arr">▶</span></button>`);
        p.querySelector('#pl').onclick = () => { ov.hidePrompt(); r(true); }; p.querySelector('#au').onclick = () => { ov.hidePrompt(); r(false); };
      });
      if (play) {
        $('#ov').classList.add('hidden'); atk.classList.remove('hidden');
        const res = await playAttack(atk, { players: lineup.map((p, i) => ({ p, slot: slots[i] })), kit: H === t ? hk : ak, oppKit, home, opp: { str: opp.str }, minute: ev.min,
          scoreText: `${H.short} ${home ? my : their}-${home ? their : my} ${A.short}`, scoreTextGoal: `${H.short} ${home ? my + 1 : their}-${home ? their : my + 1} ${A.short}`, tutorial: !g.playedAttack ? 0 : (g.attacksPlayed || 0) < 4 ? 1 : 2, stadium, onHelp: help });
        g.playedAttack = true; g.attacksPlayed = (g.attacksPlayed || 0) + 1;
        atk.innerHTML = ''; atk.classList.add('hidden'); $('#ov').classList.remove('hidden');
        (res.stats.tacklers || []).forEach(id => info.tackles[id] = (info.tackles[id] || 0) + 1);
        if (res.goal) {
          my++; const sc = res.scorer || pickScorer(lineup); info.scorers.push(sc); if (res.assist) info.assists.push(res.assist);
          showScore(); ov.say(`TOR durch ${esc(g.squad.find(x => x.id === sc)?.name || '')}!`, 'g');
        } else ov.say('Der Angriff ist vorbei.');
        ov.resetBall();
        await new Promise(r => setTimeout(r, 700));
      } else {
        const goal = Math.random() < G.autoChanceProb(plan.me, plan.op);
        let sc = null;
        if (goal) { my++; sc = pickScorer(lineup); info.scorers.push(sc); const as = pickScorer(lineup, sc); if (as && chance(.7)) info.assists.push(as); showScore(); }
        await ov.ownAutoResult(goal, esc(short(g.squad.find(x => x.id === sc)?.name || '')));
      }
    } else {
      const r = await ov.oppAttack(ev.type === 'oppgoal' ? 'goal' : 'miss');
      if (r === 'goal') { their++; showScore(); } else if (r === 'saved') info.saves++;
      ov.resetBall();
    }
  }
  sfx('whistle'); ov.say('Abpfiff!'); await ov.big('ABPFIFF', '', 1300);
  ov.destroy();
  const report = G.finishMatch(g, my, their, info);
  g.lastMoney = report.money;
  save();
  results(report);
}
function pickScorer(lineup, not) {
  const w = lineup.map((p, i) => { if (p.id === not) return 0; const pos = G.FORMATIONS[g.formation].slots[i][0]; return pos === 'ST' ? 5 : pos === 'MF' ? 2.2 : pos === 'AB' ? .5 : 0; });
  let r = Math.random() * w.reduce((a, b) => a + b, 0);
  for (let i = 0; i < w.length; i++) { r -= w[i]; if (r <= 0) return lineup[i].id; }
  return lineup[10].id;
}

// ───────── Nach dem Spiel ─────────
function results(rep) {
  const r = rep.result, t = G.myTeam(g), m = rep.money;
  const H = r.home ? t : r.opp, A = r.home ? r.opp : t, hs = r.home ? r.myGoals : r.oppGoals, as = r.home ? r.oppGoals : r.myGoals;
  if (r.won) sfx('win');
  const motmP = rep.motm && g.squad.find(p => p.id === rep.motm.id);
  shell(r.won ? 'Sieg!' : r.draw ? 'Unentschieden' : 'Niederlage', `<div class="grid3">
      <div class="col"><div class="box vs" style="padding:12px 10px"><div style="text-align:center">${crestSVG(H.kit, 48, H.short[0])}<div class="pix" style="font-size:9px;margin-top:4px">${esc(H.short)}</div></div><span class="pix" style="font-size:24px;white-space:nowrap;text-shadow:3px 3px 0 #000">${hs}:${as}</span><div style="text-align:center">${crestSVG(A.kit, 48, A.short[0])}<div class="pix" style="font-size:9px;margin-top:4px">${esc(A.short)}</div></div></div>
        ${rep.pens ? `<div class="box" style="text-align:center">Elfmeterschießen: <b>${rep.pens[0]}:${rep.pens[1]}</b></div>` : ''}
        <div class="box scroll"><h3>Torschützen</h3>${rep.ratings.filter(x => x.gl).map(x => `<div>⚽ ${esc(x.name)}${x.gl > 1 ? ` (${x.gl})` : ''}</div>`).join('') || '<span class="muted">–</span>'}
          ${motmP ? `<h3 style="margin-top:10px;color:var(--yel)">Spieler des Spiels</h3><div class="row"><img src="${spriteURL(lookOf(motmP), 'cheer')}" style="width:56px;height:53px;image-rendering:pixelated"><b>${esc(rep.motm.name)}</b><span class="pix" style="color:var(--yel)">${rep.motm.r.toFixed(1)}</span></div>` : ''}</div></div>
      <div class="box scroll"><h3>Noten</h3><table><tbody>${rep.ratings.map(x => `<tr><td><span class="pos ${x.pos}">${x.pos}</span></td><td class="l">${esc(x.name)}</td><td style="color:${x.r >= 7.5 ? 'var(--grn)' : x.r < 5.5 ? '#ff6a70' : ''}">${x.r.toFixed(1)}</td></tr>`).join('')}</tbody></table></div>
      <div class="col scroll"><div class="box"><h3>Einnahmen</h3>
        ${m.att ? `<div class="statrow"><span>Zuschauer</span><span>${fmt(m.att)}</span></div><div class="statrow"><span>Tickets</span>${sign(m.ticket)}</div>` : ''}
        <div class="statrow"><span>Fanartikel</span>${sign(m.merch)}</div><div class="statrow"><span>TV-Gelder</span>${sign(m.tv)}</div>
        ${m.bonus ? `<div class="statrow"><span>Prämie</span>${sign(m.bonus)}</div>` : ''}<div class="statrow"><span>Gehälter</span>${sign(-m.wages)}</div>
        <div class="statrow"><b>Kontostand</b><b style="color:var(--yel)">${fmt(g.credits)} ₵</b></div></div>
        <div class="box"><h3>Stimmung</h3><div class="statrow"><span>Fans</span>${sign(rep.delta.fans)}</div><div class="statrow"><span>Moral</span>${sign(rep.delta.morale)}</div><div class="statrow"><span>Vorstand</span>${sign(rep.delta.board)}</div></div>
        ${rep.lines.length ? `<div class="box">${rep.lines.map(l => `<div style="font-size:19px">${esc(l)}</div>`).join('')}</div>` : ''}</div></div>`,
    { cont: () => press(rep), top: `<span class="pill">${rep.type === 'cup' ? '🏆 ' : ''}${esc(rep.round)}</span>` });
}

function press(rep) {
  const q = G.pressQuestion(g, rep);
  const mic = `<svg width="96" height="96" viewBox="0 0 16 16" shape-rendering="crispEdges"><rect x="0" y="0" width="16" height="16" fill="#2a3a7e"/><rect x="4" y="3" width="8" height="8" fill="#e0ac82"/><rect x="4" y="2" width="8" height="2" fill="#3a2414"/><rect x="5" y="6" width="2" height="1" fill="#111"/><rect x="9" y="6" width="2" height="1" fill="#111"/><rect x="6" y="9" width="4" height="1" fill="#8a3a2a"/><rect x="2" y="12" width="12" height="4" fill="#6b6b8a"/><rect x="11" y="9" width="3" height="3" fill="#222"/><rect x="12" y="12" width="1" height="4" fill="#555"/></svg>`;
  shell('Pressekonferenz', `<div style="display:grid;grid-template-columns:auto 1fr;gap:18px;align-items:center;max-width:900px;margin:0 auto;height:100%">
      <div style="text-align:center">${mic}<div class="pix" style="margin-top:6px">REPORTER</div></div>
      <div class="col"><div class="speech">${esc(q.q)}</div>
        ${q.a.map((a, i) => `<button class="btn big block" data-a="${i}" style="justify-content:space-between;text-transform:none;font-family:VT323;font-size:24px;text-shadow:2px 2px 0 #5a0a12">„${esc(a.t)}“ <span style="font-size:18px;opacity:.85">${G.fxText(a.fx) || 'XP für Spieler'}</span></button>`).join('')}</div></div>`, { cont: () => newspaper(rep), contLabel: 'Überspringen' });
  app.querySelectorAll('[data-a]').forEach(b => b.onclick = () => { const a = q.a[+b.dataset.a]; G.applyFx(g, a.fx); save(); sfx('click'); newspaper(rep); });
}

function newspaper(rep) {
  const r = rep.result, t = G.myTeam(g), d = t.div, diff = r.myGoals - r.oppGoals;
  const head = rep.type === 'cup'
    ? (r.won ? `${t.name} zieht weiter!` : `Pokal-Aus für ${t.name}`)
    : diff >= 3 ? `${t.name} überrollt ${r.opp.name}!` : diff > 0 ? `Sieg für ${t.name}` : diff === 0 ? `Punkteteilung in ${r.home ? t.name : r.opp.name}` : diff <= -3 ? `Debakel für ${t.name}` : `${t.name} unterliegt ${r.opp.name}`;
  const motm = rep.motm ? `${rep.motm.name} war mit Note ${rep.motm.r.toFixed(1)} bester Mann auf dem Platz.` : '';
  const others = rep.type === 'league' ? g.results[d].filter(x => x.week === g.week - 1 && x.h !== g.teamId && x.a !== g.teamId) : [];
  shell('Zeitung', `<div style="display:flex;justify-content:center;align-items:flex-start;height:100%"><div class="paper" style="width:min(860px,100%)">
      <div class="mast">SPORTBLATT</div><div class="date">Saison ${g.season} · ${esc(rep.round)} · Preis: 1 ₵</div>
      <div class="head">${esc(head)}</div>
      <div class="cols"><p style="margin-top:0"><b>${esc(t.name)} ${r.myGoals}:${r.oppGoals} ${esc(r.opp.name)}.</b> ${esc(motm)} ${rep.type === 'league' ? `In der Tabelle steht ${esc(t.name)} nun auf Platz ${G.position(g)}.` : ''} Trainer ${esc(g.manager)} stellte sich anschließend den Fragen der Presse.</p>
        ${others.length ? `<p><b>Weitere Ergebnisse:</b><br>${others.map(x => `${esc(teamById(x.h).name)} – ${esc(teamById(x.a).name)} ${x.gh}:${x.ga}`).join('<br>')}</p>` : ''}
        <p><b>Stimmung:</b> Fans ${g.fans} % · Moral ${g.morale} % · Vorstand ${g.board} %</p></div></div></div>`,
    { cont: () => { if (G.isFired(g)) return fired(); if (g.credits < 0) toast('⚠️ Konto im Minus! Der Vorstand wird unruhig.', 3500); hub(); } });
}

function seasonEnd() {
  const pos = G.position(g), div = G.myTeam(g).div;
  const out = G.endSeason(g); save();
  sfx('win');
  modal(`<div class="box"><h3>Saison ${g.season - 1} beendet</h3><p class="pix" style="margin:6px 0 12px;color:var(--yel);font-size:14px">Platz ${pos} · ${G.DIVS[div]}</p>
    ${out.lines.map(l => `<div style="margin:3px 0">${esc(l)}</div>`).join('')}</div>
    <div class="box" style="margin-top:8px"><h3>Neues Ziel</h3>${esc(out.goal)}</div>
    <div style="text-align:right;margin-top:10px"><button class="btn big" id="ok">Neue Saison ▶</button></div>`);
  $('#ok').onclick = () => { closeModal(); if (G.isFired(g)) return fired(); hub(); };
}

function fired() {
  sfx('oppgoal');
  modal(`<div style="text-align:center"><h1 style="color:#ff6a70;margin:8px 0;font-size:24px">ENTLASSEN!</h1>
    <p>Der Vorstand hat das Vertrauen verloren.</p><p class="muted">Bilanz: ${g.stats.wins} Siege, ${g.stats.titles} Titel, ${g.stats.promotions} Aufstiege</p>
    <button class="btn big" id="ok">Neuen Verein suchen</button></div>`);
  $('#ok').onclick = () => { closeModal(); G.wipe(); g = null; chooseCountry(); };
}

function menu() {
  modal(`<div class="box menu"><h3>Menü</h3>
    <div class="col">
      <button class="btn big block" id="x">▶ Zurück zum Spiel</button>
      <button class="btn big blue block" id="help">❓ Steuerung</button>
      <button class="btn big blue block" id="mute">${isMuted() ? '🔇 Ton: aus' : '🔊 Ton: an'}</button>
      <button class="btn big dark block" id="title">🏠 Titelbild</button>
      <button class="btn dark block" id="reset" style="margin-top:6px">Spielstand löschen</button></div></div>`);
  $('#modal').classList.add('narrow');
  $('#x').onclick = closeModal;
  $('#mute').onclick = () => { toggleMute(); menu(); };
  $('#title').onclick = () => { closeModal(); title(); };
  $('#reset').onclick = async () => { if (!(await confirmBox('Spielstand wirklich löschen?'))) return; G.wipe(); g = null; title(); };
  $('#help').onclick = help;
}
function help() {
  modal(`<div class="between"><h1>Steuerung</h1><button class="btn blue xbtn" id="x" aria-label="Schließen">✕</button></div>
    <div class="grid2" style="height:auto;margin-top:10px">
      <div class="box"><h3>Laufen</h3>
        <p><b>Wischen</b>: Spieler läuft in diese Richtung weiter.<br><b>Tippen</b>: anhalten.<br><b>Lang wischen</b> in Laufrichtung: Ball vorlegen, <b>nochmal wischen</b> = Sprint.</p></div>
      <div class="box"><h3>Passen & Schießen</h3>
        <p><b>Finger halten und nach hinten ziehen</b> wie eine Schleuder: Zeitlupe, der Pfeil zeigt nach vorne. Weiter ziehen = fester. Loslassen = Schuss.<br><b>Zweiter Finger</b>: HOCH ↔ FLACH.</p></div>
      <div class="box"><h3>Verteidigen</h3><p>Gegner hat den Ball (roter Kreis): <b>zu ihm wischen</b> = Grätsche. <b>Direkt daneben tippen</b> = Zweikampf.</p></div>
      <div class="box"><h3>Kopfball & „!“</h3><p><b>Gelber Kreis</b>: dort kommt der Ball runter – <b>tippe das Ziel</b>.<br><b>Doppeltippen</b>: der nächste Mitspieler sprintet auf den Ball (Volley / Direktkopfball).</p></div>
    </div>`);
  $('#x').onclick = closeModal;
}

// Start
setBackdrop(g ? G.myTeam(g) : null);
title();

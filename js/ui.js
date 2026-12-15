import { esc, fmt, clamp, randInt, pick, chance, COUNTRIES } from './util.js';
import * as G from './game.js';
import { playAttack } from './match.js';
import { createOverview } from './sim.js';
import { crestSVG, kitsForMatch } from './kits.js';
import { faceSVG } from './portrait.js';
import { sfx, unlockAudio, toggleMute, isMuted } from './audio.js';

let g = G.load();
const $ = s => document.querySelector(s);
const app = $('#app');
let teamSel = null;        // Team-Bildschirm: ausgewählter Spieler/Platz
let leagueTab = 'table', leagueDiv = null;

function toast(msg, ms = 2400) { const t = $('#toast'); t.innerHTML = msg; t.classList.add('on'); clearTimeout(toast.t); toast.t = setTimeout(() => t.classList.remove('on'), ms); }
function modal(html) { const m = $('#modal'); m.querySelector('.inner').innerHTML = html; m.classList.remove('hidden'); m.querySelector('.inner').scrollTop = 0; return m; }
function closeModal() { $('#modal').classList.add('hidden'); }
function confirmBox(txt, yes = 'Ja', no = 'Nein') {
  return new Promise(res => {
    modal(`<p style="font-size:22px;margin:4px 0 14px">${txt}</p><div class="row" style="justify-content:flex-end"><button class="btn" id="cn">${no}</button><button class="btn go" id="cy">${yes}</button></div>`);
    $('#cn').onclick = () => { closeModal(); res(false); }; $('#cy').onclick = () => { closeModal(); res(true); };
  });
}
const save = () => G.save(g);
const starsHtml = o => { const s = G.stars(o); return `<span class="stars">${'★'.repeat(s)}<s>${'★'.repeat(5 - s)}</s></span>`; };
const crest = (t, size = 26) => `<span class="crest">${crestSVG(t.kit, size, t.short?.[0] || '')}</span>`;
const bar = (v, col) => `<div class="bar"><i style="width:${clamp(v, 0, 100)}%;background:${col || (v > 65 ? 'var(--grn)' : v > 35 ? 'var(--yel)' : 'var(--red)')}"></i></div>`;
const sign = v => v > 0 ? `<span class="plus">+${v}</span>` : v < 0 ? `<span class="minus">${v}</span>` : '<span class="muted">±0</span>';
const teamById = id => g.teams.find(t => t.id === id);
document.addEventListener('pointerdown', unlockAudio);
$('#modal').addEventListener('click', e => { if (e.target.id === 'modal' && !$('#modal').dataset.lock) closeModal(); });

// ───────── Titel & neues Spiel ─────────
function title() {
  app.innerHTML = `<div class="title">
    <div class="logo">PIXEL KICKER</div>
    <p class="muted" style="font-size:22px">Retro-Fußball · Manager & Action</p>
    <div class="row" style="margin-top:20px;flex-wrap:wrap;justify-content:center">
      ${g ? `<button class="btn go big" id="cont">▶ Weiter: ${esc(G.myTeam(g).name)}</button>` : ''}
      <button class="btn ${g ? '' : 'go'} big" id="newg">Neues Spiel</button>
      <button class="btn big" id="mute">${isMuted() ? '🔇' : '🔊'}</button>
    </div>
    <p class="pix blink" style="color:var(--yel);margin-top:18px">PRESS START</p></div>`;
  $('#cont')?.addEventListener('click', () => { sfx('click'); hub(); });
  $('#newg').onclick = async () => { if (g && !(await confirmBox('Neues Spiel starten? Der aktuelle Spielstand wird überschrieben.'))) return; sfx('click'); chooseCountry(); };
  $('#mute').onclick = () => { toggleMute(); title(); };
}

function chooseCountry() {
  app.innerHTML = `<div class="scr"><div class="top"><h1>Land wählen</h1></div><main class="body">
    <div class="cards" style="grid-template-columns:repeat(auto-fill,minmax(180px,1fr))">${Object.entries(COUNTRIES).map(([k, c]) => `<button class="btn big" data-c="${k}" style="justify-content:flex-start;height:64px">
      <span style="font-size:28px;font-family:system-ui">${c.flag}</span> ${c.name}</button>`).join('')}</div></main>
    <div class="nav"><button class="btn" id="back">◀ Zurück</button></div></div>`;
  app.querySelectorAll('[data-c]').forEach(b => b.onclick = () => chooseTeam(G.newWorld(b.dataset.c)));
  $('#back').onclick = title;
}

function chooseTeam(world, div = 3) {
  const teams = world.teams.filter(t => t.div === div).sort((a, b) => b.str - a.str);
  app.innerHTML = `<div class="scr"><div class="top"><h1>Verein wählen</h1><span class="sp"></span>
      <div class="chips">${G.DIVS.map((n, i) => `<button class="chip ${i === div ? 'on' : ''}" data-d="${i}">${n}</button>`).join('')}</div></div>
    <main class="body"><div class="cards" style="grid-template-columns:repeat(auto-fill,minmax(190px,1fr))">${teams.map(t => `<button class="pcard" data-t="${t.id}">${crestSVG(t.kit, 30, t.short[0])}
      <span style="min-width:0"><span class="nm" style="display:block">${esc(t.name)}</span>${starsHtml(t.str + 2)}</span>
      ${kitIcon(t.kit)}</button>`).join('')}</div></main>
    <div class="nav"><button class="btn" id="back">◀ Zurück</button><input class="field" id="mgr" placeholder="Dein Name (Trainer)" maxlength="18" style="max-width:260px" value="${esc(localStorage.getItem('pixelkicker.mgr') || '')}"></div></div>`;
  app.querySelectorAll('[data-d]').forEach(b => b.onclick = () => chooseTeam(world, +b.dataset.d));
  app.querySelectorAll('[data-t]').forEach(b => b.onclick = () => {
    const mgr = $('#mgr').value.trim() || 'Trainer';
    localStorage.setItem('pixelkicker.mgr', mgr);
    g = G.newGame(world, b.dataset.t, mgr); save(); sfx('win');
    const t = G.myTeam(g);
    modal(`<div class="row" style="gap:16px">${crestSVG(t.kit, 90, t.short[0])}<div><h1>${esc(t.name)}</h1>
      <p style="font-size:22px">Willkommen, Trainer ${esc(mgr)}!</p><div class="box"><h3>Ziel des Vorstands</h3>${G.boardGoal(g).text}</div>
      <button class="btn go big" id="ok" style="margin-top:10px">Los geht's ▶</button></div></div>`);
    $('#ok').onclick = () => { closeModal(); hub(); };
  });
  $('#back').onclick = chooseCountry;
}
const kitIcon = (k, s = 22) => `<svg width="${s}" height="${s}" viewBox="0 0 12 12" shape-rendering="crispEdges" style="flex:none;margin-left:auto">
  <path d="M3 1h2l1 1 1-1h2l3 3-2 2-1-1v6H3V5L2 6 0 4z" fill="#000"/><path d="M3.3 1.6h1.5l1.2 1 1.2-1h1.5l2.4 2.4-1.2 1.2-1.1-1.1v6.3H3.2V4.1L2.1 5.2.9 4z" fill="${k.shirt}"/>
  ${k.pat === 's' ? `<rect x="5" y="2" width="1" height="8" fill="${k.trim}"/><rect x="7" y="2" width="1" height="8" fill="${k.trim}"/>` : k.pat === 'h' ? `<rect x="3" y="5" width="6" height="1" fill="${k.trim}"/><rect x="3" y="7" width="6" height="1" fill="${k.trim}"/>` : k.pat === 'v' ? `<rect x="6" y="2" width="3" height="8" fill="${k.trim}"/>` : k.pat === 'x' ? `<path d="M3 3h1l5 6v1H8z" fill="${k.trim}"/>` : `<rect x="5" y="2" width="2" height="1" fill="${k.trim}"/>`}</svg>`;

// ───────── Rahmen ─────────
function frame(active, body, opts = {}) {
  const t = G.myTeam(g), nx = G.nextMatch(g);
  app.innerHTML = `<div class="scr">
    <div class="top">${crest(t, 26)}<div><div class="tn">${esc(t.name)}</div><div class="sub">${G.DIVS[t.div]} · Saison ${g.season} · ${nx ? nx.round : 'Saisonende'}</div></div>
      <span class="sp"></span><span class="pill y">₵ ${fmt(g.credits)}</span><span class="pill">${G.position(g)}. PLATZ</span><button class="btn" id="menu">☰</button></div>
    <main class="body">${body}</main>
    <div class="nav">
      ${[['hub', '🏠', 'Start'], ['office', '🏢', 'Büro'], ['team', '👕', 'Team'], ['market', '🛒', 'Transfers'], ['league', '🏆', 'Liga']].map(([k, i, n]) =>
        `<button class="btn nb ${active === k ? 'on' : ''}" data-go="${k}">${i} ${n}</button>`).join('')}
      <span class="sp"></span>
      <button class="btn go big" id="cont">${nx ? 'Weiter ▶' : 'Saisonende ▶'}</button>
    </div></div>`;
  app.querySelectorAll('[data-go]').forEach(b => b.onclick = () => { sfx('click'); SCREENS[b.dataset.go](); });
  $('#menu').onclick = menu;
  $('#cont').onclick = () => { sfx('click'); G.nextMatch(g) ? beforeMatch() : seasonEnd(); };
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
  let ni = cal.findIndex(c => c.next);
  if (ni < 0) ni = cal.length;
  const prev = cal.slice(Math.max(0, ni - 2), ni), next = cal[ni], after = cal.slice(ni + 1, ni + 3);
  const tl = (c, cls = '') => {
    if (!c) return '';
    const opp = c.opp;
    const res = c.res ? `<span class="res" style="color:${c.res[0] > c.res[1] || c.won ? 'var(--grn)' : c.res[0] < c.res[1] || c.won === false ? 'var(--red)' : 'var(--yel)'}">${c.res[0]}:${c.res[1]}${c.pens ? '*' : ''}</span>` : `<span class="pix muted">${c.home ? 'H' : 'A'}</span>`;
    return `<div class="tl ${cls} ${c.type}">${opp ? crest(opp, cls ? 34 : 20) : '<span class="pix">?</span>'}
      <div><div class="lbl">${c.type === 'cup' ? '🏆 POKAL · ' : ''}${c.round}${cls ? (c.home ? ' · HEIM' : ' · AUSWÄRTS') : ''}</div><div style="font-size:${cls ? 22 : 18}px">${opp ? esc(opp.name) : 'Auslosung folgt'}</div></div>${res}</div>`;
  };
  const tab = G.table(g, t.div);
  const st = lineStats(), last5 = g.history.filter(h => h.my != null).slice(-5);
  frame('hub', `<div class="grid3">
    <div class="col">
      <div class="box timeline scroll" style="flex:1"><h3>Spielplan</h3>${prev.map(c => tl(c)).join('')}${next ? tl(next, 'next') : '<div class="tl next"><span></span><b>Saison beendet</b><span></span></div>'}${after.map(c => tl(c)).join('')}</div>
    </div>
    <div class="box scroll"><h3>${G.DIVS[t.div]}</h3><table><thead><tr><th>#</th><th class="l">Verein</th><th>Sp</th><th>+/-</th><th>Pkt</th></tr></thead><tbody>
      ${tab.map((r, i) => `<tr class="${r.id === g.teamId ? 'me' : ''} ${t.div > 0 && i < 2 ? 'up' : ''} ${t.div < 3 && i >= tab.length - 2 ? 'down' : ''}"><td>${i + 1}</td><td class="l">${crestSVG(r.team.kit, 12)} ${esc(r.team.name)}</td><td>${r.p}</td><td>${r.gf - r.ga}</td><td><b>${r.pts}</b></td></tr>`).join('')}</tbody></table></div>
    <div class="col scroll">
      <div class="box">
        <div class="statrow"><span>Fans</span><span style="width:55%">${bar(g.fans, 'var(--blu)')}</span></div>
        <div class="statrow"><span>Moral</span><span style="width:55%">${bar(g.morale)}</span></div>
        <div class="statrow"><span>Kondition</span><span style="width:55%">${bar(st.cond)}</span></div>
        <div class="statrow"><span>Vorstand</span><span style="width:55%">${bar(g.board)}</span></div></div>
      <div class="box">
        <div class="statrow"><span>Abwehr</span>${starsHtml(st.def)}</div>
        <div class="statrow"><span>Mittelfeld</span>${starsHtml(st.mid)}</div>
        <div class="statrow"><span>Angriff</span>${starsHtml(st.att)}</div>
        <div class="statrow"><span>Form</span><span>${last5.map(h => `<b style="color:${h.my > h.their ? 'var(--grn)' : h.my < h.their ? 'var(--red)' : 'var(--yel)'}">${h.my > h.their ? 'S' : h.my < h.their ? 'N' : 'U'}</b>`).join(' ') || '–'}</span></div></div>
      <div class="box"><h3>News</h3>${g.news.slice(0, 3).map(n => `<div class="muted" style="font-size:16px">· ${esc(n.txt)}</div>`).join('') || '–'}</div>
    </div></div>`);
}

// ───────── Büro ─────────
function office() {
  const t = G.myTeam(g), s = g.stats, rep = g.lastMoney;
  frame('office', `<div class="grid3">
    <div class="col scroll">
      <div class="box"><h3>Saison ${g.season}</h3><div class="statrow"><span>Fortschritt</span><span>${g.week}/${g.weeks}</span></div>${bar(g.week / g.weeks * 100, 'var(--blu)')}
        <div class="statrow" style="margin-top:6px"><span>Vorstand</span><span style="width:55%">${bar(g.board)}</span></div>
        <div class="muted" style="font-size:16px;margin-top:4px">🎯 ${G.boardGoal(g).text}</div></div>
      <div class="box"><h3>Finanzen (letztes Spiel)</h3>${rep ? `
        ${rep.att ? `<div class="statrow"><span>Zuschauer</span><span>${fmt(rep.att)}</span></div>` : ''}
        <div class="statrow"><span>Tickets</span>${sign(rep.ticket)}</div><div class="statrow"><span>Fanartikel</span>${sign(rep.merch)}</div>
        <div class="statrow"><span>TV-Gelder</span>${sign(rep.tv)}</div><div class="statrow"><span>Prämie</span>${sign(rep.bonus)}</div>
        <div class="statrow"><span>Gehälter</span>${sign(-rep.wages)}</div>` : '<span class="muted">Noch kein Spiel.</span>'}</div>
      <div class="box"><h3>Bilanz</h3>
        <div class="statrow"><span>S / U / N</span><b>${s.wins} / ${s.draws} / ${s.losses}</b></div><div class="statrow"><span>Tore</span><b>${s.gf}:${s.ga}</b></div>
        <div class="statrow"><span>Meister / Aufstiege / Pokale</span><b>${s.titles} / ${s.promotions} / ${s.cups || 0}</b></div>
        ${g.history.filter(h => h.final).map(h => `<div class="statrow muted"><span>Saison ${h.season}</span><span>${h.final}. ${G.DIVS[h.div]} · Pokal: ${h.cup || '–'}</span></div>`).join('')}</div>
    </div>
    <div class="box scroll"><h3>Anlagen</h3>${Object.entries(G.UPGRADES).map(([k, u]) => { const lvl = g.upgrades[k], max = lvl >= G.MAX_UPGRADE;
      return `<div class="between" style="padding:5px 0;border-bottom:2px dashed #ffffff14"><div><b>${u.icon} ${u.name}</b> <span class="pix" style="color:var(--yel)">${'▮'.repeat(lvl)}<span style="opacity:.25">${'▮'.repeat(G.MAX_UPGRADE - lvl)}</span></span>
      <div class="muted" style="font-size:15px">${u.desc}</div></div><button class="btn ${max ? '' : 'yel'}" data-u="${k}" ${max ? 'disabled' : ''}>${max ? 'MAX' : fmt(G.upgradeCost(lvl)) + ' ₵'}</button></div>`; }).join('')}</div>
    <div class="box scroll"><h3>Mitarbeiter</h3>${Object.entries(G.STAFF).map(([k, st]) => `<div class="between" style="padding:5px 0;border-bottom:2px dashed #ffffff14">
      <div><b>${st.icon} ${st.name}</b><div class="muted" style="font-size:15px">${st.desc}<br>Gehalt ${st.wage} ₵/Spiel</div></div>
      <button class="btn ${g.staff[k] ? 'red' : 'go'}" data-s="${k}">${g.staff[k] ? 'Entlassen' : fmt(st.cost) + ' ₵'}</button></div>`).join('')}</div>
  </div>`);
  app.querySelectorAll('[data-u]').forEach(b => b.onclick = async () => {
    const k = b.dataset.u;
    if (!(await confirmBox(`${G.UPGRADES[k].name} ausbauen für ${fmt(G.upgradeCost(g.upgrades[k]))} ₵?`))) return;
    const err = G.upgrade(g, k); if (err) return toast(err);
    save(); sfx('win'); toast(`${G.UPGRADES[k].icon} ${G.UPGRADES[k].name} ausgebaut!`); office();
  });
  app.querySelectorAll('[data-s]').forEach(b => b.onclick = async () => {
    const k = b.dataset.s, st = G.STAFF[k];
    if (!(await confirmBox(g.staff[k] ? `${st.name} entlassen?` : `${st.name} einstellen für ${fmt(st.cost)} ₵ (plus ${st.wage} ₵ Gehalt pro Spiel)?`))) return;
    const err = G.hire(g, k); if (err) return toast(err);
    save(); sfx('click'); office();
  });
}

// ───────── Team ─────────
function team() {
  const f = G.FORMATIONS[g.formation].slots, lu = G.lineupPlayers(g), kit = G.myTeam(g).kit;
  const order = p => 'TWABMFST'.indexOf(p.pos);
  const inXI = new Map(g.lineup.map((id, i) => [id, i]));
  const rows = [...g.squad].sort((a, b) => (inXI.has(a.id) ? 0 : 1) - (inXI.has(b.id) ? 0 : 1) || order(a) - order(b) || G.overall(b) - G.overall(a));
  const pitch = f.map(([pos, x, d], i) => {
    const p = lu[i], sel = teamSel === i;
    const misfit = p && p.pos !== pos;
    return `<button class="pslot ${sel ? 'sel' : ''}" data-slot="${i}" style="left:${8 + x * 84}%;top:${94 - d * 104}%">
      <span class="sh" style="background:${pos === 'TW' ? '#29c48f' : kit.shirt}">${p ? `<span class="ovr" style="color:${pos === 'TW' ? '#000' : (kit.trim)}">${G.overall(p)}</span>` : ''}</span>
      <span class="nm">${p ? esc(p.name.split(' ').pop()) : '–'}${misfit ? ' <span class="warn">!</span>' : ''}</span></button>`;
  }).join('');
  frame('team', `<div class="grid2" style="grid-template-columns:minmax(260px,.85fr) 1.4fr">
    <div class="col">
      <div class="row chips">${Object.keys(G.FORMATIONS).map(k => `<button class="chip ${k === g.formation ? 'on' : ''}" data-f="${k}">${k}</button>`).join('')}<button class="chip" id="auto">AUTO</button></div>
      <div class="pitchbox" style="flex:1"><div class="box18"></div>${pitch}</div>
    </div>
    <div class="box scroll" style="padding:4px"><table><thead><tr><th></th><th class="l">Name</th><th>Alt</th><th>CND</th><th>GLS</th><th>AST</th><th>TAC</th><th>SAV</th><th>RAT</th><th>LVL</th><th>STÄ</th></tr></thead><tbody>
      ${rows.map(p => `<tr data-p="${p.id}" class="${teamSel === p.id ? 'sel' : ''}" style="${inXI.has(p.id) ? '' : 'opacity:.75'}">
        <td><span class="pos ${p.pos}">${p.pos}</span></td><td class="l">${inXI.has(p.id) ? '<b style="color:var(--yel)">●</b> ' : ''}${esc(p.name)}${p.inj ? ' 🚑' : ''}${p.trait ? ' <span style="color:var(--yel)">✦</span>' : ''}</td>
        <td>${p.age}</td><td style="color:${p.cond > 70 ? 'var(--grn)' : p.cond > 45 ? 'var(--yel)' : 'var(--red)'}">${p.cond}</td>
        <td>${p.s.gls}</td><td>${p.s.ast}</td><td>${p.s.tac}</td><td>${p.s.sav}</td><td>${G.rating(p)}</td><td>${p.lvl}</td><td><b>${G.overall(p)}</b></td></tr>`).join('')}
      </tbody></table><p class="muted" style="font-size:15px;margin:4px">Platz auf dem Feld antippen, dann einen Spieler aus der Liste – so wechselst du. Spieler zweimal antippen = Spielerkarte.</p></div>
  </div>`);
  app.querySelectorAll('[data-f]').forEach(b => b.onclick = () => { g.formation = b.dataset.f; G.autoLineup(g); teamSel = null; save(); team(); });
  $('#auto').onclick = () => { G.autoLineup(g); teamSel = null; save(); toast('Beste Elf aufgestellt'); team(); };
  app.querySelectorAll('[data-slot]').forEach(b => b.onclick = () => {
    const i = +b.dataset.slot;
    if (teamSel === null) { teamSel = i; sfx('click'); return team(); }
    if (typeof teamSel === 'number') { if (teamSel !== i) [g.lineup[teamSel], g.lineup[i]] = [g.lineup[i], g.lineup[teamSel]]; }
    else putIn(teamSel, i);
    teamSel = null; save(); team();
  });
  app.querySelectorAll('[data-p]').forEach(r => r.onclick = () => {
    const id = r.dataset.p;
    if (teamSel === id) { teamSel = null; return playerCard(id); }
    if (typeof teamSel === 'number') { putIn(id, teamSel); teamSel = null; save(); return team(); }
    if (teamSel && inXI.has(teamSel) !== inXI.has(id)) { const a = inXI.has(teamSel) ? teamSel : id, b = a === id ? teamSel : id; putIn(b, inXI.get(a)); teamSel = null; save(); return team(); }
    teamSel = id; sfx('click'); team();
  });
}
function putIn(pid, slot) {
  const p = g.squad.find(x => x.id === pid);
  if (p?.inj) return toast('Verletzt – kann nicht spielen');
  const cur = g.lineup.indexOf(pid);
  if (cur >= 0) [g.lineup[cur], g.lineup[slot]] = [g.lineup[slot], g.lineup[cur]];
  else g.lineup[slot] = pid;
  sfx('click');
}

function playerCard(id, fromMarket = false) {
  const p = (fromMarket ? g.market : g.squad).find(x => x.id === id); if (!p) return;
  const o = G.overall(p), tr = p.trait ? G.traitInfo(p.trait) : null, kit = G.myTeam(g).kit;
  const attr = (n, v) => `<div class="attr"><span>${n}</span>${bar(v, v > 75 ? 'var(--grn)' : v > 55 ? 'var(--yel)' : 'var(--red)')}<b>${v}</b></div>`;
  modal(`<div class="row" style="align-items:flex-start;gap:12px">
    <div style="text-align:center">${faceSVG(p, kit, 112)}<div style="margin-top:4px"><span class="pos ${p.pos}">${p.pos}</span></div><div>${starsHtml(o)}</div><div class="pix" style="font-size:16px;margin-top:4px">${o}</div></div>
    <div style="flex:1;min-width:0">
      <div class="between"><h1>${esc(p.name)}</h1><button class="btn" id="x">✕</button></div>
      <div class="muted">${G.POS[p.pos]} · ${p.age} Jahre · Level ${p.lvl} · Potenzial ${p.pot}</div>
      ${tr ? `<div style="color:var(--yel)">✦ ${tr.name}: <span class="muted">${tr.desc}</span></div>` : ''}
      <div class="grid2" style="grid-template-columns:1fr 1fr;margin-top:6px;height:auto">
        <div class="box">${p.pos === 'TW' ? attr('Torwart', p.tw) : ''}${attr('Tempo', p.tmp)}${attr('Schuss', p.sch)}${attr('Pass', p.pas)}${attr('Abwehr', p.abw)}</div>
        <div class="box">${!fromMarket ? `<div class="statrow"><span>XP</span><span style="width:55%">${bar(p.xp, 'var(--blu)')}</span></div>
          <div class="statrow"><span>Kondition</span><span style="width:55%">${bar(p.cond)}</span></div>
          <div class="statrow"><span>Saison</span><span>${p.s.apps} Sp · ${p.s.gls} T · ${p.s.ast} V · Ø ${G.rating(p)}</span></div>
          <div class="statrow"><span>Karriere</span><span>${p.apps} Sp · ${p.goals} Tore</span></div>` : ''}
          <div class="statrow"><span>Gehalt</span><b>${p.salary} ₵/Spiel</b></div>
          ${fromMarket ? `<div class="statrow"><span>Ablöse</span><b style="color:var(--yel)">${fmt(p.price)} ₵</b></div>` : `<div class="statrow"><span>Marktwert</span><b>${fmt(G.sellPrice(p))} ₵</b></div>`}</div>
      </div>
      <div class="row" style="justify-content:flex-end;margin-top:8px">${fromMarket ? `<button class="btn go big" id="buy">Verpflichten · ${fmt(p.price)} ₵</button>` : `<button class="btn red" id="sell">Verkaufen · ${fmt(G.sellPrice(p))} ₵</button>`}</div>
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
  frame('market', `<div class="box" style="margin-bottom:6px"><div class="between"><h3 style="margin:0">Transferliste</h3><span class="muted">Neue Spieler alle 2 Spieltage · Kader ${g.squad.length}/${G.SQUAD_MAX}</span></div></div>
    <div class="cards" style="grid-template-columns:repeat(auto-fill,minmax(230px,1fr))">${g.market.map(p => { const o = G.overall(p); return `<button class="pcard" data-m="${p.id}">${faceSVG(p, null, 44)}
      <span style="min-width:0;flex:1"><span class="row"><span class="pos ${p.pos}">${p.pos}</span><span class="nm">${esc(p.name)}${p.trait ? ' ✦' : ''}</span></span>
      <span class="muted" style="font-size:16px">${p.age} J. · Pot ${p.pot}</span><br>${starsHtml(o)}</span>
      <span style="text-align:right"><span class="pix" style="font-size:12px">${o}</span><br><span style="color:var(--yel)">${fmt(p.price)} ₵</span></span></button>`; }).join('') || '<div class="muted">Keine Spieler verfügbar.</div>'}</div>`);
  app.querySelectorAll('[data-m]').forEach(el => el.onclick = () => playerCard(el.dataset.m, true));
}

// ───────── Liga ─────────
function league() {
  const my = G.myTeam(g), d = leagueDiv ?? my.div;
  const tabs = [['table', 'Tabelle'], ['plan', 'Spielplan'], ['cup', 'Pokal'], ['stats', 'Statistik']];
  let body = '';
  if (leagueTab === 'table') {
    const t = G.table(g, d), lastW = g.results[d].filter(r => r.week === g.week - 1);
    body = `<div class="grid2" style="grid-template-columns:1.4fr 1fr"><div class="box scroll"><div class="chips" style="margin-bottom:4px">${G.DIVS.map((n, i) => `<button class="chip ${i === d ? 'on' : ''}" data-d="${i}">${n}</button>`).join('')}</div>
      <table><thead><tr><th>#</th><th class="l">Verein</th><th>Sp</th><th>S</th><th>U</th><th>N</th><th>Tore</th><th>Pkt</th></tr></thead><tbody>
      ${t.map((r, i) => `<tr class="${r.id === g.teamId ? 'me' : ''} ${d > 0 && i < 2 ? 'up' : ''} ${d < 3 && i >= t.length - 2 ? 'down' : ''}"><td>${i + 1}</td><td class="l">${crestSVG(r.team.kit, 13)} ${esc(r.team.name)}</td><td>${r.p}</td><td>${r.w}</td><td>${r.d}</td><td>${r.l}</td><td>${r.gf}:${r.ga}</td><td><b>${r.pts}</b></td></tr>`).join('')}</tbody></table></div>
      <div class="box scroll"><h3>Letzter Spieltag</h3>${lastW.map(r => `<div class="statrow"><span>${esc(teamById(r.h).name)} – ${esc(teamById(r.a).name)}</span><b>${r.gh}:${r.ga}</b></div>`).join('') || '<span class="muted">–</span>'}</div></div>`;
  } else if (leagueTab === 'plan') {
    body = `<div class="box scroll" style="height:100%"><div class="timeline">${G.calendar(g).map(c => `<div class="tl ${c.type} ${c.next ? 'next' : ''}">${c.opp ? crest(c.opp, 18) : '?'}
      <div><span class="lbl">${c.type === 'cup' ? '🏆 POKAL · ' : ''}${c.round} · ${c.home ? 'HEIM' : 'AUSWÄRTS'}</span> ${c.opp ? esc(c.opp.name) : 'Auslosung folgt'}</div>
      <span class="res">${c.res ? `${c.res[0]}:${c.res[1]}${c.pens ? ` (i.E. ${c.pens[0]}:${c.pens[1]})` : ''}` : '–'}</span></div>`).join('')}</div></div>`;
  } else if (leagueTab === 'cup') {
    const c = g.cup;
    body = `<div class="grid2" style="grid-template-columns:1fr 1fr"><div class="box"><h3>Pokalweg</h3>${G.CUP_ROUNDS.map((r, i) => { const x = c.path.find(p => p.round === i);
      return `<div class="tl ${!x && c.alive && c.round === i ? 'next' : ''}" style="margin-bottom:4px"><span class="pix" style="font-size:7px;color:var(--org)">${i + 1}</span><div><span class="lbl">${r}</span> ${x ? esc(teamById(x.opp).name) : !c.alive ? '<span class="muted">–</span>' : c.round === i && c.opp ? esc(teamById(c.opp).name) : '<span class="muted">offen</span>'}</div>
      <span class="res" style="color:${x ? (x.won ? 'var(--grn)' : 'var(--red)') : ''}">${x ? `${x.my}:${x.their}${x.pens ? '*' : ''}` : ''}</span></div>`; }).join('')}</div>
      <div class="box"><h3>Info</h3><p>Der Pokal wird im K.-o.-System gespielt. Bei Unentschieden entscheidet das Elfmeterschießen (*).</p>
      <p>Prämien: ${G.CUP_ROUNDS.map((r, i) => `${r} ${G.CUP_PRIZE[i]} ₵`).join(' · ')}</p>
      <p>${c.winner ? (c.winner === g.teamId ? '<b style="color:var(--yel)">🥇 Du hast den Pokal gewonnen!</b>' : `Ausgeschieden. Pokalsieger: ${esc(teamById(c.winner).name)}`) : c.alive ? '<b class="plus">Noch im Wettbewerb!</b>' : ''}</p></div></div>`;
  } else {
    const top = (k, n) => [...g.squad].sort((a, b) => b.s[k] - a.s[k]).slice(0, 5).map(p => `<div class="statrow"><span>${esc(p.name)}</span><b>${p.s[k]}</b></div>`).join('');
    const rt = [...g.squad].filter(p => p.s.apps).sort((a, b) => b.s.rsum / b.s.apps - a.s.rsum / a.s.apps).slice(0, 5).map(p => `<div class="statrow"><span>${esc(p.name)}</span><b>${G.rating(p)}</b></div>`).join('');
    body = `<div class="grid3" style="grid-template-columns:1fr 1fr 1fr"><div class="box"><h3>Tore</h3>${top('gls')}</div><div class="box"><h3>Vorlagen</h3>${top('ast')}</div><div class="box"><h3>Ø Note</h3>${rt || '–'}</div></div>`;
  }
  frame('league', `<div class="col" style="height:100%"><div class="chips">${tabs.map(([k, n]) => `<button class="chip ${leagueTab === k ? 'on' : ''}" data-lt="${k}">${n}</button>`).join('')}</div><div style="flex:1;min-height:0">${body}</div></div>`);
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
      modal(`<h3 style="color:var(--org)">EREIGNIS</h3><h1 style="margin:4px 0 8px">${esc(dl.title)}</h1><p style="font-size:22px">${esc(dl.txt)}</p>
        <div class="col">${dl.a.map((a, i) => `<button class="btn block" data-a="${i}" style="justify-content:space-between;font-size:9px">${esc(a.t)} <span class="muted" style="font-family:VT323;font-size:16px;text-transform:none">${G.fxText(a.fx)}</span></button>`).join('')}</div>`);
      $('#modal').dataset.lock = 1;
      app.ownerDocument.querySelectorAll('[data-a]').forEach(b => b.onclick = () => res(dl.a[+b.dataset.a]));
    });
    delete $('#modal').dataset.lock;
    G.applyFx(g, choice.fx); save(); closeModal(); toast(G.fxText(choice.fx) || 'OK');
  }
  preMatch();
}

function preMatch() {
  if (!G.validLineup(g)) { G.autoLineup(g); if (!G.validLineup(g)) return toast('Keine gültige Aufstellung – zu viele Verletzte?'); }
  const fx = G.nextMatch(g), t = G.myTeam(g), opp = fx.opp, me = G.teamRating(g), op = G.aiRating(opp);
  const H = fx.home ? t : opp, A = fx.home ? opp : t;
  const [hk, ak] = kitsForMatch(H.kit, A.kit);
  const tired = G.lineupPlayers(g).filter(p => p.cond < 50).length;
  const cmp = (n, a, b) => `<div class="statrow"><span style="width:30%">${starsHtml(a)}</span><span class="pix" style="font-size:7px">${n}</span><span style="width:30%;text-align:right">${starsHtml(b)}</span></div>`;
  const ha = fx.home ? me : op, aa = fx.home ? op : me;
  app.innerHTML = `<div class="scr" style="grid-template-rows:auto 1fr auto"><div class="top"><h1 style="color:${fx.type === 'cup' ? 'var(--org)' : 'var(--yel)'}">${fx.type === 'cup' ? '🏆 POKAL · ' : ''}${fx.round}</h1><span class="sp"></span><span class="pill">${fx.neutral ? 'NEUTRALER PLATZ' : esc(H.name) + ' · STADION'}</span></div>
    <main class="body" style="display:grid;grid-template-columns:1fr 1.1fr 1fr;gap:8px;align-items:center">
      <div style="text-align:center">${crestSVG(H.kit, 90, H.short[0])}<h2 style="margin-top:6px">${esc(H.name)}</h2>${kitIcon(hk, 40).replace('margin-left:auto', '')}<div class="muted">${H === t ? 'Dein Team' : G.DIVS[H.div]}</div></div>
      <div class="box">${cmp('ABWEHR', ha.def, aa.def)}${cmp('ANGRIFF', ha.att, aa.att)}${cmp('TORWART', ha.gk, aa.gk)}${cmp('GESAMT', ha.ovr, aa.ovr)}
        <div class="statrow" style="margin-top:6px"><span>Moral</span><span style="width:55%">${bar(g.morale)}</span></div>
        ${tired ? `<p class="minus" style="margin:6px 0 0">⚠ ${tired} Spieler mit wenig Kondition in der Startelf</p>` : ''}</div>
      <div style="text-align:center">${crestSVG(A.kit, 90, A.short[0])}<h2 style="margin-top:6px">${esc(A.name)}</h2>${kitIcon(ak, 40).replace('margin-left:auto', '')}<div class="muted">${A === t ? 'Dein Team' : G.DIVS[A.div]}</div></div>
    </main>
    <div class="nav"><button class="btn" id="back">◀ Zurück</button><button class="btn" id="lu">👕 Aufstellung</button><span class="sp"></span>
      <label class="row muted" style="font-size:17px"><input type="checkbox" id="auto" ${g.autoAttacks ? 'checked' : ''}> Angriffe simulieren</label>
      <button class="btn go big" id="kick">Anpfiff ▶</button></div></div>`;
  $('#back').onclick = hub; $('#lu').onclick = team;
  $('#auto').onchange = e => { g.autoAttacks = e.target.checked; save(); };
  $('#kick').onclick = () => { sfx('whistle'); matchDay(); };
}

// ───────── Spiel ─────────
async function matchDay() {
  const plan = G.planMatch(g), t = G.myTeam(g), opp = plan.fx.opp, home = plan.fx.home;
  const H = home ? t : opp, A = home ? opp : t;
  const [hk, ak] = kitsForMatch(H.kit, A.kit);
  const myKit = home ? hk : ak, oppKit = home ? ak : hk;
  const slots = G.FORMATIONS[g.formation].slots, lineup = G.lineupPlayers(g);
  app.innerHTML = `<div class="stagewrap"><div id="ov" style="width:100%;height:100%;display:flex;align-items:center;justify-content:center"></div><div id="atk" class="hidden" style="width:100%;height:100%;display:flex;align-items:center;justify-content:center;position:absolute;inset:0"></div></div>`;
  const ov = createOverview($('#ov'), {
    homeName: esc(H.short), awayName: esc(A.short), homeCrest: crestSVG(H.kit, 16), awayCrest: crestSVG(A.kit, 16),
    myKit, oppKit, mySlots: slots, myNames: lineup.map(p => p.name.split(' ').pop()), oppName: opp.name,
    oppNames: Array.from({ length: 11 }, () => pick(['Meyer', 'Klein', 'Ricci', 'Lopez', 'Martin', 'Smith', 'Novak', 'Berg', 'Costa', 'Dumas', 'Weber', 'Russo', 'Garcia', 'Brown'])),
  });
  let my = 0, their = 0;
  const info = { scorers: [], assists: [], tackles: {}, saves: 0 };
  const showScore = () => ov.setScore(home ? my : their, home ? their : my);
  const atk = $('#atk');
  ov.say(`Anpfiff! ${esc(H.name)} gegen ${esc(A.name)}.`);
  await ov.big('ANPFIFF', '', 1000);
  let minute = 0, half = false;
  for (const ev of [...plan.events, { min: 90, type: 'end' }]) {
    if (!half && ev.min > 45) { await ov.passTime(minute, 45); minute = 45; half = true; sfx('whistle'); ov.say(`Halbzeit. Stand ${home ? my : their}:${home ? their : my}.`); await ov.big('HALBZEIT', '', 1400); ov.resetBall(); }
    await ov.passTime(minute, ev.min); minute = ev.min;
    if (ev.type === 'end') break;
    if (ev.type === 'chance') {
      await ov.buildUp();
      let res;
      const play = !g.autoAttacks && await new Promise(r => {
        const p = ov.prompt(`<h1 style="color:var(--yel);text-shadow:3px 3px 0 #000">${ev.min}' ANGRIFF!</h1><div class="row"><button class="btn go big" id="pl">▶ Spielen</button><button class="btn big" id="au">Simulieren</button></div>`);
        p.querySelector('#pl').onclick = () => { ov.hidePrompt(); r(true); }; p.querySelector('#au').onclick = () => { ov.hidePrompt(); r(false); };
      });
      if (play) {
        $('#ov').classList.add('hidden'); atk.classList.remove('hidden');
        res = await playAttack(atk, { players: lineup.map((p, i) => ({ p, slot: slots[i] })), kit: H === t ? hk : ak, oppKit, home, opp: { str: opp.str }, minute: ev.min,
          scoreText: `${H.short} ${home ? my : their}-${home ? their : my} ${A.short}`, firstTime: !g.playedAttack });
        g.playedAttack = true;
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
        await ov.ownAutoResult(goal, esc(g.squad.find(x => x.id === sc)?.name.split(' ').pop() || ''));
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
  const nm = id => esc(g.squad.find(p => p.id === id)?.name || '');
  app.innerHTML = `<div class="scr"><div class="top"><h1 style="color:${r.won ? 'var(--grn)' : r.draw ? 'var(--yel)' : 'var(--red)'}">${r.won ? 'SIEG!' : r.draw ? 'UNENTSCHIEDEN' : 'NIEDERLAGE'}</h1><span class="sp"></span><span class="pill">${rep.type === 'cup' ? '🏆 ' : ''}${rep.round}</span></div>
    <main class="body grid3" style="grid-template-columns:1.1fr 1fr 1fr">
      <div class="col"><div class="box vs" style="padding:12px">${crestSVG(H.kit, 46, H.short[0])}<span class="pix" style="font-size:22px">${hs} : ${as}</span>${crestSVG(A.kit, 46, A.short[0])}</div>
        ${rep.pens ? `<div class="box" style="text-align:center">Elfmeterschießen: <b>${rep.pens[0]}:${rep.pens[1]}</b></div>` : ''}
        <div class="box scroll"><h3>Torschützen</h3>${(info => info.length ? info : '<span class="muted">–</span>')(rep.ratings.filter(x => x.gl).map(x => `<div>⚽ ${esc(x.name)}${x.gl > 1 ? ` (${x.gl})` : ''}</div>`).join(''))}
          ${rep.motm ? `<h3 style="margin-top:8px">Spieler des Spiels</h3><div class="row">${faceSVG(g.squad.find(p => p.id === rep.motm.id) || {}, t.kit, 36)} <b>${esc(rep.motm.name)}</b> <span class="pix" style="color:var(--yel)">${rep.motm.r.toFixed(1)}</span></div>` : ''}</div></div>
      <div class="box scroll"><h3>Noten</h3><table><tbody>${rep.ratings.map(x => `<tr><td><span class="pos ${x.pos}">${x.pos}</span></td><td class="l">${esc(x.name)}</td><td style="color:${x.r >= 7.5 ? 'var(--grn)' : x.r < 5.5 ? 'var(--red)' : ''}">${x.r.toFixed(1)}</td></tr>`).join('')}</tbody></table></div>
      <div class="col scroll"><div class="box"><h3>Einnahmen</h3>
        ${m.att ? `<div class="statrow"><span>Zuschauer</span><span>${fmt(m.att)}</span></div><div class="statrow"><span>Tickets</span>${sign(m.ticket)}</div>` : ''}
        <div class="statrow"><span>Fanartikel</span>${sign(m.merch)}</div><div class="statrow"><span>TV-Gelder</span>${sign(m.tv)}</div>
        ${m.bonus ? `<div class="statrow"><span>Prämie</span>${sign(m.bonus)}</div>` : ''}<div class="statrow"><span>Gehälter</span>${sign(-m.wages)}</div>
        <div class="statrow"><b>Kontostand</b><b style="color:var(--yel)">${fmt(g.credits)} ₵</b></div></div>
        <div class="box"><div class="statrow"><span>Fans</span>${sign(rep.delta.fans)}</div><div class="statrow"><span>Moral</span>${sign(rep.delta.morale)}</div><div class="statrow"><span>Vorstand</span>${sign(rep.delta.board)}</div></div>
        ${rep.lines.length ? `<div class="box">${rep.lines.map(l => `<div style="font-size:16px">${esc(l)}</div>`).join('')}</div>` : ''}</div>
    </main><div class="nav"><span class="sp"></span><button class="btn go big" id="ok">Weiter ▶</button></div></div>`;
  $('#ok').onclick = () => press(rep);
}

function press(rep) {
  const q = G.pressQuestion(g, rep);
  const mic = `<svg width="64" height="64" viewBox="0 0 16 16" shape-rendering="crispEdges"><rect x="0" y="0" width="16" height="16" fill="#2a3a5e"/><rect x="4" y="3" width="8" height="8" fill="#e0ac82"/><rect x="4" y="2" width="8" height="2" fill="#3a2414"/><rect x="5" y="6" width="2" height="1" fill="#111"/><rect x="9" y="6" width="2" height="1" fill="#111"/><rect x="6" y="9" width="4" height="1" fill="#8a3a2a"/><rect x="2" y="12" width="12" height="4" fill="#6b6b8a"/><rect x="11" y="9" width="3" height="3" fill="#222"/><rect x="12" y="12" width="1" height="4" fill="#555"/></svg>`;
  app.innerHTML = `<div class="scr"><div class="top"><h1>Pressekonferenz</h1></div>
    <main class="body" style="display:grid;grid-template-columns:auto 1fr;gap:14px;align-items:center;max-width:820px;margin:0 auto;width:100%">
      <div style="text-align:center">${mic}<div class="muted">Reporter</div></div>
      <div class="col"><div class="speech">${esc(q.q)}</div><div style="height:10px"></div>
        ${q.a.map((a, i) => `<button class="btn block" data-a="${i}" style="justify-content:space-between;text-transform:none;font-family:VT323;font-size:20px">„${esc(a.t)}“ <span class="muted" style="font-size:16px">${G.fxText(a.fx).replace(/\+\d+ XP/, '') || 'XP für Spieler'}</span></button>`).join('')}</div>
    </main><div class="nav"></div></div>`;
  app.querySelectorAll('[data-a]').forEach(b => b.onclick = () => { const a = q.a[+b.dataset.a]; G.applyFx(g, a.fx); save(); sfx('click'); newspaper(rep); });
}

function newspaper(rep) {
  const r = rep.result, t = G.myTeam(g), d = t.div;
  const diff = r.myGoals - r.oppGoals;
  const head = rep.type === 'cup'
    ? (r.won ? `${t.name} zieht weiter!` : `Pokal-Aus für ${t.name}`)
    : diff >= 3 ? `${t.name} überrollt ${r.opp.name}!` : diff > 0 ? `Sieg für ${t.name}` : diff === 0 ? `Punkteteilung in ${r.home ? t.name : r.opp.name}` : diff <= -3 ? `Debakel für ${t.name}` : `${t.name} unterliegt ${r.opp.name}`;
  const motm = rep.motm ? `${rep.motm.name} war mit Note ${rep.motm.r.toFixed(1)} bester Mann auf dem Platz.` : '';
  const others = rep.type === 'league' ? g.results[d].filter(x => x.week === g.week - 1 && x.h !== g.teamId && x.a !== g.teamId) : [];
  const pos = G.position(g);
  app.innerHTML = `<div class="scr"><div class="top"><h1>Sportblatt</h1></div><main class="body" style="display:flex;justify-content:center">
    <div class="paper" style="width:min(780px,100%)">
      <div class="mast">SPORTBLATT</div><div class="date">Saison ${g.season} · ${esc(rep.round)} · Preis: 1 ₵</div>
      <div class="head">${esc(head)}</div>
      <div class="cols"><p style="margin-top:0"><b>${esc(t.name)} ${r.myGoals}:${r.oppGoals} ${esc(r.opp.name)}.</b> ${esc(motm)} ${rep.type === 'league' ? `In der Tabelle steht ${esc(t.name)} nun auf Platz ${pos}.` : ''} Trainer ${esc(g.manager)} stellte sich anschließend den Fragen der Presse.</p>
        ${others.length ? `<p><b>Weitere Ergebnisse:</b><br>${others.map(x => `${esc(teamById(x.h).name)} – ${esc(teamById(x.a).name)} ${x.gh}:${x.ga}`).join('<br>')}</p>` : ''}
        <p><b>Stimmung:</b> Fans ${g.fans} % · Moral ${g.morale} % · Vorstand ${g.board} %</p></div>
    </div></main><div class="nav"><span class="sp"></span><button class="btn go big" id="ok">Weiter ▶</button></div></div>`;
  $('#ok').onclick = () => {
    if (G.isFired(g)) return fired();
    if (g.credits < 0) toast('⚠️ Konto im Minus! Der Vorstand wird unruhig.', 3500);
    hub();
  };
}

function seasonEnd() {
  const pos = G.position(g), div = G.myTeam(g).div;
  const out = G.endSeason(g); save();
  sfx('win');
  modal(`<h1>Saison ${g.season - 1} beendet</h1><p class="pix" style="margin:10px 0;color:var(--yel)">Platz ${pos} · ${G.DIVS[div]}</p>
    <div class="box">${out.lines.map(l => `<div style="margin:3px 0">${esc(l)}</div>`).join('')}</div>
    <div class="box" style="margin-top:6px"><h3>Neues Ziel</h3>${esc(out.goal)}</div>
    <button class="btn go big" id="ok" style="margin-top:8px">Neue Saison ▶</button>`);
  $('#ok').onclick = () => { closeModal(); if (G.isFired(g)) return fired(); hub(); };
}

function fired() {
  sfx('oppgoal');
  modal(`<div style="text-align:center"><h1 style="color:var(--red);margin:8px 0">ENTLASSEN!</h1>
    <p>Der Vorstand hat das Vertrauen verloren.</p><p class="muted">Bilanz: ${g.stats.wins} Siege, ${g.stats.titles} Titel, ${g.stats.promotions} Aufstiege</p>
    <button class="btn go big" id="ok">Neuen Verein suchen</button></div>`);
  $('#ok').onclick = () => { closeModal(); G.wipe(); g = null; chooseCountry(); };
}

function menu() {
  modal(`<div class="between"><h1>Menü</h1><button class="btn" id="x">✕</button></div>
    <div class="row" style="margin-top:12px;flex-wrap:wrap">
      <button class="btn" id="mute">${isMuted() ? '🔇 Ton aus' : '🔊 Ton an'}</button>
      <button class="btn" id="help">❓ Steuerung</button>
      <button class="btn" id="title">🏠 Titel</button>
      <button class="btn red" id="reset">Spielstand löschen</button></div>`);
  $('#x').onclick = closeModal;
  $('#mute').onclick = () => { toggleMute(); menu(); };
  $('#title').onclick = () => { closeModal(); title(); };
  $('#reset').onclick = async () => { if (!(await confirmBox('Spielstand wirklich löschen?'))) return; G.wipe(); g = null; title(); };
  $('#help').onclick = help;
}
function help() {
  modal(`<div class="between"><h1>Steuerung</h1><button class="btn" id="x">✕</button></div>
    <div class="grid2" style="grid-template-columns:1fr 1fr;height:auto;margin-top:8px">
      <div class="box"><h3>Laufen</h3>
        <p><b>Wischen</b>: Spieler läuft in diese Richtung – automatisch weiter.<br><b>Tippen</b>: anhalten.<br><b>Lang wischen</b> in Laufrichtung: Ball vorlegen.<br><b>Nochmal wischen</b> beim Hinterherlaufen: Sprint (Pfeil über dem Kopf) – bis er den Ball wieder hat.</p></div>
      <div class="box"><h3>Passen & Schießen</h3>
        <p><b>Ziehen & halten</b>: Zeitlupe, Flugbahn wird angezeigt. Startet als hoher Ball: kurz = flach, länger = höher & weiter. Loslassen = schießen.<br><b>Zweiter Finger tippen</b> während du hältst: Umschalten HOCH ↔ FLACH.</p></div>
      <div class="box"><h3>Kopfball</h3><p><b>Gelber Kreis</b>: Dort kommt der Ball auf Kopfhöhe herunter. Steht ein Mitspieler dort, gibt es Zeitlupe – <b>tippe das Ziel</b> für den Kopfball.</p></div>
      <div class="box"><h3>„!“ – Attacke</h3><p><b>Doppeltippen</b>: Mitspieler in Ballnähe bekommen ein „!“ und gehen sofort auf den Ball – Volley, Direktkopfball oder Grätsche gegen den Ballführer.</p>
        <p>Der Angriff endet, wenn der Ball über die Mittellinie geht (außer ein Mitspieler nimmt ihn direkt an), bei Tor, Abstoß oder Ballverlust. Abwehr wird simuliert.</p></div>
    </div>`);
  $('#x').onclick = closeModal;
}

// Start
title();

import { VEHICLES, BY_ID, TYPES, RARITIES, CATEGORIES, cardLevel, nextLevelAt, statValue, statText,
  playerLevel, xpForLevel, COOLDOWN_MS, STARTER_IDS, roundCategory, LEVEL_AT, loadVehicles, yearsText, MIGRATE } from './data.js';
import { backend, hasFirebase, NAME_RE } from './backend.js';
import { loadDetector, detectVehicle } from './detect.js';

// ───────────────────────── Grundlagen ─────────────────────────
let S = null;                 // Spielstand
let tab = 'hunt';
let duels = [];               // Online-Duelle (live)
let stopDuelWatch = null;
const $ = s => document.querySelector(s);
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const sleep = ms => new Promise(r => setTimeout(r, ms));
const me = () => backend.user;

function toast(msg, ms = 2600) {
  const t = $('#toast'); t.innerHTML = msg; t.classList.add('on');
  clearTimeout(toast.t); toast.t = setTimeout(() => t.classList.remove('on'), ms);
}
function vibrate(p) { try { navigator.vibrate?.(p); } catch {} }

function overlay(html, { closable = true } = {}) {
  const o = $('#overlay');
  o.innerHTML = (closable ? '<button class="close" data-close>✕</button>' : '') + html;
  o.classList.remove('hidden'); o.scrollTop = 0;
  o.querySelectorAll('[data-close]').forEach(b => b.onclick = closeOverlay);
  hydratePhotos(o);
  return o;
}
function closeOverlay() { $('#overlay').classList.add('hidden'); $('#overlay').innerHTML = ''; const f = overlay.onclose; overlay.onclose = null; f?.(); }

function confetti(color = '#ffb627', n = 40) {
  const b = document.createElement('div'); b.className = 'burst';
  const cols = [color, '#ff3d6e', '#fff', '#3b9bff'];
  for (let i = 0; i < n; i++) {
    const a = Math.random() * Math.PI * 2, d = 120 + Math.random() * 260;
    b.insertAdjacentHTML('beforeend', `<i style="background:${cols[i % 4]};--x:${Math.cos(a) * d}px;--y:${Math.sin(a) * d - 80}px;--r:${Math.random() * 720}deg"></i>`);
  }
  document.body.appendChild(b); setTimeout(() => b.remove(), 1500);
}

async function save() {
  try { await backend.saveState(S); } catch (e) { console.error(e); toast('⚠️ Speichern fehlgeschlagen – Internet?'); }
}

// ───────────────────────── Karten ─────────────────────────
const SIL = {
  car: '<path d="M5 35 L11 27 L30 23 L41 13 L68 13 L80 23 L94 27 L96 35 L96 39 L5 39 Z"/><circle cx="26" cy="39" r="7.5"/><circle cx="76" cy="39" r="7.5"/>',
  moto: '<g fill="none" stroke="currentColor" stroke-width="4"><circle cx="20" cy="36" r="10"/><circle cx="80" cy="36" r="10"/><path d="M20 36 L40 22 L62 22 L80 36 M40 22 L35 13 L47 13 M64 22 L71 11" stroke-linecap="round"/></g><path d="M42 17 L60 17 L65 24 L45 27 Z"/>',
  truck: '<rect x="3" y="5" width="64" height="31" rx="2"/><path d="M70 14 L86 14 L95 25 L95 37 L70 37 Z"/><circle cx="16" cy="40" r="6"/><circle cx="31" cy="40" r="6"/><circle cx="83" cy="40" r="6"/>',
  bus: '<rect x="3" y="7" width="94" height="30" rx="6"/><circle cx="22" cy="39" r="6.5"/><circle cx="78" cy="39" r="6.5"/>',
};
const silhouette = type => `<svg viewBox="0 0 100 50" fill="currentColor" style="color:var(--rc)">${SIL[type]}</svg>`;

function cardHTML(id, { lvl = 1, count = null, locked = false, uid = null, big = false, cls = '', hl = null, attrs = '' } = {}) {
  const v = BY_ID[id], r = RARITIES[v.rarity];
  const photo = !locked && uid ? `<img data-ph="${uid}/${id}" alt="" class="hidden">` : '';
  let extra = '';
  if (big) {
    extra = `<div class="rar">${r.name} · ${TYPES[v.type].icon} ${TYPES[v.type].name}${v.y0 ? ' · ' + yearsText(v) : ''}</div>
      <div class="stats">${CATEGORIES.map(c => `<div class="${hl === c.key ? 'hl' : ''}"><span>${c.name}</span><b>${statText(id, lvl, c)}</b></div>`).join('')}</div>`;
    if (count != null) {
      const nx = nextLevelAt(count), prev = LEVEL_AT[cardLevel(count) - 1];
      extra += `<div class="lvlprog small muted">${nx ? `${count} Fotos · noch ${nx - count} bis Level ${cardLevel(count) + 1}` : `${count} Fotos · Max-Level!`}
        <div class="progress" style="margin-top:4px"><i style="width:${nx ? ((count - prev) / (nx - prev)) * 100 : 100}%;background:${r.color}"></i></div></div>`;
    }
  }
  return `<div class="card r${v.rarity} ${locked ? 'locked' : ''} ${big ? 'bigcard' : ''} ${cls}" style="--rc:${r.color}" ${attrs}>
    <div class="in">
      <div class="img">${silhouette(v.type)}${photo}</div>
      ${locked ? '' : `<div class="lv">Lv ${lvl}</div>`}
      ${!locked && count != null && !big ? `<div class="cnt">📸 ${count}</div>` : ''}
      <div class="nm"><small>${locked ? r.name : esc(v.brand)}</small><span>${locked ? '???' : esc(v.model)}</span></div>
      ${extra}
    </div></div>`;
}

async function hydratePhotos(root) {
  for (const img of root.querySelectorAll('img[data-ph]')) {
    const [uid, id] = img.dataset.ph.split('/');
    img.removeAttribute('data-ph');
    backend.getPhoto(uid, id).then(src => {
      if (!src) return;
      img.onload = () => { img.classList.remove('hidden'); img.previousElementSibling?.remove(); };
      img.src = src;
    }).catch(() => {});
  }
}

const myCard = id => S.cards[id];
const myLvl = id => cardLevel(S.cards[id]?.count || 1);

// ───────────────────────── Kopfzeile & Tabs ─────────────────────────
function updateHeader() {
  const lvl = playerLevel(S.xp), a = xpForLevel(lvl), b = xpForLevel(lvl + 1);
  $('#plvl').textContent = lvl;
  $('#pname').textContent = me().name;
  $('#pxp').style.width = ((S.xp - a) / (b - a)) * 100 + '%';
  $('#pxptxt').textContent = `${S.xp.toLocaleString('de-DE')} XP · noch ${(b - S.xp).toLocaleString('de-DE')} bis Level ${lvl + 1}`;
  const n = duels.filter(d => duelNeedsMe(d)).length;
  $('#duelBadge').textContent = n; $('#duelBadge').classList.toggle('hidden', !n);
}

function show(t) {
  if (tab === 'hunt' && t !== 'hunt') stopCamera();
  tab = t;
  document.querySelectorAll('#tabs button').forEach(b => b.classList.toggle('on', b.dataset.tab === t));
  const v = $('#view'); v.scrollTop = 0;
  ({ hunt: viewHunt, collection: viewCollection, duel: viewDuel, friends: viewFriends })[t](v);
  hydratePhotos(v);
}

// ───────────────────────── Login ─────────────────────────
function viewLogin() {
  const l = $('#login'); l.classList.remove('hidden'); $('#app').classList.add('hidden');
  const demo = ['ferrari-f40', 'vw-golf', 'h2'];
  l.innerHTML = `<div class="login">
    <div class="logo">SPOT<br>JAGD</div>
    <div class="logo-sub">Fahrzeuge jagen · Karten sammeln · Quartett battlen</div>
    <div style="position:relative;height:150px;margin:8px 0">
      ${demo.map((id, i) => `<div style="position:absolute;left:calc(50% - 50px + ${(i - 1) * 70}px);top:${i === 1 ? 0 : 14}px;width:100px;transform:rotate(${(i - 1) * 10}deg);z-index:${i === 1 ? 2 : 1}">${cardHTML(id, { lvl: 3 + i })}</div>`).join('')}
    </div>
    <input class="field" id="lname" placeholder="Spielername" autocomplete="username" maxlength="16">
    ${hasFirebase ? `<input class="field" id="lpw" type="password" placeholder="Passwort (mind. 6 Zeichen)" autocomplete="current-password">` : ''}
    <button class="btn primary block" id="lgo">${hasFirebase ? 'Einloggen' : 'Los geht\'s'}</button>
    ${hasFirebase ? `<button class="btn block" id="lnew">Neues Konto erstellen</button>` :
      `<p class="small muted" style="text-align:center">Offline-Modus: Dein Spielstand bleibt auf diesem Gerät. Für Konten & Duelle mit Freunden muss Firebase eingerichtet werden.</p>`}
    <p class="small muted" id="lerr" style="text-align:center;color:var(--bad)"></p>
  </div>`;
  const go = async isNew => {
    const name = $('#lname').value.trim(), pw = $('#lpw')?.value || '';
    if (!NAME_RE.test(name)) return $('#lerr').textContent = 'Name: 3–16 Zeichen, nur Buchstaben, Zahlen und _';
    if (hasFirebase && pw.length < 6) return $('#lerr').textContent = 'Passwort: mindestens 6 Zeichen';
    $('#lerr').textContent = '…';
    try {
      await (isNew ? backend.signUp(name, pw) : backend.signIn(name, pw));
      start();
    } catch (e) {
      const c = e.code || '';
      $('#lerr').textContent = c.includes('invalid-credential') || c.includes('wrong-password') || c.includes('user-not-found') ? 'Name oder Passwort falsch'
        : c.includes('email-already-in-use') ? 'Name ist schon vergeben' : e.message;
    }
  };
  $('#lgo').onclick = () => go(!hasFirebase);
  if ($('#lnew')) $('#lnew').onclick = () => go(true);
}

// Karten aus der ersten Spielversion auf die neuen IDs umstellen
function migrate() {
  let changed = false;
  for (const [oldId, newId] of Object.entries(MIGRATE)) {
    const c = S.cards[oldId]; if (!c) continue;
    delete S.cards[oldId]; changed = true;
    if (!newId || !BY_ID[newId]) continue;
    const n = S.cards[newId];
    S.cards[newId] = n ? { count: n.count + c.count, first: Math.min(n.first, c.first), last: Math.max(n.last, c.last) } : c;
    if (!backend.online) {
      const ph = localStorage.getItem('sj.photo.' + oldId);
      if (ph) { try { localStorage.setItem('sj.photo.' + newId, ph); } catch {} localStorage.removeItem('sj.photo.' + oldId); }
    }
  }
  for (const id of Object.keys(S.cards)) if (!BY_ID[id]) { delete S.cards[id]; changed = true; }
  if (changed) { localStorage.removeItem('sj.deck'); save(); }
}

async function start() {
  $('#login').classList.add('hidden');
  S = await backend.loadState();
  migrate();
  $('#app').classList.remove('hidden');
  if (backend.online && !stopDuelWatch) stopDuelWatch = backend.watchDuels(list => { duels = list; updateHeader(); if (tab === 'duel' && $('#overlay').classList.contains('hidden')) show('duel'); });
  updateHeader();
  show(tab);
  if (!S.starter) starterPack();
}

// ───────────────────────── Starterpaket ─────────────────────────
function starterPack() {
  overlay(`<div class="reveal">
    <h1 style="font-size:28px">Willkommen, ${esc(me().name)}!</h1>
    <p class="muted">Hier ist dein Starterpaket mit 5 Karten.<br>Danach heißt es: raus und Fahrzeuge jagen! 📸</p>
    <div style="font-size:110px;animation:pop .6s both" id="pack">🎁</div>
    <button class="btn gold" id="openPack">Paket öffnen</button></div>`, { closable: false });
  $('#openPack').onclick = async () => {
    for (const id of STARTER_IDS) S.cards[id] = S.cards[id] || { count: 1, first: Date.now(), last: 0 };
    S.starter = true; save();
    confetti(); vibrate([30, 40, 30]);
    overlay(`<div class="reveal"><h1>Deine ersten Karten</h1>
      <div class="grid flip" style="width:100%;max-width:420px">${STARTER_IDS.map((id, i) => `<div style="animation:flipin .8s ${i * .15}s both">${cardHTML(id, { count: 1 })}</div>`).join('')}</div>
      <button class="btn primary" data-close>Los geht's!</button></div>`, { closable: false });
    overlay.onclose = () => { updateHeader(); show(tab); };
  };
}

// ───────────────────────── Jagd (Kamera) ─────────────────────────
let stream = null, busy = false;

function viewHunt(v) {
  const total = Object.keys(S.cards).length;
  v.innerHTML = `
    <div class="cam" id="cam">
      <video id="video" playsinline muted autoplay></video>
      <div class="frame"></div>
      <div class="msg" id="camMsg"></div>
      <div class="start" id="camStart"><div>
        <div style="font-size:54px">📸</div>
        <h2 style="margin:8px 0">Auf die Jagd!</h2>
        <p class="muted small">Richte die Kamera auf ein Auto, Motorrad, LKW oder einen Bus und drück auf den Auslöser.</p>
        <button class="btn primary" id="camGo">Kamera starten</button>
      </div></div>
    </div>
    <button class="shutter" id="shutter" disabled aria-label="Foto"></button>
    <input type="file" accept="image/*" capture="environment" id="fileCam" class="hidden">
    <div class="section-title"><h2>Deine Jagd</h2><span class="muted small">${total}/${VEHICLES.length} Karten</span></div>
    <div class="stat-tiles">
      <div><b>${S.stats.photos || 0}</b><span>Fotos</span></div>
      <div><b>${total}</b><span>Karten</span></div>
      <div><b>${Object.values(S.cards).filter(c => cardLevel(c.count) >= 5).length}</b><span>Karten Lv 5+</span></div>
    </div>
    <p class="small muted" style="margin-top:14px">💡 Je seltener das Fahrzeug, desto mehr XP. Neue Karten geben doppelte XP. Jedes weitere Foto vom gleichen Modell bringt die Karte ein Level höher – das macht sie im Duell stärker.</p>`;
  $('#camGo').onclick = startCamera;
  $('#shutter').onclick = snap;
  $('#fileCam').onchange = e => { const f = e.target.files[0]; if (f) fromFile(f); e.target.value = ''; };
  if (stream) startCamera();
  loadDetector().catch(() => {});
}

async function startCamera() {
  try {
    if (!stream) stream = await navigator.mediaDevices.getUserMedia({ video: { facingMode: { ideal: 'environment' }, width: { ideal: 1280 }, height: { ideal: 1280 } }, audio: false });
    const vid = $('#video'); if (!vid) return;
    vid.srcObject = stream; await vid.play().catch(() => {});
    $('#camStart').classList.add('hidden'); $('#shutter').disabled = false;
    $('#camMsg').textContent = 'Fahrzeug in den Rahmen nehmen';
  } catch (e) {
    console.warn(e);
    if (!$('#camStart') || tab !== 'hunt') return;
    $('#camStart').innerHTML = `<div><div style="font-size:44px">🚫</div><p>Kein Kamerazugriff.<br><span class="small muted">Erlaube die Kamera in den Einstellungen – oder nimm das Foto so auf:</span></p>
      <button class="btn primary" id="camFile">Foto aufnehmen</button></div>`;
    $('#camFile').onclick = () => $('#fileCam').click();
  }
}
function stopCamera() { stream?.getTracks().forEach(t => t.stop()); stream = null; }

async function snap() {
  if (busy) return;
  const vid = $('#video');
  if (!vid?.videoWidth) return;
  vibrate(20);
  const c = document.createElement('canvas');
  const scale = Math.min(1, 1024 / Math.max(vid.videoWidth, vid.videoHeight));
  c.width = vid.videoWidth * scale; c.height = vid.videoHeight * scale;
  c.getContext('2d').drawImage(vid, 0, 0, c.width, c.height);
  analyse(c);
}

function fromFile(file) {
  const img = new Image();
  img.onload = () => {
    const c = document.createElement('canvas');
    const scale = Math.min(1, 1024 / Math.max(img.width, img.height));
    c.width = img.width * scale; c.height = img.height * scale;
    c.getContext('2d').drawImage(img, 0, 0, c.width, c.height);
    URL.revokeObjectURL(img.src);
    analyse(c);
  };
  img.src = URL.createObjectURL(file);
}

async function analyse(canvas) {
  busy = true;
  const cam = $('#cam');
  $('#camStart')?.classList.add('hidden');
  canvas.className = 'shot'; canvas.style.cssText = 'position:absolute;inset:0';
  cam.appendChild(canvas);
  const scan = document.createElement('div'); scan.className = 'scan'; cam.appendChild(scan);
  $('#camMsg').textContent = 'Analysiere…';
  $('#shutter').disabled = true;
  const cleanup = () => { canvas.remove(); scan.remove(); cam.querySelector('.box')?.remove(); busy = false;
    if ($('#shutter')) $('#shutter').disabled = !stream; if ($('#camMsg')) $('#camMsg').textContent = stream ? 'Fahrzeug in den Rahmen nehmen' : ''; };
  let hit = null;
  try {
    const [res] = await Promise.all([detectVehicle(canvas), sleep(900)]);
    hit = res;
  } catch (e) {
    console.error(e); scan.remove(); $('#camMsg').textContent = '⚠️ Erkennung konnte nicht geladen werden';
    await sleep(2000); return cleanup();
  }
  scan.remove();
  if (!hit) {
    vibrate([60, 60, 60]);
    $('#camMsg').textContent = '🤔 Kein Fahrzeug erkannt – näher ran!';
    await sleep(1800); return cleanup();
  }
  // Rahmen um das Fahrzeug zeichnen (Video ist per object-fit:cover beschnitten)
  const cw = cam.clientWidth, ch = cam.clientHeight;
  const sc = Math.max(cw / canvas.width, ch / canvas.height);
  const ox = (cw - canvas.width * sc) / 2, oy = (ch - canvas.height * sc) / 2;
  const [x, y, w, h] = hit.box;
  cam.insertAdjacentHTML('beforeend', `<div class="box" style="left:${ox + x * sc}px;top:${oy + y * sc}px;width:${w * sc}px;height:${h * sc}px">
    <b>${TYPES[hit.type].icon} ${TYPES[hit.type].name.split(' ')[0]} · ${Math.round(hit.score * 100)} %</b></div>`);
  $('#camMsg').textContent = '';
  vibrate([20, 30, 60]);
  const thumb = cropThumb(canvas, hit.box);
  await sleep(900);
  cleanup();
  pickModel(hit.type, thumb);
}

function cropThumb(canvas, [x, y, w, h]) {
  // Ausschnitt im Kartenformat (5:4) rund um das Fahrzeug
  const pad = 0.12, cx = x + w / 2, cy = y + h / 2;
  let cw = w * (1 + pad * 2), chh = h * (1 + pad * 2);
  if (cw / chh > 1.25) chh = cw / 1.25; else cw = chh * 1.25;
  const out = document.createElement('canvas'); out.width = 400; out.height = 320;
  const g = out.getContext('2d'); g.fillStyle = '#0d1328'; g.fillRect(0, 0, 400, 320);
  g.drawImage(canvas, cx - cw / 2, cy - chh / 2, cw, chh, 0, 0, 400, 320);
  return out.toDataURL('image/jpeg', 0.72);
}

// ───────────────────────── Modell auswählen ─────────────────────────
function pickModel(type, thumb) {
  let curType = type, brand = null, q = '';
  const render = () => {
    const list = VEHICLES.filter(v => v.type === curType);
    const brands = [...new Set(list.map(v => v.brand))].sort((a, b) => a.localeCompare(b));
    let body;
    if (q) {
      const ql = q.toLowerCase();
      const words = ql.split(/\s+/).filter(Boolean);
      const hits = VEHICLES.filter(v => { const t = (v.brand + ' ' + v.model).toLowerCase(); return words.every(w => t.includes(w)); })
        .sort((a, b) => (a.type !== curType) - (b.type !== curType) || (b.y1 || 9999) - (a.y1 || 9999));
      body = modelList(hits.slice(0, 80)) + (hits.length > 80 ? `<p class="small muted">… und ${hits.length - 80} weitere – genauer suchen</p>` : '');
    } else if (brand) {
      body = `<button class="chip" id="backBrand" style="margin-bottom:10px">← Alle Marken</button>` +
        modelList(list.filter(v => v.brand === brand).sort((a, b) => ((b.y1 || 0) >= 2010) - ((a.y1 || 0) >= 2010) || a.model.localeCompare(b.model, 'de', { numeric: true })));
    } else {
      body = `<div class="brandgrid">${brands.map(b => `<button data-brand="${esc(b)}">${esc(b)}</button>`).join('')}</div>`;
    }
    const o = overlay(`
      <div style="display:flex;gap:12px;align-items:center;margin:4px 40px 14px 0">
        <img src="${thumb}" style="width:96px;height:77px;object-fit:cover;border-radius:12px;border:2px solid var(--ok)">
        <div><h2 style="font-size:20px">Was hast du erwischt?</h2><div class="small muted">Erkannt: ${TYPES[type].icon} ${TYPES[type].name}</div></div>
      </div>
      <div class="chips" style="margin-bottom:10px">${Object.entries(TYPES).map(([k, t]) => `<button class="chip ${k === curType && !q ? 'on' : ''}" data-type="${k}">${t.icon} ${t.name}</button>`).join('')}</div>
      <input class="field" id="pq" placeholder="🔍 Marke oder Modell suchen…" value="${esc(q)}" style="margin-bottom:12px">
      <div class="pick-list">${body}</div>
      <p class="small muted" style="text-align:center">Modell nicht dabei? Dann zählt dieses Foto leider noch nicht.</p>`);
    const pq = o.querySelector('#pq');
    pq.oninput = () => { q = pq.value.trim(); const pos = pq.selectionStart; render(); const n = $('#pq'); n.focus(); n.setSelectionRange(pos, pos); };
    o.querySelectorAll('[data-type]').forEach(b => b.onclick = () => { curType = b.dataset.type; brand = null; q = ''; render(); });
    o.querySelectorAll('[data-brand]').forEach(b => b.onclick = () => { brand = b.dataset.brand; render(); });
    o.querySelector('#backBrand')?.addEventListener('click', () => { brand = null; render(); });
    o.querySelectorAll('[data-id]').forEach(b => b.onclick = () => catchIt(b.dataset.id, thumb));
  };
  const modelList = list => list.map(v => {
    const c = myCard(v.id), r = RARITIES[v.rarity];
    return `<button data-id="${v.id}"><span class="dot" style="background:${r.color};box-shadow:0 0 8px ${r.color}"></span>
      <span><b>${esc(v.brand)} ${esc(v.model)}</b><br><span class="small" style="color:${r.color}">${r.name} · ${r.xp} XP</span><span class="small muted">${v.y0 ? ' · ' + yearsText(v) : ''}</span></span>
      <span class="own">${c ? `Lv ${cardLevel(c.count)} · 📸 ${c.count}` : '✨ NEU'}</span></button>`;
  }).join('') || '<p class="muted">Nichts gefunden.</p>';
  render();
}

// ───────────────────────── Fangen & Belohnung ─────────────────────────
async function catchIt(id, thumb) {
  const now = Date.now(), v = BY_ID[id], r = RARITIES[v.rarity];
  const c = S.cards[id] || { count: 0, first: now, last: 0 };
  if (c.last && now - c.last < COOLDOWN_MS) {
    const min = Math.ceil((COOLDOWN_MS - (now - c.last)) / 60000);
    return toast(`⏳ Den ${esc(v.model)} hast du gerade erst erwischt. Such ein anderes Fahrzeug (noch ${min} Min.)`, 3500);
  }
  const isNew = c.count === 0;
  const oldLvl = isNew ? 0 : cardLevel(c.count);
  const oldPlayer = playerLevel(S.xp);
  c.count++; c.last = now; S.cards[id] = c;
  const newLvl = cardLevel(c.count);
  const xp = r.xp * (isNew ? 2 : 1) + (newLvl > oldLvl && !isNew ? r.xp : 0);
  S.xp += xp; S.stats.photos = (S.stats.photos || 0) + 1;
  backend.savePhoto(id, thumb).catch(() => {});
  save();

  const tag = isNew ? '✨ Neue Karte!' : newLvl > oldLvl ? `⬆️ Level ${newLvl}!` : `+1 Foto`;
  overlay(`<div class="rays" style="--rc:${r.color}"></div>
    <div class="reveal">
      <div class="tagline" style="color:${r.color}">${r.name}</div>
      <div class="flip">${cardHTML(id, { lvl: newLvl, count: c.count, uid: me().uid, big: true })}</div>
      <div class="xpgain">+${xp} XP</div>
      <div class="tagline">${tag}</div>
      <button class="btn primary" data-close style="animation:pop .4s 1.2s both">Weiter jagen</button>
    </div>`, { closable: false });
  // Das frische Foto sofort zeigen
  const img = $('#overlay .bigcard img'); if (img) { img.src = thumb; img.classList.remove('hidden'); img.previousElementSibling?.remove(); }
  setTimeout(() => { vibrate(isNew || newLvl > oldLvl ? [40, 40, 120] : 40); if (isNew || newLvl > oldLvl || v.rarity >= 2) confetti(r.color, v.rarity >= 3 ? 80 : 40); }, 700);
  overlay.onclose = () => {
    updateHeader(); show(tab);
    const pl = playerLevel(S.xp);
    if (pl > oldPlayer) { confetti('#ff3d6e', 70); toast(`🎉 Spielerlevel ${pl} erreicht!`, 3500); }
  };
}

// ───────────────────────── Sammlung ─────────────────────────
let colFilter = 'all', colOwned = true, colQ = '', colLimit = 60;
function viewCollection(v) {
  const owned = VEHICLES.filter(x => S.cards[x.id]);
  let list = VEHICLES.filter(x => colFilter === 'all' || x.type === colFilter);
  if (colOwned) list = list.filter(x => S.cards[x.id]);
  if (colQ) { const w = colQ.toLowerCase().split(/\s+/); list = list.filter(x => { const t = (x.brand + ' ' + x.model).toLowerCase(); return w.every(k => t.includes(k)); }); }
  const shownList = list.slice(0, colLimit);
  list = [...list].sort((a, b) => (!!S.cards[b.id] - !!S.cards[a.id]) || b.rarity - a.rarity || (S.cards[b.id]?.count || 0) - (S.cards[a.id]?.count || 0));
  v.innerHTML = `
    <h1 style="font-size:26px">Sammlung</h1>
    <p class="muted small" style="margin:4px 0 12px">${owned.length} von ${VEHICLES.length} Fahrzeugen entdeckt</p>
    <div class="panel" style="padding:12px 14px">${RARITIES.map((r, i) => {
      const all = VEHICLES.filter(x => x.rarity === i).length, have = owned.filter(x => x.rarity === i).length;
      return `<div class="row small" style="margin:5px 0"><span style="width:84px;color:${r.color};font-weight:800">${r.name}</span>
        <div class="progress" style="flex:1"><i style="width:${have / all * 100}%;background:${r.color}"></i></div><span class="muted" style="width:44px;text-align:right">${have}/${all}</span></div>`;
    }).join('')}</div>
    <div class="chips" style="margin-bottom:12px">
      <button class="chip ${colFilter === 'all' ? 'on' : ''}" data-f="all">Alle</button>
      ${Object.entries(TYPES).map(([k, t]) => `<button class="chip ${colFilter === k ? 'on' : ''}" data-f="${k}">${t.icon} ${t.name}</button>`).join('')}
      <button class="chip ${colOwned ? 'on' : ''}" id="ownTgl">Nur meine</button>
    </div>
    <input class="field" id="colQ" placeholder="🔍 In der Sammlung suchen (z. B. Porsche)" value="${esc(colQ)}" style="margin-bottom:12px">
    ${!list.length ? `<p class="muted small">${colOwned ? 'Hier hast du noch keine Karten. Tipp auf „Nur meine“, um alle Fahrzeuge zu sehen.' : 'Nichts gefunden.'}</p>` : ''}
    <div class="grid">${shownList.map(x => {
      const c = S.cards[x.id];
      return c ? cardHTML(x.id, { lvl: cardLevel(c.count), count: c.count, uid: me().uid, attrs: `data-card="${x.id}"` })
               : cardHTML(x.id, { locked: true, attrs: `data-locked="${x.id}"` });
    }).join('')}</div>
    ${list.length > colLimit ? `<button class="btn block" id="colMore" style="margin-top:14px">Mehr anzeigen (${list.length - colLimit} weitere)</button>` : ''}`;
  v.querySelectorAll('[data-f]').forEach(b => b.onclick = () => { colFilter = b.dataset.f; colLimit = 60; show('collection'); });
  v.querySelector('#ownTgl').onclick = () => { colOwned = !colOwned; colLimit = 60; show('collection'); };
  v.querySelector('#colMore')?.addEventListener('click', () => { const st = v.scrollTop; colLimit += 120; show('collection'); v.scrollTop = st; });
  const cq = v.querySelector('#colQ');
  cq.onchange = () => { colQ = cq.value.trim(); colLimit = 60; show('collection'); };
  cq.onkeydown = e => { if (e.key === 'Enter') cq.blur(); };
  v.querySelectorAll('[data-card]').forEach(el => el.onclick = () => cardDetail(el.dataset.card));
  v.querySelectorAll('[data-locked]').forEach(el => el.onclick = () => {
    const x = BY_ID[el.dataset.locked];
    toast(`🔒 ${TYPES[x.type].icon} ${RARITIES[x.rarity].name}es Fahrzeug von <b>${esc(x.brand)}</b> – noch nicht gefunden!`);
  });
}

function cardDetail(id) {
  const c = S.cards[id];
  overlay(`<div class="reveal">${cardHTML(id, { lvl: cardLevel(c.count), count: c.count, uid: me().uid, big: true })}
    <p class="small muted">Zuerst gefunden: ${new Date(c.first).toLocaleDateString('de-DE')}</p></div>`);
}

// ───────────────────────── Duelle ─────────────────────────
const BOT_NAMES = ['Turbo-Tom', 'Diesel-Dana', 'Blitz-Ben', 'Kolben-Kim', 'Nitro-Nils', 'Felgen-Fiona'];

function duelNeedsMe(d) {
  const uid = me()?.uid; if (!uid) return false;
  if (d.status === 'pending') return d.from !== uid;
  if (d.status !== 'active' && !(d.status === 'done' && !d.rewarded?.[uid])) return false;
  const opp = d.players.find(p => p !== uid);
  const mine = Object.keys(d.picks?.[uid] || {}).length, theirs = Object.keys(d.picks?.[opp] || {}).length;
  return (mine < d.size && mine <= theirs) || (mine === d.size && theirs === d.size && !d.rewarded?.[uid]);
}

function viewDuel(v) {
  const owned = Object.keys(S.cards).length;
  const uid = me().uid;
  const list = duels.filter(d => d.status !== 'declined').slice(0, 15);
  v.innerHTML = `
    <h1 style="font-size:26px">Quartett-Duell</h1>
    <p class="muted small" style="margin:4px 0 14px">Stell dein Deck aus bis zu 10 Karten zusammen. Jede Runde wird eine zufällige Kategorie gezogen – du wählst die passende Karte. Höherer Wert gewinnt (bei 0–100 km/h der niedrigere).</p>
    <div class="panel" style="background:linear-gradient(135deg,#1d2a5c,#2a1240)">
      <div class="row"><div style="font-size:40px">🤖</div><div style="flex:1"><h3>Gegen den Computer</h3>
      <div class="small muted">Training · halbe XP · ab 3 Karten</div></div></div>
      <button class="btn primary block" id="botGo" style="margin-top:12px" ${owned < 3 ? 'disabled' : ''}>Duell starten</button>
    </div>
    ${backend.online ? `
      <div class="section-title"><h2>Online-Duelle</h2><button class="chip" id="toFriends">+ Freund herausfordern</button></div>
      ${list.length ? list.map(d => duelItem(d, uid)).join('') : '<p class="muted small">Noch keine Duelle. Fordere einen Freund heraus!</p>'}`
    : `<div class="panel small muted">👥 Duelle gegen Freunde gibt es, sobald das Spiel mit Firebase verbunden ist.</div>`}`;
  v.querySelector('#botGo').onclick = () => deckBuilder({ min: 3, max: 10, title: 'Deck gegen Computer' }, deck => playBot(deck));
  v.querySelector('#toFriends')?.addEventListener('click', () => show('friends'));
  v.querySelectorAll('[data-duel]').forEach(b => b.onclick = () => openDuel(b.dataset.duel, b.dataset.act));
}

function duelItem(d, uid) {
  const opp = d.players.find(p => p !== uid), oppName = d.names?.[opp] || '?';
  let txt, btn = '';
  if (d.status === 'pending' && d.from === uid) txt = 'Wartet auf Annahme…';
  else if (d.status === 'pending') { txt = `fordert dich heraus! (${d.size} Karten)`; btn = `<button class="btn primary" data-duel="${d.id}" data-act="accept">Annehmen</button><button class="btn" data-duel="${d.id}" data-act="decline">✕</button>`; }
  else {
    const sc = duelScore(d, uid);
    const done = sc.rounds === d.size;
    txt = done ? (sc.me > sc.opp ? `🏆 Gewonnen ${sc.me}:${sc.opp}` : sc.me < sc.opp ? `Verloren ${sc.me}:${sc.opp}` : `Unentschieden ${sc.me}:${sc.opp}`)
      : `Runde ${Math.min(sc.rounds + 1, d.size)}/${d.size} · ${sc.me}:${sc.opp}${duelNeedsMe(d) ? ' · <b style="color:var(--acc)">Du bist dran!</b>' : ''}`;
    btn = `<button class="btn ${duelNeedsMe(d) ? 'primary' : ''}" data-duel="${d.id}" data-act="open">${done ? (d.rewarded?.[uid] ? 'Ansehen' : 'Belohnung') : 'Spielen'}</button>`;
  }
  return `<div class="duel-item"><div class="avatar">${esc(oppName[0]?.toUpperCase())}</div>
    <div class="t"><b>${esc(oppName)}</b><div class="small muted">${txt}</div></div>${btn}</div>`;
}

// Deck-Auswahl
function deckBuilder({ min, max, title, exact = false }, done) {
  const ids = Object.keys(S.cards).sort((a, b) => BY_ID[b].rarity - BY_ID[a].rarity || myLvl(b) - myLvl(a));
  const need = exact ? max : Math.min(max, ids.length);
  if (ids.length < min || (exact && ids.length < max)) return toast(`Du brauchst mindestens ${exact ? max : min} Karten. Geh auf die Jagd! 📸`);
  const saved = JSON.parse(localStorage.getItem('sj.deck') || '[]').filter(id => S.cards[id]);
  const sel = new Set(saved.slice(0, need));
  const render = () => {
    const o = overlay(`<h2 style="margin:4px 40px 4px 0">${title}</h2>
      <p class="small muted" style="margin:0 0 10px">Wähle ${exact ? `genau ${max}` : `${min}–${need}`} Karten · <b style="color:var(--text)">${sel.size} gewählt</b></p>
      <div class="row" style="margin-bottom:12px"><button class="chip" id="autoDeck">⚡ Beste Karten</button><button class="chip" id="clrDeck">Leeren</button></div>
      <div class="grid" style="padding:4px">${ids.map(id => cardHTML(id, { lvl: myLvl(id), count: S.cards[id].count, uid: me().uid, cls: sel.has(id) ? 'sel' : '', attrs: `data-d="${id}"` })).join('')}</div>
      <div style="position:sticky;bottom:0;padding:14px 0 4px;background:linear-gradient(#0000,#05081a 40%)">
        <button class="btn primary block" id="deckOk" ${(exact ? sel.size !== max : sel.size < min) ? 'disabled' : ''}>Mit ${sel.size} Karten los!</button></div>`);
    o.querySelectorAll('[data-d]').forEach(el => el.onclick = () => {
      const id = el.dataset.d;
      if (sel.has(id)) sel.delete(id); else if (sel.size < need) sel.add(id); else return toast(`Maximal ${need} Karten`);
      const st = o.scrollTop; render(); $('#overlay').scrollTop = st;
    });
    o.querySelector('#autoDeck').onclick = () => { sel.clear(); ids.slice(0, need).forEach(i => sel.add(i)); render(); };
    o.querySelector('#clrDeck').onclick = () => { sel.clear(); render(); };
    o.querySelector('#deckOk').onclick = () => {
      const deck = [...sel].map(id => ({ id, lvl: myLvl(id) }));
      localStorage.setItem('sj.deck', JSON.stringify([...sel]));
      closeOverlay(); done(deck);
    };
  };
  render();
}

// Gemeinsame Spiellogik für Computer- und Online-Duelle
function roundResult(match, r) {
  const cat = roundCategory(match.seed, r);
  const a = match.my[match.myPicks['r' + r]], b = match.opp[match.oppPicks['r' + r]];
  const va = statValue(a.id, a.lvl, cat), vb = statValue(b.id, b.lvl, cat);
  const diff = (va - vb) * cat.better;
  return { cat, a, b, win: diff > 0 ? 1 : diff < 0 ? -1 : 0 };
}
function score(match) {
  let me = 0, opp = 0, rounds = 0;
  for (let r = 0; r < match.size; r++) {
    if (match.myPicks['r' + r] == null || match.oppPicks['r' + r] == null) break;
    const w = roundResult(match, r).win; rounds++;
    if (w > 0) me++; else if (w < 0) opp++;
  }
  return { me, opp, rounds };
}
function duelToMatch(d, uid) {
  const opp = d.players.find(p => p !== uid);
  return { mode: 'online', id: d.id, seed: d.id, size: d.size, my: d.decks[uid], opp: d.decks[opp], oppUid: opp, oppName: d.names[opp],
    myPicks: d.picks?.[uid] || {}, oppPicks: d.picks?.[opp] || {}, rewarded: !!d.rewarded?.[uid] };
}
const duelScore = (d, uid) => d.decks?.[d.players.find(p => p !== uid)] ? score(duelToMatch(d, uid)) : { me: 0, opp: 0, rounds: 0 };

function playBot(deck) {
  const pool = r => VEHICLES.filter(v => v.rarity === r);
  const opp = deck.map(c => { const p = pool(BY_ID[c.id].rarity); return { id: p[Math.floor(Math.random() * p.length)].id, lvl: Math.max(1, Math.min(10, c.lvl + Math.round(Math.random() * 2 - 1))) }; });
  const match = { mode: 'bot', seed: 'bot' + Date.now(), size: deck.length, my: deck, opp, oppName: BOT_NAMES[Math.floor(Math.random() * BOT_NAMES.length)],
    oppUid: null, myPicks: {}, oppPicks: {}, rewarded: false };
  runMatch(match);
}

async function openDuel(id, act) {
  const d = duels.find(x => x.id === id); if (!d) return;
  if (act === 'decline') { await backend.declineDuel(id); return toast('Duell abgelehnt'); }
  if (act === 'accept') {
    return deckBuilder({ min: d.size, max: d.size, exact: true, title: `Deck gegen ${esc(d.names[d.from])}` }, async deck => {
      await backend.acceptDuel(id, deck); toast('⚔️ Duell angenommen!');
      const d2 = { ...d, decks: { ...d.decks, [me().uid]: deck }, status: 'active' };
      runMatch(duelToMatch(d2, me().uid));
    });
  }
  runMatch(duelToMatch(d, me().uid));
}

// Duell-Bildschirm
function runMatch(match) {
  let shown = 0, animating = false, unsub = null, closed = false;
  const uid = me().uid;
  const latest = { m: match };

  if (match.mode === 'online') {
    unsub = backend.watchDuel(match.id, d => { if (d.decks) { latest.m = duelToMatch(d, uid); if (!animating) render(); } });
  }
  overlay.onclose = () => { closed = true; unsub?.(); show(tab); };
  // Bereits gesehene Runden beim Wiederöffnen nicht erneut animieren
  shown = Math.max(0, score(match).rounds - 1);

  async function render() {
    if (closed) return;
    const m = latest.m, sc = score(m);
    if (shown < sc.rounds) return reveal(m, shown);
    if (sc.rounds === m.size) return finish(m, sc);
    const r = sc.rounds, cat = roundCategory(m.seed, r);
    const head = header(m, sc, r);
    if (m.myPicks['r' + r] != null) {
      overlay(`${head}<div class="catbox"><small>Kategorie</small><div class="cat">${cat.name}</div></div>
        <div class="reveal"><div style="font-size:50px;animation:spin 2s linear infinite">⏳</div><p class="muted">Warte auf ${esc(m.oppName)}…</p>
        <p class="small muted">Du kannst das Duell schließen – du siehst es später unter „Duell“.</p></div>`);
      return;
    }
    const used = new Set(Object.values(m.myPicks));
    overlay(`${head}<div class="catbox"><small>Runde ${r + 1} · Kategorie</small><div class="cat" id="catName">${cat.name}</div></div>
      <p class="small muted" style="text-align:center;margin:0">Wähle deine Karte – ${cat.better > 0 ? 'höherer' : 'niedrigerer'} Wert gewinnt</p>
      <div class="hand">${m.my.map((c, i) => `<div class="slot ${used.has(i) ? 'used' : ''}" data-i="${i}">${cardHTML(c.id, { lvl: c.lvl, uid })}
        <div class="val">${statText(c.id, c.lvl, cat)}</div></div>`).join('')}</div>`);
    // Kategorie-Roulette
    if (shownSpin !== m.seed + r) {
      shownSpin = m.seed + r;
      const el = $('#catName'); el.classList.add('spin');
      for (let k = 0; k < 12; k++) { el.textContent = CATEGORIES[k % CATEGORIES.length].name; await sleep(60 + k * 12); if (closed) return; }
      el.textContent = cat.name; el.classList.remove('spin'); vibrate(30);
    }
    $('#overlay').querySelectorAll('.slot[data-i]').forEach(s => s.onclick = () => pick(+s.dataset.i));
  }
  let shownSpin = null;

  function header(m, sc, r) {
    return `<div class="vs" style="margin:4px 44px 0 0"><div class="p"><div class="small muted">${esc(me().name)}</div><b>${sc.me}</b></div>
      <div class="mid">VS</div><div class="p"><div class="small muted">${esc(m.oppName)}</div><b>${sc.opp}</b></div></div>
      <div class="small muted" style="text-align:center">Runde ${Math.min(r + 1, m.size)} von ${m.size}</div>`;
  }

  async function pick(i) {
    const m = latest.m, r = score(m).rounds;
    vibrate(20);
    if (m.mode === 'bot') {
      m.myPicks['r' + r] = i;
      m.oppPicks['r' + r] = botPick(m, r);
      render();
    } else {
      m.myPicks = { ...m.myPicks, ['r' + r]: i };
      render();
      try { await backend.pick(m.id, r, i); } catch (e) { toast('⚠️ Zug konnte nicht gesendet werden'); }
    }
  }

  function botPick(m, r) {
    const cat = roundCategory(m.seed, r), used = new Set(Object.values(m.oppPicks));
    const free = m.opp.map((c, i) => i).filter(i => !used.has(i));
    if (Math.random() < 0.55) return free.sort((a, b) => (statValue(m.opp[b].id, m.opp[b].lvl, cat) - statValue(m.opp[a].id, m.opp[a].lvl, cat)) * cat.better)[0];
    return free[Math.floor(Math.random() * free.length)];
  }

  async function reveal(m, r) {
    animating = true;
    const res = roundResult(m, r);
    const before = score({ ...m, size: r });
    overlay(`${header(m, before, r)}<div class="catbox"><small>Runde ${r + 1}</small><div class="cat">${res.cat.name}</div></div>
      <div class="battle">
        <div class="side slidein-l" id="sa">${cardHTML(res.a.id, { lvl: res.a.lvl, uid, hl: res.cat.key })}<div class="val">${statText(res.a.id, res.a.lvl, res.cat)}</div></div>
        <div class="mid" style="font-family:var(--head);color:var(--acc)">VS</div>
        <div class="side slidein-r" id="sb">${cardHTML(res.b.id, { lvl: res.b.lvl, uid: m.oppUid })}<div class="val">${statText(res.b.id, res.b.lvl, res.cat)}</div></div>
      </div><div class="result" id="res"></div>`, { closable: true });
    await sleep(1100); if (closed) return;
    const w = res.win;
    if (w > 0) { $('#sa').classList.add('win'); $('#sb').classList.add('lose'); $('#res').innerHTML = '<span style="color:var(--ok)">Punkt für dich! 💪</span>'; vibrate([30, 30, 60]); }
    else if (w < 0) { $('#sb').classList.add('win'); $('#sa').classList.add('lose'); $('#res').innerHTML = `<span style="color:var(--bad)">Punkt für ${esc(m.oppName)}</span>`; vibrate(100); }
    else $('#res').textContent = 'Gleichstand!';
    await sleep(1900); if (closed) return;
    shown = r + 1; animating = false;
    render();
  }

  async function finish(m, sc) {
    const won = sc.me > sc.opp, draw = sc.me === sc.opp;
    let xp = won ? 100 : draw ? 40 : 20;
    if (m.mode === 'bot') xp = Math.round(xp / 2);
    let gained = 0;
    if (!m.rewarded) {
      m.rewarded = true; gained = xp; S.xp += xp;
      S.stats.duels = (S.stats.duels || 0) + 1; if (won) S.stats.wins = (S.stats.wins || 0) + 1;
      save(); if (m.mode === 'online') backend.finish(m.id).catch(() => {});
      if (won) setTimeout(() => confetti('#ffb627', 90), 200);
    }
    overlay(`<div class="reveal">
      <div style="font-size:80px;animation:pop .6s both">${won ? '🏆' : draw ? '🤝' : '😤'}</div>
      <h1 style="font-size:34px">${won ? 'Sieg!' : draw ? 'Unentschieden' : 'Niederlage'}</h1>
      <div class="vs" style="width:100%;max-width:300px"><div class="p"><div class="small muted">${esc(me().name)}</div><b>${sc.me}</b></div><div class="mid">:</div>
        <div class="p"><div class="small muted">${esc(m.oppName)}</div><b>${sc.opp}</b></div></div>
      ${gained ? `<div class="xpgain">+${gained} XP</div>` : ''}
      <p class="small muted">${won ? 'Starke Karten! Mehr Fotos = höhere Level = mehr Power.' : 'Tipp: Fotografiere deine Karten öfter, um sie aufzuleveln.'}</p>
      <button class="btn primary" data-close>Weiter</button></div>`);
    updateHeader();
  }

  render();
}

// ───────────────────────── Freunde ─────────────────────────
async function viewFriends(v) {
  if (!backend.online) {
    v.innerHTML = `<h1 style="font-size:26px">Freunde</h1>
      <div class="panel" style="margin-top:14px"><div style="font-size:40px">🔌</div>
      <h3 style="margin:6px 0">Noch offline</h3>
      <p class="muted small">Für Konten, Freunde und Online-Duelle muss das Spiel einmal mit Firebase verbunden werden (kostenlos). Die Anleitung steht in <b>FIREBASE-EINRICHTEN.md</b> im Repository.</p></div>`;
    return;
  }
  v.innerHTML = `<h1 style="font-size:26px">Freunde</h1>
    <div class="panel" style="margin-top:14px">
      <div class="small muted">Dein Spielername – gib ihn deinen Freunden:</div>
      <div style="font-family:var(--head);font-size:24px;margin:4px 0 12px">${esc(me().name)}</div>
      <div class="row"><input class="field" id="fname" placeholder="Name eines Freundes"><button class="btn primary" id="fadd">+</button></div>
    </div>
    <div class="section-title"><h2>Deine Freunde</h2></div>
    <div id="flist"><p class="muted small">Lädt…</p></div>`;
  v.querySelector('#fadd').onclick = async () => {
    const n = v.querySelector('#fname').value.trim();
    if (!n) return;
    if (n.toLowerCase() === me().name.toLowerCase()) return toast('Das bist du selbst 😄');
    const u = await backend.findUser(n).catch(() => null);
    if (!u) return toast('Spieler nicht gefunden');
    if (!S.friends.some(f => f.uid === u.uid)) { S.friends.push({ uid: u.uid, name: u.name }); await save(); }
    toast(`✅ ${esc(u.name)} ist jetzt dein Freund`); show('friends');
  };
  const profiles = await backend.getProfiles(S.friends.map(f => f.uid));
  const fl = v.querySelector('#flist'); if (!fl) return;
  fl.innerHTML = profiles.length ? profiles.map(p => `<div class="duel-item"><div class="avatar">${esc(p.name[0].toUpperCase())}</div>
      <div class="t"><b>${esc(p.name)}</b><div class="small muted">Level ${playerLevel(p.xp || 0)} · ${p.cardCount || 0} Karten · ${p.wins || 0} Siege</div></div>
      <button class="btn primary" data-ch="${p.uid}" data-n="${esc(p.name)}">⚔️</button></div>`).join('')
    : '<p class="muted small">Noch keine Freunde. Füge oben jemanden über seinen Spielernamen hinzu.</p>';
  fl.querySelectorAll('[data-ch]').forEach(b => b.onclick = () =>
    deckBuilder({ min: 10, max: 10, exact: true, title: `Duell gegen ${esc(b.dataset.n)}` }, async deck => {
      await backend.createDuel({ uid: b.dataset.ch, name: b.dataset.n }, deck);
      toast(`⚔️ Herausforderung an ${esc(b.dataset.n)} gesendet!`); show('duel');
    }));
}

// ───────────────────────── Menü ─────────────────────────
function menu() {
  const owned = Object.keys(S.cards).length;
  overlay(`<div style="max-width:420px;margin:30px auto 0;width:100%">
    <div class="row" style="margin-bottom:16px"><div class="avatar" style="width:56px;height:56px;font-size:26px">${esc(me().name[0].toUpperCase())}</div>
      <div><h2>${esc(me().name)}</h2><div class="small muted">${backend.online ? '🟢 Online-Konto' : '📱 Offline-Modus (nur dieses Gerät)'}</div></div></div>
    <div class="stat-tiles" style="margin-bottom:14px">
      <div><b>${playerLevel(S.xp)}</b><span>Level</span></div><div><b>${owned}</b><span>Karten</span></div><div><b>${S.stats.wins || 0}</b><span>Siege</span></div></div>
    <div class="panel small"><b>So funktioniert's</b><ul style="padding-left:18px;margin:8px 0 0;color:var(--mute)">
      <li>Fahrzeug fotografieren → das Spiel erkennt Auto, Motorrad, LKW oder Bus.</li>
      <li>Marke & Modell auswählen → Karte + XP. Seltene Fahrzeuge geben viel mehr XP.</li>
      <li>Gleiches Modell erneut fotografieren → Karte steigt im Level (max. 10) und wird im Duell stärker.</li>
      <li>Dasselbe Modell zählt nur alle 3 Minuten.</li></ul></div>
    <div class="panel small"><b>Als App speichern</b><p class="muted" style="margin:6px 0 0">Safari: Teilen → „Zum Home-Bildschirm“.</p></div>
    <button class="btn block" id="logout">Abmelden</button>
    ${!backend.online ? '<p class="small muted" style="text-align:center">Achtung: Im Offline-Modus bleibt der Spielstand trotz Abmelden auf dem Gerät.</p>' : ''}
  </div>`);
  $('#logout').onclick = async () => { stopCamera(); stopDuelWatch?.(); stopDuelWatch = null; duels = []; await backend.signOut(); closeOverlay(); viewLogin(); };
}

// ───────────────────────── Start ─────────────────────────
document.querySelectorAll('#tabs button').forEach(b => b.onclick = () => show(b.dataset.tab));
$('#menuBtn').onclick = menu;
document.addEventListener('visibilitychange', () => { if (document.hidden && tab === 'hunt') { stopCamera(); } });

(async () => {
  try {
    await loadVehicles();
    const u = await backend.init();
    if (u) start(); else viewLogin();
  } catch (e) {
    console.error(e);
    document.body.innerHTML = `<div class="login"><div class="logo">SPOT<br>JAGD</div><p style="text-align:center">⚠️ Verbindung fehlgeschlagen.<br><span class="small muted">${esc(e.message)}</span></p>
      <button class="btn primary" onclick="location.reload()">Nochmal versuchen</button></div>`;
  }
})();

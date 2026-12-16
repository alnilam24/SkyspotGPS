// Simulierte Spielübersicht (Taktik-Ansicht von oben) mit Kommentar.
// Eigenes Team spielt immer nach LINKS (wie im spielbaren Angriff).
import { clamp, rand, pick } from './util.js';
import { sfx } from './audio.js';

const H = 225, PL = 105, PW = 68;
const MY = 14, SX = (400 - 36) / PL, SY = (H - 2 * MY - 18) / PW;

const OPP_F = [['TW', .5, .03], ['AB', .15, .25], ['AB', .38, .22], ['AB', .62, .22], ['AB', .85, .25], ['MF', .15, .5], ['MF', .38, .47], ['MF', .62, .47], ['MF', .85, .5], ['ST', .38, .75], ['ST', .62, .75]];

export function createOverview(host, o) {
  // Breite passend zum Bildschirm, Spielfeld mittig
  const asp = Math.min(2.4, Math.max(1.4, (host.clientWidth || innerWidth) / Math.max(1, host.clientHeight || innerHeight)));
  const W = Math.round(H * asp / 2) * 2, MX = (W - PL * SX) / 2;
  const toS = (x, y) => [MX + x * SX, MY + y * SY];
  host.innerHTML = `<div class="stage ov">
    <canvas width="${W}" height="${H}" class="pitch"></canvas>
    <div class="ov-top"><span class="ov-t">${o.homeCrest} <b>${o.homeName}</b></span><span class="ov-sc"><i class="ov-min">0'</i> <b class="ov-score">0 - 0</b></span><span class="ov-t"><b>${o.awayName}</b> ${o.awayCrest}</span></div>
    <div class="ov-com"></div>
    <button class="ov-fast" aria-label="Schneller">▶▶</button>
    <div class="hud-big hidden"></div>
    <div class="ov-prompt hidden"></div>
  </div>`;
  const cv = host.querySelector('canvas'), ctx = cv.getContext('2d');
  const $h = s => host.querySelector(s);
  let speed = 1;
  const setFast = on => { speed = on ? 3 : 1; $h('.ov-fast').classList.toggle('yel', on); };
  $h('.ov-fast').onclick = () => { setFast(speed === 1); api.onFast?.(speed > 1); };

  // Spieler: Team 0 (wir) greift nach links an → eigene Tiefe d=0 bei x=PL
  const ps = [];
  o.mySlots.forEach(([pos, sx, d], i) => ps.push({ team: 0, pos, bx: PL - d * PL, by: sx * PW, x: PL - d * PL, y: sx * PW, name: o.myNames[i] || '' }));
  OPP_F.forEach(([pos, sx, d], i) => ps.push({ team: 1, pos, bx: d * PL, by: (1 - sx) * PW, x: d * PL, y: (1 - sx) * PW, name: o.oppNames?.[i] || '' }));
  const ball = { x: PL / 2, y: PW / 2 };
  let path = [], pathRes = null, holder = null, minute = 0, banner = null;

  function setTarget(x, y) { path.push({ x, y }); }
  function draw(dt) {
    // Ball bewegen
    if (path.length) {
      const t = path[0], dx = t.x - ball.x, dy = t.y - ball.y, d = Math.hypot(dx, dy), v = (t.v || 22) * speed * dt;
      if (d <= v) { ball.x = t.x; ball.y = t.y; path.shift(); if (!path.length && pathRes) { const r = pathRes; pathRes = null; r(); } }
      else { ball.x += dx / d * v; ball.y += dy / d * v; }
    }
    // Spieler verschieben mit dem Ball
    const shift = (ball.x - PL / 2) * .55;
    for (const p of ps) {
      let tx = p.bx + shift, ty = p.by + (ball.y - PW / 2) * .25;
      if (p.pos === 'TW') { tx = p.team === 0 ? PL - 2 : 2; ty = PW / 2 + (ball.y - PW / 2) * .15; }
      tx = clamp(tx, 1, PL - 1);
      const k = Math.min(1, dt * 1.6 * speed);
      p.x += (tx - p.x) * k; p.y += (ty - p.y) * k;
    }
    // nächster Spieler „hat“ den Ball
    let best = null, bd = 99;
    for (const p of ps) { const d = Math.hypot(p.x - ball.x, p.y - ball.y); if (d < bd) { bd = d; best = p; } }
    holder = bd < 6 ? best : null;
    if (holder && holder.pos !== 'TW') { holder.x += (ball.x + (holder.team ? -1 : 1) - holder.x) * .2; holder.y += (ball.y - holder.y) * .2; }

    // Zeichnen
    ctx.fillStyle = '#1d4f1d'; ctx.fillRect(0, 0, W, H);
    { const [a0, b0] = toS(-4, -4), [a1, b1] = toS(PL + 4, PW + 4); ctx.fillStyle = '#245f24'; ctx.fillRect(Math.round(a0), Math.round(b0), Math.round(a1 - a0), Math.round(b1 - b0)); }
    for (let i = 0; i < 14; i++) { ctx.fillStyle = i % 2 ? '#2b6e2b' : '#286828'; const [x0] = toS(i * PL / 14, 0); ctx.fillRect(Math.round(x0), MY, Math.ceil(SX * PL / 14), Math.round(PW * SY)); }
    ctx.strokeStyle = '#d8f0d8'; ctx.lineWidth = 1;
    const rect = (x, y, w, h) => { const [a, b] = toS(x, y); ctx.strokeRect(Math.round(a) + .5, Math.round(b) + .5, Math.round(w * SX), Math.round(h * SY)); };
    rect(0, 0, PL, PW); rect(0, 13.84, 16.5, 40.32); rect(PL - 16.5, 13.84, 16.5, 40.32); rect(0, 24.84, 5.5, 18.32); rect(PL - 5.5, 24.84, 5.5, 18.32);
    const [hx, hy0] = toS(PL / 2, 0), [, hy1] = toS(PL / 2, PW);
    ctx.beginPath(); ctx.moveTo(Math.round(hx) + .5, hy0); ctx.lineTo(Math.round(hx) + .5, hy1); ctx.stroke();
    const [cx, cy] = toS(PL / 2, PW / 2); ctx.beginPath(); ctx.ellipse(cx, cy, 9.15 * SX, 9.15 * SY, 0, 0, Math.PI * 2); ctx.stroke();
    ctx.fillStyle = '#fff'; const [g0x, g0y] = toS(-1.2, PW / 2 - 3.66), [g1x, g1y] = toS(PL, PW / 2 - 3.66);
    ctx.fillRect(Math.round(g0x), Math.round(g0y), 4, Math.round(7.32 * SY)); ctx.fillRect(Math.round(g1x), Math.round(g1y), 4, Math.round(7.32 * SY));
    ctx.font = '8px monospace'; ctx.textAlign = 'center';
    for (const p of ps) {
      const [x, y] = toS(p.x, p.y), kit = p.team === 0 ? o.myKit : o.oppKit;
      const col = p.pos === 'TW' ? (p.team === 0 ? '#29c48f' : '#9a9a9a') : kit.shirt;
      const X = Math.round(x), Y = Math.round(y);
      ctx.fillStyle = '#00000055'; ctx.fillRect(X - 3, Y + 3, 8, 2);                       // Schatten
      ctx.fillStyle = '#111'; ctx.fillRect(X - 3, Y - 3, 7, 7); ctx.fillRect(X - 2, Y - 7, 5, 5);   // Kontur
      ctx.fillStyle = col; ctx.fillRect(X - 2, Y - 2, 5, 4);                                // Trikot
      if (p.pos !== 'TW') { ctx.fillStyle = kit.trim; ctx.fillRect(X, Y - 2, 1, 4); }
      ctx.fillStyle = kit.shorts || '#fff'; ctx.fillRect(X - 2, Y + 2, 5, 1);
      ctx.fillStyle = '#e8b896'; ctx.fillRect(X - 1, Y - 6, 3, 3);                         // Kopf
      if (p === holder) { ctx.fillStyle = '#ffd23f'; ctx.fillRect(X - 1, Y - 10, 3, 1); ctx.fillRect(X, Y - 9, 1, 1); }
      if (p === holder && p.name) { ctx.fillStyle = '#000a'; const w = p.name.length * 5 + 4; ctx.fillRect(Math.round(x - w / 2), Math.round(y) - 13, w, 9); ctx.fillStyle = '#fff'; ctx.fillText(p.name, Math.round(x), Math.round(y) - 6); }
    }
    const [bx, by] = toS(ball.x, ball.y);
    ctx.fillStyle = '#000'; ctx.fillRect(Math.round(bx) - 2, Math.round(by) - 2, 4, 4); ctx.fillStyle = '#fff'; ctx.fillRect(Math.round(bx) - 1, Math.round(by) - 1, 2, 2);
  }
  let last = performance.now(), raf, alive = true;
  const loop = now => { const dt = Math.min(.05, (now - last) / 1000); last = now; draw(dt); if (alive) raf = requestAnimationFrame(loop); };
  raf = requestAnimationFrame(loop);

  const wait = ms => new Promise(r => setTimeout(r, ms / speed));
  const say = (txt, cls = '') => { const c = $h('.ov-com'); c.innerHTML = `<span class="${cls}">${txt}</span>`; };
  const move = pts => new Promise(r => { path = pts.map(([x, y, v]) => ({ x: clamp(x, 0, PL), y: clamp(y, 0, PW), v })); pathRes = r; });
  const nameOf = (team, pos) => { const c = ps.filter(p => p.team === team && (!pos || pos.includes(p.pos))); return pick(c).name; };

  const api = {
    get speed() { return speed; },
    setFast,
    setScore(h, a) { $h('.ov-score').textContent = `${h} - ${a}`; },
    setMinute(m) { minute = m; $h('.ov-min').textContent = `${m}'`; },
    say,
    async big(txt, cls = '', ms = 1600) { const b = $h('.hud-big'); b.textContent = txt; b.className = 'hud-big ' + cls; await wait(ms); b.className = 'hud-big hidden'; },
    // Zeit vergehen lassen mit Ballzirkulation im Mittelfeld
    async passTime(from, to) {
      const lines = ['Ballbesitz im Mittelfeld.', 'Beide Teams tasten sich ab.', 'Das Spiel läuft hin und her.', 'Es wird über die Flügel versucht.', 'Ruhige Phase.', 'Viele Fehlpässe gerade.', 'Die Zuschauer werden ungeduldig.'];
      say(pick(lines));
      for (let m = from; m < to; m++) {
        api.setMinute(m + 1);
        if (!path.length) setTarget(rand(30, 75), rand(8, 60));
        await wait(110);
      }
    },
    // Eigener Aufbau bis vor den Strafraum, danach übernimmt der Spieler
    async buildUp() {
      const n = nameOf(0, ['AB', 'MF']);
      say(pick([`${n} spielt von hinten heraus.`, `${n} treibt den Ball nach vorne.`, `Ballgewinn durch ${n}!`, `${n} findet die Lücke.`]));
      await move([[rand(55, 70), rand(12, 56), 18], [rand(42, 52), rand(10, 58), 20]]);
      say(`${nameOf(0, ['MF', 'ST'])} übernimmt – ANGRIFF!`, 'g');
    },
    // Gegnerischer Angriff (simuliert)
    async oppAttack(outcome) {
      const n = nameOf(1, ['MF', 'ST']);
      say(pick([`${n} kontert!`, `${n} kommt über links.`, `${n} mit Tempo über rechts.`, `Ballverlust – ${n} ist durch!`]), 'b');
      await move([[rand(60, 72), rand(10, 58), 20], [rand(80, 90), rand(14, 54), 22]]);
      const s = nameOf(1, ['ST']);
      say(`${s} zieht ab...`, 'b');
      if (outcome === 'goal') { await move([[PL - .5, PW / 2 + rand(-3, 3), 40]]); sfx('oppgoal'); say(`TOR für ${o.oppName}. ${s} trifft.`, 'b'); await api.big('GEGENTOR', 'bad'); }
      else {
        const saved = Math.random() < .55;
        if (saved) { await move([[PL - 2.5, PW / 2 + rand(-2, 2), 35]]); sfx('save'); say(pick(['Gehalten! Starke Parade.', 'Der Keeper ist da!', 'Sicher gefangen.'])); await api.big('GEHALTEN', '', 1100); }
        else { await move([[PL + .5, PW / 2 + rand(5, 12) * (Math.random() < .5 ? -1 : 1), 35]]); sfx('miss'); say(pick(['Vorbei! Abstoß.', 'Drüber – Abstoß.', 'Knapp daneben.'])); await api.big('ABSTOSS', '', 1000); }
        await move([[PL - 10, PW / 2, 30], [rand(55, 70), rand(20, 48), 22]]);
        return saved ? 'saved' : 'miss';
      }
      return 'goal';
    },
    async ownAutoResult(goal, scorerName) {
      if (goal) { await move([[.2, PW / 2 + rand(-3, 3), 40]]); sfx('goal'); say(`TOR! ${scorerName} trifft!`, 'g'); await api.big('TOR!', 'goal', 1800); }
      else { await move([[rand(-.5, 2), PW / 2 + rand(-9, 9), 35]]); sfx('miss'); say(pick(['Der Torwart pariert.', 'Knapp vorbei!', 'Geblockt!'])); await api.big('VERGEBEN', '', 1000); }
      await move([[PL / 2, PW / 2, 30]]);
    },
    resetBall() { path = []; ball.x = PL / 2; ball.y = PW / 2; },
    prompt(html) { const p = $h('.ov-prompt'); p.innerHTML = html; p.classList.remove('hidden'); return p; },
    hidePrompt() { const p = $h('.ov-prompt'); p.classList.add('hidden'); p.innerHTML = ''; },
    destroy() { alive = false; cancelAnimationFrame(raf); },
  };
  return api;
}

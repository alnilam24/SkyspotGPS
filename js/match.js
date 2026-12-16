// Spielbarer Angriff im Querformat: Schrägperspektive, 3D-Ballphysik, Wisch-Steuerung.
//
// Steuerung
//  • Kurz wischen ............ Spieler läuft in diese Richtung (läuft automatisch weiter)
//  • Tippen .................. anhalten
//  • Lang wischen in Laufrichtung: Ball vorlegen; erneut wischen = Sprint zum Ball (Pfeil über dem Kopf)
//  • Ziehen & halten ......... Zeitlupe + Zielen wie eine Schleuder: nach HINTEN ziehen, der Ball geht nach VORNE.
//                               Kurz = sanft, weiter ziehen = fester (Reichweite ist begrenzt)
//      ↳ zweiter Finger tippen  Umschalten Flach ↔ Hoch
//  • Gelber Kreis ............ dort kommt der Ball auf Kopfhöhe herunter. Landet er bei einem Mitspieler:
//      Zeitlupe → Tippen bestimmt das Kopfballziel
//  • Doppeltippen ............ „!“ – EIN Mitspieler sprintet auf den Ball: Volley oder Kopfball
//  • Gegner am Ball .......... zu ihm wischen = Grätsche, nah dran tippen = Zweikampf
import { clamp, rand, gauss } from './util.js';
import { kitsForMatch } from './kits.js';
import { sfx } from './audio.js';
import { S, K as SHEAR, Q as DEPTH, ZS, buildStadium, WOX, WOY } from './stadium.js';
import { makeLook, getSprite, OX as SOX, OY as SOY } from './sprites.js';

const PL = 105, PW = 68, GW = 7.32, GH = 2.44;
const G0 = PW / 2 - GW / 2, G1 = PW / 2 + GW / 2;
const HALF = PL / 2;
const GRAV = 9.81;
const OPP_SLOTS = [['TW', .5, .02], ['AB', .12, .2], ['AB', .37, .17], ['AB', .63, .17], ['AB', .88, .2], ['MF', .12, .45], ['MF', .37, .42], ['MF', .63, .42], ['MF', .88, .45], ['ST', .38, .68], ['ST', .62, .68]];

const len = (x, y) => Math.hypot(x, y);
const norm = (x, y) => { const l = Math.hypot(x, y) || 1; return [x / l, y / l]; };
const dist2 = (a, b) => Math.hypot(a.x - b.x, a.y - b.y);

// Tempo: Spieler bewegen sich in m/s, die ganze Szene läuft etwas ruhiger als Echtzeit
const PACE = .86;

export function playAttack(host, o) {
  return new Promise(resolve => {
    // logische Auflösung: feste Höhe, Breite passend zum Bildschirm (kein schwarzer Rand)
    const H = 236, asp = clamp((host.clientWidth || innerWidth) / Math.max(1, host.clientHeight || innerHeight), 1.4, 2.4);
    const W = Math.round(H * asp / 2) * 2;
    host.innerHTML = `<div class="stage">
      <canvas width="${W}" height="${H}" class="pitch"></canvas>
      <div class="hud-tl"><span class="hud-min">${o.minute}'</span><span class="hud-score">${o.scoreText}</span><i class="hud-time"></i></div>
      <button class="hud-pause" aria-label="Pause">II</button>
      <div class="hud-pausemenu hidden"><div class="box"><h3>Pause</h3><div class="col">
        <button class="btn big block" data-pm="go">▶ Weiter</button>
        <button class="btn big blue block" data-pm="help">❓ Steuerung</button>
        <button class="btn big dark block" data-pm="end">Angriff beenden</button></div></div></div>
      <div class="hud-bl"><div class="hud-name">–</div><div class="hud-cond"><i></i></div></div>
      <canvas class="hud-map" width="105" height="68"></canvas>
      <div class="hud-mode hidden"></div>
      <div class="hud-hint"></div>
      <div class="hud-big hidden"></div>
    </div>`;
    const cv = host.querySelector('canvas.pitch'), ctx = cv.getContext('2d');
    const pause = () => { if (over || paused) return; paused = true; aim = null; pts.clear(); host.querySelector('.hud-pausemenu').classList.remove('hidden'); };
    host.querySelector('.hud-pause').onclick = () => { pause(); sfx('click'); };
    // App im Hintergrund (Anruf, App-Wechsel): automatisch pausieren
    const onHide = () => { if (document.hidden) pause(); };
    document.addEventListener('visibilitychange', onHide);
    host.querySelectorAll('[data-pm]').forEach(b => b.onclick = () => {
      const k = b.dataset.pm; sfx('click');
      if (k === 'help') { o.onHelp?.(); return; }
      host.querySelector('.hud-pausemenu').classList.add('hidden'); paused = false;
      if (k === 'end') end('time');
    });
    const mapCv = host.querySelector('.hud-map'), mctx = mapCv.getContext('2d');
    const $h = s => host.querySelector(s);
    const [myKit, oppKit] = o.home ? kitsForMatch(o.kit, o.oppKit) : kitsForMatch(o.oppKit, o.kit).reverse();

    // ───── Aufbau
    const ents = [];
    const ballX = rand(38, 50), ballY = rand(10, 58);
    const shift = ballX - HALF;
        for (const { p, slot } of o.players) {
      if (!p) continue;
      const [pos, sx, d] = slot;
      const x = pos === 'TW' ? PL - 3 : clamp(PL - d * PL + shift, 6, PL - 4);
      const y = sx * PW;
      ents.push(mkEnt(0, pos, x, y, p, myKit));
    }
    for (const [pos, sx, d] of OPP_SLOTS) {
      const r = () => clamp(o.opp.str + gauss() * 5, 25, 95);
      const q = { spd: r(), tck: r(), tec: r(), drb: r(), agi: r(), ref: r(), han: r(), name: '', face: Math.floor(Math.random() * 99999), age: 26 };
      const e = mkEnt(1, pos, 0, 0, q, oppKit); e.sx = sx; e.d = d;
      ents.push(e);
    }
    function mkEnt(team, pos, x, y, p, kit) {
      return { team, pos, x, y, vx: 0, vy: 0, tx: x, ty: y, p, kit, hx: x, hy: y, spd: (pos === 'TW' ? 3.1 : 3.5) + p.spd / 38 + (p.trait === 'speed' ? .45 : 0),
        frame: Math.random() * 8, face: team === 0 ? -1 : 1, state: 'run', st: 0, z: 0, retarget: rand(0, 1.5), tried: 0, kickT: 0, ph: Math.random() * 2,
        look: makeLook(p, kit, pos === 'TW', team === 0 ? '#2fc49a' : '#f0a020') };
    }
    const mine = ents.filter(e => e.team === 0), theirs = ents.filter(e => e.team === 1);
    const oppGK = theirs.find(e => e.pos === 'TW');
    theirs.forEach(e => { blockPos(e, ballX, ballY); e.x = e.tx; e.y = e.ty; });
    let carrier = mine.filter(e => e.pos === 'MF' || e.pos === 'ST').sort((a, b) => len(a.x - ballX, a.y - ballY) - len(b.x - ballX, b.y - ballY))[0];
    carrier.x = ballX; carrier.y = ballY;
    const ball = { x: ballX - .5, y: ballY, z: 0, vx: 0, vy: 0, vz: 0, owner: carrier, last: carrier, prev: null, noCtl: 0, ignore: null, shot: false, gkDone: false };
    let oppCarrier = null;
    let ctl = carrier;               // gesteuerter Spieler
    ctl.runDir = norm(-1, (PW / 2 - ctl.y) / 60);
    let chasing = false, sprint = false, knockDir = null, alertRunner = null;
    let aim = null, flatMode = false, header = null, ring = null, alertT = 0;
    let overHow = null, over = false, overT = 0, gameT = 0, maxT = 38, ts = 1, paused = false, overHalfT = 0, flash = 0, shake = 0;
    const stats = { passes: 0, shots: 0, tackles: 0, tacklers: [] };
    const cam = { x: ballX - 8, y: ballY };
    sfx('whistle');

    // ───── Projektion
    let camOX = 0, camOY = 0;
    const P = (x, y, z = 0) => [W / 2 + x * S - y * S * SHEAR - camOX, H / 2 + y * S * DEPTH - z * S * ZS - camOY];
    const unP = (sx, sy) => { const y = (sy - H / 2 + camOY) / (S * DEPTH); return [(sx - W / 2 + camOX + y * S * SHEAR) / S, y]; };

    // ───── Eingabe
    const pts = new Map();
    let lastTap = 0;
    const toL = ev => { const r = cv.getBoundingClientRect(); return [(ev.clientX - r.left) / r.width * W, (ev.clientY - r.top) / r.height * H]; };
    cv.addEventListener('pointerdown', ev => {
      ev.preventDefault();
      if (over || paused) return;
      const [x, y] = toL(ev);
      if (header && !header.target) { header.target = unP(x, y); sfx('click'); return; }
      if (aim) { flatMode = !flatMode; modeAuto = false; sfx('click'); showMode(); return; }      // zweiter Finger: Modus umschalten
      pts.set(ev.pointerId, { x0: x, y0: y, x, y, t0: performance.now() });
      try { cv.setPointerCapture(ev.pointerId); } catch {}
    });
    cv.addEventListener('pointermove', ev => {
      const g = pts.get(ev.pointerId); if (!g) return;
      [g.x, g.y] = toL(ev);
      if (aim && aim.id === ev.pointerId) { aim.x = g.x; aim.y = g.y; return; }
      const held = performance.now() - g.t0, moved = len(g.x - g.x0, g.y - g.y0);
      if (!aim && held > 170 && moved > 5 && canKick()) startAim(ev.pointerId, g);
    });
    const up = ev => {
      const g = pts.get(ev.pointerId); if (!g) return;
      pts.delete(ev.pointerId);
      if (over) return;
      if (aim && aim.id === ev.pointerId) { releaseAim(); return; }
      const dx = g.x - g.x0, dy = g.y - g.y0, l = len(dx, dy), dt = performance.now() - g.t0;
      if (l < 7 && dt < 300) {                       // Tippen
        if (oppCarrier && ctl && ctl.state === 'run' && dist2(ctl, oppCarrier) < 2.2) { standTackle(ctl, oppCarrier); return; }
        const now = performance.now();
        if (now - lastTap < 320) { startAlert(); lastTap = 0; if (ctl) ctl.runDir = ctl._prevDir || ctl.runDir; return; }
        lastTap = now;
        if (ctl) { ctl._prevDir = ctl.runDir; ctl.runDir = null; ctl.userT = 1.2; }
        sprint = false;
        return;
      }
      // Wischen
      const [wx, wy] = screenDirToWorld(dx, dy);
      if (!ctl) return;
      // Gegner hat den Ball: Wischen in seine Richtung = Grätsche
      if (oppCarrier && ctl.state === 'run' && ctl.pos !== 'TW') {
        const dd = dist2(ctl, oppCarrier), [tx2, ty2] = norm(oppCarrier.x - ctl.x, oppCarrier.y - ctl.y);
        if (dd < 5.5 && (wx * tx2 + wy * ty2 > .35 || dd < 1.6)) { slide(ctl, [wx, wy]); return; }
      }
      if (chasing && ctl === ball.last) { sprint = true; ctl.runDir = norm(ball.x - ctl.x, ball.y - ctl.y); sfx('click'); return; }
      const cur = ctl.runDir;
      const same = cur && (cur[0] * wx + cur[1] * wy) > .85;
      if (ctl === carrier && same && l > 55) knockOn(wx, wy);
      else { ctl.runDir = [wx, wy]; ctl.userT = 1.6; }
      tut('swiped');
    };
    cv.addEventListener('pointerup', up); cv.addEventListener('pointercancel', up);

    function screenDirToWorld(dx, dy) {
      const wy = dy / (S * DEPTH), wx = (dx + wy * S * SHEAR) / S;
      return norm(wx, wy);
    }
    const canKick = () => ctl && (ctl === carrier || (ball.owner === null && dist2(ctl, ball) < 1.3 && ball.z < 1));
    let modeAuto = true;
    function startAim(id, g) { aim = { id, x0: g.x0, y0: g.y0, x: g.x, y: g.y }; modeAuto = true; autoMode(); showMode(); tut('aiming'); }
    // Automatisch: aufs Tor und kurze Pässe flach, lange Bälle hoch – zweiter Finger übersteuert
    function autoMode() {
      if (!aim || !modeAuto) return;
      const { ux, t } = aimParams();
      const f = (ctl && ctl.x < 34 && ux < -.3) || t < .55;
      if (f !== flatMode) { flatMode = f; showMode(); }
    }
    function showMode() { if (!header) $h('.hud-mode').classList.add('hidden'); }
    const aimLen = () => aim ? len(aim.x0 - aim.x, aim.y0 - aim.y) : 0;
    const CANCEL = 10;
    // Wo kommt der Ball an? Hoch: erster Aufsetzer · Flach: wo er langsam genug zum Annehmen ist
    function reachOf(ux, uy, t, p) {
      const v = kickVel(ux, uy, t, flatMode, p), q = { x: ball.x, y: ball.y, z: .11, vx: v.vx, vy: v.vy, vz: v.vz };
      for (let i = 0; i < 400; i++) { stepBall(q, 1 / 60); if (flatMode ? len(q.vx, q.vy) < 9 : (i > 3 && q.z <= 0)) break; }
      return len(q.x - ball.x, q.y - ball.y);
    }
    // Passhilfe: Mitspieler grob in Schussrichtung finden
    function passTarget(ux, uy, t) {
      if (!ctl) return null;
      const v = kickVel(ux, uy, t, flatMode, ctl.p);
      const q = { x: ball.x, y: ball.y, z: .11, vx: v.vx, vy: v.vy, vz: v.vz };
      let reach = 0; for (let i = 0; i < 400 && len(q.vx, q.vy) > 2.2; i++) stepBall(q, 1 / 60);
      reach = len(q.x - ball.x, q.y - ball.y);
      let best = null, bs = 1e9;
      for (const e of mine) {
        if (e === ctl || e.pos === 'TW' || e.state !== 'run') continue;
        const dx = e.x - ball.x, dy = e.y - ball.y, d = len(dx, dy);
        if (d < 4 || d > reach * 1.35 + 4) continue;
        const ang = Math.acos(clamp((dx * ux + dy * uy) / d, -1, 1));
        if (ang > .26) continue;
        const sc = ang * 30 + Math.abs(d - reach) * .15;
        if (sc < bs) { bs = sc; best = e; }
      }
      return best;
    }
    function aimParams() {
      // Schleuder: Ziehrichtung umgekehrt = Schussrichtung
      const dx = aim.x0 - aim.x, dy = aim.y0 - aim.y, l = len(dx, dy);
      const [ux, uy] = screenDirToWorld(dx, dy);
      const t = clamp(l / 95, .08, 1);
      return { ux, uy, t };
    }
    function kickVel(ux, uy, t, flat, p) {
      let ang, v;
      if (flat) { ang = .03 + t * .035; v = 7 + t * (13 + p.tec / 14); }
      else { ang = (8 + Math.pow(t, 1.1) * 40) * Math.PI / 180; v = 7.5 + t * (10 + p.tec / 30); }
      return { vx: ux * v * Math.cos(ang), vy: uy * v * Math.cos(ang), vz: v * Math.sin(ang), v };
    }
    function releaseAim() {
      autoMode();
      let { ux, uy, t } = aimParams();
      const cancelled = aimLen() < CANCEL;
      aim = null; showMode();
      if (cancelled) { flashHint('Abgebrochen'); return; }
      if (!canKick()) return;
      const kicker = ctl;
      const toGoal = kicker.x < 36 && ux < -.2;
      if (!toGoal) {                                   // Passhilfe: auf den Laufweg des Mitspielers
        const r = passTarget(ux, uy, t);
        if (r) {
          const d = dist2(r, ball), lead = d / (12 + t * 8); [ux, uy] = norm(r.x + r.vx * lead - ball.x, r.y + r.vy * lead - ball.y);
          // zu fest gespielt? Kraft so weit senken, dass der Ball beim Mitspieler ankommt (nie erhöhen)
          const want = len(r.x + r.vx * lead - ball.x, r.y + r.vy * lead - ball.y) * (flatMode ? 1.15 : 1);
          if (reachOf(ux, uy, t, kicker.p) > want * 1.25) { let lo = .08, hi = t; for (let i = 0; i < 12; i++) { const m = (lo + hi) / 2; if (reachOf(ux, uy, m, kicker.p) > want) hi = m; else lo = m; } t = Math.max(lo, .08); }
        }
      }
      tut('kicked');
      const rating = kicker.p.tec, trait = toGoal ? kicker.p.trait === 'sniper' : kicker.p.trait === 'maestro';
      let err = gauss() * (1 - rating / 105) * .15 * (.5 + t) * (trait ? .55 : 1) * (kicker.cond != null ? 1 : 1);
      const c = Math.cos(err), s = Math.sin(err);
      const [ex, ey] = [ux * c - uy * s, ux * s + uy * c];
      kick(kicker, kickVel(ex, ey, t, flatMode, kicker.p), toGoal);
      kicker.runDir = null;
    }
    function kick(k, v, isShot) {
      ball.vx = v.vx; ball.vy = v.vy; ball.vz = v.vz; ball.z = Math.max(ball.z, .11);
      ball.owner = null; ball.prev = ball.last?.team === 0 ? ball.last : null; ball.last = k; ball.noCtl = .28; ball.ignore = k; ball.shot = isShot; ball.gkDone = false;
      carrier = null; chasing = false; sprint = false; k.kickT = .3;
      ents.forEach(e => e.tried = 0);
      if (isShot) stats.shots++; else stats.passes++;
      sfx(isShot || v.v > 22 ? 'shot' : 'kick');
      ring = predictRing();
      header = null;
    }
    function knockOn(wx, wy) {
      const k = carrier;
      ball.vx = wx * (8.5 + k.p.spd / 30); ball.vy = wy * (8.5 + k.p.spd / 30); ball.vz = 1;
      ball.owner = null; ball.last = k; ball.noCtl = .22; ball.ignore = k; ball.shot = false;
      carrier = null; chasing = true; knockDir = [wx, wy]; k.runDir = [wx, wy];
      sfx('kick');
    }

    // Testzugang (nur lesend): Zustand und Projektion für automatische Tests
    host._dbg = () => ({ W, H, over, overHow, carrier: carrier && { x: carrier.x, y: carrier.y }, ctl: ctl && { x: ctl.x, y: ctl.y }, opp: !!oppCarrier, ball: { x: ball.x, y: ball.y, z: ball.z }, mates: mine.filter(e => e.pos !== 'TW' && e !== ctl).map(e => ({ x: e.x, y: e.y })), ring, last: ball.last && { x: ball.last.x, team: ball.last.team }, vz: ball.vz, flat: flatMode, scr: (x, y) => P(x, y), rect: cv.getBoundingClientRect() });
        // ───── Hinweise / Tutorial (o.tutorial: 0 = erstes Mal, 1 = kurz, 2 = aus)
    const tutLvl = o.tutorial ?? 2;
    let tutStep = tutLvl < 2 ? 'start' : 'done', hintT = 0, tackleHinted = tutLvl >= 2;
    function setHint(html, secs = 0) { const h = $h('.hud-hint'); h.innerHTML = html; hintT = secs; }
    function flashHint(txt) { setHint(txt, 1.2); }
    function tut(ev) {
      if (tutStep === 'done') return;
      if (tutStep === 'start' && ev === 'swiped') { tutStep = 'aim'; setHint('Super! Jetzt <b style="color:var(--yel)">Finger halten</b> und <b style="color:var(--yel)">nach hinten ziehen</b><br>– wie eine Schleuder. Loslassen = Pass / Schuss.'); }
      else if ((tutStep === 'aim' || tutStep === 'start') && ev === 'aiming') { tutStep = 'release'; setHint('Weiter ziehen = fester · Zurück zum Startpunkt = abbrechen<br>Zweiter Finger tippen = HOCH / FLACH wechseln'); }
      else if (ev === 'kicked') { tutStep = 'done'; setHint(tutLvl === 0 ? 'Doppeltipp = „!“ – ein Mitspieler sprintet auf den Ball' : '', 2.5); }
    }
    if (tutStep === 'start') setHint(tutLvl === 0 ? '<b style="color:var(--yel)">Wische</b>, um zu laufen · <b style="color:var(--yel)">Tippen</b> = stehen bleiben' : 'Wischen = laufen · Halten & nach hinten ziehen = schießen', tutLvl === 0 ? 0 : 3.5);

    // Flugbahn vorausberechnen (gleiche Physik)
    function simulate(b, steps = 240, dt = 1 / 60, cb) {
      const q = { ...b };
      for (let i = 0; i < steps; i++) { stepBall(q, dt); if (cb && cb(q, i)) break; }
      return q;
    }
    function predictRing() {
      let apex = 0, hit = null;
      simulate(ball, 300, 1 / 60, q => { apex = Math.max(apex, q.z); if (apex > 2.3 && q.vz < 0 && q.z <= 1.9) { hit = [q.x, q.y]; return true; } if (q.x < -1 || q.x > PL + 1 || q.y < -1 || q.y > PW + 1) return true; });
      return hit;
    }

    // ───── Ballphysik
    function stepBall(b, dt) {
      if (b.z > 0 || b.vz > 0) {
        b.vz -= GRAV * dt;
        const drag = 1 - .12 * dt; b.vx *= drag; b.vy *= drag;
        b.z += b.vz * dt;
        if (b.z <= 0) {
          b.z = 0;
          if (b.vz < -1.6) { b.vz = -b.vz * .48; b.vx *= .82; b.vy *= .82; }
          else b.vz = 0;
        }
      } else {
        const sp = len(b.vx, b.vy), ns = Math.max(0, sp - (3.2 + .16 * sp) * dt);
        if (sp > 0) { b.vx *= ns / sp; b.vy *= ns / sp; }
      }
      b.x += b.vx * dt; b.y += b.vy * dt;
    }

    // ───── KI-Positionen
    function blockPos(e, bx, by) {
      if (e.pos === 'TW') { e.tx = 1.2 + clamp((bx - 10) / 25, 0, 1) * 2; e.ty = clamp(PW / 2 + (by - PW / 2) * .22, G0 + .4, G1 - .4); return; }
      const back = clamp(bx * .42 + 3, 7, 32), mid = clamp(bx * .72 + 3, 15, 52), fwd = mid + 13;
      e.tx = e.pos === 'AB' ? back : e.pos === 'MF' ? mid : fwd;
      e.ty = clamp(PW / 2 + (e.sx * PW - PW / 2) * .78 + (by - PW / 2) * .32, 2, PW - 2);
    }

    // ───── Ende
    function end(how) {
      if (over) return;
      over = true; overHow = how; aim = null; header = null; ring = null; showMode();
      const txt = { goal: 'TOR!', saved: 'GEHALTEN', goalkick: 'ABSTOSS', out: 'AUS', lost: 'BALLVERLUST', cleared: 'GEKLÄRT', time: 'ANGRIFF VORBEI' }[how];
      const big = $h('.hud-big'); big.textContent = txt; big.classList.remove('hidden'); big.classList.toggle('goal', how === 'goal');
      if (how === 'goal') { flash = 2; shake = .5; sfx('goal'); if (o.scoreTextGoal) $h('.hud-score').textContent = o.scoreTextGoal; } else sfx('miss');
      const scorer = how === 'goal' && ball.last?.team === 0 ? ball.last.p.id : null;
      const assist = how === 'goal' && ball.prev && ball.prev !== ball.last ? ball.prev.p.id : null;
      let done = false;
      const finish = () => { if (done) return; done = true; cancelAnimationFrame(raf); document.removeEventListener('visibilitychange', onHide); cv.removeEventListener('pointerdown', skip); resolve({ goal: how === 'goal', how, scorer, assist, stats }); };
      const t0 = performance.now(), skip = () => { if (performance.now() - t0 > 600) finish(); };
      cv.addEventListener('pointerdown', skip);
      setHint('<span style="opacity:.8">Tippen = weiter</span>');
      if (how === 'goal' && hist.length > 30) {
        // Wiederholung: die letzten ~2,5 s in halber Geschwindigkeit
        setTimeout(() => { if (done) return; big.classList.add('hidden'); replay = { i: Math.max(0, hist.length - 150), sub: 0, end: finish }; const m = $h('.hud-mode'); m.textContent = '● WIEDERHOLUNG'; m.classList.remove('hidden', 'flat'); m.classList.add('replay'); }, 1500);
        setTimeout(finish, 1500 + 150 * 2 * 17 + 2000);
      } else setTimeout(finish, how === 'goal' ? 2800 : 1700);
    }

    // ───── Update
    function update(dt) {
      gameT += dt;
      if (gameT > maxT) return end('time');
      if (hintT > 0) { hintT -= dt / Math.max(ts, .2); if (hintT <= 0) setHint(''); }
      if (oppCarrier && !tackleHinted) { tackleHinted = true; setHint('Gegner hat den Ball! <b style="color:var(--yel)">Zu ihm wischen</b> = Grätsche', 3); }
      if (alertT > 0) alertT -= dt;
      ball.noCtl -= dt;
      const bx = ball.x, by = ball.y;

      // Gesteuerter Spieler: Ballführer oder Nächster zum Ball
      if (carrier) ctl = carrier;
      else if (!header && !(chasing && ball.last?.team === 0)) {
        const cand = mine.filter(e => e.pos !== 'TW' && e.state === 'run' && (e !== ball.ignore || ball.noCtl <= 0));
        const target = ring && ball.owner === null ? { x: ring[0], y: ring[1] } : ball;
        const best = cand.sort((a, b) => dist2(a, target) - dist2(b, target))[0];
        if (best && best !== ctl && (!ctl || dist2(best, target) + 1.5 < dist2(ctl, target) || ctl.state !== 'run')) { ctl = best; ctl.runDir = null; ctl.userT = 0; }
      }

      // Kopfball-Situation erkennen
      if (!header && ring && ball.owner === null && ball.vz < 0 && ball.z > 1.4) {
        const recv = mine.filter(e => e.pos !== 'TW' && e !== ball.ignore).sort((a, b) => len(a.x - ring[0], a.y - ring[1]) - len(b.x - ring[0], b.y - ring[1]))[0];
        const tRem = (ball.z - 1.9) / Math.max(1, -ball.vz);
        if (recv && recv.x < 30 && len(recv.x - ring[0], recv.y - ring[1]) < 3.2 && tRem < .55) {   // Kopfball nur im Angriffsdrittel, sonst Brust-/Ballannahme
          header = { who: recv, target: null }; ctl = recv; showHeaderHint(true); }
      }

      const presserO = theirs.filter(e => e.pos !== 'TW' && e.state === 'run').sort((a, b) => len(a.x - bx, a.y - by) - len(b.x - bx, b.y - by));
      const p1 = presserO[0], p2 = presserO[1];

      for (const e of ents) {
        e.frame += dt * len(e.vx, e.vy) * 2.3; if (e.kickT > 0) e.kickT -= dt;
        if (e.state !== 'run') {
          e.st -= dt;
          if (e.state === 'slide') { e.x += e.vx * dt; e.y += e.vy * dt; const f = Math.exp(-3.2 * dt); e.vx *= f; e.vy *= f; if (e.team === 0) slideHit(e); }
          if (e.state === 'jump') e.z = Math.max(0, Math.sin((.45 - e.st) / .45 * Math.PI) * .5);
          if (e.state === 'dive') { e.x += e.vx * dt; e.y += e.vy * dt; }
          if (e.st <= 0) { e.state = e.state === 'slide' || e.state === 'dive' ? 'down' : 'run'; e.st = e.state === 'down' ? .8 : 0; e.z = 0; }
          continue;
        }
        let tx = e.tx, ty = e.ty, sp = e.spd * .8;
        if (e.team === 0) {
          if (e === ctl) {
            e.userT = (e.userT || 0) - dt;
            if (e === carrier) {
              if (e.runDir) { tx = e.x + e.runDir[0] * 5; ty = e.y + e.runDir[1] * 5; sp = 3.1 + e.p.spd / 45 + e.p.drb / 85; }
              else { tx = e.x; ty = e.y; }
            } else if (header) { tx = ring ? ring[0] : bx; ty = ring ? ring[1] : by; sp = e.spd; }
            else if (chasing && e === ball.last) { const d = norm(bx - e.x, by - e.y); tx = e.x + d[0] * 5; ty = e.y + d[1] * 5; sp = e.spd * (sprint ? 1.32 : .95); }
            else if (e.runDir && e.userT > 0) { tx = e.x + e.runDir[0] * 5; ty = e.y + e.runDir[1] * 5; sp = e.spd; }
            else if (e.runDir === null && e.userT > 0) { tx = e.x; ty = e.y; }
            else { const t = ring && ball.owner === null ? ring : [bx, by]; tx = t[0]; ty = t[1]; sp = e.spd * .95; }
          } else if (alertT > 0 && e === alertRunner) {
            if (carrier) { tx = clamp(Math.min(carrier.x - 10, e.x - 4), 6, PL); ty = PW / 2 + (e.y - PW / 2) * .5; }
            else { const t = ring && ball.owner === null ? ring : [bx, by]; tx = t[0]; ty = t[1]; }
            sp = e.spd * 1.12;
          }
          else {
            e.retarget -= dt;
            if (e.retarget <= 0) {
              e.retarget = rand(1.3, 2.6);
              if (e.pos === 'ST') { e.tx = clamp(Math.min(bx - rand(6, 16), 30), 5, PL); e.ty = clamp(e.hy * .6 + PW / 2 * .4 + rand(-7, 7), 4, PW - 4); }
              else if (e.pos === 'MF') { e.tx = clamp(bx + rand(-8, 6), 10, PL - 6); e.ty = clamp(e.hy + rand(-6, 6) + (by - e.hy) * .25, 3, PW - 3); }
              else if (e.pos === 'AB') { e.tx = clamp(bx + rand(14, 24), HALF - 6, PL - 6); e.ty = clamp(e.hy, 4, PW - 4); }
              else { e.tx = PL - 2; e.ty = PW / 2; }
            }
            tx = e.tx; ty = e.ty;
            if (ring && ball.owner === null && e.pos !== 'TW' && e === nearestMine(ring)) { tx = ring[0]; ty = ring[1]; sp = e.spd; }
          }
        } else {
          if (e.pos === 'TW') gkThink(e, dt);
          else {
            blockPos(e, bx, by);
            if (oppCarrier === e) { tx = e.x + 6; ty = e.y + (PW / 2 - e.y) * .1; sp = e.spd * .85; }
            else if (e === p1 || (e === p2 && dist2(e, ball) < 9)) { tx = bx; ty = by; sp = e.spd * (e === p1 ? .97 : .85); }
            else {
              let near = null, nd = 10;
              for (const a of mine) { if (a.pos === 'TW') continue; const d = dist2(a, e); if (d < nd) { nd = d; near = a; } }
              tx = e.tx; ty = e.ty;
              if (near) { tx = tx * .45 + (near.x - 1.6) * .55; ty = ty * .45 + near.y * .55; }
            }
          }
          if (e.pos === 'TW') { tx = e.tx; ty = e.ty; sp = e.spd * .9; }
        }
        const dx = tx - e.x, dy = ty - e.y, d = len(dx, dy);
        if (d > .12) { const m = Math.min(d, sp * dt); e.vx = dx / d * sp; e.vy = dy / d * sp; e.x += dx / d * m; e.y += dy / d * m; if (Math.abs(dx) > .2) e.face = dx < 0 ? -1 : 1; }
        else { e.vx = e.vy = 0; }
        e.x = clamp(e.x, -1, PL + 1); e.y = clamp(e.y, -1, PW + 1);
      }
      // Abstand halten
      for (let i = 0; i < ents.length; i++) for (let j = i + 1; j < ents.length; j++) {
        const a = ents[i], b = ents[j], dx = b.x - a.x, dy = b.y - a.y, d = len(dx, dy);
        if (d > 0 && d < .7) { const push = (.7 - d) / 2; a.x -= dx / d * push; a.y -= dy / d * push; b.x += dx / d * push; b.y += dy / d * push; }
      }

      // Ball am Fuß
      if (carrier) {
        const d = carrier.runDir || [carrier.face, 0], moving = !!carrier.runDir;
        const touch = moving ? .55 + Math.abs(Math.sin(carrier.frame * .8)) * .35 : .35;
        ball.x = carrier.x + d[0] * touch; ball.y = carrier.y + d[1] * touch; ball.z = 0; ball.vx = ball.vy = ball.vz = 0;
        // Zweikampf
        for (const o2 of [p1, p2]) {
          if (!o2 || gameT < 1.4 || dist2(o2, carrier) > 1.05) continue;   // kurze Schonfrist zum Orientieren
          const rate = (aim ? .4 : .9) * o2.p.tck / (o2.p.tck + carrier.p.spd * .35 + carrier.p.drb * .65);
          if (Math.random() < rate * dt) {
            sfx('tackle');
            if (Math.random() < .5) { const lost = carrier; winOpp(o2); lost.state = 'down'; lost.st = .55; }
            else { const [ux, uy] = norm(rand(-1, 1), rand(-1, 1)); ball.vx = ux * 6; ball.vy = uy * 6; ball.vz = 1.5; ball.owner = null; ball.last = o2; ball.ignore = o2; ball.noCtl = .2; carrier = null; ring = null; }
            break;
          }
        }
      } else if (oppCarrier) {
        ball.x = oppCarrier.x + .55; ball.y = oppCarrier.y; ball.z = 0;
        if (oppCarrier.x > HALF) return end('cleared');
        // Pass nach vorne
        oppCarrier.passT = (oppCarrier.passT ?? rand(.6, 1.6)) - dt;
        if (oppCarrier.passT <= 0) {
          const fw = theirs.filter(e => e !== oppCarrier && e.pos !== 'TW' && e.x > oppCarrier.x + 3).sort((a, b) => b.x - a.x)[0];
          if (fw) { const [ux, uy] = norm(fw.x + 3 - oppCarrier.x, fw.y - oppCarrier.y); const v = clamp(dist2(fw, oppCarrier) * .9 + 6, 10, 24);
            ball.vx = ux * v; ball.vy = uy * v; ball.vz = v > 18 ? 4 : .3; ball.owner = null; ball.last = oppCarrier; ball.ignore = oppCarrier; ball.noCtl = .3; oppCarrier = null; sfx('kick'); }
          else oppCarrier.passT = rand(.5, 1);
        }
        // Grätschen / Zweikampf unserer Spieler
        if (oppCarrier) for (const m of mine) {
          if (m.state !== 'run' || m.pos === 'TW') continue;
          const d = dist2(m, oppCarrier);
          if (alertT > 0 && m === alertRunner && d < 2.3 && d > .6) { slide(m, norm(oppCarrier.x - m.x, oppCarrier.y - m.y)); break; }
          if (m !== ctl && d < .95 && Math.random() < dt * .9 * m.p.tck / (m.p.tck + o.opp.str)) { regain(m); break; }
        }
      } else {
        stepBall(ball, dt);
        if (checkGoalOut()) return;
        // Torwart
        if (!ball.gkDone && ball.vx < 0 && dist2(oppGK, ball) < 1.6 + (oppGK.state === 'dive' ? 1.2 : 0) && ball.z < 2.6) { if (gkSave()) return; }
        // Annahme, Volley, Kopfball, Abfangen
        for (const e of ents) {
          if (e.pos === 'TW' || e.state === 'down') continue;
          const d = dist2(e, ball), sp = len(ball.vx, ball.vy);
          if (e === ball.ignore && ball.noCtl > 0) continue;
          if (e.team === 0) {
            if (header && header.who === e && d < 1.4 && ball.z > 1.2 && ball.z < 2.9) { doHeader(e); break; }
            if (d < 1.25 && ball.z > 1.3 && ball.z < 2.7 && alertT > 0 && e === alertRunner) { doHeader(e, true); break; }
            if (d < .95 && (ball.z < 1.3 || (ball.z < 1.75 && ball.vz < 0 && !header && !ball.shot))) {   // flach oder mit der Brust
              if (alertT > 0 && e === alertRunner && sp > 4 && e !== ball.last) { volley(e); break; }
              if (sp < 25) { trap(e); break; }
            }
          } else {
            if (e.tried > 0) continue;
            if (d < 1.0 && ball.z < 1.0) {
              e.tried = 1;
              const p = clamp(.62 - (sp - 8) * .045, .07, .8) * (e.p.tck / 70) * (ball.shot ? .7 : 1);
              if (Math.random() < p) { sfx('tackle'); if (Math.random() < .65) winOpp(e); else deflect(e); break; }
            } else if (d < 1.3 && ball.z >= 1.3 && ball.z < 2.7) {
              e.tried = 1;
              if (Math.random() <   .45 * e.p.tck / 70 && !(header && dist2(header.who, ball) < d)) { e.state = 'jump'; e.st = .45; clearHeader(e); break; }
            }
          }
        }
        // Liegender Ball in der eigenen Hälfte → vorbei
        if (!carrier && ball.x > HALF) { overHalfT += dt; if (overHalfT > .7) return end('cleared'); } else overHalfT = 0;
      }
      // Gegner hat den Ball über die Mitte gebracht
      if (ball.owner === null && !carrier && !oppCarrier && len(ball.vx, ball.vy) < .3 && ball.z === 0) {
        const no = theirs.filter(e => e.pos !== 'TW').sort((a, b) => dist2(a, ball) - dist2(b, ball))[0];
        const nm = mine.filter(e => e.pos !== 'TW').sort((a, b) => dist2(a, ball) - dist2(b, ball))[0];
        if (no && dist2(no, ball) < .8 && (!nm || dist2(nm, ball) > dist2(no, ball))) winOpp(no);
      }
      // GK nimmt liegenden Ball im Strafraum
      if (!carrier && !oppCarrier && ball.z < .6 && ball.x < 16.5 && ball.y > 13.84 && ball.y < 54.16 && dist2(oppGK, ball) < 1.1 && len(ball.vx, ball.vy) < 14) { sfx('save'); return end('saved'); }
    }

    const nearestMine = pt => mine.filter(e => e.pos !== 'TW' && e !== ctl).sort((a, b) => len(a.x - pt[0], a.y - pt[1]) - len(b.x - pt[0], b.y - pt[1]))[0];

    function trap(e) {
      carrier = e; ball.owner = e; ball.vx = ball.vy = ball.vz = 0; ball.z = 0; ring = null; header = null; showHeaderHint(false);
      if (ball.last !== e) ball.prev = ball.last?.team === 0 ? ball.last : null;
      ball.last = e; oppCarrier = null; alertT = 0;
      if (chasing) { e.runDir = knockDir; chasing = false; sprint = false; }
      else e.runDir = norm(-1, (PW / 2 - e.y) / 50);
      ctl = e; e.userT = 0;
      sfx('trap');
    }
    function volley(e) {
      const ty = clamp(PW / 2 + (e.y < PW / 2 ? 1 : -1) * rand(1.2, 3.2), G0 + .4, G1 - .4);
      let [ux, uy] = norm(0 - e.x, ty - e.y);
      const err = gauss() * (1 - e.p.tec / 105) * .2;
      [ux, uy] = [ux * Math.cos(err) - uy * Math.sin(err), ux * Math.sin(err) + uy * Math.cos(err)];
      const v = 20 + e.p.tec / 7;
      ball.prev = ball.last?.team === 0 && ball.last !== e ? ball.last : ball.prev;
      kick(e, { vx: ux * v, vy: uy * v, vz: rand(1, 3.5), v }, true);
      e.state = 'jump'; e.st = .35;
      alertT = 0;
    }
    function doHeader(e, auto = false) {
      let tgt = header?.target;
      if (!tgt) tgt = e.x < 22 ? [0, clamp(PW / 2 + (e.y < PW / 2 ? 2.5 : -2.5), G0 + .5, G1 - .5)] : [Math.max(0, e.x - 14), PW / 2];
      const dx = tgt[0] - e.x, dy = tgt[1] - e.y, d = len(dx, dy);
      let [ux, uy] = norm(dx, dy);
      const err = gauss() * (1 - ((e.p.tec * .7 + e.p.spd * .3)) / 105) * .18;
      [ux, uy] = [ux * Math.cos(err) - uy * Math.sin(err), ux * Math.sin(err) + uy * Math.cos(err)];
      const toGoal = tgt[0] < 1;
      const v = clamp(d * .9 + 5, 9, 19);
      ball.prev = ball.last?.team === 0 && ball.last !== e ? ball.last : ball.prev;
      e.state = 'jump'; e.st = .45;
      kick(e, { vx: ux * v, vy: uy * v, vz: toGoal ? -1.2 : 3, v }, toGoal);
      ball.z = Math.max(1.6, ball.z);
      header = null; showHeaderHint(false); alertT = auto ? 0 : alertT;
      sfx('header');
    }
    function clearHeader(e) {
      const [ux, uy] = norm(rand(.6, 1), rand(-.6, .6));
      ball.vx = ux * 13; ball.vy = uy * 13; ball.vz = 5; ball.last = e; ball.ignore = e; ball.noCtl = .25; ball.owner = null;
      ring = predictRing(); header = null; showHeaderHint(false); sfx('header');
    }
    function deflect(e) {
      const [ux, uy] = norm(rand(-.2, 1), rand(-1, 1));
      const v = len(ball.vx, ball.vy) * .45 + 3;
      ball.vx = ux * v; ball.vy = uy * v; ball.vz = rand(.5, 3); ball.last = e; ball.ignore = e; ball.noCtl = .2; ring = predictRing();
    }
    function winOpp(e) {
      oppCarrier = e; carrier = null; ball.owner = e; ball.last = e; ring = null; header = null; showHeaderHint(false); chasing = false; sprint = false;
      if (ctl) ctl.runDir = null;
      e.passT = rand(.5, 1.4);
      stats.lost = true;
    }
    function regain(m) {
      sfx('tackle'); stats.tackles++; stats.tacklers.push(m.p.id);
      oppCarrier = null; trap(m);
    }
    // Grätsche in Richtung dir; getroffen wird, was in den ersten 0,45 s im Weg liegt
    function slide(m, dir) {
      m.state = 'slide'; m.st = .5; m.slideDone = false;
      m.vx = dir[0] * 8.5; m.vy = dir[1] * 8.5; m.face = dir[0] < 0 ? -1 : 1; m.runDir = null;
      sfx('slide');
    }
    function slideHit(m) {
      if (m.slideDone || m.st < .08) return;
      if (dist2(m, ball) > 1.15 || ball.z > .9) return;
      m.slideDone = true;
      const [ux, uy] = norm(m.vx, m.vy);
      if (oppCarrier) {
        const tgt = oppCarrier;
        const p = clamp(.55 + (m.p.tck - (tgt.p.drb + tgt.p.spd) / 2) / 110 + (m.p.trait === 'wall' ? .12 : 0), .25, .88);
        if (Math.random() > p) { sfx('miss'); return; }           // daneben – Gegner läuft weiter
        stats.tackles++; stats.tacklers.push(m.p.id);
        oppCarrier = null; tgt.state = 'down'; tgt.st = .8;
        ball.ignore = tgt;
      } else if (carrier) return;
      else ball.ignore = m;
      ball.vx = ux * 5.5 + rand(-1, 1); ball.vy = uy * 5.5 + rand(-1, 1); ball.vz = .6; ball.z = .1;
      ball.owner = null; ball.last = m; ball.noCtl = .25; ring = null;
      sfx('tackle');
    }
    function standTackle(m, tgt) {
      m.kickT = .3; m.face = tgt.x < m.x ? -1 : 1;
      const p = clamp(.42 + (m.p.tck - (tgt.p.drb + tgt.p.spd) / 2) / 120, .18, .75);
      if (Math.random() < p) { stats.tackles++; stats.tacklers.push(m.p.id); tgt.state = 'down'; tgt.st = .5; oppCarrier = null; trap(m); sfx('tackle'); }
      else { sfx('miss'); m.state = 'down'; m.st = .35; }
    }
    function startAlert() {
      const tgt = ring && ball.owner === null ? { x: ring[0], y: ring[1] } : carrier ? { x: carrier.x - 10, y: PW / 2 } : ball;
      alertRunner = mine.filter(e => e.pos !== 'TW' && e !== ctl && e !== carrier && e.state === 'run').sort((a, b) => dist2(a, tgt) - dist2(b, tgt))[0] || null;
      if (!alertRunner) return;
      alertT = 2.6; sfx('alert');
    }

    // Torwart
    function gkThink(e, dt) {
      blockPos(e, ball.x, ball.y);
      e.spd = 3.4 + e.p.spd / 40 + e.p.agi / 45;
      if (ball.owner === null && ball.vx < -4 && ball.x < 40) {
        const t = (ball.x - e.x) / -ball.vx;
        if (t > 0 && t < 2.5) {
          const yAt = ball.y + ball.vy * t;
          if (yAt > G0 - 2 && yAt < G1 + 2) {
            e.ty = clamp(yAt, G0 - .5, G1 + .5); e.tx = clamp(e.x, .6, 3);
            if (Math.abs(yAt - e.y) > 1.2 && t < .45 && e.state === 'run' && ball.gkDone === false && Math.random() < .5 + e.p.ref / 200) {
              e.state = 'dive'; e.st = .55; e.vy = Math.sign(yAt - e.y) * (4.5 + e.p.agi / 30); e.vx = 0; e.face = Math.sign(yAt - e.y);
            }
          }
        }
      }
      // aus dem Tor kommen, wenn ein Angreifer frei durch ist
      if (carrier && carrier.x < 18 && Math.abs(carrier.y - PW / 2) < 14) { e.tx = clamp(carrier.x * .45, 1, 8); e.ty = PW / 2 + (carrier.y - PW / 2) * .6; }
    }
    function gkSave() {
      ball.gkDone = true;
      const sp = len(ball.vx, ball.vy, ball.vz), lat = Math.abs(ball.y - oppGK.y);
      const reach = .8 + oppGK.p.agi / 110 + (oppGK.state === 'dive' ? 1.1 : 0);
      if (lat > reach + .3) return false;
      const corner = Math.abs(ball.y - PW / 2) > 2.3 ? .14 : 0;      // platziert = schwerer zu halten
      const pSave = clamp(.92 - (sp - 10) * .045 - lat * .3 - corner + (oppGK.p.ref - 60) / 150 - (ball.z > 1.9 ? .12 : 0), .05, .92);
      if (Math.random() > pSave) return false;
      sfx('save');
      if (sp < 18 && ball.z < 1.7 && Math.random() <   .55 + (oppGK.p.han - 50) / 120) { ball.vx = ball.vy = ball.vz = 0; ball.x = oppGK.x + .3; end('saved'); return true; }
      // abklatschen → Abpraller
      ball.vx = Math.abs(ball.vx) * rand(.2, .45) + 2; ball.vy = rand(-7, 7); ball.vz = rand(1, 4.5); ball.last = oppGK; ball.ignore = oppGK; ball.noCtl = .35; ball.shot = false;
      ring = predictRing();
      return false;
    }

    function checkGoalOut() {
      // Pfosten & Latte (linkes Tor)
      if (ball.x < .25 && ball.x > -.3 && ball.vx < 0) {
        const nearPost = Math.min(Math.abs(ball.y - G0), Math.abs(ball.y - G1)) < .14 && ball.z < GH;
        const bar = ball.y > G0 && ball.y < G1 && Math.abs(ball.z - GH) < .14;
        if (nearPost) { ball.vx = -ball.vx * .55; ball.vy += rand(-2, 2); sfx('post'); ball.gkDone = false; ring = predictRing(); return false; }
        if (bar) { ball.vz = -Math.abs(ball.vz) * .4 - 1; ball.vx = -ball.vx * .4; sfx('post'); ring = predictRing(); return false; }
      }
      if (ball.x < 0) {
        if (ball.y > G0 && ball.y < G1 && ball.z < GH) { ball.x = Math.max(ball.x, -1.6); ball.vx *= .1; ball.vy *= .1; end('goal'); return true; }
        end('goalkick'); return true;
      }
      if (ball.y < -.2 || ball.y > PW + .2 || ball.x > PL) { end('out'); return true; }
      return false;
    }
    function showHeaderHint(on) { $h('.hud-mode').classList.toggle('hidden', !on); if (on) { $h('.hud-mode').textContent = 'TIPPEN = KOPFBALL-ZIEL'; } }

    // ───── Zeichnen
    const world = buildStadium(o.stadium || { type: 2, kit: myKit, name: 'PIXEL' }).canvas;
    function px(x, y, w, h, c) { ctx.fillStyle = c; ctx.fillRect(Math.round(x), Math.round(y), w, h); }
    function pline(a, b, col, w = 1) {
      const x0 = Math.round(a[0]), y0 = Math.round(a[1]), x1 = Math.round(b[0]), y1 = Math.round(b[1]);
      const n = Math.max(Math.abs(x1 - x0), Math.abs(y1 - y0)) || 1;
      ctx.fillStyle = col;
      for (let i = 0; i <= n; i++) ctx.fillRect(Math.round(x0 + (x1 - x0) * i / n), Math.round(y0 + (y1 - y0) * i / n), w, w);
    }
    const lw = (a, b, col, w) => pline(P(...a), P(...b), col, w);
    const NET = 'rgba(255,255,255,.42)';
    // Tor: Teil hinten (Netz, Rückwand, Dach, ferne Seite) und vorne (nahe Seite, Pfosten, Latte)
    function goalBack(gx, dir) {
      const D = gx + dir * 2, HB = 1.9;
      for (let y = G0; y <= G1 + .01; y += .25) { lw([D, y, 0], [D, y, HB], NET); lw([gx, y, GH], [D, y, HB], NET); }
      for (let z = 0; z <= HB + .01; z += .25) lw([D, G0, z], [D, G1, z], NET);
      for (let f = 0; f <= 1.01; f += .125) { const x = gx + (D - gx) * f, z = GH + (HB - GH) * f; lw([x, G0, z], [x, G1, z], NET); }
      sideNet(gx, dir, G0);
      lw([D, G0, 0], [D, G1, 0], 'rgba(255,255,255,.7)');
      post(gx, G0, '#dfe4ea');
    }
    function sideNet(gx, dir, y) {
      const D = gx + dir * 2, HB = 1.9;
      for (let f = 0; f <= 1.01; f += .125) { const x = gx + (D - gx) * f; lw([x, y, 0], [x, y, GH + (HB - GH) * f], NET); }
      for (let z = 0; z <= GH; z += .25) { const zz = Math.min(z, HB); lw([gx, y, z], [D, y, zz], NET); }
    }
    function post(gx, y, col) {
      const a = P(gx, y, 0), b = P(gx, y, GH);
      px(a[0] - 1, b[1], 2, a[1] - b[1] + 1, col); px(a[0] + 1, b[1], 1, a[1] - b[1] + 1, '#9aa4b0');
    }
    function goalFront(gx, dir) {
      sideNet(gx, dir, G1);
      post(gx, G1, '#ffffff');
      const a = P(gx, G0, GH), b = P(gx, G1, GH);
      pline(a, b, '#ffffff', 2); pline([a[0], a[1] + 2], [b[0], b[1] + 2], '#9aa4b0');
    }
    function star(e) {
      const pts = [];
      for (let i = 0; i < 10; i++) { const r = i % 2 ? .5 : 1.3, a = -Math.PI / 2 + i * Math.PI / 5 + .3; pts.push(P(e.x + Math.cos(a) * r, e.y + Math.sin(a) * r * 1.25)); }
      ctx.beginPath(); pts.forEach(([x, y], i) => i ? ctx.lineTo(Math.round(x) + .5, Math.round(y) + .5) : ctx.moveTo(Math.round(x) + .5, Math.round(y) + .5)); ctx.closePath();
      ctx.fillStyle = 'rgba(255,255,255,.22)'; ctx.fill(); ctx.strokeStyle = 'rgba(255,255,255,.9)'; ctx.lineWidth = 1; ctx.stroke();
    }
    function poseFor(e) {
      if (over && !replay && overHow === 'goal' && e.team === 0) return ['cheer', Math.floor(gameT * 4 + e.ph) % 2];
      if (e.state === 'slide') return ['slide', 0];
      if (e.state === 'down') return ['down', 0];
      if (e.state === 'dive') return ['dive', 0];
      if (e.state === 'jump') return ['jump', 0];
      if (aim && e === ctl) return ['kick', 0];
      if (e.kickT > 0) return ['kick', e.kickT > .17 ? 1 : 2];
      const v = len(e.vx, e.vy);
      if (v > .5) return [v > 7.3 ? 'sprint' : 'run', Math.floor(e.frame) % 8];
      return [e.pos === 'TW' ? 'gk' : 'idle', Math.floor(gameT * 1.5 + e.ph) % 2];
    }
    function drawPlayer(e) {
      const [gx, gy] = P(e.x, e.y);
      ctx.fillStyle = 'rgba(10,40,5,.3)';
      ctx.fillRect(Math.round(gx) - 6, Math.round(gy) - 1, 10, 3); ctx.fillRect(Math.round(gx) - 4, Math.round(gy) - 2, 6, 5);
      const [sx, sy] = P(e.x, e.y, e.z);
      const [name, f] = poseFor(e);
      let flip = e.face < 0;
      if (e.state === 'dive') flip = e.vy < 0;
      ctx.drawImage(getSprite(e.look, name, f, flip), Math.round(sx) - SOX, Math.round(sy) - SOY);
    }
    function drawBall() {
      const [gx, gy] = P(ball.x, ball.y);
      const sh = Math.max(.15, .45 - ball.z * .06);
      ctx.fillStyle = `rgba(0,30,0,${sh})`; ctx.fillRect(Math.round(gx) - 2, Math.round(gy), 5, 2);
      const [x0, y0] = P(ball.x, ball.y, ball.z + .11);
      const x = Math.round(x0) - 2, y = Math.round(y0) - 2;
      px(x, y + 1, 5, 3, '#1a2a1a'); px(x + 1, y, 3, 5, '#1a2a1a');
      px(x + 1, y + 1, 3, 3, '#ffffff'); px(x, y + 2, 1, 1, '#d8d8d8'); px(x + 4, y + 2, 1, 1, '#d8d8d8'); px(x + 2, y, 1, 1, '#ffffff'); px(x + 2, y + 4, 1, 1, '#c8c8c8');
      const spin = Math.floor((ball.x + ball.y) * 3) & 3;
      px(x + 1 + (spin & 1) * 2, y + 1 + (spin >> 1) * 2, 1, 1, '#333');
    }
    function marker(e, txt, col) { const [x, y] = P(e.x, e.y, e.z); ctx.fillStyle = '#000'; ctx.font = 'bold 11px monospace'; ctx.textAlign = 'center'; ctx.fillText(txt, Math.round(x) + 1, Math.round(y) - 41); ctx.fillStyle = col; ctx.fillText(txt, Math.round(x), Math.round(y) - 42); }
    function ellipse(wx, wy, r, col, w = 1) { ctx.strokeStyle = col; ctx.lineWidth = w; ctx.beginPath(); for (let i = 0; i <= 24; i++) { const a = i / 24 * Math.PI * 2; const [x, y] = P(wx + Math.cos(a) * r, wy + Math.sin(a) * r); i ? ctx.lineTo(x, y) : ctx.moveTo(x, y); } ctx.stroke(); ctx.lineWidth = 1; }

    const camV = { x: 0, y: 0 };
    function draw(realDt) {
      // Kamera: Ball + Vorausschau in Flugrichtung, leicht Richtung Tor
      let tx = ball.x + ball.vx * .45 - 5, ty = ball.y + ball.vy * .3 + 1.5;
      if (aim && canKick()) { const { ux, uy, t } = aimParams(); tx += ux * 10 * t; ty += uy * 6 * t; }
      if (ring && ball.owner === null) { tx = (tx + ring[0]) / 2; ty = (ty + ring[1]) / 2; }
      tx = clamp(tx, W / 2 / S - 15, PL - W / 2 / S + 15); ty = clamp(ty, 2, PW - 3);
      // gedämpfte Feder
      const kS = 9, dS = 2 * Math.sqrt(kS);
      camV.x += ((tx - cam.x) * kS - camV.x * dS) * realDt; camV.y += ((ty - cam.y) * kS - camV.y * dS) * realDt;
      cam.x += camV.x * realDt; cam.y += camV.y * realDt;
      camOX = Math.round(cam.x * S - cam.y * S * SHEAR); camOY = Math.round(cam.y * S * DEPTH);
      ctx.save();
      if (shake > 0) ctx.translate(Math.round(rand(-2, 2)), Math.round(rand(-2, 2)));
      ctx.imageSmoothingEnabled = false;
      ctx.drawImage(world, WOX + camOX - W / 2, WOY + camOY - H / 2, W, H, 0, 0, W, H);
      goalBack(0, -1); goalBack(PL, 1);
      // Markierungen am Boden
      if (ctl && !over) star(ctl);
      if (ring && ball.owner === null && !over) ellipse(ring[0], ring[1], 1.1 + Math.sin(gameT * 10) * .15, '#ffd23f', 2);
      if (header?.target) { const [a, b] = P(header.target[0], header.target[1]); px(a - 3, b, 7, 2, '#ff4f5e'); px(a, b - 3, 2, 7, '#ff4f5e'); }
      // Spieler, Ball und vordere Torteile nach Tiefe sortiert
      const list = [...ents.map(e => ({ y: e.y, e })), { y: ball.y + .01, b: true }, { y: G1 + .05, g: 0 }, { y: G1 + .05, g: PL }].sort((a, b) => a.y - b.y);
      for (const it of list) {
        if (it.b) drawBall();
        else if (it.g != null) goalFront(it.g, it.g ? 1 : -1);
        else drawPlayer(it.e);
      }
      // Flugbahn beim Zielen
      if (aim && canKick()) {
        autoMode();
        const { ux, uy, t } = aimParams();
        const v = kickVel(ux, uy, t, flatMode, ctl.p);
        if (aimLen() < CANCEL) {                       // zu kurz gezogen: Abbruch-Hinweis statt Pfeil
          const [kx, ky] = P(ctl.x, ctl.y, ctl.z); ctx.fillStyle = '#000'; ctx.font = 'bold 9px monospace'; ctx.textAlign = 'center'; ctx.fillText('ZIEHEN', Math.round(kx) + 1, Math.round(ky) - 51); ctx.fillStyle = '#fff'; ctx.fillText('ZIEHEN', Math.round(kx), Math.round(ky) - 52);
        } else {
        const rcv = ux < -.2 && ctl.x < 36 ? null : passTarget(ux, uy, t);
        if (rcv) { ellipse(rcv.x, rcv.y, 1.3, '#ffd23f', 2); const [rx, ry] = P(rcv.x, rcv.y, rcv.z); px(rx - 2, ry - 46, 5, 2, '#ffd23f'); px(rx - 1, ry - 44, 3, 2, '#ffd23f'); px(rx, ry - 42, 1, 2, '#ffd23f'); }
        // kurze Vorschau: nur der Anfang der Flugbahn, Länge wächst mit der Kraft
        const q = { x: ball.x, y: ball.y, z: .11, vx: v.vx, vy: v.vy, vz: v.vz };
        const steps = Math.round(12 + t * 22), col = flatMode ? '#8fd0ff' : '#ffffff';
        let prev = null;
        for (let i = 0; i < steps; i++) {
          stepBall(q, 1 / 60);
          if (i % 3 === 0 && i < steps - 3) { const [a, b] = P(q.x, q.y, q.z + .11); px(a - 1, b - 1, 2, 2, '#000'); px(a - 1, b - 2, 2, 2, col); }
          if (i === steps - 4) prev = P(q.x, q.y, q.z + .11);
        }
        const tip = P(q.x, q.y, q.z + .11);
        if (prev) { const [dx, dy] = norm(tip[0] - prev[0], tip[1] - prev[1]); const bx2 = tip[0] - dx * 6, by2 = tip[1] - dy * 6;
          pline([bx2 - dy * 4, by2 + dx * 4], tip, col, 2); pline([bx2 + dy * 4, by2 - dx * 4], tip, col, 2); }
        // Kraftbalken über dem Schützen
        const [kx, ky] = P(ctl.x, ctl.y, ctl.z); px(kx - 12, ky - 50, 24, 4, '#000'); px(kx - 11, ky - 49, Math.round(22 * t), 2, t > .8 ? '#ff4f5e' : t > .5 ? '#ffd23f' : '#46e07e');
        const lbl = flatMode ? 'FLACH' : 'HOCH', lw2 = lbl.length * 6 + 6; px(kx - lw2 / 2, ky - 62, lw2, 11, flatMode ? '#3d7be0' : '#fff');
        ctx.fillStyle = flatMode ? '#fff' : '#000'; ctx.font = 'bold 9px monospace'; ctx.textAlign = 'center'; ctx.fillText(lbl, Math.round(kx), Math.round(ky) - 53);
        }
      }
      // Symbole über Köpfen
      if (!over) {
        if (alertT > 0 && alertRunner) marker(alertRunner, '!', Math.floor(gameT * 8) % 2 ? '#ff4f5e' : '#ffd23f');
        if (oppCarrier && !over) { const [x, y] = P(oppCarrier.x, oppCarrier.y); ellipse(oppCarrier.x, oppCarrier.y, .9, '#ff4f5e', 1); }
        if (ctl && sprint) { const [x, y] = P(ctl.x, ctl.y, ctl.z); const d = ctl.runDir || [-1, 0]; const l = d[0] < 0; const ax = Math.round(x), ay = Math.round(y) - 44; px(ax - 5, ay, 10, 3, '#000'); px(ax - 4, ay + 1, 8, 1, '#ffd23f'); for (let i = 0; i < 4; i++) px(l ? ax - 5 + i : ax + 4 - i, ay + 1 - i, 1, 1 + i * 2, '#ffd23f'); }
        else if (ctl) { const [x, y] = P(ctl.x, ctl.y, ctl.z); const ax = Math.round(x), ay = Math.round(y) - 44; px(ax - 3, ay, 7, 1, '#fff'); px(ax - 2, ay + 1, 5, 1, '#fff'); px(ax - 1, ay + 2, 3, 1, '#fff'); px(ax, ay + 3, 1, 1, '#fff'); }
      }
      ctx.restore();
      if (replay) { ctx.fillStyle = '#000'; ctx.fillRect(0, 0, W, 12); ctx.fillRect(0, H - 12, W, 12); }
      if (flash > 0) { ctx.fillStyle = `rgba(255,210,63,${Math.max(0, Math.sin(flash * 12)) * .18})`; ctx.fillRect(0, 0, W, H); }
      if (ts < 1 && !over) { ctx.fillStyle = '#00000018'; ctx.fillRect(0, 0, W, H); }
      // Minikarte
      mctx.fillStyle = '#2b7a2bdd'; mctx.fillRect(0, 0, 105, 68); mctx.strokeStyle = '#ffffff88'; mctx.strokeRect(.5, .5, 104, 67);
      mctx.beginPath(); mctx.moveTo(52.5, 0); mctx.lineTo(52.5, 68); mctx.stroke(); mctx.strokeRect(.5, 13.8, 16, 40.4);
      for (const e of ents) { mctx.fillStyle = e.team === 0 ? myKit.shirt : oppKit.shirt; mctx.fillRect(Math.round(e.x) - 1, Math.round(e.y) - 1, 3, 3); }
      mctx.fillStyle = '#fff'; mctx.fillRect(Math.round(ball.x) - 1, Math.round(ball.y) - 1, 2, 2);
      $h('.hud-time').style.width = clamp(100 - gameT / maxT * 100, 0, 100) + '%';
      if (ctl) { $h('.hud-name').textContent = ctl.p.name?.split(' ').pop()?.toUpperCase() || ''; $h('.hud-cond i').style.width = (ctl.p.cond ?? 100) + '%'; }
    }

    // Verlauf für die Tor-Wiederholung
    const hist = []; let replay = null;
    function snap() {
      hist.push({ b: [ball.x, ball.y, ball.z], e: ents.map(e => [e.x, e.y, e.z, e.vx, e.vy, e.state, e.kickT, e.frame, e.face]) });
      if (hist.length > 260) hist.shift();
    }
    function restore(h) {
      [ball.x, ball.y, ball.z] = h.b;
      h.e.forEach((v, i) => { const e = ents[i]; [e.x, e.y, e.z, e.vx, e.vy, e.state, e.kickT, e.frame, e.face] = v; });
    }
    let raf, last = performance.now();
    function loop(now) {
      const real = Math.min(.05, (now - last) / 1000); last = now;
      ts = header ? .14 : aim ? .25 : 1;
      if (paused) { last = now; raf = requestAnimationFrame(loop); return; }
      if (!over) { update(real * ts * PACE); if (!over) snap(); }
      if (flash > 0) flash -= real; if (shake > 0) shake -= real;
      if (replay) {
        restore(hist[replay.i]);
        if (++replay.sub % 2 === 0) replay.i++;
        if (replay.i >= hist.length) { const f = replay.end; replay = null; ball.vx = ball.vy = ball.vz = 0; setTimeout(f, 900); }
      } else if (over) { stepBall(ball, real * .6); }
      draw(real);
      raf = requestAnimationFrame(loop);
    }
    raf = requestAnimationFrame(loop);
  });
}

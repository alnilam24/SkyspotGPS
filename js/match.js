// Spielbarer Angriff im Querformat: Schrägperspektive, 3D-Ballphysik, Wisch-Steuerung.
//
// Steuerung
//  • Kurz wischen ............ Spieler läuft in diese Richtung (läuft automatisch weiter)
//  • Tippen .................. anhalten
//  • Lang wischen in Laufrichtung: Ball vorlegen; erneut wischen = Sprint zum Ball (Pfeil über dem Kopf)
//  • Ziehen & halten ......... Zeitlupe + Zielen. Startet als hoher Ball/Flanke: kurz = flach, länger = höher & weiter
//      ↳ zweiter Finger tippen  Umschalten Flach ↔ Hoch
//  • Gelber Kreis ............ dort kommt der Ball auf Kopfhöhe herunter. Landet er bei einem Mitspieler:
//      Zeitlupe → Tippen bestimmt das Kopfballziel
//  • Doppeltippen ............ „!“ – Mitspieler gehen sofort auf den Ball: Volley, Kopfball, Grätsche
import { clamp, rand, gauss } from './util.js';
import { kitsForMatch } from './kits.js';
import { sfx } from './audio.js';

const W = 400, H = 225;                  // logische Auflösung (Querformat)
const S = 5.4, SHEAR = .3, DEPTH = .52, ZS = .95;
const PL = 105, PW = 68, GW = 7.32, GH = 2.44;
const G0 = PW / 2 - GW / 2, G1 = PW / 2 + GW / 2;
const HALF = PL / 2;
const GRAV = 9.81;
const OPP_SLOTS = [['TW', .5, .02], ['AB', .12, .2], ['AB', .37, .17], ['AB', .63, .17], ['AB', .88, .2], ['MF', .12, .45], ['MF', .37, .42], ['MF', .63, .42], ['MF', .88, .45], ['ST', .38, .68], ['ST', .62, .68]];

const len = (x, y) => Math.hypot(x, y);
const norm = (x, y) => { const l = Math.hypot(x, y) || 1; return [x / l, y / l]; };
const dist2 = (a, b) => Math.hypot(a.x - b.x, a.y - b.y);
const SKIN = ['#f1c9a5', '#e0ac82', '#c68a5d', '#8d5a3b', '#5c3a24'];
const HAIR = ['#2b1a0e', '#4a2c14', '#111111', '#a0642c', '#e0c060', '#6b3a1a'];

export function playAttack(host, o) {
  return new Promise(resolve => {
    host.innerHTML = `<div class="stage">
      <canvas width="${W}" height="${H}" class="pitch"></canvas>
      <div class="hud-tl"><span class="hud-min">${o.minute}'</span><span class="hud-score">${o.scoreText}</span></div>
      <div class="hud-bl"><div class="hud-name">–</div><div class="hud-cond"><i></i></div></div>
      <canvas class="hud-map" width="105" height="68"></canvas>
      <div class="hud-mode hidden"></div>
      <div class="hud-hint">${o.firstTime ? 'Wischen = laufen · Tippen = stopp · Ziehen & halten = Pass/Schuss · Doppeltipp = „!“' : ''}</div>
      <div class="hud-big hidden"></div>
    </div>`;
    const cv = host.querySelector('canvas.pitch'), ctx = cv.getContext('2d');
    const mapCv = host.querySelector('.hud-map'), mctx = mapCv.getContext('2d');
    const $h = s => host.querySelector(s);
    const [myKit, oppKit] = o.home ? kitsForMatch(o.kit, o.oppKit) : kitsForMatch(o.oppKit, o.kit).reverse();

    // ───── Aufbau
    const ents = [];
    const ballX = rand(38, 50), ballY = rand(10, 58);
    const shift = ballX - HALF;
    let skinI = 0;
    for (const { p, slot } of o.players) {
      if (!p) continue;
      const [pos, sx, d] = slot;
      const x = pos === 'TW' ? PL - 3 : clamp(PL - d * PL + shift, 6, PL - 4);
      const y = sx * PW;
      ents.push(mkEnt(0, pos, x, y, p, myKit));
    }
    for (const [pos, sx, d] of OPP_SLOTS) {
      const r = () => clamp(o.opp.str + gauss() * 5, 25, 95);
      const q = { tmp: r(), tec: r(), sch: r(), pas: r(), abw: r(), tw: r(), name: '' };
      const e = mkEnt(1, pos, 0, 0, q, oppKit); e.sx = sx; e.d = d;
      ents.push(e);
    }
    function mkEnt(team, pos, x, y, p, kit) {
      return { team, pos, x, y, vx: 0, vy: 0, tx: x, ty: y, p, kit, hx: x, hy: y, spd: 4.8 + p.tmp / 24 + (p.trait === 'speed' ? .6 : 0),
        frame: Math.random() * 4, face: team === 0 ? -1 : 1, state: 'run', st: 0, z: 0, retarget: rand(0, 1.5), tried: 0,
        skin: SKIN[(skinI++ * 7 + (p.name?.length || 3)) % SKIN.length], hair: HAIR[(skinI * 3) % HAIR.length] };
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
    let chasing = false, sprint = false, knockDir = null;
    let aim = null, flatMode = false, header = null, ring = null, alertT = 0;
    let over = false, overT = 0, gameT = 0, maxT = 32, ts = 1, overHalfT = 0, flash = 0, shake = 0;
    const stats = { passes: 0, shots: 0, tackles: 0, tacklers: [] };
    const cam = { x: ballX - 8, y: ballY };
    sfx('whistle');

    // ───── Projektion
    const P = (x, y, z = 0) => [W / 2 + (x - cam.x) * S - (y - cam.y) * S * SHEAR, H / 2 + (y - cam.y) * S * DEPTH - z * S * ZS];
    const unP = (sx, sy) => { const dy = (sy - H / 2) / (S * DEPTH); const y = cam.y + dy; return [cam.x + (sx - W / 2 + dy * S * SHEAR) / S, y]; };

    // ───── Eingabe
    const pts = new Map();
    let lastTap = 0;
    const toL = ev => { const r = cv.getBoundingClientRect(); return [(ev.clientX - r.left) / r.width * W, (ev.clientY - r.top) / r.height * H]; };
    cv.addEventListener('pointerdown', ev => {
      ev.preventDefault();
      if (over) return;
      const [x, y] = toL(ev);
      if (header && !header.target) { header.target = unP(x, y); sfx('click'); return; }
      if (aim) { flatMode = !flatMode; sfx('click'); showMode(); return; }      // zweiter Finger: Modus umschalten
      pts.set(ev.pointerId, { x0: x, y0: y, x, y, t0: performance.now() });
      try { cv.setPointerCapture(ev.pointerId); } catch {}
      $h('.hud-hint').textContent = '';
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
        const now = performance.now();
        if (now - lastTap < 320) { alertT = 4; sfx('alert'); lastTap = 0; if (ctl) ctl.runDir = ctl._prevDir || ctl.runDir; return; }
        lastTap = now;
        if (ctl) { ctl._prevDir = ctl.runDir; ctl.runDir = null; ctl.userT = 1.2; }
        sprint = false;
        return;
      }
      // Wischen
      const [wx, wy] = screenDirToWorld(dx, dy);
      if (!ctl) return;
      if (chasing && ctl === ball.last) { sprint = true; ctl.runDir = norm(ball.x - ctl.x, ball.y - ctl.y); sfx('click'); return; }
      const cur = ctl.runDir;
      const same = cur && (cur[0] * wx + cur[1] * wy) > .85;
      if (ctl === carrier && same && l > 55) knockOn(wx, wy);
      else { ctl.runDir = [wx, wy]; ctl.userT = 1.6; }
    };
    cv.addEventListener('pointerup', up); cv.addEventListener('pointercancel', up);

    function screenDirToWorld(dx, dy) {
      const wy = dy / (S * DEPTH), wx = (dx + wy * S * SHEAR) / S;
      return norm(wx, wy);
    }
    const canKick = () => ctl && (ctl === carrier || (ball.owner === null && dist2(ctl, ball) < 1.3 && ball.z < 1));
    function startAim(id, g) { aim = { id, x0: g.x0, y0: g.y0, x: g.x, y: g.y }; flatMode = false; showMode(); }
    function showMode() { const m = $h('.hud-mode'); m.classList.toggle('hidden', !aim); m.textContent = flatMode ? 'FLACH' : 'HOCH'; m.classList.toggle('flat', flatMode); }
    function aimParams() {
      const dx = aim.x - aim.x0, dy = aim.y - aim.y0, l = len(dx, dy);
      const [ux, uy] = screenDirToWorld(dx, dy);
      const t = clamp(l / 115, .06, 1);
      return { ux, uy, t };
    }
    function kickVel(ux, uy, t, flat, p) {
      let ang, v;
      if (flat) { ang = .025 + t * .03; v = 8 + t * (20 + p.sch / 12); }
      else { ang = (2 + Math.pow(t, 1.25) * 50) * Math.PI / 180; v = 8.5 + t * (17 + p.pas / 25); }
      return { vx: ux * v * Math.cos(ang), vy: uy * v * Math.cos(ang), vz: v * Math.sin(ang), v };
    }
    function releaseAim() {
      const { ux, uy, t } = aimParams();
      aim = null; showMode();
      if (!canKick()) return;
      const kicker = ctl;
      const toGoal = kicker.x < 36 && ux < -.2;
      const rating = toGoal ? kicker.p.sch : kicker.p.pas, trait = toGoal ? kicker.p.trait === 'sniper' : kicker.p.trait === 'maestro';
      let err = gauss() * (1 - rating / 105) * .15 * (.5 + t) * (trait ? .55 : 1) * (kicker.cond != null ? 1 : 1);
      const c = Math.cos(err), s = Math.sin(err);
      const [ex, ey] = [ux * c - uy * s, ux * s + uy * c];
      kick(kicker, kickVel(ex, ey, t, flatMode, kicker.p), toGoal);
      kicker.runDir = null;
    }
    function kick(k, v, isShot) {
      ball.vx = v.vx; ball.vy = v.vy; ball.vz = v.vz; ball.z = Math.max(ball.z, .11);
      ball.owner = null; ball.prev = ball.last?.team === 0 ? ball.last : null; ball.last = k; ball.noCtl = .28; ball.ignore = k; ball.shot = isShot; ball.gkDone = false;
      carrier = null; chasing = false; sprint = false;
      ents.forEach(e => e.tried = 0);
      if (isShot) stats.shots++; else stats.passes++;
      sfx(isShot || v.v > 22 ? 'shot' : 'kick');
      ring = predictRing();
      header = null;
    }
    function knockOn(wx, wy) {
      const k = carrier;
      ball.vx = wx * (8.5 + k.p.tmp / 30); ball.vy = wy * (8.5 + k.p.tmp / 30); ball.vz = 1;
      ball.owner = null; ball.last = k; ball.noCtl = .22; ball.ignore = k; ball.shot = false;
      carrier = null; chasing = true; knockDir = [wx, wy]; k.runDir = [wx, wy];
      sfx('kick');
    }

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
        const drag = 1 - .045 * dt; b.vx *= drag; b.vy *= drag;
        b.z += b.vz * dt;
        if (b.z <= 0) {
          b.z = 0;
          if (b.vz < -1.6) { b.vz = -b.vz * .48; b.vx *= .82; b.vy *= .82; }
          else b.vz = 0;
        }
      } else {
        const sp = len(b.vx, b.vy), ns = Math.max(0, sp - 3.4 * dt);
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
      over = true; aim = null; header = null; ring = null; showMode();
      const txt = { goal: 'TOR!', saved: 'GEHALTEN', goalkick: 'ABSTOSS', out: 'AUS', lost: 'BALLVERLUST', cleared: 'GEKLÄRT', time: 'ANGRIFF VORBEI' }[how];
      const big = $h('.hud-big'); big.textContent = txt; big.classList.remove('hidden'); big.classList.toggle('goal', how === 'goal');
      if (how === 'goal') { flash = 2; shake = .5; sfx('goal'); } else sfx('miss');
      const scorer = how === 'goal' && ball.last?.team === 0 ? ball.last.p.id : null;
      const assist = how === 'goal' && ball.prev && ball.prev !== ball.last ? ball.prev.p.id : null;
      setTimeout(() => { cancelAnimationFrame(raf); resolve({ goal: how === 'goal', how, scorer, assist, stats }); }, how === 'goal' ? 2600 : 1600);
    }

    // ───── Update
    function update(dt) {
      gameT += dt;
      if (gameT > maxT) return end('time');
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
        if (recv && len(recv.x - ring[0], recv.y - ring[1]) < 3.2 && tRem < .55) { header = { who: recv, target: null }; ctl = recv; showHeaderHint(true); }
      }

      const presserO = theirs.filter(e => e.pos !== 'TW' && e.state === 'run').sort((a, b) => len(a.x - bx, a.y - by) - len(b.x - bx, b.y - by));
      const p1 = presserO[0], p2 = presserO[1];

      for (const e of ents) {
        e.frame += dt * (len(e.vx, e.vy) > .5 ? 9 : 0);
        if (e.state !== 'run') {
          e.st -= dt;
          if (e.state === 'slide') { e.x += e.vx * dt; e.y += e.vy * dt; e.vx *= .9; e.vy *= .9; }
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
              if (e.runDir) { tx = e.x + e.runDir[0] * 5; ty = e.y + e.runDir[1] * 5; sp = 4.4 + e.p.tmp / 26; }
              else { tx = e.x; ty = e.y; }
            } else if (header) { tx = ring ? ring[0] : bx; ty = ring ? ring[1] : by; sp = e.spd; }
            else if (chasing && e === ball.last) { const d = norm(bx - e.x, by - e.y); tx = e.x + d[0] * 5; ty = e.y + d[1] * 5; sp = e.spd * (sprint ? 1.32 : .95); }
            else if (e.runDir && e.userT > 0) { tx = e.x + e.runDir[0] * 5; ty = e.y + e.runDir[1] * 5; sp = e.spd; }
            else if (e.runDir === null && e.userT > 0) { tx = e.x; ty = e.y; }
            else { const t = ring && ball.owner === null ? ring : [bx, by]; tx = t[0]; ty = t[1]; sp = e.spd * .95; }
          } else if (alertT > 0 && e.pos !== 'TW' && dist2(e, ball) < 16) { tx = bx; ty = by; sp = e.spd * 1.15; }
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
          if (!o2 || dist2(o2, carrier) > 1.05) continue;
          const rate = 1.25 * o2.p.abw / (o2.p.abw + carrier.p.tmp * .45 + (carrier.p.tec ?? carrier.p.pas) * .55);
          if (Math.random() < rate * dt) {
            sfx('tackle');
            if (Math.random() < .5) { winOpp(o2); }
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
          if (alertT > 0 && d < 2.3 && d > .6) { slide(m, oppCarrier); break; }
          if (d < .95 && Math.random() < dt * 1.2 * m.p.abw / (m.p.abw + o.opp.str)) { regain(m); break; }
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
            if (d < 1.25 && ball.z > 1.3 && ball.z < 2.7 && alertT > 0) { doHeader(e, true); break; }
            if (d < .95 && ball.z < 1.3) {
              if (alertT > 0 && sp > 4 && e !== ball.last) { volley(e); break; }
              if (sp < 25) { trap(e); break; }
            }
          } else {
            if (e.tried > 0) continue;
            if (d < 1.0 && ball.z < 1.0) {
              e.tried = 1;
              const p = clamp(.7 - (sp - 8) * .03, .12, .85) * (e.p.abw / 70);
              if (Math.random() < p) { sfx('tackle'); if (Math.random() < .65) winOpp(e); else deflect(e); break; }
            } else if (d < 1.3 && ball.z >= 1.3 && ball.z < 2.7) {
              e.tried = 1;
              if (Math.random() < .45 * e.p.abw / 70 && !(header && dist2(header.who, ball) < d)) { e.state = 'jump'; e.st = .45; clearHeader(e); break; }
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
      const err = gauss() * (1 - e.p.sch / 105) * .2;
      [ux, uy] = [ux * Math.cos(err) - uy * Math.sin(err), ux * Math.sin(err) + uy * Math.cos(err)];
      const v = 20 + e.p.sch / 7;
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
      const err = gauss() * (1 - ((e.p.sch + e.p.tmp) / 2) / 105) * .18;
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
    function slide(m, target) {
      m.state = 'slide'; m.st = .45;
      const [ux, uy] = norm(target.x - m.x, target.y - m.y);
      m.vx = ux * 9; m.vy = uy * 9; m.face = ux < 0 ? -1 : 1;
      sfx('slide');
      const p = clamp(.45 + (m.p.abw - o.opp.str) / 120 + (m.p.trait === 'wall' ? .15 : 0), .15, .85);
      setTimeout(() => {
        if (over || oppCarrier !== target) return;
        if (dist2(m, target) < 1.8 && Math.random() < p) {
          stats.tackles++; stats.tacklers.push(m.p.id);
          oppCarrier = null; target.state = 'down'; target.st = .9;
          const [vx, vy] = norm(-1 + rand(-.3, .3), rand(-.6, .6));
          ball.vx = vx * 5; ball.vy = vy * 5; ball.vz = .8; ball.owner = null; ball.last = m; ball.ignore = target; ball.noCtl = .4;
          sfx('tackle');
        }
      }, 260);
    }

    // Torwart
    function gkThink(e, dt) {
      blockPos(e, ball.x, ball.y);
      e.spd = 3.8 + e.p.tw / 30;
      if (ball.owner === null && ball.vx < -4 && ball.x < 40) {
        const t = (ball.x - e.x) / -ball.vx;
        if (t > 0 && t < 2.5) {
          const yAt = ball.y + ball.vy * t;
          if (yAt > G0 - 2 && yAt < G1 + 2) {
            e.ty = clamp(yAt, G0 - .5, G1 + .5); e.tx = clamp(e.x, .6, 3);
            if (Math.abs(yAt - e.y) > 1.2 && t < .45 && e.state === 'run' && ball.gkDone === false && Math.random() < .5 + e.p.tw / 200) {
              e.state = 'dive'; e.st = .55; e.vy = Math.sign(yAt - e.y) * (4.5 + e.p.tw / 30); e.vx = 0; e.face = Math.sign(yAt - e.y);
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
      const reach = .8 + oppGK.p.tw / 110 + (oppGK.state === 'dive' ? 1.1 : 0);
      if (lat > reach + .3) return false;
      const pSave = clamp(.97 - (sp - 12) * .028 - lat * .22 + (oppGK.p.tw - 60) / 140 - (ball.z > 1.9 ? .12 : 0), .04, .96);
      if (Math.random() > pSave) return false;
      sfx('save');
      if (sp < 18 && ball.z < 1.7 && Math.random() < .55 + oppGK.p.tw / 300) { ball.vx = ball.vy = ball.vz = 0; ball.x = oppGK.x + .3; end('saved'); return true; }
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
    function showHeaderHint(on) { $h('.hud-mode').classList.toggle('hidden', !on && !aim); if (on) { $h('.hud-mode').textContent = 'TIPPEN = KOPFBALL-ZIEL'; } }

    // ───── Zeichnen
    const crowd = Array.from({ length: 900 }, () => [Math.random(), Math.random(), ['#e04a4a', '#f2e6d0', '#4a7ae0', '#f2c12e', '#2a2a2a', '#c8c8c8', myKit.shirt, oppKit.shirt][Math.floor(Math.random() * 8)]]);
    function poly(pts, fill) { ctx.beginPath(); pts.forEach(([x, y], i) => i ? ctx.lineTo(x, y) : ctx.moveTo(x, y)); ctx.closePath(); ctx.fillStyle = fill; ctx.fill(); }
    function lineW(a, b, col = '#f4f4f4') { const p = P(...a), q = P(...b); ctx.strokeStyle = col; ctx.beginPath(); ctx.moveTo(Math.round(p[0]) + .5, Math.round(p[1]) + .5); ctx.lineTo(Math.round(q[0]) + .5, Math.round(q[1]) + .5); ctx.stroke(); }
    function arcW(cx, cy, r, a0, a1) { ctx.beginPath(); for (let i = 0; i <= 28; i++) { const a = a0 + (a1 - a0) * i / 28; const [x, y] = P(cx + Math.cos(a) * r, cy + Math.sin(a) * r); i ? ctx.lineTo(x, y) : ctx.moveTo(x, y); } ctx.stroke(); }
    function drawPitch() {
      ctx.fillStyle = '#2f7a2f'; ctx.fillRect(0, 0, W, H);
      // Tribüne
      const [, standY] = P(0, -6); const [, boardY] = P(0, -2.2);
      ctx.fillStyle = '#3b3550'; ctx.fillRect(0, 0, W, Math.max(0, standY));
      for (const [u, v, c] of crowd) { const x = ((u * 160 - cam.x * .9) % 160 + 160) % 160 * (W / 160) * 1.0, y = v * standY - 2; if (y > 0) { ctx.fillStyle = c; ctx.fillRect(Math.round(x), Math.round(y), 1, 1); } }
      // Bandenwerbung
      for (let x = -40; x < PL + 40; x += 10) {
        const a = P(x, -2.5), b = P(x + 10, -2.5), c2 = P(x + 10, -2.5, 1), d = P(x, -2.5, 1);
        poly([a, b, c2, d], Math.floor(x / 10) % 2 ? '#1c4da1' : '#e8e8e8');
      }
      // Rasen mit Mähstreifen
      for (let i = 0; i < 20; i++) for (let j = 0; j < 8; j++) {
        const x0 = i * 5.25, x1 = x0 + 5.25, y0 = j * 8.5, y1 = y0 + 8.5;
        const c = (i + (j % 2 ? 1 : 0)) % 2 ? '#3f9e3f' : '#389238';
        poly([P(x0, y0), P(x1, y0), P(x1, y1), P(x0, y1)], c);
      }
      ctx.lineWidth = 1;
      lineW([0, 0], [PL, 0]); lineW([0, PW], [PL, PW]); lineW([0, 0], [0, PW]); lineW([PL, 0], [PL, PW]); lineW([HALF, 0], [HALF, PW]);
      ctx.strokeStyle = '#f4f4f4'; arcW(HALF, PW / 2, 9.15, 0, Math.PI * 2);
      for (const side of [0, 1]) {
        const X = v => side ? PL - v : v;
        lineW([X(0), 13.84], [X(16.5), 13.84]); lineW([X(16.5), 13.84], [X(16.5), 54.16]); lineW([X(16.5), 54.16], [X(0), 54.16]);
        lineW([X(0), 24.84], [X(5.5), 24.84]); lineW([X(5.5), 24.84], [X(5.5), 43.16]); lineW([X(5.5), 43.16], [X(0), 43.16]);
        const [sx, sy] = P(X(11), PW / 2); ctx.fillStyle = '#f4f4f4'; ctx.fillRect(Math.round(sx), Math.round(sy), 1, 1);
        ctx.strokeStyle = '#f4f4f4';
        side ? arcW(PL - 11, PW / 2, 9.15, Math.PI - .93, Math.PI + .93) : arcW(11, PW / 2, 9.15, -.93, .93);
      }
    }
    function drawGoal(back) {
      // Tor links (x=0); back=true: Netz hinten, sonst vordere Pfosten
      const net = '#ffffff55', D = -2;
      if (back) {
        ctx.strokeStyle = net;
        for (let y = G0; y <= G1 + .01; y += .6) lineW([D, y, 0], [D, y, GH], net);
        for (let z = 0; z <= GH; z += .5) lineW([D, G0, z], [D, G1, z], net);
        for (let x = D; x <= 0; x += .5) { lineW([x, G0, GH], [x, G1, GH], net); }
        lineW([0, G0, GH], [D, G0, GH], net); lineW([D, G0, GH], [D, G0, 0], net);
      } else {
        ctx.lineWidth = 2;
        lineW([0, G0, 0], [0, G0, GH], '#ffffff'); lineW([0, G1, 0], [0, G1, GH], '#ffffff'); lineW([0, G0, GH], [0, G1, GH], '#ffffff');
        ctx.lineWidth = 1;
        lineW([0, G1, GH], [D, G1, GH], net); lineW([D, G1, GH], [D, G1, 0], net);
        // rechtes Tor (Richtung eigenes Tor), schlicht
        ctx.lineWidth = 2; lineW([PL, G0, 0], [PL, G0, GH], '#ffffff'); lineW([PL, G1, 0], [PL, G1, GH], '#ffffff'); lineW([PL, G0, GH], [PL, G1, GH], '#ffffff'); ctx.lineWidth = 1;
      }
    }
    function px(x, y, w, h, c) { ctx.fillStyle = c; ctx.fillRect(Math.round(x), Math.round(y), w, h); }
    function drawPlayer(e) {
      const [sx, sy] = P(e.x, e.y, e.z);
      const [gx, gy] = P(e.x, e.y);
      px(gx - 3, gy - 1, 7, 2, '#00000040');
      const k = e.kit, isGK = e.pos === 'TW';
      const shirt = isGK ? (e.team === 0 ? '#29c48f' : '#9a9a9a') : k.shirt, trim = isGK ? '#111' : k.trim;
      const shorts = isGK ? '#111' : k.shorts, socks = isGK ? shirt : k.socks;
      const x = Math.round(sx), y = Math.round(sy);
      if (e.state === 'slide' || e.state === 'down' || e.state === 'dive') {
        const f = e.face, yy = e.state === 'dive' ? y - 4 : y - 2;
        px(x - 5, yy - 1, 10, 3, shirt); px(x + (f > 0 ? 4 : -7), yy - 1, 3, 3, e.skin);
        px(x + (f > 0 ? -7 : 4), yy, 3, 2, shorts); px(x + (f > 0 ? -9 : 7), yy, 2, 2, socks);
        return;
      }
      const step = Math.floor(e.frame) % 4, run = len(e.vx, e.vy) > .4;
      const l1 = run ? [0, 1, 0, -1][step] : 0;
      // Beine
      px(x - 2 + Math.max(0, l1), y - 3, 1, 2, '#e8c09a'); px(x + 1 - Math.max(0, -l1), y - 3, 1, 2, '#e8c09a');
      px(x - 2 + l1, y - 1, 2, 1, socks); px(x + 1 - l1, y - 1, 2, 1, socks);
      px(x - 2 + l1, y, 2, 1, '#111'); px(x + 1 - l1, y, 2, 1, '#111');
      // Hose
      px(x - 2, y - 5, 5, 2, shorts);
      // Trikot
      px(x - 2, y - 9, 5, 4, shirt);
      if (!isGK) {
        if (k.pat === 's') { px(x - 1, y - 9, 1, 4, trim); px(x + 1, y - 9, 1, 4, trim); }
        else if (k.pat === 'h') { px(x - 2, y - 8, 5, 1, trim); px(x - 2, y - 6, 5, 1, trim); }
        else if (k.pat === 'v') { px(x + 1, y - 9, 2, 4, trim); }
        else if (k.pat === 'x') { px(x - 2, y - 9, 1, 1, trim); px(x - 1, y - 8, 1, 1, trim); px(x, y - 7, 1, 1, trim); px(x + 1, y - 6, 1, 1, trim); }
        else px(x - 1, y - 9, 3, 1, trim);
      }
      // Arme
      const sw = run ? [1, 0, -1, 0][step] : 0;
      px(x - 3, y - 9 + Math.max(0, sw), 1, 3, shirt); px(x + 3, y - 9 + Math.max(0, -sw), 1, 3, shirt);
      px(x - 3, y - 6 + Math.max(0, sw), 1, 1, e.skin); px(x + 3, y - 6 + Math.max(0, -sw), 1, 1, e.skin);
      // Kopf
      px(x - 1, y - 12, 3, 3, e.skin); px(x - 1, y - 13, 3, 1, e.hair);
      px(x + (e.face < 0 ? -1 : 1), y - 12, 1, 1, e.hair);
    }
    function marker(e, txt, col) { const [x, y] = P(e.x, e.y, e.z); ctx.fillStyle = col; ctx.font = 'bold 8px monospace'; ctx.textAlign = 'center'; ctx.fillText(txt, Math.round(x), Math.round(y) - 15); }
    function ellipse(wx, wy, r, col, w = 1) { ctx.strokeStyle = col; ctx.lineWidth = w; ctx.beginPath(); for (let i = 0; i <= 20; i++) { const a = i / 20 * Math.PI * 2; const [x, y] = P(wx + Math.cos(a) * r, wy + Math.sin(a) * r); i ? ctx.lineTo(x, y) : ctx.moveTo(x, y); } ctx.stroke(); ctx.lineWidth = 1; }

    function draw(realDt) {
      // Kamera: Ball im Blick, Richtung Tor vorausschauen
      const tx = clamp(ball.x - 7, W / 2 / S - 8, PL - W / 2 / S + 4), ty = clamp(ball.y + 2, 8, PW - 2);
      const k = Math.min(1, realDt * 4);
      cam.x += (tx - cam.x) * k; cam.y += (ty - cam.y) * k;
      ctx.save();
      if (shake > 0) ctx.translate(Math.round(rand(-2, 2)), Math.round(rand(-2, 2)));
      drawPitch();
      drawGoal(true);
      // Markierungen am Boden
      if (ctl && !over) ellipse(ctl.x, ctl.y, .9, '#ffe14a');
      if (ring && ball.owner === null && !over) ellipse(ring[0], ring[1], 1.1 + Math.sin(gameT * 10) * .15, '#ffd23f', 2);
      // Flugbahn beim Zielen
      if (aim && canKick()) {
        const { ux, uy, t } = aimParams();
        const v = kickVel(ux, uy, t, flatMode, ctl.p);
        let hit = null, apex = 0;
        const q = { x: ball.x, y: ball.y, z: .11, vx: v.vx, vy: v.vy, vz: v.vz };
        for (let i = 0; i < 200; i++) {
          stepBall(q, 1 / 60); apex = Math.max(apex, q.z);
          if (i % 4 === 0) { const [a, b] = P(q.x, q.y, q.z); px(a, b, 1, 1, flatMode ? '#8fd0ff' : '#ffffff'); }
          if (!hit && apex > 2.3 && q.vz < 0 && q.z <= 1.9) hit = [q.x, q.y];
          if (q.x < -1 || (flatMode && i > 90) || (!flatMode && q.z === 0 && i > 20)) break;
        }
        if (hit) ellipse(hit[0], hit[1], 1.1, '#ffd23f', 2);
      }
      if (header?.target) { const [a, b] = P(header.target[0], header.target[1]); px(a - 2, b, 5, 1, '#ff4f5e'); px(a, b - 2, 1, 5, '#ff4f5e'); }
      // Ball-Schatten
      const [bsx, bsy] = P(ball.x, ball.y); px(bsx - 1, bsy, 3, 1, '#00000066');
      // Spieler + Ball nach Tiefe sortiert
      const list = [...ents.map(e => ({ y: e.y, e })), { y: ball.y + .01, b: true }].sort((a, b) => a.y - b.y);
      for (const it of list) {
        if (it.b) { const [x, y] = P(ball.x, ball.y, ball.z); px(x - 1, y - 2, 3, 3, '#111'); px(x - 1, y - 2, 2, 2, '#ffffff'); }
        else drawPlayer(it.e);
      }
      drawGoal(false);
      // Symbole über Köpfen
      if (!over) {
        if (alertT > 0) for (const e of mine) if (e.pos !== 'TW' && dist2(e, ball) < 16) marker(e, '!', Math.floor(gameT * 8) % 2 ? '#ff4f5e' : '#ffd23f');
        if (ctl && sprint) { const [x, y] = P(ctl.x, ctl.y); const d = ctl.runDir || [ -1, 0 ]; const ax = Math.round(x + d[0] * 3), ay = Math.round(y - 17); px(ax - 3, ay, 7, 2, '#ffd23f'); px(ax + (d[0] < 0 ? -4 : 4), ay - 1, 1, 4, '#ffd23f'); }
        else if (ctl) { const [x, y] = P(ctl.x, ctl.y, ctl.z); px(x - 2, y - 17, 5, 1, '#ffffff'); px(x - 1, y - 16, 3, 1, '#ffffff'); px(x, y - 15, 1, 1, '#ffffff'); }
      }
      ctx.restore();
      if (flash > 0) { ctx.fillStyle = `rgba(255,210,63,${Math.max(0, Math.sin(flash * 12)) * .18})`; ctx.fillRect(0, 0, W, H); }
      if (ts < 1 && !over) { ctx.fillStyle = '#00000018'; ctx.fillRect(0, 0, W, H); }
      // Minikarte
      mctx.fillStyle = '#2b7a2bdd'; mctx.fillRect(0, 0, 105, 68); mctx.strokeStyle = '#ffffff88'; mctx.strokeRect(.5, .5, 104, 67);
      mctx.beginPath(); mctx.moveTo(52.5, 0); mctx.lineTo(52.5, 68); mctx.stroke(); mctx.strokeRect(.5, 13.8, 16, 40.4);
      for (const e of ents) { mctx.fillStyle = e.team === 0 ? myKit.shirt : oppKit.shirt; mctx.fillRect(Math.round(e.x) - 1, Math.round(e.y) - 1, 3, 3); }
      mctx.fillStyle = '#fff'; mctx.fillRect(Math.round(ball.x) - 1, Math.round(ball.y) - 1, 2, 2);
      // HUD unten links
      if (ctl) { $h('.hud-name').textContent = ctl.p.name?.split(' ').pop()?.toUpperCase() || ''; $h('.hud-cond i').style.width = (ctl.p.cond ?? 100) + '%'; }
    }

    let raf, last = performance.now();
    function loop(now) {
      const real = Math.min(.05, (now - last) / 1000); last = now;
      ts = header ? .14 : aim ? .25 : 1;
      if (!over) update(real * ts);
      if (flash > 0) flash -= real; if (shake > 0) shake -= real;
      if (over) { stepBall(ball, real * .7); }
      draw(real);
      raf = requestAnimationFrame(loop);
    }
    raf = requestAnimationFrame(loop);
  });
}

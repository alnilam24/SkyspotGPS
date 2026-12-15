// Spielbare Torchance: Pixel-Spielfeld von oben, Wischen zum Passen/Schießen.
import { clamp, rand, gauss } from './util.js';
import { FORMATIONS } from './game.js';
import { sfx } from './audio.js';

const LW = 180, LH = 300, PPM = 4.5;            // logische Auflösung, Pixel pro Meter
const VW = LW / PPM, VH = LH / PPM;              // sichtbarer Ausschnitt in Metern
const PW = 68, PL = 105, GOAL_W = 7.32;
const G0 = PW / 2 - GOAL_W / 2, G1 = PW / 2 + GOAL_W / 2;
const OPP_FORM = FORMATIONS['4-4-2'].slots;

const dist = (a, b) => Math.hypot(a.x - b.x, a.y - b.y);
const norm = (x, y) => { const l = Math.hypot(x, y) || 1; return [x / l, y / l]; };

function similar(c1, c2) {
  const h = c => [1, 3, 5].map(i => parseInt(c.slice(i, i + 2), 16));
  const a = h(c1), b = h(c2);
  return Math.hypot(a[0] - b[0], a[1] - b[1], a[2] - b[2]) < 120;
}

/**
 * Spielt eine Chance. opts: { players:[{p, slot:[pos,x,d]}], colors:[a,b], opp:{str, colors}, minute, score:[a,b] }
 * Ergebnis: Promise<{ goal:boolean, scorer:id|null, how:string }>
 */
export function playChance(host, opts) {
  return new Promise(resolve => {
    host.innerHTML = `<div class="pitch-wrap">
      <canvas width="${LW}" height="${LH}" class="pitch"></canvas>
      <div class="hud"><span class="hud-score">${opts.score[0]} : ${opts.score[1]}</span><span class="hud-min">${opts.minute}'</span></div>
      <div class="hud-bar"><i></i></div>
      <div class="hud-hint">WISCHEN = PASS / SCHUSS</div>
      <div class="hud-big hidden"></div>
    </div>`;
    const cv = host.querySelector('canvas'), ctx = cv.getContext('2d');
    const bar = host.querySelector('.hud-bar i'), big = host.querySelector('.hud-big'), hint = host.querySelector('.hud-hint');

    // ── Aufbau der Szene
    const ballY = rand(48, 68), ballX = rand(12, 56);
    const shiftY = ballY - PL / 2;
    const myCol = opts.colors, oppCol = similar(opts.opp.colors[0], myCol[0]) ? [opts.opp.colors[1], opts.opp.colors[0]] : opts.opp.colors;
    const ents = [];
    for (const { p, slot } of opts.players) {
      if (!p) continue;
      const [pos, sx, d] = slot;
      const y = pos === 'TW' ? PL - 2 : clamp(PL - d * PL + shiftY, 6, PL - 4);
      ents.push({ team: 0, pos, x: sx * PW, y, hx: sx * PW, hy: y, tx: sx * PW, ty: y, p,
        spd: 4.2 + p.tmp / 28 + (p.trait === 'speed' ? .6 : 0), frame: Math.random() * 10, retarget: rand(0, 1) });
    }
    const os = opts.opp.str;
    for (const [pos, sx, d] of OPP_FORM) {
      const r = () => clamp(os + gauss() * 5, 25, 95);
      const e = { team: 1, pos, sx, d, x: 0, y: 0, tx: 0, ty: 0, abw: r(), tw: r(), spd: 4 + r() / 28, frame: Math.random() * 10, tried: false };
      oppBlockPos(e, ballX, ballY); e.x = e.tx; e.y = e.ty;
      ents.push(e);
    }
    // Ballführender: Feldspieler (MF/ST) am nächsten zum Ball
    const mine = ents.filter(e => e.team === 0 && e.pos !== 'TW');
    let carrier = mine.filter(e => e.pos !== 'AB').sort((a, b) => Math.hypot(a.x - ballX, a.y - ballY) - Math.hypot(b.x - ballX, b.y - ballY))[0] || mine[0];
    carrier.x = ballX; carrier.y = ballY;
    const ball = { x: ballX, y: ballY - .6, vx: 0, vy: 0, free: false, lastKicker: null, noCtl: 0, shot: false, gkTried: false };
    const gk = ents.find(e => e.team === 1 && e.pos === 'TW');

    let time = 14, over = false, aiming = null, scale = 1, cam = { x: 0, y: 0 }, t0 = performance.now(), flash = 0;
    sfx('whistle');

    // ── Eingabe
    const toLogical = ev => { const r = cv.getBoundingClientRect(); return { x: (ev.clientX - r.left) / r.width * LW, y: (ev.clientY - r.top) / r.height * LH }; };
    cv.onpointerdown = ev => { if (over || !carrier) return; cv.setPointerCapture(ev.pointerId); const p = toLogical(ev); aiming = { sx: p.x, sy: p.y, x: p.x, y: p.y }; hint.classList.add('hidden'); };
    cv.onpointermove = ev => { if (!aiming) return; const p = toLogical(ev); aiming.x = p.x; aiming.y = p.y; };
    cv.onpointerup = cv.onpointercancel = () => {
      if (!aiming) return;
      const dx = aiming.x - aiming.sx, dy = aiming.y - aiming.sy, len = Math.hypot(dx, dy);
      aiming = null;
      if (len > 8 && carrier && !over) kick(dx, dy, len);
    };

    function kick(dx, dy, len) {
      let [ux, uy] = norm(dx, dy);
      const power = clamp(len / 90, .25, 1);
      const p = carrier.p;
      // Schuss, wenn grob aufs Tor gezielt und nah genug
      const tToLine = uy < 0 ? (carrier.y) / -uy : Infinity;
      const hitX = carrier.x + ux * tToLine;
      const isShot = uy < -.2 && carrier.y < 38 && hitX > G0 - 6 && hitX < G1 + 6;
      let speed, rating, trait;
      if (isShot) { speed = 13 + power * (13 + p.sch / 8); rating = p.sch; trait = p.trait === 'sniper'; }
      else {
        speed = 7 + power * 17; rating = p.pas; trait = p.trait === 'maestro';
        // Zielhilfe: Mitspieler im Kegel von ±15°
        let best = null, bestA = .27;
        for (const e of ents) {
          if (e.team !== 0 || e === carrier || e.pos === 'TW') continue;
          const lx = e.x + (e.tx - e.x) * .25 - carrier.x, ly = e.y + (e.ty - e.y) * .25 - carrier.y;
          const a = Math.acos(clamp((lx * ux + ly * uy) / (Math.hypot(lx, ly) || 1), -1, 1));
          if (a < bestA && Math.hypot(lx, ly) < 40) { bestA = a; best = [lx, ly]; }
        }
        if (best) { const [bx, by] = norm(...best); [ux, uy] = norm(ux * .4 + bx * .6, uy * .4 + by * .6); }
      }
      const err = gauss() * (1 - rating / 110) * .2 * (.6 + power * .6) * (trait ? .55 : 1);
      const c = Math.cos(err), s = Math.sin(err);
      [ux, uy] = [ux * c - uy * s, ux * s + uy * c];
      ball.vx = ux * speed; ball.vy = uy * speed; ball.free = true; ball.shot = isShot; ball.gkTried = false;
      ball.lastKicker = carrier; ball.noCtl = .3;
      ents.forEach(e => e.tried = false);
      carrier = null;
      sfx(isShot ? 'shot' : 'kick');
    }

    function end(result) {
      if (over) return;
      over = true; aiming = null;
      const txt = { goal: 'TOR!', saved: 'GEHALTEN!', lost: 'BALL VERLOREN', out: 'VORBEI!', intercept: 'ABGEFANGEN', time: 'CHANCE VERTAN' }[result];
      big.textContent = txt; big.classList.remove('hidden'); big.classList.toggle('goal', result === 'goal');
      sfx(result === 'goal' ? 'goal' : 'miss');
      if (result === 'goal') flash = 1.6;
      setTimeout(() => { cancelAnimationFrame(raf); resolve({ goal: result === 'goal', scorer: result === 'goal' ? ball.lastKicker?.p.id : null, how: result }); }, result === 'goal' ? 2200 : 1500);
    }

    // ── KI
    function oppBlockPos(e, bx, by) {
      if (e.pos === 'TW') { e.tx = PW / 2 + (bx - PW / 2) * .3; e.ty = 1.2; return; }
      const depth = clamp(by + 4, 18, 70);
      e.ty = clamp(e.d * depth * .95 + 2, 4, by + 8);
      e.tx = clamp(e.sx * PW * .72 + PW * .14 + (bx - PW / 2) * .35, 2, PW - 2);
    }

    function update(dt) {
      time -= dt;
      if (time <= 0 && !over) return end('time');
      const bx = ball.x, by = ball.y;
      const opps = ents.filter(e => e.team === 1 && e.pos !== 'TW');
      // nächster Gegner presst
      const presser = opps.slice().sort((a, b) => Math.hypot(a.x - bx, a.y - by) - Math.hypot(b.x - bx, b.y - by))[0];
      const attackers = ents.filter(e => e.team === 0 && e.pos !== 'TW');

      for (const e of ents) {
        e.frame += dt * 10;
        if (e === carrier) continue;
        if (e.team === 1) {
          if (e.pos === 'TW') {
            const d = Math.hypot(bx - PW / 2, by);
            e.tx = clamp(PW / 2 + (bx - PW / 2) * .45, G0 - 1, G1 + 1);
            e.ty = clamp(1 + (d < 20 ? (20 - d) / 4 : 0), 1, 6);
            if (ball.free && ball.shot) { // auf Schusslinie
              const t = ball.vy < 0 ? (ball.y - e.y) / -ball.vy : 0;
              e.tx = clamp(ball.x + ball.vx * t, G0 - 1.5, G1 + 1.5);
            }
          } else if (e === presser) { e.tx = bx; e.ty = by; }
          else {
            oppBlockPos(e, bx, by);
            // nächsten Angreifer decken
            let near = null, nd = 9;
            for (const a of attackers) { const d = dist(a, e); if (d < nd) { nd = d; near = a; } }
            if (near) { e.tx = e.tx * .4 + (near.x + (PW / 2 - near.x) * .08) * .6; e.ty = e.ty * .4 + (near.y - 1.8) * .6; }
          }
        } else {
          // eigene Spieler: Laufwege in den freien Raum
          e.retarget -= dt;
          if (e.retarget <= 0) {
            e.retarget = rand(1.2, 2.4);
            const ahead = e.pos === 'ST' ? rand(10, 20) : e.pos === 'MF' ? rand(2, 12) : rand(-14, -6);
            e.tx = clamp(e.hx + rand(-6, 6) + (bx - PW / 2) * .25, 3, PW - 3);
            e.ty = e.pos === 'AB' ? clamp(by + 14, 30, PL - 4) : clamp(by - ahead, 7, PL - 4);
            if (e.pos === 'ST') e.ty = clamp(Math.min(e.ty, 22 + rand(-6, 6)), 7, PL);
          }
        }
      }
      // freier Ball: Nächste laufen hin
      if (ball.free) {
        const stopT = Math.hypot(ball.vx, ball.vy) / 7;
        const px = ball.x + ball.vx * stopT * .5, py = ball.y + ball.vy * stopT * .5;
        const chaser = attackers.filter(a => a !== ball.lastKicker || ball.noCtl <= 0).sort((a, b) => Math.hypot(a.x - px, a.y - py) - Math.hypot(b.x - px, b.y - py))[0];
        if (chaser) { chaser.tx = px; chaser.ty = py; chaser.retarget = .3; }
      }
      // Bewegung
      for (const e of ents) {
        if (e === carrier) continue;
        const dx = e.tx - e.x, dy = e.ty - e.y, d = Math.hypot(dx, dy);
        const sp = e.team === 1 && e === presser ? e.spd * .95 : e.spd * (d < 3 ? .5 : .85);
        if (d > .15) { const m = Math.min(d, sp * dt); e.x += dx / d * m; e.y += dy / d * m; e.vx = dx / d; e.vy = dy / d; }
        else { e.vx = 0; e.vy = 0; }
      }
      // Ballführender dribbelt Richtung Tor
      if (carrier) {
        let [gx, gy] = norm(PW / 2 - carrier.x, (carrier.y < 14 ? 3 : 0) - carrier.y);
        for (const o of ents) {
          if (o.team !== 1) continue;
          const dx = carrier.x - o.x, dy = carrier.y - o.y, d = Math.hypot(dx, dy);
          if (d < 7 && dy > -2) { gx += dx / d * (7 - d) / 4; gy += dy / d * (7 - d) / 9; }
        }
        [gx, gy] = norm(gx, gy);
        if (carrier.y < 6 && Math.abs(carrier.x - PW / 2) < 10) { gx *= .2; gy = 0; }
        const sp = carrier.spd * .82;
        carrier.x = clamp(carrier.x + gx * sp * dt, 1, PW - 1);
        carrier.y = clamp(carrier.y + gy * sp * dt, 1.5, PL - 1);
        carrier.vx = gx; carrier.vy = gy;
        ball.x = carrier.x + gx * .7; ball.y = carrier.y + gy * .7 - .3;
        // Zweikampf
        if (presser && dist(presser, carrier) < 1.1) {
          const p = carrier.p;
          const rate = 1.6 * presser.abw / (presser.abw + p.tmp * .6 + p.pas * .4);
          if (Math.random() < rate * dt) { sfx('tackle'); return end('lost'); }
        }
      } else if (ball.free) {
        ball.x += ball.vx * dt; ball.y += ball.vy * dt;
        const sp = Math.hypot(ball.vx, ball.vy), ns = Math.max(0, sp - 7 * dt);
        if (sp > 0) { ball.vx *= ns / sp; ball.vy *= ns / sp; }
        ball.noCtl -= dt;
        // Tor / Aus
        if (ball.y <= 0) { if (ball.x > G0 + .15 && ball.x < G1 - .15) return end('goal'); return end('out'); }
        if (ball.x < 0 || ball.x > PW || ball.y > PL) return end('out');
        // Torwart
        if (!ball.gkTried && Math.hypot(ball.x - gk.x, ball.y - gk.y) < 2.3 + gk.tw / 60 && ball.vy < 0) {
          ball.gkTried = true;
          const lat = Math.abs(ball.x - gk.x);
          const pSave = clamp(.95 - (ns - 10) * .033 + (gk.tw - 60) / 120 - lat * .14, .05, .96);
          if (Math.random() < pSave) { sfx('save'); gk.x = ball.x; gk.y = ball.y; ball.vx = ball.vy = 0; return end('saved'); }
        }
        // Annahme / Abfangen
        for (const e of ents) {
          if (e.pos === 'TW') continue;
          const d = Math.hypot(e.x - ball.x, e.y - ball.y);
          if (e.team === 0 && d < 1.4 && ns < 22 && (e !== ball.lastKicker || ball.noCtl <= 0)) {
            carrier = e; ball.free = false; ball.shot = false; ball.vx = ball.vy = 0; sfx('trap'); break;
          }
          if (e.team === 1 && d < 1.2 && !e.tried) {
            e.tried = true;
            const pInt = clamp(.75 - (ns - 6) * .035, .12, .85) * (e.abw / 75);
            if (Math.random() < pInt) { sfx('tackle'); return end('intercept'); }
          }
        }
        if (ns === 0 && !carrier) {
          // liegender Ball: wer zuerst da ist
          const nearO = opps.some(o => Math.hypot(o.x - ball.x, o.y - ball.y) < 1);
          if (nearO) return end('intercept');
        }
      }
    }

    // ── Zeichnen
    const px = (x) => Math.round((x - cam.x) * PPM), py = (y) => Math.round((y - cam.y) * PPM);
    function drawPitch() {
      for (let y = -10; y < PL + 10; y += 6) {
        ctx.fillStyle = Math.floor((y + 10) / 6) % 2 ? '#3f9a3f' : '#378b37';
        ctx.fillRect(0, py(y), LW, Math.ceil(6 * PPM));
      }
      ctx.fillStyle = '#2d742d';
      ctx.fillRect(0, 0, Math.max(0, px(0)), LH); ctx.fillRect(px(PW), 0, LW, LH);
      ctx.fillRect(0, 0, LW, Math.max(0, py(0) - 1));
      ctx.strokeStyle = '#e9f5e9'; ctx.lineWidth = 1;
      const rect = (x, y, w, h) => ctx.strokeRect(px(x) + .5, py(y) + .5, Math.round(w * PPM), Math.round(h * PPM));
      rect(0, 0, PW, PL);
      rect(PW / 2 - 20.16, 0, 40.32, 16.5);
      rect(PW / 2 - 9.16, 0, 18.32, 5.5);
      ctx.beginPath(); ctx.moveTo(px(0), py(PL / 2) + .5); ctx.lineTo(px(PW), py(PL / 2) + .5); ctx.stroke();
      ctx.beginPath(); ctx.arc(px(PW / 2), py(PL / 2), 9.15 * PPM, 0, Math.PI * 2); ctx.stroke();
      ctx.beginPath(); ctx.arc(px(PW / 2), py(11), 9.15 * PPM, .2 * Math.PI, .8 * Math.PI); ctx.stroke();
      ctx.fillStyle = '#e9f5e9'; ctx.fillRect(px(PW / 2) - 1, py(11) - 1, 2, 2);
      // Tor mit Netz
      const gx0 = px(G0), gx1 = px(G1), gy = py(0);
      ctx.fillStyle = '#ffffff22';
      for (let x = gx0; x <= gx1; x += 2) ctx.fillRect(x, gy - 9, 1, 9);
      for (let y = gy - 9; y < gy; y += 2) ctx.fillRect(gx0, y, gx1 - gx0, 1);
      ctx.fillStyle = '#ffffff';
      ctx.fillRect(gx0 - 1, gy - 10, 2, 11); ctx.fillRect(gx1 - 1, gy - 10, 2, 11); ctx.fillRect(gx0 - 1, gy - 10, gx1 - gx0 + 2, 2);
    }
    function drawPlayer(e) {
      const x = px(e.x), y = py(e.y), cols = e.team === 0 ? myCol : oppCol;
      const moving = Math.hypot(e.vx || 0, e.vy || 0) > .1, f = moving ? Math.floor(e.frame) % 2 : 0;
      ctx.fillStyle = '#00000044'; ctx.fillRect(x - 3, y + 1, 7, 2);
      ctx.fillStyle = '#1b1b1b'; ctx.fillRect(x - 2 + (f ? 0 : 1), y - 1, 1, 2); ctx.fillRect(x + 1 - (f ? 0 : 1), y - 1, 1, 2);
      ctx.fillStyle = e.pos === 'TW' ? (e.team === 0 ? '#2ad1a0' : '#f2e02e') : cols[1]; ctx.fillRect(x - 2, y - 3, 5, 2);
      ctx.fillStyle = e.pos === 'TW' ? (e.team === 0 ? '#2ad1a0' : '#f2e02e') : cols[0]; ctx.fillRect(x - 3, y - 8, 7, 5);
      ctx.fillStyle = '#f0c8a0'; ctx.fillRect(x - 1, y - 11, 3, 3);
      ctx.fillStyle = '#4a2c14'; ctx.fillRect(x - 1, y - 12, 3, 1);
    }
    function draw(real) {
      // Kamera folgt dem Ball (Tor bleibt im Blick)
      const tx = clamp(ball.x - VW / 2, -3, PW + 3 - VW), ty = clamp(ball.y - VH * .55, -5, PL - VH);
      cam.x += (tx - cam.x) * Math.min(1, real * 5); cam.y += (ty - cam.y) * Math.min(1, real * 5);
      drawPitch();
      const sorted = [...ents].sort((a, b) => a.y - b.y);
      for (const e of sorted) drawPlayer(e);
      if (carrier) { ctx.fillStyle = '#ffe14a'; const x = px(carrier.x), y = py(carrier.y); ctx.fillRect(x - 1, y - 16, 3, 2); ctx.fillRect(x, y - 14, 1, 1); }
      // Ball
      ctx.fillStyle = '#00000055'; ctx.fillRect(px(ball.x) - 1, py(ball.y) + 1, 3, 1);
      ctx.fillStyle = '#ffffff'; ctx.fillRect(px(ball.x) - 1, py(ball.y) - 1, 2, 2);
      // Zielpfeil
      if (aiming && carrier) {
        const dx = aiming.x - aiming.sx, dy = aiming.y - aiming.sy, len = Math.hypot(dx, dy);
        if (len > 4) {
          const [ux, uy] = norm(dx, dy), L = 10 + clamp(len / 90, .25, 1) * 40;
          const sx = px(carrier.x), sy = py(carrier.y) - 4;
          ctx.fillStyle = '#ffe14a';
          for (let i = 6; i < L; i += 4) ctx.fillRect(Math.round(sx + ux * i) - 1, Math.round(sy + uy * i) - 1, 2, 2);
          ctx.fillRect(Math.round(sx + ux * L) - 2, Math.round(sy + uy * L) - 2, 4, 4);
        }
      }
      if (flash > 0) { ctx.fillStyle = `rgba(255,225,74,${(Math.sin(flash * 20) + 1) * .12})`; ctx.fillRect(0, 0, LW, LH); }
    }

    let raf, last = performance.now();
    function loop(now) {
      const real = Math.min(.05, (now - last) / 1000); last = now;
      scale = aiming ? .3 : 1;
      if (!over) update(real * scale);
      if (flash > 0) flash -= real;
      draw(real);
      bar.style.width = clamp(time / 14 * 100, 0, 100) + '%';
      raf = requestAnimationFrame(loop);
    }
    // Kamera direkt richtig setzen
    cam.x = clamp(ball.x - VW / 2, -3, PW + 3 - VW); cam.y = clamp(ball.y - VH * .55, -5, PL - VH);
    raf = requestAnimationFrame(loop);
  });
}

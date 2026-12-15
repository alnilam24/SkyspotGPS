// 8-Bit-Soundeffekte mit WebAudio (keine Dateien nötig)
let ac = null;
let muted = localStorage.getItem('pixelkicker.mute') === '1';
export const isMuted = () => muted;
export function toggleMute() { muted = !muted; localStorage.setItem('pixelkicker.mute', muted ? '1' : '0'); return muted; }
export function unlockAudio() { if (!ac) { try { ac = new (window.AudioContext || window.webkitAudioContext)(); } catch {} } ac?.resume?.(); }

function tone(freq, dur, type = 'square', vol = .08, when = 0, slide = 0) {
  if (!ac || muted) return;
  const t = ac.currentTime + when, o = ac.createOscillator(), g = ac.createGain();
  o.type = type; o.frequency.setValueAtTime(freq, t);
  if (slide) o.frequency.linearRampToValueAtTime(freq + slide, t + dur);
  g.gain.setValueAtTime(vol, t); g.gain.exponentialRampToValueAtTime(.0001, t + dur);
  o.connect(g).connect(ac.destination); o.start(t); o.stop(t + dur + .02);
}
function noise(dur, vol = .1, when = 0) {
  if (!ac || muted) return;
  const len = Math.floor(ac.sampleRate * dur), buf = ac.createBuffer(1, len, ac.sampleRate), d = buf.getChannelData(0);
  for (let i = 0; i < len; i++) d[i] = (Math.random() * 2 - 1) * (1 - i / len);
  const s = ac.createBufferSource(), g = ac.createGain(); s.buffer = buf; g.gain.value = vol;
  s.connect(g).connect(ac.destination); s.start(ac.currentTime + when);
}

export function sfx(name) {
  switch (name) {
    case 'kick': tone(220, .06, 'square', .07); noise(.04, .05); break;
    case 'shot': tone(160, .1, 'square', .09, 0, -80); noise(.08, .09); break;
    case 'trap': tone(330, .04, 'triangle', .06); break;
    case 'tackle': noise(.12, .12); tone(110, .1, 'sawtooth', .05); break;
    case 'save': noise(.1, .1); tone(440, .08, 'square', .06, 0, -200); break;
    case 'whistle': tone(2100, .12, 'sine', .05); tone(2300, .25, 'sine', .05, .14); break;
    case 'goal': [523, 659, 784, 1047, 784, 1047].forEach((f, i) => tone(f, .14, 'square', .07, i * .11)); noise(1.2, .04, .1); break;
    case 'miss': tone(300, .15, 'triangle', .06, 0, -120); tone(200, .25, 'triangle', .06, .15, -60); break;
    case 'click': tone(880, .03, 'square', .04); break;
    case 'oppgoal': tone(220, .2, 'sawtooth', .05); tone(165, .35, 'sawtooth', .05, .2); break;
    case 'header': tone(260, .05, 'triangle', .07); noise(.03, .05); break;
    case 'slide': noise(.25, .09); break;
    case 'post': tone(1250, .25, 'triangle', .07, 0, -300); tone(1870, .2, 'sine', .04); break;
    case 'alert': tone(990, .05, 'square', .05); tone(1320, .07, 'square', .05, .06); break;
    case 'crowd': noise(.9, .03); break;
    case 'win': [392, 523, 659, 784].forEach((f, i) => tone(f, .18, 'square', .07, i * .15)); break;
  }
}

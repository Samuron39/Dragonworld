// Makes Dragonworld\Media\wedding.mp3: the tune of the wedding banner
// (Modules\Achievements.lua, CheckWeddings).
//
//   node tools\make_wedding_tune.js <path to lamejs's lame.all.js> [output file]
//
// The tune is the opening of the Bridal Chorus from Richard Wagner's
// Lohengrin (1850), "Here comes the bride": two phrases and a held chord,
// set as a small fanfare for a fantasy orchestra. Horns carry the melody,
// with trumpets on top from the second phrase; strings hold the chords;
// timpani mark the beats and roll into the last chord, which rings with
// bells and a cymbal in a large hall. About seven seconds.
//
// The music is in the public domain, and the sound is made here from
// nothing but the notes, so the file is the addon's own and under its
// licence. Every instrument is built from sine waves: a note and its
// overtones, brighter the louder it is played, several players a little out
// of tune with each other. (A first version let the waver of each note grow
// with the note's length, which made long notes sour; here every player
// keeps its own phase, so the pitch stays where it is put.)
//
// An mp3 needs an encoder, and the repository has none: lamejs (LGPL-3.0,
// npm) is used only to write the file and is not part of the addon. Get it
// into a folder of its own, outside the repository, with
//   npm install --prefix <folder> lamejs@1.2.1 --ignore-scripts
// and give the path to <folder>\node_modules\lamejs\lame.all.js.

const fs = require("fs");
const path = require("path");

const encoderFile = process.argv[2];
const outFile = process.argv[3] || path.join(__dirname, "..", "Dragonworld", "Media", "wedding.mp3");
if (!encoderFile || !fs.existsSync(encoderFile)) {
  console.error("usage: node tools\\make_wedding_tune.js <path to lame.all.js> [output file]");
  process.exit(1);
}
// lame.all.js is written for a web page: it defines the function lamejs and
// hangs the encoder on it.
const lamejs = new Function(fs.readFileSync(encoderFile, "utf8") + "\nreturn lamejs;")();

const RATE = 44100;
const BEAT = 0.6;       // seconds for a quarter note: a stately walk
const LEAD = 0.05;      // silence before the first note
const LAST_BEAT = 8.6;  // where the last chord is let go
const TAIL = 2.6;       // seconds for the hall to ring out
const PEAK = 0.7;       // of full scale

const total = Math.ceil((LEAD + LAST_BEAT * BEAT + TAIL) * RATE);
const left = new Float64Array(total), right = new Float64Array(total);
const at = (beat) => LEAD + beat * BEAT;

// The same "random" numbers every run, so the file is the same every time.
let seed = 20261201;
function rnd() {
  seed = (seed + 0x6d2b79f5) | 0;
  let x = Math.imul(seed ^ (seed >>> 15), 1 | seed);
  x = (x + Math.imul(x ^ (x >>> 7), 61 | x)) ^ x;
  return ((x ^ (x >>> 14)) >>> 0) / 4294967296;
}

const freq = (midi) => 440 * Math.pow(2, (midi - 69) / 12);
const cents = (c) => Math.pow(2, c / 1200);
const pan = (p) => [Math.cos((p + 1) * Math.PI / 4), Math.sin((p + 1) * Math.PI / 4)];

// One player holding one note. The tone is the note and its overtones; how
// many of them sound follows how loud the note is at that moment
// (o.bright), which is what makes brass bloom. The pitch is kept as a phase
// that is stepped forward sample by sample, so a scoop into the note and a
// vibrato stay as small as they are set.
function player(o) {
  const from = Math.round(o.start * RATE);
  const hold = Math.round(o.length * RATE);
  const attack = Math.max(1, Math.round(o.attack * RATE));
  const release = Math.max(1, Math.round(o.release * RATE));
  const decay = Math.max(1, Math.round((o.decay || 0.3) * RATE));
  const count = Math.min(o.harmonics, Math.floor(0.42 * RATE / o.freq));
  const base = [];
  let norm = 0;
  for (let k = 1; k <= count; k++) {
    base[k] = Math.pow(k, -o.slope);
    norm += base[k];
  }
  const [gl, gr] = pan(o.pan);
  const tune = cents(o.detune || 0);
  const vibPhase = rnd() * 2 * Math.PI;
  let phase = rnd() * 2 * Math.PI;
  let level = 0, letGo = 0;
  for (let i = 0; i < hold + release && from + i < total; i++) {
    const t = i / RATE;
    if (i < hold) {
      if (i < attack) {
        const x = i / attack;
        level = x * x * (3 - 2 * x);
      } else {
        level = 1 - (1 - o.sustain) * Math.min(1, (i - attack) / decay);
      }
      letGo = level;
    } else {
      const x = (i - hold) / release;
      level = letGo * (1 - x) * (1 - x);
    }
    const scoop = o.scoop ? cents(-o.scoop * Math.exp(-t / 0.035)) : 1;
    const vib = o.vibDepth ? o.vibDepth * Math.min(1, Math.max(0, (t - o.vibDelay) / 0.3)) : 0;
    phase += 2 * Math.PI * o.freq * tune * scoop * (1 + vib * Math.sin(2 * Math.PI * o.vibRate * t + vibPhase)) / RATE;
    const cut = o.bright(level);
    let sample = 0;
    for (let k = 1; k <= count; k++) {
      const x = k / cut;
      sample += base[k] / (1 + (o.sharp ? x * x * x * x : x * x)) * Math.sin(k * phase);
    }
    const value = o.gain * level * sample / norm;
    left[from + i] += value * gl;
    right[from + i] += value * gr;
  }
}

// The sections of the orchestra: several players on each note.
function horns(midi, beat, beats, gain) {
  [[-5, -0.4], [0, -0.25], [6, -0.1]].forEach(([detune, where]) => player({
    freq: freq(midi), start: at(beat), length: beats * BEAT, gain, pan: where, detune,
    attack: 0.05, decay: 0.25, sustain: 0.84, release: 0.18, harmonics: 12, slope: 0.8, sharp: true,
    bright: (level) => 2.5 + 7.0 * level * level, scoop: 30, vibRate: 5.1, vibDepth: 0.003, vibDelay: 0.4,
  }));
}
function trumpets(midi, beat, beats, gain) {
  [[-4, 0.2], [5, 0.38]].forEach(([detune, where]) => player({
    freq: freq(midi), start: at(beat), length: beats * BEAT, gain, pan: where, detune,
    attack: 0.03, decay: 0.2, sustain: 0.86, release: 0.14, harmonics: 14, slope: 0.7, sharp: true,
    bright: (level) => 3.0 + 10.0 * level * level, scoop: 22, vibRate: 5.4, vibDepth: 0.0035, vibDelay: 0.35,
  }));
}
function strings(midi, beat, beats, gain, centre) {
  [[-11, -0.45], [-5, 0.25], [0, 0], [6, -0.25], [12, 0.45]].forEach(([detune, where]) => player({
    freq: freq(midi), start: at(beat), length: beats * BEAT, gain, pan: Math.max(-0.9, Math.min(0.9, (centre || 0) + where)), detune,
    attack: 0.16, decay: 0.3, sustain: 0.95, release: 0.4, harmonics: 12, slope: 1.0, sharp: false,
    bright: () => 8, vibRate: 5.3 + rnd() * 0.6, vibDepth: 0.003, vibDelay: 0.2,
  }));
}

// A kettledrum: a low note whose overtones die away faster than it does,
// with the thud of the stick at the start.
function timpani(midi, beat, gain) {
  const from = Math.round(at(beat) * RATE);
  const f = freq(midi);
  const partials = [[1, 1, 0.5], [1.5, 0.5, 0.32], [1.98, 0.28, 0.22], [2.44, 0.14, 0.16]];
  const phases = partials.map(() => 0);
  const [gl, gr] = pan(0.15);
  let thud = 0;
  for (let i = 0; i < 1.8 * RATE && from + i < total; i++) {
    const t = i / RATE;
    const glide = 1 + 0.06 * Math.exp(-t / 0.02);
    let sample = 0;
    partials.forEach(([ratio, amount, life], k) => {
      phases[k] += 2 * Math.PI * f * ratio * glide / RATE;
      sample += amount * Math.exp(-t / life) * Math.sin(phases[k]);
    });
    thud += 0.2 * ((rnd() * 2 - 1) - thud);
    sample += 1.5 * thud * Math.exp(-t / 0.012);
    const value = gain * Math.min(1, t / 0.002) * sample;
    left[from + i] += value * gl;
    right[from + i] += value * gr;
  }
}

// A bell (after Jean-Claude Risset's): overtones that are not in tune with
// each other, each dying away at its own pace.
function bell(midi, beat, seconds, gain, where) {
  const from = Math.round(at(beat) * RATE);
  const f = freq(midi);
  const partials = [[0.56, 0, 1, 1], [0.56, 1, 0.67, 0.9], [0.92, 0, 1, 0.65], [0.92, 1.7, 1.8, 0.55], [1.19, 0, 2.67, 0.325],
    [1.7, 0, 1.67, 0.35], [2, 0, 1.46, 0.25], [2.74, 0, 1.33, 0.2], [3, 0, 1.33, 0.15], [3.76, 0, 1, 0.1], [4.07, 0, 1.33, 0.075]];
  const [gl, gr] = pan(where);
  for (let i = 0; i < seconds * RATE && from + i < total; i++) {
    const t = i / RATE;
    let sample = 0;
    for (const [ratio, shift, amount, life] of partials) {
      sample += amount * Math.pow(2, -10 * t / (seconds * life)) * Math.sin(2 * Math.PI * (f * ratio + shift) * t);
    }
    const value = gain * Math.min(1, t / 0.003) * sample / 14;
    left[from + i] += value * gl;
    right[from + i] += value * gr;
  }
}

// A cymbal: hiss with the low end taken out, dying away.
function cymbal(beat, gain) {
  const from = Math.round(at(beat) * RATE);
  let lowL = 0, lowR = 0;
  for (let i = 0; i < 2.4 * RATE && from + i < total; i++) {
    const t = i / RATE;
    const a = rnd() * 2 - 1, b = rnd() * 2 - 1;
    lowL += 0.3 * (a - lowL);
    lowR += 0.3 * (b - lowR);
    const level = gain * Math.min(1, t / 0.006) * Math.exp(-t / 0.7);
    left[from + i] += level * (a - lowL);
    right[from + i] += level * (b - lowR);
  }
}

// Notes by MIDI number (69 = the A above middle C).
const Bb1 = 34, F2 = 41, Bb2 = 46, F3 = 53, A3 = 57, Bb3 = 58, C4 = 60, D4 = 62, Eb4 = 63, F4 = 65, A4 = 69, Bb4 = 70, C5 = 72, D5 = 74, F5 = 77;

// "Here comes the bride": the horns, at an easy loudness.
horns(F4, 0, 0.95, 0.2);
horns(Bb4, 1, 0.72, 0.23);
horns(Bb4, 1.75, 0.24, 0.22);
horns(Bb4, 2, 1.95, 0.24);
horns(Bb3, 2, 1.95, 0.09);
// "all dressed in white": louder, with the trumpets.
horns(F4, 4, 0.95, 0.23);
horns(C5, 5, 0.72, 0.27);
horns(A4, 5.75, 0.24, 0.26);
trumpets(C5, 5, 0.72, 0.1);
trumpets(A4, 5.75, 0.24, 0.1);
// The last chord: everyone.
horns(Bb4, 6, LAST_BEAT - 6, 0.3);
horns(Bb3, 6, LAST_BEAT - 6, 0.13);
trumpets(Bb4, 6, LAST_BEAT - 6, 0.12);
trumpets(D5, 6, LAST_BEAT - 6, 0.11);
trumpets(F5, 6, LAST_BEAT - 6, 0.1);

// The strings under it: F, B flat, F with its seventh, B flat.
const STRING = 0.036, LOW = 0.034;
[[F3, STRING], [C4, STRING], [F2, LOW]].forEach(([note, gain]) => strings(note, 0, 1, gain, note < 50 ? 0.2 : -0.1));
[[F3, STRING], [Bb3, STRING], [D4, STRING], [F4, STRING], [Bb2, LOW]].forEach(([note, gain]) => strings(note, 1, 3, gain, note < 50 ? 0.2 : -0.1));
[[F3, STRING], [A3, STRING], [C4, STRING], [F2, LOW]].forEach(([note, gain]) => strings(note, 4, 1, gain, note < 50 ? 0.2 : -0.1));
[[F3, STRING], [A3, STRING], [C4, STRING], [Eb4, STRING], [F2, LOW]].forEach(([note, gain]) => strings(note, 5, 1, gain, note < 50 ? 0.2 : -0.1));
[[F3, 0.044], [Bb3, 0.044], [D4, 0.044], [F4, 0.044], [Bb4, 0.04], [Bb2, 0.04], [Bb1, 0.03]]
  .forEach(([note, gain]) => strings(note, 6, LAST_BEAT - 6, gain, note < 50 ? 0.2 : -0.1));

// The drums: on the beats, and a roll into the last chord.
timpani(F2, 0, 0.08);
timpani(Bb2, 1, 0.16);
timpani(Bb2, 2, 0.13);
timpani(F2, 4, 0.1);
timpani(F2, 5, 0.15);
for (let hit = 0; hit < 6; hit++) {
  timpani(F2, 5.5 + hit / 12, 0.04 + 0.02 * hit);
}
timpani(Bb2, 6, 0.24);

// Bells and a cymbal on the last chord, and one bell on "bride".
bell(Bb4, 2, 2.2, 0.16, -0.5);
bell(Bb4, 6, 3.6, 0.4, -0.45);
bell(F5, 6.02, 3.2, 0.3, 0.45);
cymbal(6, 0.06);

// A hall around it (Freeverb: echoes that feed themselves and lose their
// brightness, then four that smear), a little different for each ear.
function hall(input, spread) {
  const out = new Float64Array(input.length);
  for (const size of [1116, 1188, 1277, 1356, 1422, 1491, 1557, 1617]) {
    const buffer = new Float64Array(size + spread);
    let index = 0, store = 0;
    for (let i = 0; i < input.length; i++) {
      const echo = buffer[index];
      store = echo * 0.78 + store * 0.22;
      buffer[index] = input[i] + store * 0.92;
      index = (index + 1) % buffer.length;
      out[i] += echo;
    }
  }
  for (const size of [556, 441, 341, 225]) {
    const buffer = new Float64Array(size + spread);
    let index = 0;
    for (let i = 0; i < out.length; i++) {
      const echo = buffer[index];
      const value = out[i];
      out[i] = echo - value;
      buffer[index] = value + echo * 0.5;
      index = (index + 1) % buffer.length;
    }
  }
  return out;
}
const rms = (signal) => Math.sqrt(signal.reduce((sum, x) => sum + x * x, 0) / signal.length);
const middle = new Float64Array(total);
for (let i = 0; i < total; i++) middle[i] = (left[i] + right[i]) / 2;
const hallL = hall(middle, 0), hallR = hall(middle, 23);
const wet = 0.5 * rms(middle) / rms(hallL);

for (let i = 0; i < total; i++) {
  left[i] += wet * hallL[i];
  right[i] += wet * hallR[i];
}
// The level is set from how loud the loudest half second is, not from the
// one loudest instant (a drum), and what then goes over the top is rounded
// off rather than cut.
let fullest = 0;
for (let from = 0; from + RATE / 2 <= total; from += Math.round(RATE / 10)) {
  let sum = 0;
  for (let i = from; i < from + RATE / 2; i++) sum += left[i] * left[i] + right[i] * right[i];
  fullest = Math.max(fullest, Math.sqrt(sum / RATE));
}
const loudest = fullest / 0.22 * PEAK;
const round = (x) => {
  const size = Math.abs(x);
  return size <= 0.7 ? x : Math.sign(x) * (0.7 + 0.28 * Math.tanh((size - 0.7) / 0.28));
};
// Fade the very end out, so the file does not stop with a click.
const fade = Math.round(0.6 * RATE);
const pcmL = new Int16Array(total), pcmR = new Int16Array(total);
for (let i = 0; i < total; i++) {
  const end = i > total - fade ? (total - i) / fade : 1;
  pcmL[i] = Math.round(round((left[i] / loudest) * PEAK) * end * 32767);
  pcmR[i] = Math.round(round((right[i] / loudest) * PEAK) * end * 32767);
}

const encoder = new lamejs.Mp3Encoder(2, RATE, 160);
const pieces = [];
for (let i = 0; i < total; i += 1152) {
  const piece = encoder.encodeBuffer(pcmL.subarray(i, i + 1152), pcmR.subarray(i, i + 1152));
  if (piece.length > 0) pieces.push(Buffer.from(piece));
}
const last = encoder.flush();
if (last.length > 0) pieces.push(Buffer.from(last));
const mp3 = Buffer.concat(pieces);
fs.mkdirSync(path.dirname(outFile), { recursive: true });
fs.writeFileSync(outFile, mp3);

// What was made, so it can be checked without ears: the length, how loud it
// is half second by half second, how the sound is spread from low to high,
// and that the file starts as an mp3 does.
const seconds = total / RATE;
const loudness = [];
for (let s = 0; s < seconds; s += 0.5) {
  let sum = 0, n = 0;
  for (let i = Math.round(s * RATE); i < Math.min(total, Math.round((s + 0.5) * RATE)); i++) { sum += pcmL[i] * pcmL[i]; n++; }
  loudness.push((Math.sqrt(sum / n) / 32767).toFixed(2));
}
let low = 0, lowSum = 0, midSum = 0, highSum = 0, mid = 0;
for (let i = 0; i < total; i++) {
  const x = pcmL[i] / 32767;
  low += 0.028 * (x - low);          // below about 200 Hz
  mid += 0.25 * (x - mid);           // below about 2 kHz
  lowSum += low * low;
  midSum += (mid - low) * (mid - low);
  highSum += (x - mid) * (x - mid);
}
const all = lowSum + midSum + highSum;
function strength(hz, fromBeat, toBeat) {
  const from = Math.round(at(fromBeat) * RATE), to = Math.round(at(toBeat) * RATE);
  let re = 0, im = 0;
  for (let i = from; i < to; i++) {
    const window = 0.5 - 0.5 * Math.cos(2 * Math.PI * (i - from) / (to - from));
    re += window * pcmL[i] * Math.cos(2 * Math.PI * hz * i / RATE);
    im += window * pcmL[i] * Math.sin(2 * Math.PI * hz * i / RATE);
  }
  return Math.sqrt(re * re + im * im);
}
const tuning = [["F4", F4, 0.2, 0.9], ["Bb4", Bb4, 2.3, 3.8], ["C5", C5, 5.1, 5.7], ["Bb4 (last)", Bb4, 6.4, 8.4]].map(([name, note, a, b]) => {
  const here = strength(freq(note), a, b);
  const beside = Math.max(strength(freq(note - 1), a, b), strength(freq(note + 1), a, b));
  return `${name} ${(here / beside).toFixed(0)}x`;
});
const sync = mp3[0] === 0xff && (mp3[1] & 0xe0) === 0xe0;
console.log(`${path.basename(outFile)}: ${seconds.toFixed(1)} s, ${mp3.length} bytes, mp3 header ${sync ? "ok" : "MISSING"}`);
let top = 0, over = 0;
for (let i = 0; i < total; i++) {
  top = Math.max(top, Math.abs(pcmL[i]), Math.abs(pcmR[i]));
  if (Math.abs(left[i] / loudest * PEAK) > 0.7) over++;
}
console.log(`loudness per half second: ${loudness.join(" ")}`);
console.log(`highest sample: ${(top / 32767).toFixed(2)} of full scale, rounded off: ${(100 * over / total).toFixed(2)}% of the samples`);
console.log(`the melody's notes against their neighbours: ${tuning.join(", ")}`);
console.log(`low / middle / high: ${(100 * lowSum / all).toFixed(0)}% / ${(100 * midSum / all).toFixed(0)}% / ${(100 * highSum / all).toFixed(0)}%`);
if (!sync) process.exit(1);

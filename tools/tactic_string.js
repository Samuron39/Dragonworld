#!/usr/bin/env node
// Makes and reads Dragonworks tactic texts ("!DWT1!..."), the ones the
// Tactics tab exports and imports, outside the game. The format is described
// in docs/tactic-strings.md, and must stay the same as T.ExportString and
// T.ImportString in Dragonworld/Modules/TacticsCore.lua (the tests import the
// text this tool makes of tools/tactic_example.json).
//
//   node tools/tactic_string.js encode <plan.json>     prints the text to paste into Import
//   node tools/tactic_string.js decode <text or file>  prints the plan in a text as JSON
//   node tools/tactic_string.js check <plan.json>      only says what is wrong with a plan
//
// encode and check print warnings (things that were cut or left out) on
// stderr, and stop with exit code 1 on an error. Only Node's own modules.
"use strict";
const fs = require("fs");

// Limits and lists, as in TacticsCore.lua and TacticsBoard.lua.
const BOARD_W = 1000, BOARD_H = 625;
const MAX_SCENES = 10, MAX_ITEMS = 40, MAX_POINTS = 24, MAX_NOTES = 5;
const MAX_NOTE = 90, MAX_NAME = 40, MAX_LABEL = 24, MAX_RADIUS = 300;
const MIN_ZOOM = 10, MAX_ZOOM = 80, MAX_BYTES = 6000, HEADER_BYTES = 230;
const COLORS = ["white", "red", "orange", "yellow", "green", "blue", "purple", "black"];
const ICONS = [
  "boss", "add", "tank", "heal", "dps", "melee", "ranged",
  "rt1", "rt2", "rt3", "rt4", "rt5", "rt6", "rt7", "rt8",
  "stack", "spread", "move", "safe", "danger", "fire", "frost", "poison", "void",
  "bolt", "bomb", "interrupt", "dispel", "swap", "eye", "flag",
];
// Raid target marks may also be written by name.
const MARK_NAMES = { star: "rt1", circle: "rt2", diamond: "rt3", triangle: "rt4", moon: "rt5", square: "rt6", cross: "rt7", skull: "rt8" };
const ROOMS = ["round", "square", "hall", "corridor", "cross", "ring", "bridge", "cave", "stairs", "open"];
const CLASSES = ["WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "DEATHKNIGHT", "SHAMAN",
  "MAGE", "WARLOCK", "MONK", "DRUID", "DEMONHUNTER", "EVOKER"];
const PREFIX = "!DWT1!";

const warnings = [];
function warn(where, text) { warnings.push(where + ": " + text); }
class PlanError extends Error {}
function fail(where, text) { throw new PlanError(where + ": " + text); }

// Base 36 and the checksum, as in TacticsCore.lua.
function base36(n, width) { let s = Math.floor(n).toString(36); while (width && s.length < width) s = "0" + s; return s; }
const CHECK_MOD = 2147483629;
function checksum(bytes) {
  let sum = bytes.length % CHECK_MOD;
  for (const b of bytes) sum = (sum * 31 + b) % CHECK_MOD;
  return base36(sum, 6);
}

// A text the way the addon keeps it: no control characters, "|" becomes "/",
// no spaces at the ends, at most `limit` letters.
function cleanText(value, limit, where) {
  if (value === undefined || value === null) return "";
  if (typeof value !== "string") fail(where, "must be a text");
  let text = value.replace(/[\u0000-\u001f\u007f]/g, " ").replace(/\|/g, "/").trim();
  const letters = Array.from(text);
  if (letters.length > limit) {
    text = letters.slice(0, limit).join("").trimEnd();
    warn(where, `cut to ${limit} letters: "${text}"`);
  }
  return text;
}
const escape = (t) => t.replace(/[~;,]/g, (c) => ({ "~": "~0", ";": "~1", ",": "~2" })[c]);
const unescape = (t) => (t || "").replace(/~([012])/g, (_, d) => ["~", ";", ","][d]);

function whole(value, low, high, where, fallback) {
  if (value === undefined || value === null) {
    if (fallback !== undefined) return fallback;
    fail(where, "is missing");
  }
  if (typeof value !== "number" || !isFinite(value)) fail(where, "must be a number");
  const n = Math.round(value);
  if (n < low || n > high) {
    warn(where, `${value} is outside ${low} to ${high}; moved to the edge`);
    return Math.min(high, Math.max(low, n));
  }
  return n;
}
function colour(value, where) {
  if (value === undefined || value === null) return 1;
  if (typeof value === "string") {
    const index = COLORS.indexOf(value.toLowerCase());
    if (index < 0) fail(where, `unknown colour "${value}" (use ${COLORS.join(", ")} or 1 to 8)`);
    return index + 1;
  }
  return whole(value, 1, COLORS.length, where);
}
const size = (value, where) => whole(value, 1, 3, where, 2);

function cleanItem(item, where) {
  if (!item || typeof item !== "object") fail(where, "must be an object");
  const k = item.k;
  if (k === "l") {
    const p = item.p;
    if (!Array.isArray(p) || p.length < 4) fail(where, "a line needs p = [x1, y1, x2, y2, ...] with at least 2 points");
    if (p.length > MAX_POINTS * 2) warn(where, `a line has at most ${MAX_POINTS} points; the rest is left out`);
    const points = p.slice(0, MAX_POINTS * 2 - (Math.min(p.length, MAX_POINTS * 2) % 2));
    return { k, p: points.map((v, i) => whole(v, 0, i % 2 === 0 ? BOARD_W : BOARD_H, `${where}.p[${i}]`)), c: colour(item.c, where + ".c"), s: size(item.s, where + ".s") };
  }
  const x = whole(item.x, 0, BOARD_W, where + ".x"), y = whole(item.y, 0, BOARD_H, where + ".y");
  switch (k) {
    case "m": {
      let icon = typeof item.i === "string" ? item.i.toLowerCase() : item.i;
      icon = MARK_NAMES[icon] || icon;
      if (!ICONS.includes(icon)) fail(where, `unknown icon "${item.i}" (use one of ${ICONS.join(", ")})`);
      return { k, i: icon, x, y, t: cleanText(item.t, MAX_LABEL, where + ".t"), c: colour(item.c, where + ".c"), s: size(item.s, where + ".s") };
    }
    case "p": {
      const n = cleanText(item.n, MAX_NAME, where + ".n");
      if (!n) fail(where, "a player needs a name n");
      let cl = typeof item.cl === "string" ? item.cl.toUpperCase().replace(/[^A-Z]/g, "") : "";
      if (cl && !CLASSES.includes(cl)) { warn(where, `unknown class "${item.cl}"`); cl = ""; }
      return { k, n, cl, x, y };
    }
    case "g": {
      const groups = [...new Set((Array.isArray(item.g) ? item.g : [item.g]).map(Number).filter((g) => Number.isInteger(g) && g >= 1 && g <= 8))].sort();
      if (!groups.length) fail(where, "raid groups need g = [1 to 8, ...]");
      return { k, g: groups, x, y, t: cleanText(item.t, MAX_LABEL, where + ".t") };
    }
    case "a":
      return { k, x, y, x2: whole(item.x2, 0, BOARD_W, where + ".x2"), y2: whole(item.y2, 0, BOARD_H, where + ".y2"), c: colour(item.c, where + ".c"), s: size(item.s, where + ".s") };
    case "z":
      return { k, x, y, r: whole(item.r, 1, MAX_RADIUS, where + ".r", 80), c: colour(item.c, where + ".c") };
    case "t": {
      const t = cleanText(item.t, MAX_LABEL, where + ".t");
      if (!t) fail(where, "a text needs t");
      return { k, x, y, t, c: colour(item.c, where + ".c"), s: size(item.s, where + ".s") };
    }
  }
  fail(where, `unknown kind k = "${k}" (use m, p, g, a, l, z or t)`);
}

function cleanBackground(bg, where) {
  if (bg === undefined || bg === null) return { kind: "room", room: "round" };
  if (typeof bg === "string") bg = { kind: "room", room: bg };
  if (bg.kind === "map") {
    return { kind: "map", map: whole(bg.map, 1, 999999, where + ".map"), zoom: whole(bg.zoom, MIN_ZOOM, MAX_ZOOM, where + ".zoom", MIN_ZOOM),
      cx: whole(bg.cx, 0, 1000, where + ".cx", 500), cy: whole(bg.cy, 0, 1000, where + ".cy", 500) };
  }
  const room = bg.room || "round";
  if (!ROOMS.includes(room)) fail(where, `unknown room "${room}" (use ${ROOMS.join(", ")})`);
  return { kind: "room", room };
}

function cleanPlan(plan) {
  if (!plan || typeof plan !== "object") fail("plan", "must be an object");
  const scenes = plan.scenes;
  if (!Array.isArray(scenes) || !scenes.length) fail("plan.scenes", "needs at least one scene");
  if (scenes.length > MAX_SCENES) fail("plan.scenes", `at most ${MAX_SCENES} scenes`);
  const clean = {
    name: cleanText(plan.name, MAX_NAME, "plan.name"),
    inst: whole(plan.inst, 0, 9999, "plan.inst", 0),
    instName: cleanText(plan.instName, MAX_NAME, "plan.instName"),
    boss: cleanText(plan.boss, MAX_NAME, "plan.boss"),
    author: cleanText(plan.author, MAX_NAME, "plan.author"),
    updated: whole(plan.updated, 0, 2147483647, "plan.updated", Math.floor(Date.now() / 1000)),
    scenes: [],
  };
  if (!clean.name) warn("plan.name", "no name: the addon names it after the boss");
  scenes.forEach((scene, index) => {
    const where = `scene ${index + 1}`;
    const notes = (scene.notes || []).map((n, i) => cleanText(n, MAX_NOTE, `${where}.notes[${i}]`)).filter(Boolean);
    if (notes.length > MAX_NOTES) fail(where + ".notes", `at most ${MAX_NOTES} lines`);
    const items = (scene.items || []).map((item, i) => cleanItem(item, `${where}.items[${i}]`));
    if (items.length > MAX_ITEMS) fail(where + ".items", `at most ${MAX_ITEMS} items`);
    clean.scenes.push({ title: cleanText(scene.title, MAX_NAME, where + ".title"), notes, bg: cleanBackground(scene.bg, where + ".bg"), items });
  });
  return clean;
}

// Packing, as PackScene and PackHeader in TacticsCore.lua.
const place = (x, y) => base36(x, 2) + base36(y, 2);
const record = (...fields) => fields.join(",").replace(/,+$/, "");
const unless = (value, usual) => (value === usual ? "" : value);
function packItem(it) {
  const c = unless(it.c, 1), s = unless(it.s, 2);
  if (it.k === "l") {
    let places = "";
    for (let i = 0; i < it.p.length; i += 2) places += place(it.p[i], it.p[i + 1]);
    return "l" + record(places, c, s);
  }
  const at = it.k + place(it.x, it.y);
  switch (it.k) {
    case "m": return at + record(it.i, escape(it.t), c, s);
    case "p": { const i = CLASSES.indexOf(it.cl); return at + record(i >= 0 ? base36(i + 1) : it.cl, escape(it.n)); }
    case "g": return at + record(it.g.join(""), escape(it.t));
    case "a": return at + record(place(it.x2, it.y2), c, s);
    case "z": return at + record(base36(it.r), c);
    default: return at + record(escape(it.t), c, s);
  }
}
function packScene(sc) {
  const bg = sc.bg.kind === "map" ? "m" + record(sc.bg.map, unless(sc.bg.zoom, MIN_ZOOM), unless(sc.bg.cx, 500), unless(sc.bg.cy, 500)) : "r" + sc.bg.room;
  return [escape(sc.title), bg, sc.notes.map(escape).join(","), ...sc.items.map(packItem)].join(";");
}
function encode(plan) {
  const clean = cleanPlan(plan);
  // The id is left out on import (the addon gives every imported plan a new
  // one), so a plan may bring its own to keep the text the same each time.
  const id = typeof plan.id === "string" && /^[a-z0-9]{1,12}$/.test(plan.id) ? plan.id : "p" + base36(Math.floor(Math.random() * 2176782336), 6);
  const header = [id, escape(clean.name), clean.inst, escape(clean.instName),
    escape(clean.boss), escape(clean.author), clean.updated, clean.scenes.length].join(",");
  if (Buffer.byteLength(header) > HEADER_BYTES) fail("plan", "the name, place, boss and author together are too long: shorten them");
  const scenes = clean.scenes.map(packScene);
  const packed = Buffer.from([header, ...scenes].join("\n"), "utf8");
  const bytes = packed.length - scenes.length;
  if (bytes > MAX_BYTES) warn("plan", `${bytes} bytes packed: more than ${MAX_BYTES}, so it can be imported and edited but not shown to a group until it is smaller`);
  return PREFIX + packed.toString("base64") + "!" + checksum(packed);
}

// Reading a text back, for checking what a text holds.
function decode(text) {
  text = text.replace(/\s+/g, "");
  const m = /^!DWT(\d+)!([^!]*)!(\w+)$/.exec(text);
  if (!m) fail("text", "not a Dragonworks tactic text");
  if (m[1] !== "1") fail("text", `format ${m[1]}; this tool reads format 1`);
  const packed = Buffer.from(m[2].replace(/-/g, "+").replace(/_/g, "/"), "base64");
  if (checksum(packed) !== m[3].toLowerCase()) fail("text", "damaged: the checksum does not match");
  const parts = packed.toString("utf8").split("\n");
  const h = parts[0].split(",");
  if (h.length !== 8 || Number(h[7]) !== parts.length - 1) fail("text", "damaged: the header does not fit");
  const fromPlace = (s) => [parseInt(s.slice(0, 2), 36), parseInt(s.slice(2, 4), 36)];
  const scenes = parts.slice(1).map((sceneText) => {
    const r = sceneText.split(";");
    const bgf = r[1].slice(1).split(",");
    const bg = r[1][0] === "m"
      ? { kind: "map", map: +bgf[0], zoom: +(bgf[1] || MIN_ZOOM), cx: +(bgf[2] || 500), cy: +(bgf[3] || 500) }
      : { kind: "room", room: r[1].slice(1) };
    const items = r.slice(3).map((rec) => {
      const k = rec[0];
      if (k === "l") {
        const f = rec.slice(1).split(","), p = [];
        for (let i = 0; i < f[0].length; i += 4) p.push(...fromPlace(f[0].slice(i, i + 4)));
        return { k, p, c: +(f[1] || 1), s: +(f[2] || 2) };
      }
      const [x, y] = fromPlace(rec.slice(1, 5)), f = rec.slice(5).split(",");
      switch (k) {
        case "m": return { k, i: f[0], x, y, t: unescape(f[1]), c: +(f[2] || 1), s: +(f[3] || 2) };
        case "p": return { k, n: unescape(f[1]), cl: /^[A-Z]+$/.test(f[0]) ? f[0] : CLASSES[parseInt(f[0], 36) - 1] || "", x, y };
        case "g": return { k, g: f[0].split("").map(Number), x, y, t: unescape(f[1]) };
        case "a": { const [x2, y2] = fromPlace(f[0]); return { k, x, y, x2, y2, c: +(f[1] || 1), s: +(f[2] || 2) }; }
        case "z": return { k, x, y, r: parseInt(f[0], 36), c: +(f[1] || 1) };
        default: return { k, x, y, t: unescape(f[0]), c: +(f[1] || 1), s: +(f[2] || 2) };
      }
    });
    return { title: unescape(r[0]), notes: r[2] ? r[2].split(",").map(unescape) : [], bg, items };
  });
  return { name: unescape(h[1]), inst: +h[2], instName: unescape(h[3]), boss: unescape(h[4]), author: unescape(h[5]), updated: +h[6], scenes };
}

function main() {
  const [command, arg] = process.argv.slice(2);
  if (!["encode", "decode", "check"].includes(command) || !arg) {
    console.error("usage: node tools/tactic_string.js encode|check <plan.json>  |  decode <text or file>");
    process.exit(2);
  }
  try {
    if (command === "decode") {
      const text = fs.existsSync(arg) ? fs.readFileSync(arg, "utf8") : arg;
      console.log(JSON.stringify(decode(text), null, 2));
    } else {
      const plan = JSON.parse(fs.readFileSync(arg, "utf8"));
      const text = encode(plan);
      warnings.forEach((w) => console.error("warning: " + w));
      if (command === "encode") console.log(text);
      else console.log(`ok: ${plan.scenes.length} scenes, ${text.length} characters`);
    }
  } catch (e) {
    warnings.forEach((w) => console.error("warning: " + w));
    console.error("error: " + e.message);
    process.exit(1);
  }
}

if (require.main === module) main();
// The warnings of the last encode or check, and a fresh start for the next.
function takeWarnings() { return warnings.splice(0, warnings.length); }

module.exports = { encode, decode, cleanPlan, takeWarnings, MAX_BYTES };

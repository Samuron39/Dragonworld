#!/usr/bin/env node
// Makes the ready-made tactics the addon comes with (the Tactics tab's
// "Ready-made tactics"), from the plans in tools/presets/*.json:
//
//   node tools/make_presets.js
//
// writes Dragonworld/Modules/TacticsPresets.lua (the tactic texts, read by
// T.Presets in TacticsCore.lua) and docs/ready-made-tactics.md (the same texts,
// to paste into Import or share). A file in tools/presets holds
// { "plans": [ { "key": "...", ...a plan as in docs/tactic-strings.md } ] };
// the files are read in the order of their names, and the plans in each in
// the order they are written. The key (small letters and digits, at most 12)
// stays the same when a plan is changed: the addon remembers by it which
// ready-made tactics a player has kept a copy of. Anything the encoder would
// cut or leave out stops the tool, as does a plan too big to show to a group.
"use strict";
const fs = require("fs");
const path = require("path");
const { encode, takeWarnings } = require("./tactic_string.js");

const root = path.join(__dirname, "..");
const dir = path.join(__dirname, "presets");
// One time for all of them, so that the texts only change when a plan does.
const UPDATED = Math.floor(Date.UTC(2026, 11, 18) / 1000);

// The boss lists of the raids in TacticsCore.lua's catalogue: a ready-made
// tactic must use the same name, or it is filed under a boss of its own.
const core = fs.readFileSync(path.join(root, "Dragonworld", "Modules", "TacticsCore.lua"), "utf8");
const raidBosses = {};
for (const [, id, body] of core.matchAll(/\[(\d+)\] = \{ journal = true, bosses = ((?:"[^"]*"\s*(?:\.\.\s*)?)+)\}/g)) {
  raidBosses[id] = new Set([...body.matchAll(/"([^"]*)"/g)].map((m) => m[1]).join("").split(";"));
}
const status = fs.readFileSync(path.join(root, "Dragonworld", "Status.lua"), "utf8");
const raidIds = {};
for (const [, id, name] of status.matchAll(/\{ id = (\d+), name = "([^"]+)"/g)) raidIds[name] = id;

const entries = [];
const keys = new Set();
let failed = false;
for (const file of fs.readdirSync(dir).filter((f) => f.endsWith(".json")).sort()) {
  const { plans } = JSON.parse(fs.readFileSync(path.join(dir, file), "utf8"));
  for (const plan of plans) {
    const where = `${file}, ${plan.key}`;
    if (!/^[a-z0-9]{1,12}$/.test(plan.key || "") || keys.has(plan.key)) {
      console.error(`error: ${where}: the key must be new, small letters and digits, at most 12`);
      failed = true;
      continue;
    }
    keys.add(plan.key);
    const list = raidBosses[raidIds[plan.instName]];
    if (!list || !list.has(plan.boss)) {
      console.error(`error: ${where}: "${plan.boss}" is not a boss of "${plan.instName}" in TacticsCore.lua's catalogue`);
      failed = true;
    }
    let text;
    try {
      text = encode({ ...plan, id: plan.key, updated: plan.updated || UPDATED });
    } catch (e) {
      console.error(`error: ${where}: ${e.message}`);
      failed = true;
      continue;
    }
    for (const w of takeWarnings()) {
      console.error(`error: ${where}: ${w}`);
      failed = true;
    }
    entries.push({ key: plan.key, plan, text });
  }
}
if (failed) process.exit(1);

const lua = [
  "-- Dragonworld - Tactics: the ready-made tactics",
  "--",
  "-- Made by tools/make_presets.js from tools/presets/*.json: change those and",
  "-- run the tool again, never this file. Each is a tactic text as Export makes",
  "-- it (docs/tactic-strings.md); T.Presets in TacticsCore.lua reads them.",
  "",
  "local ADDON_NAME, DW = ...",
  "local T = DW.Tactics",
  "",
  "T.PRESET_TEXTS = {",
  ...entries.map((e) => `    { key = "${e.key}", text = "${e.text}" }, -- ${e.plan.instName}: ${e.plan.name}`),
  "}",
  "",
];
fs.writeFileSync(path.join(root, "Dragonworld", "Modules", "TacticsPresets.lua"), lua.join("\n"));

const md = [
  "# Ready-made tactics",
  "",
  "The tactics Dragonworks comes with, under **Ready-made tactics** in the Tactics",
  "tab. Each one is also here as a tactic text: copy the whole line, then in the",
  "game Tactics tab, **Import**, Ctrl+V. Made from the raid guides on the web as",
  "they were on 18 December 2026; the plans are in `tools/presets/`, and",
  "`node tools/make_presets.js` makes this page and the addon's copy again.",
  "",
];
let inst = "";
for (const e of entries) {
  if (e.plan.instName !== inst) {
    inst = e.plan.instName;
    md.push(`## ${inst}`, "");
  }
  md.push(`### ${e.plan.name}`, "", e.plan.scenes.map((s, i) => `${i + 1}. ${s.title}`).join("\n"), "", "```", e.text, "```", "");
}
fs.writeFileSync(path.join(root, "docs", "ready-made-tactics.md"), md.join("\n"));
console.log(`ok: ${entries.length} tactics`);

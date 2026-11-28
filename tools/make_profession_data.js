// Makes Dragonworld\Modules\ProfessionData.lua: the route for levelling each
// profession from 1 to 300, worked out by ourselves from facts the game gives.
//
// WHERE THE FACTS COME FROM
//   The addon collects them in the game (Professions.lua, "Recipe facts"): your own
//   crafting window, profession trainers and vendors. The game saves them in
//   WTF\Account\<account>\SavedVariables\Dragonworld.lua at /reload or logout.
//   This script reads that file, merges what is new into tools\profession_facts.json
//   (kept in git, so the route can be worked out again), and writes ProfessionData.lua.
//
//   One number the game does not tell an addon: the skill where a recipe turns yellow.
//   It is in the game client's own table SkillLineAbility, which wago.tools publishes as
//   CSV for every build (https://wago.tools/db2/SkillLineAbility/csv?version=...). With
//   --tables <version> this script downloads that one table (as wago.tools asks tools to:
//   the CSV export, a pinned version, once) and keeps the few columns it needs in
//   tools\profession_tables.json. The table is never taken on trust: for every recipe its
//   gray point must equal the game's, and its yellow point must fit every colour the game
//   has shown, or the game's own limits are used instead and the report says so.
//   wago.tools states no licence for reuse of what it shows; the numbers are the game's.
//   The user decided on 2026-11-28 to use it for this. Nothing comes from Wowhead.
//
// USAGE (from the repository folder)
//   node tools\make_profession_data.js --read "<...>\SavedVariables\Dragonworld.lua"
//       read new facts from one or more saved files (repeat --read), then work the route out
//   node tools\make_profession_data.js
//       work the route out again from tools\profession_facts.json
//   node tools\make_profession_data.js --tables 1.60.1.71139 --wiki
//       fetch the client tables for that game version (the version /dw debug shows) and the wiki's
//       recipe pages, then work the route out. --cache <folder> is where the downloaded tables are kept.
//   --report   print the routes and what is missing, but do not write ProfessionData.lua
//   --facts <file>   use another facts file than tools\profession_facts.json
//   --out <file>     write another file than Dragonworld\Modules\ProfessionData.lua
//
// THE METHOD
//   1. Skill points. A craft always gives a point while the recipe is orange. From
//      the skill where it turns yellow the chance falls evenly, to nothing where it
//      turns gray: chance = (gray - skill) / (gray - yellow). Green starts halfway.
//   2. The game tells where a recipe turns gray, but not where it turns yellow: only
//      the colour it has at your skill right now. So every reading closes in on it:
//      orange at skill S means yellow comes after S; yellow at S means it came at S
//      or before, and after 2S - gray; green at S means at 2S - gray or before. The
//      skill a trainer or a recipe item asks for is the lowest it can be. When the
//      client table's yellow point lies within those limits (and its gray point is
//      the game's), it is used. Otherwise we take the middle of the limits, and mark
//      the recipe as estimated ("est") while they are more than 2 apart.
//   3. What a craft costs is counted in effort, not gold (the game has no prices for
//      what players sell): the craft itself, plus each material by how you get it.
//      Sold by a vendor is next to nothing. Anything else counts by what a vendor
//      pays for it, which is the game's own measure of its worth (a mithril bar
//      counts about three bronze bars), more when it is of uncommon quality or an
//      elemental, much more when it is rare. Something the profession makes itself
//      counts as its own materials.
//   4. Only recipes anyone can get are used: from the trainer, known from the start,
//      or sold by a vendor (which counts as a detour). Recipes that drop or come from
//      quests or reputation are left out.
//   5. For every skill point from 1 to 300 the cheapest recipe is chosen, where
//      changing recipe costs a little (so the steps become long) and learning a new
//      one costs what the trainer takes. A recipe that has turned green is not used
//      unless nothing else gives points there. This is solved exactly (dynamic programming
//      over skill and current recipe), so the result is the cheapest whole route by
//      these rules, not a guess step by step.
//   6. A tool the profession makes itself (a rod, a spanner) gets a step of its own
//      just before it is first needed, while it still gives a sure point.
//   All numbers that steer this are in WEIGHTS below.

"use strict";
const fs = require("fs");
const path = require("path");

const MAX_SKILL = 300;
const CAPS = [75, 150, 225]; // a new rank must be learned before each of these
// Crafting professions first, then the secondary ones. Mining has a crafting
// window (smelting); it gets a route only if smelting alone reaches 300.
const LINES = [171, 164, 333, 202, 165, 197, 185, 129, 186];
const SECONDARY = new Set([185, 129]);
const ENGLISH = { 171: "Alchemy", 164: "Blacksmithing", 333: "Enchanting", 202: "Engineering", 165: "Leatherworking", 197: "Tailoring", 185: "Cooking", 129: "First Aid", 186: "Mining" };
const ICONS = {
  171: "Trade_Alchemy", 164: "Trade_BlackSmithing", 333: "Trade_Engraving", 202: "Trade_Engineering", 165: "Trade_LeatherWorking",
  197: "Trade_Tailoring", 185: "INV_Misc_Food_15", 129: "Spell_Holy_SealOfSacrifice", 186: "Trade_Mining",
};

// The three kinds of route. Each is the same search with another measure of
// what a craft costs:
//   fast   fewest crafts: a craft counts 1, the materials next to nothing
//   lean   fewest materials: every piece you must gather or find counts 1
//   cheap  cheapest: what the materials are worth, in silver
// The game has no prices for what players sell each other. What it does have is
// what a vendor pays for a thing, and vendors sell their own goods for four
// times what they pay (flux, coal: checked), so "cheap" counts a material no
// vendor sells as four times its vendor value.
const BOTH = {
  minChance: 0.5,        // a recipe is not used once it is green (the chance of a point is below a half) ...
  lastResort: 0.1,       // ... unless nothing else gives points at that skill
};
const KINDS = {
  fast: { ...BOTH,
    craft: 1,              // the craft itself
    made: 0,               // something you must craft first is a craft too (counted by "craft")
    vendor: 0.004,         // a material a vendor always has ...
    vendorPerCopper: 0,    // ... plus its price
    vendorLimited: 0.08,   // a vendor has it, but only a few at a time
    value: () => 0.08,     // every other piece: a little, so that a recipe needing heaps of materials loses to one a few crafts slower
    noValue: 0.08,         // a material vendors pay nothing for
    uncommon: 2,           // uncommon (green) quality counts this many times more ...
    rare: 5,               // ... and rare or better this many times,
    rareLeast: 5,          // but never less than this
    elemental: 1.5,        // elementals count this many times more
    enchanting: [0.08, 0.08, 0.16, 0.4, 0.8], // dust, essences, shards: by quality (their price says nothing)
    smelted: 0.01,         // extra for a bar (Mining makes it)
    otherProfession: 1.5,  // extra for something another crafting profession must make for you
    special: 10,           // gear, potions and the like that nothing we can use makes, and quest items
    unknownItem: 0.08,     // the game has not described the item yet
    switchRecipe: 0.3,     // changing to another recipe
    trainerPerCopper: 0,   // learning from the trainer
    vendorRecipe: 3,       // the recipe must be bought from a vendor ...
    vendorRecipePerCopper: 0, // ... plus its price,
    vendorRecipeLimited: 1,   // ... and more when the vendor has only a few
  },
  lean: { ...BOTH,
    craft: 0.02, made: 0,
    vendor: 0.05, vendorPerCopper: 0, vendorLimited: 1,
    value: () => 1, noValue: 1,
    uncommon: 2, rare: 5, rareLeast: 5, elemental: 1.5,
    enchanting: [1, 1, 2, 5, 10],
    smelted: 0, otherProfession: 2, special: 20, unknownItem: 1,
    switchRecipe: 3, trainerPerCopper: 0,
    vendorRecipe: 6, vendorRecipePerCopper: 0, vendorRecipeLimited: 3,
  },
  cheap: { ...BOTH, // in silver
    craft: 0.02, made: 0,
    vendor: 0, vendorPerCopper: 1 / 100, vendorLimited: 10,
    value: (copper) => Math.max(0.2, 4 * copper / 100), noValue: 5,
    uncommon: 1.5, rare: 3, rareLeast: 50, elemental: 1.5,
    enchanting: [3, 3, 10, 40, 300],
    smelted: 0, otherProfession: 5, special: 200, unknownItem: 5,
    switchRecipe: 5, trainerPerCopper: 1 / 100,
    vendorRecipe: 10, vendorRecipePerCopper: 1 / 100, vendorRecipeLimited: 5,
  },
};
const KIND_NAMES = { fast: "fewest crafts", lean: "fewest materials", cheap: "cheapest" };
let WEIGHTS = KINDS.fast; // the kind being worked out
// Trade goods (item class 7) by subclass, as this game numbers them.
const ELEMENTAL = 10, ENCHANTING = 12;
const GATHERED_SUBCLASS = new Set([6, 7, 9]); // leather, metal & stone, herbs

// What a material no vendor sells counts, in the measure of the kind being worked out.
function materialWeight(info) {
  if (info.q === undefined) return WEIGHTS.unknownItem;
  if (info.c === 7 && info.s === ENCHANTING) return WEIGHTS.enchanting[Math.min(info.q, 4)] || WEIGHTS.enchanting[1];
  let weight = info.p > 0 ? WEIGHTS.value(info.p) : WEIGHTS.noValue;
  if (info.c === 7 && info.s === ELEMENTAL) weight *= WEIGHTS.elemental;
  if (info.q >= 3) weight = Math.max(WEIGHTS.rareLeast, weight * WEIGHTS.rare);
  else if (info.q === 2) weight *= WEIGHTS.uncommon;
  return weight;
}
const ENGLISH_LOCALES = new Set(["enUS", "enGB"]);
const TABLES_FILE = path.join(__dirname, "profession_tables.json");
const TABLES_URL = "https://wago.tools/db2/";
// The client tables a recipe is described by, and what each gives.
const TABLE_NAMES = ["SkillLineAbility", "SpellReagents", "SpellName", "SpellEffect", "ItemSparse", "Item",
  "SpellTotems", "TotemCategory", "SpellFocusObject", "SpellCastingRequirements", "SpellCooldowns"];
// Every profession's skill line, also the ones without a route.
const TABLE_LINES = new Set([171, 164, 333, 202, 165, 197, 185, 129, 186, 182, 393, 356]);
let TABLES = null; // what is kept of the client tables (tools\profession_tables.json), if any

const WIKI_FILE = path.join(__dirname, "profession_wiki.json");
const WIKI_URL = "https://warcraft.wiki.gg/";
const WIKI_LICENCE = "CC BY-SA 4.0 (https://creativecommons.org/licenses/by-sa/4.0/)";
// The wiki's page of recipes for each profession.
const WIKI_PAGES = { 171: "Forever alchemy recipes", 164: "Forever blacksmithing plans", 333: "Forever enchanting formulas",
  202: "Forever engineering schematics", 165: "Forever leatherworking patterns", 197: "Forever tailoring patterns",
  185: "Forever cooking recipes", 129: "Forever first aid recipes" };
const STARTER_GRAY = 75; // see "known from the start" in buildModel
const SLOW = 300;        // a recipe that can be made only once every so many seconds is no way to level
const MINING = 186;      // its "recipes" are smelting: bars are a material like any other
// What a profession's ranks (Journeyman, Expert, Artisan) ask for, where no trainer of that
// profession has been read in the game: [skill, level, how]. The game does not tell an addon
// this outside the trainer's window, and it is not in the client tables.
//   - "trainer" for all three is what Warcraft Wiki's Forever pages say of Alchemy and
//     Leatherworking ("all available at trainers"). The numbers are what the game's own
//     trainers asked for when we read them: Journeyman skill 50 and level 10, Expert skill 125
//     and level 20 (Blacksmithing), Artisan skill 200 (Mining; no level was asked for).
//   - Cooking and First Aid: the wiki says Artisan is a quest at skill 225 and level 35, that
//     Cooking's Journeyman is bought from a vendor and First Aid's is taught by trainers.
//   - Nothing is said of Enchanting, Engineering and Tailoring: they stay unknown until a
//     trainer's window has been read.
const TRAINER_RANKS = [[50, 10, "trainer"], [125, 20, "trainer"], [200, 0, "trainer"]];
const RANKS = {
  171: TRAINER_RANKS, 165: TRAINER_RANKS,
  164: TRAINER_RANKS, // its Journeyman and Expert were read at the trainers; Artisan by the same rule
  185: [[0, 0, "book"], [0, 0, ""], [225, 35, "quest"]],
  129: [[0, 0, "trainer"], [0, 0, ""], [225, 35, "quest"]],
};
let WIKI = null; // what is kept of the wiki's recipe pages (tools\profession_wiki.json), if any

// The client table ----------------------------------------------------------------

function parseCsv(text) {
  const rows = [];
  let row = [], field = "", quoted = false;
  for (let i = 0; i < text.length; i++) {
    const c = text[i];
    if (quoted) {
      if (c === '"' && text[i + 1] === '"') { field += '"'; i++; }
      else if (c === '"') quoted = false;
      else field += c;
    } else if (c === '"') quoted = true;
    else if (c === ",") { row.push(field); field = ""; }
    else if (c === "\n") { row.push(field); rows.push(row); row = []; field = ""; }
    else if (c !== "\r") field += c;
  }
  if (field !== "" || row.length) { row.push(field); rows.push(row); }
  const head = rows.shift() || [];
  return rows.filter((r) => r.length === head.length).map((r) => Object.fromEntries(head.map((h, i) => [h, r[i]])));
}

const AGENT = { "User-Agent": "Dragonworld-profession-tool" };

// One client table for one game version, as rows. Downloaded once and kept in the cache folder.
async function tableRows(name, version, cache) {
  const file = path.join(cache, version, name + ".csv");
  if (!fs.existsSync(file) || !fs.statSync(file).size) {
    const url = TABLES_URL + name + "/csv?version=" + version;
    const res = await fetch(url, { headers: AGENT });
    if (!res.ok) throw new Error(url + ": HTTP " + res.status);
    fs.mkdirSync(path.dirname(file), { recursive: true });
    fs.writeFileSync(file, Buffer.from(await res.arrayBuffer()));
    console.log("downloaded " + url);
  }
  return parseCsv(fs.readFileSync(file, "utf8"));
}

// Builds tools\profession_tables.json from the client tables of one game version:
//   lines[skillLine][spell] = { n = name, y = yellow from, g = gray from, u = points per craft,
//     a = 1 when you get it with the profession, r = { { item, count } }, i = made item,
//     q1/q2 = made count, req = { { name, type } } (type 1 a tool, 0 something to stand at),
//     cd = seconds between two crafts when it has a cooldown }
//   items[item] = { n, q = quality, c/s = class, p = what a vendor pays, b = what a vendor would ask, k = stack }
//   papers[skillLine][recipe name] = { { item, r = skill it needs, b = price, rep = the faction whose
//     reputation it needs } }  the recipe items ("Plans: ...")
async function fetchTables(version, cache) {
  if (!/^\d+\.\d+\.\d+\.\d+$/.test(version)) throw new Error("--tables needs the whole version, like 1.60.1.71139");
  const t = {};
  for (const name of TABLE_NAMES) t[name] = await tableRows(name, version, cache);
  if (!t.SkillLineAbility.length || t.SkillLineAbility[0].TrivialSkillLineRankLow === undefined) throw new Error("SkillLineAbility is not the table that was expected");
  const spellName = Object.fromEntries(t.SpellName.map((r) => [r.ID, r.Name_lang]));
  const sparse = Object.fromEntries(t.ItemSparse.map((r) => [r.ID, r]));
  const itemClass = Object.fromEntries(t.Item.map((r) => [r.ID, r]));
  const reagentsOf = {};
  for (const r of t.SpellReagents) {
    const list = [];
    for (let i = 0; i < 8; i++) if (Number(r["Reagent_" + i]) > 0 && Number(r["ReagentCount_" + i]) > 0) list.push([Number(r["Reagent_" + i]), Number(r["ReagentCount_" + i])]);
    reagentsOf[r.SpellID] = list;
  }
  const makes = {}; // the effect that creates an item (effect 24)
  for (const r of t.SpellEffect) if (r.Effect === "24" && Number(r.EffectItemType) > 0 && !makes[r.SpellID]) makes[r.SpellID] = r;
  const totemName = Object.fromEntries(t.TotemCategory.map((r) => [r.ID, r.Name_lang]));
  const focusName = Object.fromEntries(t.SpellFocusObject.map((r) => [r.ID, r.Name_lang]));
  const needsOf = {};
  for (const r of t.SpellTotems) {
    const list = (needsOf[r.SpellID] ||= []);
    for (const key of ["Totem_0", "Totem_1"]) if (Number(r[key]) > 0 && sparse[r[key]]) list.push([sparse[r[key]].Display_lang, 1, Number(r[key])]);
    for (const key of ["RequiredTotemCategoryID_0", "RequiredTotemCategoryID_1"]) if (Number(r[key]) > 0 && totemName[r[key]]) list.push([totemName[r[key]], 1]);
  }
  for (const r of t.SpellCastingRequirements) if (Number(r.RequiresSpellFocus) > 0 && focusName[r.RequiresSpellFocus]) (needsOf[r.SpellID] ||= []).push([focusName[r.RequiresSpellFocus], 0]);

  const cooldown = {};
  for (const r of t.SpellCooldowns) cooldown[r.SpellID] = Math.max(cooldown[r.SpellID] || 0, Number(r.RecoveryTime) || 0, Number(r.CategoryRecoveryTime) || 0) / 1000;

  const items = {};
  const keep = (id) => {
    const row = sparse[id];
    if (!row || items[id]) return;
    const kind = itemClass[id] || {};
    items[id] = { n: row.Display_lang, q: Number(row.OverallQualityID), c: Number(kind.ClassID), s: Number(kind.SubclassID),
      p: Number(row.SellPrice), b: Number(row.BuyPrice), k: Number(row.Stackable) };
  };
  const lines = {};
  let count = 0;
  for (const row of t.SkillLineAbility) {
    const line = Number(row.SkillLine), spell = Number(row.Spell);
    const reagents = reagentsOf[spell];
    if (!TABLE_LINES.has(line) || !(spell > 0) || !reagents || !reagents.length) continue; // ranks and the like have no materials
    const into = (lines[line] ||= {});
    if (into[spell]) continue;
    const made = makes[spell];
    const needs = (needsOf[spell] || []).map(([name, type]) => [name, type]);
    into[spell] = { n: spellName[spell] || "", y: Number(row.TrivialSkillLineRankLow), g: Number(row.TrivialSkillLineRankHigh), u: Number(row.NumSkillUps),
      a: Number(row.AcquireMethod) === 1 ? 1 : undefined, r: reagents,
      i: made ? Number(made.EffectItemType) : undefined, q1: made ? Number(made.EffectBasePointsF) || 1 : undefined, q2: made ? Number(made.EffectBasePointsF) || 1 : undefined,
      req: needs.length ? needs : undefined, cd: cooldown[spell] >= 60 ? Math.round(cooldown[spell]) : undefined };
    reagents.forEach(([id]) => keep(id));
    if (made) keep(made.EffectItemType);
    for (const need of needsOf[spell] || []) if (need[2]) keep(need[2]);
    count++;
  }
  // Recipe items: class 9, and a profession they need.
  const papers = {};
  for (const row of t.ItemSparse) {
    const line = Number(row.RequiredSkill);
    if (!TABLE_LINES.has(line) || !itemClass[row.ID] || itemClass[row.ID].ClassID !== "9" || !row.Display_lang.includes(": ")) continue;
    const name = row.Display_lang.slice(row.Display_lang.indexOf(": ") + 2);
    ((papers[line] ||= {})[name] ||= []).push({ item: Number(row.ID), r: Number(row.RequiredSkillRank), b: Number(row.BuyPrice),
      rep: Number(row.MinFactionID) > 0 ? Number(row.MinFactionID) : undefined });
    keep(row.ID);
  }
  const tables = { source: TABLES_URL + "<table>/csv?version=" + version, tables: TABLE_NAMES, version, fetched: new Date().toISOString().slice(0, 10), lines, items, papers };
  fs.writeFileSync(TABLES_FILE, JSON.stringify(tables) + "\n", "utf8");
  console.log(`client tables ${version}: ${count} recipes of ${Object.keys(lines).length} professions and ${Object.keys(items).length} items kept in ${path.basename(TABLES_FILE)}`);
  return tables;
}

// The rows of the recipe tables on a wiki page: [name, skill, source]. The source
// is "trainer", "start" (you get it with the profession), "vendor", or the page's
// own words for anything else (Drop, Quest, a reputation, "?").
function wikiRows(text) {
  const rows = [];
  let columns = null;
  for (const line of text.split(/\r?\n/)) {
    if (line.startsWith("!")) {
      const head = line.slice(1).split("!!").map((cell) => cell.replace(/^.*\|/, "").trim());
      columns = head.includes("Item") && head.includes("Skill") && head.includes("Source") ? head : null;
      continue;
    }
    if (!columns || !line.startsWith("|") || line.startsWith("|-") || line.startsWith("|}") || line.startsWith("|+")) continue;
    const cells = line.slice(1).split("||").map((cell) => cell.trim());
    if (cells.length !== columns.length) continue;
    const link = /\[\[([^\]|]+)(?:\|([^\]]*))?\]\]/.exec(cells[columns.indexOf("Item")]);
    const skill = Number(cells[columns.indexOf("Skill")]);
    if (!link || !(skill > 0)) continue;
    const name = (link[2] || link[1]).replace(/#.*$/, "").replace(/\s*\([^)]*\)\s*$/, "").trim();
    const told = cells[columns.indexOf("Source")].replace(/\[\[(?:[^\]|]*\|)?([^\]]*)\]\]/g, "$1").trim();
    const source = told === "Trainer" ? "trainer" : told === "Automatic" ? "start" : told === "Vendor" ? "vendor" : told.slice(0, 60);
    rows.push([name, skill, source]);
  }
  return rows;
}

// Builds tools\profession_wiki.json from Warcraft Wiki's pages of Forever recipes.
// The wiki's text is under CC BY-SA 4.0: what is built from it must say where it
// is from and carry the same licence (ProfessionData.lua does both).
async function fetchWiki() {
  const pages = {};
  for (const [line, title] of Object.entries(WIKI_PAGES)) {
    const name = encodeURIComponent(title.replace(/ /g, "_"));
    const res = await fetch(WIKI_URL + "index.php?title=" + name + "&action=raw", { headers: AGENT });
    if (!res.ok) throw new Error(title + ": HTTP " + res.status);
    const rows = wikiRows(await res.text());
    let revised = "";
    const info = await fetch(WIKI_URL + "api.php?action=query&prop=revisions&titles=" + name + "&rvprop=timestamp&rvlimit=1&format=json", { headers: AGENT });
    if (info.ok) {
      const page = Object.values((await info.json()).query.pages)[0];
      revised = (page.revisions && page.revisions[0].timestamp || "").slice(0, 10);
    }
    pages[line] = { title, url: WIKI_URL + "wiki/" + name, revised, rows };
    console.log(`wiki: ${title} (changed ${revised}): ${rows.length} recipes, ${rows.filter((r) => r[2] === "trainer").length} from a trainer`);
  }
  const wiki = { source: "Warcraft Wiki (" + WIKI_URL + ")", licence: WIKI_LICENCE, fetched: new Date().toISOString().slice(0, 10),
    kept: "of each recipe table: the recipe's name, the skill and the source", pages };
  fs.writeFileSync(WIKI_FILE, JSON.stringify(wiki, null, 1) + "\n", "utf8");
  return wiki;
}

// Which of the routes' materials vendors sell, from the wiki's page of each item: its text says
// so in words ("can be purchased from trade goods vendors"). Only materials of recipes anyone can
// get are asked for, and not the kinds that are gathered. Kept in the wiki file as
// items[itemID] = { n = name, limited = true when the page speaks of a limited supply }.
async function fetchWikiItems(wiki, cat) {
  const want = new Map(); // name -> itemID
  // Not what some profession makes: a vendor may have a few, but then you make it or buy it from players.
  const made = new Set();
  for (const entry of Object.values(cat.lines)) for (const fact of Object.values(entry.recipes)) if (fact.i) made.add(fact.i);
  for (const line of LINES) {
    if (!cat.lines[line]) continue;
    for (const recipe of Object.values(buildModel(cat, line).recipes)) {
      if (!routable(recipe)) continue;
      for (const [id] of recipe.reagents) {
        const item = cat.items[id];
        if (item && item.n && !made.has(id) && !(item.c === 7 && [6, 7, 9, 10, 12].includes(item.s))) want.set(item.n, id);
      }
    }
  }
  const names = [...want.keys()];
  const items = {};
  let read = 0;
  for (let at = 0; at < names.length; at += 40) {
    const batch = names.slice(at, at + 40);
    const url = WIKI_URL + "api.php?action=query&prop=revisions&rvprop=content&rvslots=main&redirects=1&format=json&titles=" + encodeURIComponent(batch.join("|"));
    const res = await fetch(url, { headers: AGENT });
    if (!res.ok) throw new Error("wiki items: HTTP " + res.status);
    const query = (await res.json()).query || {};
    const moved = {}; // the title a name was led on to
    for (const step of [...(query.normalized || []), ...(query.redirects || [])]) moved[step.from] = step.to;
    const text = {};
    for (const page of Object.values(query.pages || {})) {
      const revision = page.revisions && page.revisions[0];
      text[page.title] = revision ? ((revision.slots && revision.slots.main && revision.slots.main["*"]) || revision["*"] || "") : "";
    }
    for (const name of batch) {
      let title = name;
      for (let hop = 0; hop < 3 && moved[title]; hop++) title = moved[title];
      const page = text[title];
      if (page === undefined || page === "") continue;
      read++;
      // The sentences that tell where it comes from: up to the list of what it is used in.
      const about = page.split(/==\s*As an? (ingredient|reagent|component)|==\s*(Reagent for|Used in)/i)[0];
      const seller = "(vendors?|suppliers?|merchants?|innkeepers?|grocers?)";
      const sold = new RegExp("(purchased|bought|sold|available)[^.\\n=]{0,140}\\b" + seller + "\\b", "i");
      const sells = new RegExp("\\b" + seller + "\\b[^.\\n=]{0,60}\\b(sell|sells|selling)\\b", "i");
      if (sold.test(about) || sells.test(about)) {
        items[want.get(name)] = { n: name, limited: /limited (supply|quantit|stock|number)/i.test(about) || undefined };
      }
    }
  }
  wiki.items = items;
  wiki.itemsAsked = names.length;
  fs.writeFileSync(WIKI_FILE, JSON.stringify(wiki, null, 1) + "\n", "utf8");
  console.log(`wiki: ${read} of ${names.length} materials have a page; ${Object.keys(items).length} are sold by vendors`);
  return wiki;
}

// Does the table's yellow and gray point agree with everything the game showed of a recipe?
function tableFits(fact) {
  const low = fact.table.y, high = fact.table.g;
  if (!(high > 0) || high !== fact.g || low > high) return false;
  const [least, most] = yellowLimits(fact, 1);
  return low >= least && low <= most;
}

// Everything known, put together: what the game itself told (the facts file), the
// client tables for what the game has not listed for us, and the wiki for who
// teaches a recipe. Where they tell the same thing the game's word is kept.
function catalogue(all) {
  const cat = { readings: all.readings, lines: {}, items: { ...(TABLES ? TABLES.items : {}) }, vendors: all.vendors, trainers: all.trainers, notes: {},
    wikiVendor: (WIKI && WIKI.items) || {} };
  for (const [id, item] of Object.entries(all.items)) cat.items[id] = { ...(cat.items[id] || {}), ...item };
  const lines = new Set([...Object.keys(all.lines), ...Object.keys(TABLES ? TABLES.lines : {})]);
  for (const line of lines) {
    const game = all.lines[line] || { name: ENGLISH[line] || "", max: 0, at: [], recipes: {}, ranks: {} };
    const table = (TABLES && TABLES.lines[line]) || {};
    const papers = (TABLES && TABLES.papers[line]) || {};
    const entry = { ...game, recipes: {}, listed: Object.keys(game.recipes).length };
    const notes = (cat.notes[line] = []);
    const byName = {}; // recipes by their name, and by the name of what they make
    for (const id of new Set([...Object.keys(table), ...Object.keys(game.recipes)])) {
      const fromTable = table[id], fromGame = game.recipes[id];
      const fact = { ...(fromTable ? { n: fromTable.n, g: fromTable.g, u: fromTable.u, r: fromTable.r, i: fromTable.i, q1: fromTable.q1, q2: fromTable.q2, req: fromTable.req } : {}) };
      for (const [key, value] of Object.entries(fromGame || {})) if (value !== undefined && value !== null) fact[key] = value;
      if (fact.train) fact.train = { ...fact.train };
      fact.table = fromTable;
      fact.listed = !!fromGame;
      fact.id = id;
      entry.recipes[id] = fact;
      (byName[fact.n] ||= []).push(fact);
    }
    // Several recipes can share a name (an old one and a new one, say). What a list
    // says of that name is handed out in order of skill, each to the recipe whose
    // yellow point is the lowest that is not below it.
    const yellow = (fact) => (fact.table ? fact.table.y : fact.g - 40);
    const handOut = (facts, rows, skillOf, give) => {
      const left = [...facts].sort((a, b) => yellow(a) - yellow(b));
      for (const row of [...rows].sort((a, b) => skillOf(a) - skillOf(b))) {
        if (!left.length) break;
        let at = left.findIndex((fact) => yellow(fact) >= skillOf(row) - 5);
        if (at < 0) at = left.length - 1;
        give(left[at], row);
        left.splice(at, 1);
      }
    };
    // The wiki names a recipe by what it makes; that is nearly always the recipe's own name.
    const wikiBy = {};
    for (const row of (WIKI && WIKI.pages[line] ? WIKI.pages[line].rows : [])) (wikiBy[row[0]] ||= []).push(row);
    const used = new Set();
    let shared = 0;
    for (const [name, facts] of Object.entries(byName)) {
      if (facts.length > 1) shared++;
      if (wikiBy[name]) {
        used.add(name);
        handOut(facts, wikiBy[name], (row) => row[1], (fact, row) => { fact.wiki = { skill: row[1], source: row[2] }; });
      }
      if (papers[name]) handOut(facts, papers[name], (paper) => paper.r, (fact, paper) => { fact.paper = paper; });
      // A trainer's line was tied to every recipe of that name when it was read: keep it on one.
      const trained = facts.filter((fact) => fact.train);
      if (trained.length > 1) {
        const known = trained.filter((fact) => fact.k !== undefined);
        const among = trained[0].train.known && known.length ? known : trained;
        const keepers = new Set();
        handOut(among, [trained[0].train], (train) => train.r, (fact) => keepers.add(fact));
        for (const fact of trained) if (!keepers.has(fact)) delete fact.train;
      }
    }
    for (const fact of Object.values(entry.recipes)) {
      if (fact.wiki) continue;
      const made = fact.i && cat.items[fact.i] && cat.items[fact.i].n;
      if (made && made !== fact.n && wikiBy[made] && !used.has(made)) {
        used.add(made);
        fact.wiki = { skill: wikiBy[made][0][1], source: wikiBy[made][0][2] };
      }
    }
    entry.wikiUnused = Object.keys(wikiBy).filter((name) => !used.has(name));
    if (shared) notes.push(`${shared} names are shared by more than one recipe: what the lists say of a name is handed out by skill`);
    cat.lines[line] = entry;
  }
  return cat;
}

// Reading the game's saved file ---------------------------------------------------

// The value of a Lua table constructor as the game writes it: tables, strings,
// numbers, true/false/nil, and "-- [1]" comments.
function parseLua(text, start) {
  let i = start;
  const skip = () => {
    for (;;) {
      while (i < text.length && /\s/.test(text[i])) i++;
      if (text.startsWith("--", i)) {
        while (i < text.length && text[i] !== "\n") i++;
      } else {
        return;
      }
    }
  };
  const string = () => {
    const quote = text[i++];
    let out = "";
    while (i < text.length && text[i] !== quote) {
      if (text[i] === "\\") {
        const c = text[++i];
        if (c === "n") out += "\n";
        else if (c === "r") out += "\r";
        else if (c === "t") out += "\t";
        else if (/\d/.test(c)) {
          let digits = c;
          while (digits.length < 3 && /\d/.test(text[i + 1])) digits += text[++i];
          out += String.fromCharCode(Number(digits));
        } else out += c; // \\ \" \' and an escaped line break
        i++;
      } else out += text[i++];
    }
    i++;
    // The game writes bytes; names with accents are UTF-8.
    return Buffer.from(out, "latin1").toString("utf8");
  };
  const value = () => {
    skip();
    const c = text[i];
    if (c === "{") {
      i++;
      const table = {};
      let index = 1;
      for (;;) {
        skip();
        if (text[i] === "}") { i++; break; }
        let key;
        if (text[i] === "[") {
          i++;
          key = value();
          skip();
          if (text[i] !== "]") throw new Error("expected ] at " + i);
          i++;
          skip();
          if (text[i] !== "=") throw new Error("expected = at " + i);
          i++;
          table[key] = value();
        } else {
          const m = /^([A-Za-z_][A-Za-z0-9_]*)\s*=/.exec(text.slice(i, i + 200));
          if (m) {
            i += m[0].length;
            table[m[1]] = value();
          } else {
            table[index++] = value();
          }
        }
        skip();
        if (text[i] === "," || text[i] === ";") i++;
      }
      return table;
    }
    if (c === '"' || c === "'") return string();
    const m = /^(true|false|nil|-?(?:0x[0-9a-fA-F]+|\d+\.?\d*(?:[eE][-+]?\d+)?|\.\d+))/.exec(text.slice(i, i + 60));
    if (!m) throw new Error("cannot read the saved file at position " + i + ": " + JSON.stringify(text.slice(i, i + 40)));
    i += m[0].length;
    return m[0] === "true" ? true : m[0] === "false" ? false : m[0] === "nil" ? null : Number(m[0]);
  };
  return value();
}

// The collected facts in a saved file, or null when it has none.
function factsInSavedFile(file) {
  const text = fs.readFileSync(file, "latin1");
  const m = /(^|\n)\s*DragonworldDB\s*=\s*/.exec(text);
  if (!m) throw new Error(file + ": no DragonworldDB in this file");
  const saved = parseLua(text, m.index + m[0].length);
  const facts = saved && saved.modules && saved.modules.professions && saved.modules.professions.facts;
  return facts && facts.v === 1 ? facts : null;
}

// Merging a reading into the facts file -----------------------------------------

const list = (table) => (table && typeof table === "object" ? Object.keys(table).filter((k) => /^\d+$/.test(k)).sort((a, b) => a - b).map((k) => table[k]) : []);
const emptyFacts = () => ({ format: 1, readings: [], lines: {}, items: {}, vendors: {}, trainers: {} });

function mergeColours(into, from) {
  for (const [key, skill] of Object.entries(from || {})) {
    if (typeof skill !== "number") continue;
    const lowest = key.endsWith("1");
    if (into[key] === undefined || (lowest ? skill < into[key] : skill > into[key])) into[key] = skill;
  }
}

// Adds one reading (the facts table of one saved file) to the merged facts.
// Names are in the reader's game language: trainer and vendor entries are tied
// to recipes here, inside the reading, where the names match. Returns a summary.
function mergeReading(all, reading, label) {
  const english = ENGLISH_LOCALES.has(reading.locale);
  const summary = { from: label, build: reading.build || "", locale: reading.locale || "", lines: {} };
  const setName = (target, name) => {
    if (typeof name === "string" && name !== "" && (english || !target.n || !target.english)) {
      target.n = name;
      target.english = english || undefined;
    }
  };
  const byName = {}; // [recipe name] = [{ line, id }]
  const byMade = {}; // [name of the item a recipe makes] = [{ line, id }]
  for (const [line, entry] of Object.entries(reading.lines || {})) {
    const into = (all.lines[line] ||= { name: "", max: 0, at: [], recipes: {}, ranks: {} });
    if (english && entry.name) into.name = entry.name;
    into.name ||= entry.name || "";
    into.localName = entry.name || into.localName;
    into.max = Math.max(into.max, entry.max || 0);
    into.at = [...new Set([...into.at, ...Object.keys(entry.at || {}).map(Number)])].sort((a, b) => a - b);
    let count = 0;
    for (const [id, fact] of Object.entries(entry.recipes || {})) {
      if (!fact || typeof fact !== "object") continue;
      count++;
      const recipe = (into.recipes[id] ||= {});
      setName(recipe, fact.n);
      if (fact.n) (byName[fact.n] ||= []).push({ line, id });
      const made = fact.i && reading.items && reading.items[fact.i] && reading.items[fact.i].n;
      if (made) (byMade[made] ||= []).push({ line, id });
      if (fact.g > 0) recipe.g = fact.g;
      if (fact.u > (recipe.u || 0)) recipe.u = fact.u;
      if (fact.st !== undefined && fact.st !== null) recipe.st = fact.st;
      if (fact.src) recipe.src = fact.src;
      if (fact.p) recipe.p = fact.p;
      const reagents = list(fact.r).map((r) => [r[1], r[2]]).filter((r) => r[0] > 0 && r[1] > 0);
      if (reagents.length) recipe.r = reagents;
      if (fact.i > 0) {
        recipe.i = fact.i;
        recipe.q1 = fact.q1 || 1;
        recipe.q2 = fact.q2 || recipe.q1;
      }
      const needs = list(fact.req).map((r) => [r[1], r[2] || 0]);
      if (needs.length && (english || !recipe.req)) recipe.req = needs;
      if (typeof fact.k === "number") recipe.k = Math.min(recipe.k ?? fact.k, fact.k);
      if (fact.c) mergeColours((recipe.c ||= {}), fact.c);
      if (fact.cu) mergeColours((recipe.cu ||= {}), fact.cu);
    }
    summary.lines[line] = { name: entry.name || "", skills: Object.keys(entry.at || {}).map(Number).sort((a, b) => a - b), recipes: count };
  }
  for (const [id, item] of Object.entries(reading.items || {})) {
    if (!item || typeof item !== "object") continue;
    const into = (all.items[id] ||= {});
    setName(into, item.n);
    for (const key of ["q", "k", "p", "c", "s"]) if (typeof item[key] === "number") into[key] = item[key];
  }

  // A profession by the name the reader's game uses for it.
  const lineByName = {};
  for (const [line, entry] of Object.entries(reading.lines || {})) if (entry.name) lineByName[entry.name] = line;

  summary.unmatched = [];
  for (const [npc, place] of Object.entries(reading.trainers || {})) {
    if (!place || typeof place !== "object") continue;
    const trainer = (all.trainers[npc] ||= {});
    setName(trainer, place.n);
    trainer.z = place.z || trainer.z;
    trainer.f = side(trainer.f, place.f);
    for (const [name, service] of Object.entries(place.s || {})) {
      const line = lineByName[service.s];
      let matches = (byName[name] || []).filter((m) => !line || m.line === line);
      if (!matches.length) matches = (byMade[name] || []).filter((m) => !line || m.line === line);
      if (matches.length) {
        for (const m of matches) {
          const train = (all.lines[m.line].recipes[m.id].train ||= { npc: [] });
          if (service.known) train.known = true;
          train.r = service.r || 0;
          train.c = service.c || 0;
          train.l = service.l || 0;
          if (!train.npc.includes(Number(npc) || npc)) train.npc.push(Number(npc) || npc);
        }
      } else if (line && (service.step || /* a rank has a level requirement and no recipe */ service.l > 0)) {
        all.lines[line].ranks[service.r || 0] = { n: name, r: service.r || 0, l: service.l || 0, c: service.c || 0 };
      } else if (service.s) {
        // A recipe the crafting window did not list (or a profession not read yet).
        summary.unmatched.push({ trainer: place.n, name, skill: service.s, r: service.r || 0, c: service.c || 0 });
      }
    }
  }
  for (const [npc, place] of Object.entries(reading.vendors || {})) {
    if (!place || typeof place !== "object") continue;
    const vendor = (all.vendors[npc] ||= { i: {} });
    setName(vendor, place.n);
    vendor.z = place.z || vendor.z;
    vendor.f = side(vendor.f, place.f);
    vendor.i = {}; // the stock as it was at the latest reading
    for (const [itemID, item] of Object.entries(place.i || {})) {
      if (!item || typeof item.p !== "number") continue;
      vendor.i[itemID] = { p: item.p, k: item.k || 1, a: item.a ?? -1, x: item.x || undefined, c: item.c, s: item.s };
      if (item.c !== 9) continue;
      // A recipe: the one named after "Plans: " (or "Pattern: ", "Formula: " ...).
      const itemName = reading.items && reading.items[itemID] && reading.items[itemID].n;
      const need = recipeItemNeed(list(item.tt), lineByName);
      let matches = itemName && itemName.includes(": ") ? byName[itemName.slice(itemName.indexOf(": ") + 2)] || [] : [];
      if (need.line) matches = matches.filter((m) => m.line === need.line);
      for (const m of matches) {
        const sold = (all.lines[m.line].recipes[m.id].sold ||= []);
        const entry = { npc: Number(npc) || npc, item: Number(itemID), p: item.p, a: item.a ?? -1, r: need.skill, x: item.x || undefined };
        const at = sold.findIndex((s) => s.npc === entry.npc && s.item === entry.item);
        if (at >= 0) sold[at] = entry; else sold.push(entry);
      }
      if (!matches.length) summary.unmatched.push({ vendor: place.n, name: itemName || "item " + itemID, r: need.skill });
    }
  }
  return summary;
}

// The skill a recipe item asks for, from its tooltip lines: the line that names a
// profession and ends with a number in brackets ("Requires Blacksmithing (160)").
// The line listing the materials ends that way too, but has commas or no profession.
function recipeItemNeed(lines, lineByName) {
  for (const text of lines) {
    const m = typeof text === "string" && /\((\d+)\)\s*$/.exec(text);
    if (!m) continue;
    for (const [name, line] of Object.entries(lineByName)) {
      if (name && text.includes(name)) return { skill: Number(m[1]), line };
    }
  }
  return { skill: 0 };
}

// "A", "H" or "N" (seen by both sides).
function side(before, now) {
  if (!now) return before;
  return !before || before === now ? now : "N";
}

// The model ------------------------------------------------------------------------

// The limits for where a recipe turns yellow, from everything seen of it.
function yellowLimits(recipe, learn) {
  const gray = recipe.g;
  let low = Math.max(1, learn ?? 1), high = gray;
  for (const seen of [recipe.c, recipe.cu]) {
    if (!seen) continue;
    if (seen.o2 !== undefined) low = Math.max(low, seen.o2 + 1);          // still orange at o2
    if (seen.y2 !== undefined) low = Math.max(low, 2 * seen.y2 - gray + 1); // still yellow at y2: green comes later
    if (seen.y1 !== undefined) high = Math.min(high, seen.y1);            // already yellow at y1
    if (seen.e1 !== undefined) high = Math.min(high, 2 * seen.e1 - gray); // already green at e1
  }
  return [low, high];
}

function buildModel(all, line) {
  const entry = all.lines[line];
  const problems = [...((all.notes && all.notes[line]) || [])];
  const recipes = {};
  const makers = {}; // [itemID] = recipes of this profession that make it
  // A trainer of this profession has been read with the recipes you know in its list.
  const trained = Object.values(entry.recipes).some((fact) => fact.train && fact.train.known);
  const differs = []; // where the wiki and the game tell different things
  for (const [id, fact] of Object.entries(entry.recipes)) {
    if (!(fact.g > 0) || !fact.r || !fact.r.length) continue;
    const table = fact.table, wiki = fact.wiki, paper = fact.paper;
    const recipe = { id: Number(id), name: fact.n || "recipe " + id, gray: fact.g, up: Math.max(1, fact.u || 1), reagents: fact.r,
      creates: fact.i, makes: fact.i ? ((fact.q1 || 1) + (fact.q2 || fact.q1 || 1)) / 2 : 0, needs: fact.req || [], fact, listed: fact.listed };
    // How you get it, and the lowest skill you can have it at. The game's own
    // trainer and vendor windows come first, then the client table (what you get
    // with the profession), then the wiki.
    const sold = (fact.sold || []).filter((s) => !s.x && s.r > 0);
    if (fact.train) {
      recipe.source = fact.train.r <= 1 && fact.train.c === 0 ? "starter" : "trainer";
      recipe.learn = Math.max(1, fact.train.r);
      recipe.cost = fact.train.c;
      if (wiki && (wiki.source !== "trainer" || wiki.skill !== recipe.learn)) differs.push(`${recipe.name}: the trainer asks ${recipe.learn}, the wiki says ${wiki.source} ${wiki.skill}`);
    } else if (fact.k === 1 || (table && table.a === 1)) {
      recipe.source = "starter"; // known at skill 1 and no trainer asks for it, or the client table says so
      recipe.learn = 1;
    } else if (!table && fact.k !== undefined && trained && !sold.length && fact.g <= STARTER_GRAY) {
      // No client table to tell: learned, in no trainer's list we have read, sold by no
      // vendor, and gray early. Taken to be known from the start.
      recipe.source = "starter";
      recipe.learn = 1;
      recipe.assumed = true;
    } else if (wiki && wiki.source === "trainer") {
      recipe.source = "trainer";
      recipe.learn = Math.max(1, wiki.skill);
      recipe.byWiki = true;
    } else if (wiki && wiki.source === "start") {
      recipe.source = "starter";
      recipe.learn = 1;
      recipe.byWiki = true;
    } else if (sold.length) {
      recipe.source = "vendor";
      recipe.learn = Math.max(1, ...sold.map((s) => s.r || 1));
      recipe.sold = sold;
    } else if (wiki && wiki.source === "vendor" && paper && paper.rep) {
      recipe.source = "other"; // the vendor asks for reputation
      recipe.how = "reputation";
      recipe.learn = paper.r > 0 ? paper.r : undefined;
    } else if (wiki && wiki.source === "vendor") {
      // The wiki says a vendor sells it, not which. The recipe item tells the skill it needs.
      recipe.source = "vendor";
      recipe.learn = Math.max(1, (paper && paper.r) || wiki.skill);
      recipe.sold = [];
      recipe.paper = paper;
      recipe.byWiki = true;
    } else {
      recipe.source = "other";
      recipe.how = wiki ? wiki.source : undefined;
      recipe.learn = paper && paper.r > 0 ? paper.r : undefined;
    }
    // Without a table, the skill a recipe is learned at is taken as the lowest yellow can be. (With one we
    // know better: in Forever some recipes are yellow already when you can learn them.)
    let [low, high] = yellowLimits(fact, table || recipe.source === "other" ? undefined : recipe.learn);
    // Not known where it is learned: take it that orange lasts at most 75 points.
    if (recipe.learn === undefined && !table) low = Math.max(low, Math.min(high, recipe.gray - 75));
    if (low > high) {
      problems.push(`${recipe.name} (${id}): the colours seen do not fit together (yellow after ${low - 1} and by ${high})`);
      low = high = Math.round((low + high) / 2);
    }
    recipe.yellow = Math.min(recipe.gray, Math.max(1, Math.round((low + high) / 2)));
    recipe.estimated = high - low > 2;
    recipe.limits = [low, high];
    if (table && tableFits(fact)) {
      recipe.yellow = Math.max(1, table.y);
      recipe.estimated = false;
      recipe.exact = true;
    } else if (table) {
      problems.push(`${recipe.name} (${id}): the client table (yellow ${table.y}, gray ${table.g}) does not fit what the game showed `
        + `(gray ${fact.g}, yellow between ${yellowLimits(fact, 1).join(" and ")}): the game's own limits are used`);
    }
    recipe.green = Math.floor((recipe.yellow + recipe.gray) / 2);
    recipe.slow = !!(table && table.cd >= SLOW); // a cooldown: no way to level
    recipes[id] = recipe;
    if (recipe.creates) (makers[recipe.creates] ||= []).push(recipe);
  }
  if (differs.length) problems.push(`the wiki and the game's trainers differ for ${differs.length}: ${differs.slice(0, 5).join("; ")}`);
  for (const made of Object.values(makers)) made.sort((a, b) => (a.learn ?? 999) - (b.learn ?? 999) || a.id - b.id);
  return { line, entry, recipes, makers, problems };
}

// What every other profession makes: [itemID] = { line, recipe }.
function madeElsewhere(all, line) {
  const made = {};
  for (const [other, entry] of Object.entries(all.lines)) {
    if (other === String(line)) continue;
    for (const [id, fact] of Object.entries(entry.recipes)) {
      if (fact.table && fact.table.cd >= SLOW) continue; // a transmute, say: nobody gets their materials that way
      if (fact.i && fact.r && !made[fact.i]) made[fact.i] = { line: Number(other), id: Number(id), fact };
    }
  }
  return made;
}

// The cheapest way a vendor sells an item: { price per piece, limited }.
function vendorOffer(all, itemID) {
  let best;
  for (const vendor of Object.values(all.vendors)) {
    const item = vendor.i && vendor.i[itemID];
    if (!item || item.x || !(item.p > 0)) continue;
    const offer = { price: item.p / (item.k || 1), limited: item.a !== -1 };
    if (!best || (best.limited && !offer.limited) || (best.limited === offer.limited && offer.price < best.price)) best = offer;
  }
  // No vendor's window read in the game has it, but the wiki says vendors sell it: the price is
  // the one in the client table (what a vendor asks), or four times what a vendor pays.
  if (!best && all.wikiVendor && all.wikiVendor[itemID]) {
    const item = all.items[itemID] || {};
    best = { price: item.b > 0 ? item.b : (item.p || 0) * 4, limited: !!all.wikiVendor[itemID].limited, byWiki: true };
  }
  return best;
}

// A recipe anyone can get ...
function usable(recipe) {
  return recipe.source === "trainer" || recipe.source === "starter" || recipe.source === "vendor";
}
// ... and that you can make again and again.
function routable(recipe) {
  return usable(recipe) && !recipe.slow;
}

function effortOf(all, model) {
  const elsewhere = madeElsewhere(all, model.line);
  const memo = {};
  const kinds = {}; // [itemID] = "vendor" | "craft" | "prof" | "gather" | "other"
  const item = (itemID, depth = 0) => {
    if (memo[itemID] !== undefined) return memo[itemID];
    const info = all.items[itemID] || {};
    const offer = vendorOffer(all, itemID);
    const raw = info.c === 7 || info.c === 5; // trade goods and reagents: things you gather, find or buy
    const makers = model.makers[itemID] || [];
    // What the thing counts when you must get it as it is. Gear, potions and the like that nothing we can
    // use makes, quest items, and what this profession makes only with a cooldown: not for levelling.
    const plain = () => (offer ? WEIGHTS.vendorLimited : info.q !== undefined && (!raw || makers.length) ? WEIGHTS.special : materialWeight(info));
    let effort;
    if (offer && !offer.limited) {
      kinds[itemID] = "vendor";
      effort = WEIGHTS.vendor + offer.price * WEIGHTS.vendorPerCopper;
    } else {
      const maker = makers.find((r) => routable(r) && r.source !== "vendor"
        && !r.reagents.some(([sub]) => (model.makers[sub] || []).some((m) => m.reagents.some(([x]) => x === itemID))));
      if (maker && depth < 5) {
        kinds[itemID] = "craft";
        memo[itemID] = Infinity; // a loop never pays
        effort = (WEIGHTS.craft + WEIGHTS.made + maker.reagents.reduce((sum, [sub, count]) => sum + count * item(sub, depth + 1), 0)) / (maker.makes || 1);
        if (!isFinite(effort)) effort = plain();
      } else if (elsewhere[itemID] && depth < 5) {
        kinds[itemID] = "prof";
        const fact = elsewhere[itemID].fact;
        const per = ((fact.q1 || 1) + (fact.q2 || fact.q1 || 1)) / 2;
        memo[itemID] = Infinity;
        effort = (elsewhere[itemID].line === MINING ? WEIGHTS.smelted : WEIGHTS.otherProfession)
          + fact.r.reduce((sum, [sub, count]) => sum + count * item(sub, depth + 1), 0) / per;
        if (!isFinite(effort)) effort = plain();
      } else {
        kinds[itemID] = info.c === 7 && GATHERED_SUBCLASS.has(info.s) ? "gather" : "other";
        effort = plain();
      }
    }
    memo[itemID] = effort;
    return effort;
  };
  const craft = (recipe) => WEIGHTS.craft + recipe.reagents.reduce((sum, [itemID, count]) => sum + count * item(itemID), 0);
  return { item, craft, kinds, elsewhere };
}

function chance(recipe, skill) {
  if (skill < recipe.yellow) return 1;
  if (skill >= recipe.gray) return 0;
  return (recipe.gray - skill) / (recipe.gray - recipe.yellow);
}

// The tools a recipe needs that the profession makes itself: [{ name, itemID, maker }].
function ownTools(all, model, recipe) {
  const tools = [];
  for (const [name, type] of recipe.needs) {
    if (type !== 1) continue; // a place (anvil, forge), not a tool
    for (const [itemID, makers] of Object.entries(model.makers)) {
      const info = all.items[itemID];
      if (info && info.n === name && makers.some(routable)) tools.push({ name, itemID: Number(itemID), maker: makers.find(routable) });
    }
  }
  return tools;
}

// The cheapest route from 1 to MAX_SKILL. Returns { steps, gaps, effort }.
function findRoute(all, model, effort) {
  const candidates = Object.values(model.recipes).filter(routable).sort((a, b) => a.id - b.id);
  for (const recipe of candidates) {
    recipe.craftEffort = effort.craft(recipe);
    recipe.tools = ownTools(all, model, recipe);
    // A tool you make yourself must be learnable first.
    recipe.from = Math.max(recipe.learn, ...recipe.tools.map((t) => t.maker.learn));
    recipe.learnEffort = recipe.source === "trainer" ? (recipe.cost || 0) * WEIGHTS.trainerPerCopper
      : recipe.source === "vendor" ? WEIGHTS.vendorRecipe
        + (recipe.sold.length ? Math.min(...recipe.sold.map((s) => s.p || 0)) : (recipe.paper && recipe.paper.b) || 0) * WEIGHTS.vendorRecipePerCopper
        + (recipe.sold.length && recipe.sold.every((s) => s.a !== -1) ? WEIGHTS.vendorRecipeLimited : 0) : 0;
  }
  const n = candidates.length;
  // best[r] = the least effort to stand at the current skill with recipe r as the last one used.
  let best = new Array(n).fill(Infinity);
  const back = []; // back[skill][r] = the recipe used for the point before
  const gaps = [];
  let startAny = true; // at skill 1 nothing has been used yet
  for (let skill = 1; skill < MAX_SKILL; skill++) {
    // The cheapest and second cheapest way to stand here, for "came from another recipe".
    let first = -1, second = -1;
    for (let r = 0; r < n; r++) {
      if (best[r] === Infinity) continue;
      if (first < 0 || best[r] < best[first]) { second = first; first = r; }
      else if (second < 0 || best[r] < best[second]) second = r;
    }
    const next = new Array(n).fill(Infinity);
    const from = new Array(n).fill(-1);
    let any = false;
    // Green recipes are used only where nothing better is known.
    const open = (limit) => candidates.some((recipe) => skill >= recipe.from && chance(recipe, skill) >= limit);
    const limit = open(WEIGHTS.minChance) ? WEIGHTS.minChance : WEIGHTS.lastResort;
    for (let r = 0; r < n; r++) {
      const recipe = candidates[r];
      if (skill < recipe.from) continue;
      const p = chance(recipe, skill);
      if (p < limit) continue;
      const point = recipe.craftEffort / (p * recipe.up);
      let before, via;
      if (startAny) {
        before = recipe.learnEffort;
        via = -1;
      } else {
        const stay = best[r];
        const other = first === r ? second : first;
        const change = other >= 0 ? best[other] + WEIGHTS.switchRecipe + recipe.learnEffort : Infinity;
        if (stay <= change) { before = stay; via = r; } else { before = change; via = other; }
      }
      if (before === Infinity) continue;
      next[r] = before + point;
      from[r] = via;
      any = true;
    }
    if (!any) {
      // Nothing known gives a point here: note it, and carry on as if it were free.
      gaps.push(skill);
      back[skill] = best.map((_, r) => r);
      continue;
    }
    startAny = false;
    best = next;
    back[skill] = from;
  }
  if (startAny) return { steps: [], gaps, effort: Infinity };
  let r = 0;
  for (let k = 1; k < n; k++) if (best[k] < best[r]) r = k;
  const total = best[r];
  const used = new Array(MAX_SKILL).fill(null);
  for (let skill = MAX_SKILL - 1; skill >= 1; skill--) {
    if (r < 0) break;
    if (!gaps.includes(skill)) used[skill] = candidates[r];
    r = back[skill] ? back[skill][r] : r;
  }
  const steps = [];
  for (let skill = 1; skill < MAX_SKILL; skill++) {
    const recipe = used[skill];
    const last = steps[steps.length - 1];
    if (last && last.recipe === recipe && last.to === skill) last.to = skill + 1;
    else steps.push({ from: skill, to: skill + 1, recipe });
  }
  return { steps: steps.filter((s) => s.recipe), gaps, effort: total };
}

// Gives a tool the profession makes itself a step of its own: one sure point,
// as late as it still is orange and before the first step that needs it.
function addToolSteps(steps) {
  const done = new Set();
  for (let index = 0; index < steps.length; index++) {
    for (const tool of steps[index].recipe.tools || []) {
      if (done.has(tool.itemID)) continue;
      done.add(tool.itemID);
      if (steps.some((s) => s.recipe === tool.maker)) continue; // the route makes it anyway
      const need = steps[index].from;
      const at = Math.min(need, tool.maker.yellow - 1);
      if (at < tool.maker.learn) continue; // never a sure point: it stays in the list of tools
      // Take the point at `at` from the step that had it.
      const host = steps.findIndex((s) => s.from <= at && at < s.to);
      if (host < 0) continue;
      const { from, to, recipe } = steps[host];
      const parts = [];
      if (from < at) parts.push({ from, to: at, recipe });
      parts.push({ from: at, to: at + 1, recipe: tool.maker, tool: true });
      if (at + 1 < to) parts.push({ from: at + 1, to, recipe });
      steps.splice(host, 1, ...parts);
      index = -1; // start over: the list changed
      break;
    }
  }
  return steps;
}

// How many crafts a step takes on average (the same sum the addon makes).
function stepCrafts(recipe, from, to) {
  let crafts = 0;
  for (let skill = from; skill < to; skill += recipe.up) crafts += 1 / Math.max(chance(recipe, skill), 0.05);
  return Math.max(Math.ceil((to - from) / recipe.up), Math.round(crafts));
}

// One profession: its route and everything the route points to.
function buildProfession(all, line) {
  const model = buildModel(all, line);
  // The same search three times, each with its own measure of what a craft costs.
  const routes = {};
  let effort;
  for (const kind of Object.keys(KINDS)) {
    WEIGHTS = KINDS[kind];
    effort = effortOf(all, model);
    const route = findRoute(all, model, effort);
    routes[kind] = { steps: addToolSteps(route.steps), gaps: route.gaps, total: route.effort };
  }

  // What a route makes on the way for later steps, and the intermediate
  // products it needs but does not make as a step.
  const wanted = new Map(); // recipe id -> recipe
  const makes = {};
  const add = (recipe) => {
    if (wanted.has(recipe.id)) return;
    wanted.set(recipe.id, recipe);
    for (const [itemID] of recipe.reagents) {
      if (effort.kinds[itemID] === undefined) effort.item(itemID);
      if (effort.kinds[itemID] !== "craft" || makes[itemID]) continue;
      const maker = model.makers[itemID].find((r) => routable(r) && r.source !== "vendor");
      makes[itemID] = maker.id;
      add(maker);
    }
  };
  for (const { steps } of Object.values(routes)) {
    steps.forEach((step, index) => {
      add(step.recipe);
      const made = step.recipe.creates;
      if (step.tool) step.note = "PROF_NOTE_TOOL";
      else if (made && steps.slice(index + 1).some((later) => later.recipe !== step.recipe && later.recipe.reagents.some(([itemID]) => itemID === made))) step.note = "PROF_NOTE_KEEP";
      else if (step.recipe.source === "vendor" && !steps.slice(0, index).some((s) => s.recipe === step.recipe)) step.note = "PROF_NOTE_BUY_RECIPE";
    });
  }

  // The ranks: what the trainer asks for each.
  const ranks = Object.values(model.entry.ranks || {}).sort((a, b) => a.r - b.r);
  const gates = CAPS.map((cap, index) => {
    // The rank that lifts the cap is the one asking for a skill just below it.
    const rank = ranks.find((r) => r.r < cap && r.r >= (index ? CAPS[index - 1] : 1)) || null;
    if (rank) return [cap, rank.r, rank.l, "trainer"];
    const rule = RANKS[line] && RANKS[line][index];
    return rule ? [cap, rule[0], rule[1], rule[2]] : [cap, 0, 0, ""];
  });

  const whole = ({ steps, gaps }) => steps.length > 0 && gaps.length === 0 && steps[0].from === 1 && steps[steps.length - 1].to === MAX_SKILL;
  const complete = Object.values(routes).every(whole);
  return { line, model, effort, routes, steps: routes.fast.steps, makes, gates, wanted, gaps: routes.fast.gaps, complete };
}

// Writing ProfessionData.lua ------------------------------------------------------

function lua(value) {
  if (value === null || value === undefined) return "nil";
  if (typeof value === "boolean") return value ? "true" : "false";
  if (typeof value === "number") return String(Math.round(value * 100) / 100);
  if (typeof value === "string") return '"' + value.replace(/\\/g, "\\\\").replace(/"/g, '\\"').replace(/\n/g, "\\n") + '"';
  if (Array.isArray(value)) return "{ " + value.map(lua).join(", ") + " }";
  const parts = [];
  for (const [k, v] of Object.entries(value)) {
    if (v === undefined || v === null || v === false) continue;
    const key = /^[A-Za-z_][A-Za-z0-9_]*$/.test(k) ? k : /^\d+$/.test(k) ? "[" + k + "]" : "[" + lua(k) + "]";
    parts.push(key + " = " + lua(v));
  }
  return "{ " + parts.join(", ") + " }";
}

const toolKey = (name) => name.toLowerCase().replace(/[^a-z0-9]+/g, "_").replace(/^_|_$/g, "") || "tool";

function collect(all, professions) {
  const data = { professions: {}, recipes: {}, items: {}, vendors: {}, tools: {} };
  const usedItems = new Set();
  for (const p of professions) {
    for (const recipe of p.wanted.values()) {
      const named = {};
      if (recipe.creates) {
        named.creates = recipe.creates;
        if (recipe.makes !== 1) named.makes = recipe.makes;
        usedItems.add(recipe.creates);
      }
      if (recipe.up !== 1) named.up = recipe.up;
      if (recipe.estimated) named.est = true;
      if (recipe.source === "starter") named.starter = true;
      if (recipe.source === "trainer") {
        named.trainer = true;
        if (recipe.cost) named.cost = recipe.cost;
      }
      if (recipe.source === "vendor") {
        if (recipe.sold.length) {
          named.vendors = recipe.sold.map((s) => [s.npc, s.p || 0, 0, 0, s.a !== -1 ? 1 : 0]);
          named.recipeItem = recipe.sold[0].item;
          for (const s of recipe.sold) {
            const vendor = all.vendors[s.npc];
            if (vendor) data.vendors[s.npc] = [vendor.n || "", vendor.f || "N", vendor.z || ""];
          }
        } else {
          named.vendor = true; // a vendor sells it; which one is not known
          if (recipe.paper) named.recipeItem = recipe.paper.item;
        }
        if (named.recipeItem) usedItems.add(named.recipeItem);
      }
      const tools = [];
      for (const [name, type] of recipe.needs) {
        if (type !== 1) { // 0 = something to stand at, 2 = an area; 1 = a tool
          named.focus = named.focus ? named.focus + ", " + name : name;
          continue;
        }
        const key = toolKey(name);
        const ids = Object.entries(all.items).filter(([, item]) => item.n === name).map(([id]) => Number(id));
        data.tools[key] = [name, ids];
        ids.forEach((id) => usedItems.add(id));
        tools.push(key);
      }
      if (tools.length) named.tools = tools;
      data.recipes[recipe.id] = [[recipe.name, recipe.learn ?? 1, [recipe.learn ?? 1, recipe.yellow, recipe.green, recipe.gray], recipe.reagents], named];
      recipe.reagents.forEach(([itemID]) => usedItems.add(itemID));
    }
    for (const itemID of usedItems) {
      if (data.items[itemID]) continue;
      const info = all.items[itemID] || {};
      if (p.effort.kinds[itemID] === undefined) p.effort.item(itemID);
      const kind = p.effort.kinds[itemID] || "other";
      const offer = vendorOffer(all, itemID);
      const entry = [info.n || "item " + itemID, info.q ?? 1, kind, offer && !offer.limited ? Math.round(offer.price) : 0];
      if (kind === "prof") entry.push(ENGLISH[p.effort.elsewhere[itemID].line] || all.lines[p.effort.elsewhere[itemID].line].name);
      data.items[itemID] = entry;
    }
    data.professions[p.line] = {
      name: ENGLISH[p.line] || p.model.entry.name, icon: "Interface\\Icons\\" + (ICONS[p.line] || "INV_Misc_QuestionMark"),
      secondary: SECONDARY.has(p.line), gates: p.gates, makes: p.makes,
      steps: p.routes.fast.steps.map((s) => ({ from: s.from, to: s.to, recipe: s.recipe.id, note: s.note, name: s.recipe.name })),
      routes: Object.fromEntries(Object.keys(KINDS).filter((kind) => kind !== "fast").map((kind) =>
        [kind, p.routes[kind].steps.map((s) => ({ from: s.from, to: s.to, recipe: s.recipe.id, note: s.note, name: s.recipe.name }))])),
    };
  }
  return data;
}

function write(data, all, file) {
  const out = [];
  const today = new Date().toISOString().slice(0, 10);
  const builds = [...new Set(all.readings.map((r) => r.build).filter(Boolean))].sort();
  out.push("-- Dragonworld - data for the Professions tab");
  out.push("-- Made " + today + " by tools\\make_profession_data.js. DO NOT edit by hand: run the script again.");
  out.push("--");
  out.push("-- The routes are our own: worked out by the script, for every skill point the recipe that costs the");
  out.push("-- least by one of three measures (fewest crafts, fewest materials, cheapest), for the whole way from 1 to");
  out.push("-- " + MAX_SKILL + " at once. The method is described at the top of the script. What it is worked out from:");
  out.push("--   1. The game itself: what the addon collects in the game (Professions.lua, \"Recipe facts\"), kept in");
  out.push("--      tools\\profession_facts.json: " + all.readings.length + " readings, game version " + (builds.join(", ") || "?") + ".");
  if (TABLES) {
    out.push("--   2. The game client's own tables, version " + TABLES.version + ", as wago.tools publishes them (" + TABLES_URL + "):");
    out.push("--      the skill where a recipe turns yellow, which the game does not tell an addon, and the recipes of");
    out.push("--      professions no character of ours has opened. Where the game has shown a recipe, the tables are used");
    out.push("--      only when they agree with it.");
  }
  if (WIKI) {
    out.push("--   3. Warcraft Wiki (" + WIKI_URL + "): which recipes a trainer teaches, and at which skill, from its pages");
    out.push("--      " + Object.values(WIKI.pages).map((p) => "\"" + p.title + "\"").join(", ") + ",");
    out.push("--      read " + WIKI.fetched + ". Changed here: only the name, skill and source of each recipe were taken, and the");
    out.push("--      game's own trainer lists are used instead where we have them. Also from the wiki: which materials");
    out.push("--      vendors sell (the page of each item), and how the ranks of some professions are learned.");
    out.push("--");
    out.push("-- LICENCE OF THIS FILE: because it builds on Warcraft Wiki's text, this file is licensed under");
    out.push("-- Creative Commons Attribution-ShareAlike 4.0 International, " + WIKI_LICENCE.replace(/^[^(]*\(|\)$/g, "") + " .");
    out.push("-- You may copy and change it if you credit Warcraft Wiki and Dragonworld and share it under the same licence.");
  }
  out.push("--");
  out.push("-- A recipe with est = true has a yellow point that is estimated: no table had it, so it is the middle of");
  out.push("-- what the colours seen in the game allow.");
  out.push("--");
  out.push("-- professions[skillLine] = { name, icon, secondary, updated,");
  out.push("--     gates = { { learn before skill, needs skill, needs level, \"trainer\" or \"\" (not known) }, ... },");
  out.push("--     steps = { { from skill, to skill, recipe (spell ID), note = Locales key }, ... },  the route with fewest crafts");
  out.push("--     routes = { lean = { steps }, cheap = { steps } },  the routes with fewest materials and the cheapest one");
  out.push("--     makes = { [itemID] = the recipe the profession makes the intermediate product with } }");
  out.push("-- recipes[spellID] = { name, learned at skill, { orange, yellow, green, gray }, { { itemID, count }, ... },");
  out.push("--     creates = itemID, makes = count per craft (1 if not given), up = skill points per craft,");
  out.push("--     est = true when yellow and green are estimated, starter/trainer = true, cost = trainer price in copper,");
  out.push("--     vendors = { { npcID, price in copper, currencyID, currency amount, limited stock } }, or vendor = true when");
  out.push("--     a vendor sells the recipe but it is not known which,");
  out.push("--     recipeItem = itemID, tools = { tool keys }, focus = the place it must be made at }");
  out.push("-- items[itemID] = { name, quality, kind, vendor price in copper, made with (profession) }");
  out.push("--     kind: \"vendor\" (bought), \"craft\" (made by the profession), \"prof\" (made by another");
  out.push("--     profession), \"gather\" (gathered: ore, herbs, leather), \"other\" (drops, farmed or AH)");
  out.push("-- vendors[npcID] = { name, side (\"A\", \"H\" or \"N\" = seen by both), zone }");
  out.push("-- tools[key] = { name, { itemIDs } }");
  out.push("");
  out.push("local ADDON_NAME, DW = ...");
  out.push("");
  out.push("DW.ProfessionData = {");
  out.push("    generated = " + lua(today) + ",");
  out.push("    professions = {");
  for (const [line, p] of Object.entries(data.professions)) {
    out.push(`        [${line}] = {`);
    out.push(`            name = ${lua(p.name)}, icon = ${lua(p.icon)}, secondary = ${lua(p.secondary)}, updated = ${lua(today)},`);
    out.push(`            gates = ${lua(p.gates)},`);
    out.push("            steps = {");
    for (const s of p.steps) out.push(`                { ${s.from}, ${s.to}, ${s.recipe}${s.note ? ", note = " + lua(s.note) : ""} }, -- ${s.name}`);
    out.push("            },");
    out.push("            routes = {");
    for (const [kind, steps] of Object.entries(p.routes)) {
      out.push(`                ${kind} = {`);
      for (const s of steps) out.push(`                    { ${s.from}, ${s.to}, ${s.recipe}${s.note ? ", note = " + lua(s.note) : ""} }, -- ${s.name}`);
      out.push("                },");
    }
    out.push("            },");
    out.push(`            makes = ${lua(p.makes)},`);
    out.push("        },");
  }
  out.push("    },");
  out.push("    recipes = {");
  for (const id of Object.keys(data.recipes).map(Number).sort((a, b) => a - b)) {
    const [entry, named] = data.recipes[id];
    const rest = lua(named).slice(2, -2);
    out.push(`        [${id}] = { ${entry.map(lua).join(", ")}${rest ? ", " + rest : ""} },`);
  }
  out.push("    },");
  for (const part of ["items", "vendors"]) {
    out.push(`    ${part} = {`);
    for (const id of Object.keys(data[part]).sort((a, b) => a - b || String(a).localeCompare(String(b)))) {
      out.push(`        [${/^\d+$/.test(id) ? id : lua(id)}] = ${lua(data[part][id])},`);
    }
    out.push("    },");
  }
  out.push("    tools = {");
  for (const key of Object.keys(data.tools).sort()) out.push(`        ${key} = ${lua(data.tools[key])},`);
  out.push("    },");
  out.push("}");
  out.push("");
  fs.writeFileSync(file, out.join("\n"), "utf8");
}

// The report ---------------------------------------------------------------------

function report(all, professions) {
  const lines = [];
  for (const p of professions) {
    const name = ENGLISH[p.line] || p.model.entry.name;
    const recipes = Object.values(p.model.recipes);
    const count = (source) => recipes.filter((r) => r.source === source).length;
    lines.push("");
    lines.push(`${name} (${p.line}): read in the game at skill ${p.model.entry.at.join(", ") || "-"} (${p.model.entry.listed} recipes listed there); ${Object.keys(p.model.entry.recipes).length} recipes in all, `
      + `${recipes.length} with gray point and materials: ${count("trainer")} trainer, ${count("starter")} from the start, ${count("vendor")} vendor, ${count("other")} other`);
    for (const problem of p.model.problems) lines.push("  ! " + problem);
    const ranks = Object.values(p.model.entry.ranks || {}).sort((a, b) => a.r - b.r);
    if (ranks.length) lines.push("  ranks at the trainer: " + ranks.map((r) => `${r.n} (skill ${r.r}, level ${r.l})`).join("; "));
    if (!p.steps.length) {
      lines.push("  no route: no recipe that can be learned is known");
      continue;
    }
    for (const [kind, route] of Object.entries(p.routes)) {
      let crafts = 0;
      const pieces = {};
      for (const st of route.steps) {
        const n = stepCrafts(st.recipe, st.from, st.to);
        crafts += n;
        for (const [itemID, count] of st.recipe.reagents) pieces[itemID] = (pieces[itemID] || 0) + count * n;
      }
      const top = Object.entries(pieces).sort((a, b) => b[1] - a[1]).slice(0, 8).map(([itemID, n]) => n + " " + ((all.items[itemID] || {}).n || "item " + itemID)).join(", ");
      lines.push(`  -- ${KIND_NAMES[kind]}: ${crafts} crafts in ${route.steps.length} steps; most used: ${top}`);
      for (const st of route.steps) {
        const r = st.recipe;
        const mats = r.reagents.map(([itemID, n]) => `${n} ${(all.items[itemID] || {}).n || "item " + itemID}`).join(", ");
        lines.push(`  ${String(st.from).padStart(3)} - ${String(st.to).padEnd(3)} ${r.name} x${stepCrafts(r, st.from, st.to)}`
          + `  [${r.source} ${r.learn}, yellow ${r.yellow}${r.estimated ? "? (" + r.limits.join("-") + ")" : ""}, gray ${r.gray}]  ${mats}${st.note ? "  <" + st.note + ">" : ""}`);
      }
    }
    if (p.gaps.length) {
      const spans = [];
      for (const skill of p.gaps) {
        const last = spans[spans.length - 1];
        if (last && last[1] === skill - 1) last[1] = skill; else spans.push([skill, skill]);
      }
      lines.push("  ! nothing known gives points at skill " + spans.map(([a, b]) => (a === b ? a : a + "-" + b)).join(", "));
    }
    const taught = recipes.filter((r) => r.source === "trainer");
    if (taught.length) lines.push(`  trainer recipes: ${taught.length}, for skill ${Math.min(...taught.map((r) => r.learn))} to ${Math.max(...taught.map((r) => r.learn))}; `
      + `${taught.filter((r) => !r.byWiki).length} read at a trainer in the game, ${taught.filter((r) => r.byWiki).length} from the wiki`);
    const unused = p.model.entry.wikiUnused || [];
    if (unused.length) lines.push(`  ? on the wiki but not among the recipes: ${unused.length} (${unused.slice(0, 6).join(", ")})`);
    const routeRecipes = [...new Set(Object.values(p.routes).flatMap((route) => route.steps.map((st) => st.recipe)))];
    const wikiOnly = routeRecipes.filter((r) => r.byWiki).map((r) => r.name);
    if (wikiOnly.length) lines.push(`  the routes use ${routeRecipes.length} recipes; where to learn them is from the wiki for ${wikiOnly.length}`);
    const bought = routeRecipes.filter((r) => r.source === "vendor").map((r) => r.name + (r.sold.length ? "" : " (vendor not known)"));
    if (bought.length) lines.push(`  recipes to buy from a vendor: ${bought.join(", ")}`);
    const unseen = routeRecipes.filter((r) => !r.listed).length;
    if (unseen) lines.push(`  ${unseen} of the routes' recipes have not been listed by the game for us: they are from the client tables alone`);
    const assumed = [...new Set(p.steps.filter((s) => s.recipe.assumed).map((s) => s.recipe.name))];
    if (assumed.length) lines.push("  ? taken to be known from the start (a new character's reading settles it): " + assumed.join(", "));
    const exact = recipes.filter((r) => r.exact).length;
    lines.push(`  yellow point from the client table for ${exact} of ${recipes.length} recipes (${recipes.filter((r) => r.exact && r.listed).length} of them checked against the game)`);
    const estimated = [...new Set(p.steps.filter((s) => s.recipe.estimated).map((s) => s.recipe.name))];
    if (estimated.length) lines.push(`  ? yellow point estimated for ${estimated.length} of the route's recipes: ${estimated.join(", ")}`);
    if (p.gates.some((g) => g[3] === "")) lines.push("  ? the trainer has not told what each rank asks for (open the trainer's window with all filters on)");
    lines.push(p.complete ? `  complete: 1 to ${MAX_SKILL}` : "  NOT complete");
  }
  return lines.join("\n");
}

// Main ---------------------------------------------------------------------------

async function main(argv) {
  const option = (name) => {
    const values = [];
    argv.forEach((arg, index) => { if (arg === name && argv[index + 1]) values.push(argv[index + 1]); });
    return values;
  };
  const factsFile = option("--facts")[0] || path.join(__dirname, "profession_facts.json");
  const outFile = option("--out")[0] || path.join(__dirname, "..", "Dragonworld", "Modules", "ProfessionData.lua");
  const all = fs.existsSync(factsFile) ? JSON.parse(fs.readFileSync(factsFile, "utf8")) : emptyFacts();
  const wanted = option("--tables")[0];
  const cache = option("--cache")[0] || path.join(require("os").tmpdir(), "dragonworld-profession-tables");
  TABLES = wanted ? await fetchTables(wanted, cache) : fs.existsSync(TABLES_FILE) ? JSON.parse(fs.readFileSync(TABLES_FILE, "utf8")) : null;
  if (TABLES && !TABLES.papers) TABLES = null; // an extract from before the whole catalogue was kept
  if (TABLES) console.log(`client tables: version ${TABLES.version}, fetched ${TABLES.fetched} from wago.tools`);
  WIKI = argv.includes("--wiki") ? await fetchWiki() : fs.existsSync(WIKI_FILE) ? JSON.parse(fs.readFileSync(WIKI_FILE, "utf8")) : null;
  if (WIKI) console.log(`wiki: ${Object.keys(WIKI.pages).length} pages of Warcraft Wiki, read ${WIKI.fetched}`);

  let changed = false;
  for (const file of option("--read")) {
    const reading = factsInSavedFile(file);
    if (!reading || !reading.lines || !Object.keys(reading.lines).length && !Object.keys(reading.vendors || {}).length && !Object.keys(reading.trainers || {}).length) {
      console.log(file + ": no recipe facts in this file yet (open your crafting windows in the game, then /reload)");
      continue;
    }
    // The summary says what was read, never from whose account.
    const summary = mergeReading(all, reading, "saved file");
    const same = JSON.stringify(summary);
    if (!all.readings.some((r) => JSON.stringify({ ...r, at: undefined }) === same)) all.readings.push({ ...summary, at: new Date().toISOString().slice(0, 10) });
    changed = true;
    console.log(`read ${file}: game ${summary.build} ${summary.locale}`);
    for (const [line, info] of Object.entries(summary.lines)) console.log(`  ${info.name} (${line}): ${info.recipes} recipes, read at skill ${info.skills.join(", ")}`);
    for (const miss of summary.unmatched.slice(0, 40)) console.log("  not tied to a recipe: " + JSON.stringify(miss));
    if (summary.unmatched.length > 40) console.log(`  ... and ${summary.unmatched.length - 40} more`);
  }
  if (changed) fs.writeFileSync(factsFile, JSON.stringify(all, null, 1) + "\n", "utf8");

  let cat = catalogue(all);
  if (argv.includes("--wiki")) {
    WIKI = await fetchWikiItems(WIKI, cat);
    cat = catalogue(all);
  }
  const professions = LINES.filter((line) => cat.lines[line]).map((line) => buildProfession(cat, line));
  console.log(report(cat, professions));
  const complete = professions.filter((p) => p.complete);
  const missing = LINES.filter((line) => line !== 186 && !complete.some((p) => p.line === line)).map((line) => ENGLISH[line]);
  console.log("");
  if (missing.length) console.log("no complete route yet for: " + missing.join(", "));
  if (argv.includes("--report")) return;
  if (!complete.length) {
    console.log("nothing written: no profession has a complete route");
    return;
  }
  write(collect(cat, complete), cat, outFile);
  console.log("wrote " + outFile + " with " + complete.map((p) => ENGLISH[p.line]).join(", "));
}

if (require.main === module) {
  main(process.argv.slice(2)).catch((problem) => {
    console.error(problem);
    process.exit(1);
  });
}

// For looking into the catalogue from other scripts.
function load(factsFile) {
  const all = JSON.parse(fs.readFileSync(factsFile || path.join(__dirname, "profession_facts.json"), "utf8"));
  TABLES = fs.existsSync(TABLES_FILE) ? JSON.parse(fs.readFileSync(TABLES_FILE, "utf8")) : null;
  WIKI = fs.existsSync(WIKI_FILE) ? JSON.parse(fs.readFileSync(WIKI_FILE, "utf8")) : null;
  return catalogue(all);
}

module.exports = { parseLua, mergeReading, emptyFacts, load, buildModel, buildProfession, yellowLimits, chance, stepCrafts, collect, report, KINDS };

# Tactic texts: sharing a tactic as one line of text

The Tactics tab can **Export** a tactic as one line of text and **Import** such a
line again. The text can be pasted anywhere (Discord, a forum, a web page, a
message to another guild); anyone with Dragonworks pastes it into Import and
gets the tactic in their own library. It works like the import and export of
talent loadouts in retail.

A tactic can also be made **outside the game**: write it as JSON (below), turn
it into a text with `tools/tactic_string.js`, and paste the text into Import.
This is how Claude makes a tactic from a guide on the web.

## Making a tactic from a guide (for Claude)

1. Read the guide and pick the phases that matter: usually one scene per phase
   or per thing the raid must do differently (at most 10 scenes).
2. Write the plan as JSON, in the format below, to a file (for example
   `/tmp/onyxia.json`). Keep notes short and practical: at most 5 lines of 90
   letters per scene. Write them in the language the guild plays in.
3. `node tools/tactic_string.js check /tmp/onyxia.json` lists anything that
   is wrong or was cut. Fix it until it says `ok`.
4. `node tools/tactic_string.js encode /tmp/onyxia.json` prints the text. Give
   the user the whole line, in a code block, so it is copied as it is.
5. In the game: Tactics tab, **Import**, Ctrl+V, **Save to my tactics**. The
   tactic can then be changed in the editor like any other.

`node tools/tactic_string.js decode "<text>"` (or a file holding the text)
shows what a text holds, as JSON: useful to read a tactic someone exported, or
to start a new one from it. The tool needs only Node, no packages.
`tools/tactic_example.json` is a whole example (Onyxia, three phases); the
tests import the text the tool makes of it.

## Ready-made tactics

The tactics the addon comes with are plans like this in `tools/presets/*.json`
(`{ "plans": [ { "key": "...", ... } ] }`, files read in name order).
`node tools/make_presets.js` checks them (nothing may be cut, each must be
small enough to show, and each boss must be named as in the raid's boss list
in TacticsCore.lua) and writes `Dragonworld/Modules/TacticsPresets.lua` and
`docs/ready-made-tactics.md`. The `key` stays the same when a plan changes.

## The board

The board is 1000 wide and 625 high (16:10), in whole board units. x runs from
0 (left) to 1000 (right), y from 0 (top) to 625 (bottom). The middle is
500, 312. A guide's "north", "the entrance" and so on are up to you: say it in
a note ("The entrance is at the bottom").

## The JSON

```json
{
  "name": "Onyxia, 3 phases",
  "instName": "Onyxia's Lair",
  "boss": "Onyxia",
  "author": "Claude",
  "scenes": [ { "title": "...", "notes": ["..."], "bg": "round", "items": [ ... ] } ]
}
```

| Field | What it is |
|---|---|
| `name` | The tactic's name, at most 40 letters. Without it the addon uses the boss. |
| `instName` | The dungeon or raid, at most 40 letters. When it is one of the names in `DW.DUNGEONS` (`Dragonworld/Status.lua`), any case, Import files the tactic under it. Otherwise it is kept as typed. |
| `inst` | Optional: the number of the dungeon or raid in `DW.DUNGEONS`. Leave it out and give `instName`. |
| `boss` | The boss, at most 40 letters. |
| `author` | Who made it; shown as "Saved by". |
| `scenes` | 1 to 10 scenes, shown in this order. |

A scene:

| Field | What it is |
|---|---|
| `title` | At most 40 letters, may be empty. |
| `notes` | Up to 5 lines of at most 90 letters, shown beside the board. |
| `bg` | The room: a name from the list below (`"round"`), or the game's own map: `{ "kind": "map", "map": <uiMapID>, "zoom": 10-80, "cx": 0-1000, "cy": 0-1000 }`. Only use a map when the map id is known from the addon (a tactic made in the game and exported); otherwise use a drawn room. |
| `items` | Up to 40 things on the board, drawn in order (later on top). |

Rooms: `round`, `square`, `hall` (long, with pillars), `corridor`, `cross`,
`ring` (a pit in the middle), `bridge` (two round rooms and a bridge), `cave`,
`stairs` (two levels), `open` (open ground, no walls).

Colours (`c`): `white` (the usual), `red`, `orange`, `yellow`, `green`,
`blue`, `purple`, `black`, or their numbers 1 to 8. Sizes (`s`): 1 small,
2 usual, 3 large.

Items (`k` says which kind):

| Kind | JSON | Notes |
|---|---|---|
| Marker | `{ "k": "m", "i": "tank", "x": 500, "y": 250, "t": "MT", "c": "blue", "s": 2 }` | `t` is a label under it, at most 24 letters. |
| Player | `{ "k": "p", "n": "Akro Polis", "cl": "MAGE", "x": 300, "y": 400 }` | A named player in class colour. Rarely useful outside the guild: use markers. |
| Raid groups | `{ "k": "g", "g": [1, 2], "x": 200, "y": 500, "t": "Left" }` | Groups 1 to 8 standing together. |
| Arrow | `{ "k": "a", "x": 100, "y": 100, "x2": 300, "y2": 150, "c": "yellow", "s": 1 }` | From x, y to the tip at x2, y2. |
| Line | `{ "k": "l", "p": [10, 20, 300, 40, 500, 600], "c": "blue" }` | Through 2 to 24 points: x1, y1, x2, y2, ... |
| Area | `{ "k": "z", "x": 700, "y": 300, "r": 120, "c": "red" }` | A round area of radius `r` (1 to 300): red to stay out of, green to stand in. |
| Text | `{ "k": "t", "x": 400, "y": 50, "t": "Stack here", "c": "orange" }` | At most 24 letters. |

Marker icons (`i`):

- Enemies: `boss`, `add`
- Roles: `tank`, `heal`, `dps`, `melee`, `ranged`
- Raid marks: `star`, `circle`, `diamond`, `triangle`, `moon`, `square`,
  `cross`, `skull` (the tool turns them into `rt1` to `rt8`, as the addon
  stores them)
- Places: `stack` (gather here), `spread` (spread out), `move` (run here),
  `safe`, `danger`, `fire`, `frost`, `poison`, `void`, `bolt` (lightning),
  `bomb` (carry it out), `interrupt`, `dispel`, `swap` (tank swap or switch
  target), `eye` (look away or watch this), `flag` (any other place)

Texts may not hold `|` (it becomes `/`) or line breaks. Everything else,
including `,`, `;`, `~` and letters like æ, ø and å, is fine.

A tactic should stay under about 6000 bytes packed (the editor's meter), or it
can be imported and changed but not shown to a group. Three or four scenes with
10 to 15 items each are far below that.

## The text

```
!DWT1!<base64>!<check>
```

- `!DWT1!`: a Dragonworks tactic, format 1. A later format gets a new number;
  an older addon then says the tactic is from a newer version.
- `<base64>`: the packed plan in standard base64 (`-` and `_` are read as `+`
  and `/` too). The packed plan is the same one that goes to the group in
  a slideshow: the header (`T.EncodeHeader`) and each scene
  (`T.EncodeScene`), joined by line breaks. That packing is described at
  "Packing" in `Dragonworld/Modules/TacticsCore.lua`.
- `<check>`: a checksum of the packed plan, 6 digits in base 36 (`Checksum`
  in TacticsCore.lua): a text that lost or changed a piece on the way is
  turned away instead of being read wrong.

Spaces and line breaks anywhere in a pasted text are ignored, since forums
break long lines. An imported tactic always gets a new id, so importing the
same text twice gives two tactics, and never overwrites one.

If the packing changes, change `tools/tactic_string.js` in the same way, make
the text of `tools/tactic_example.json` again and put it in `tests/harness.lua`
(section 6b, `made`): the tests check that the addon reads it.

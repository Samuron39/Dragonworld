# Dragonworks Guild (the Dragonworld addon): notes for Claude sessions

Guild addon for World of Warcraft Forever (interface 16001, modern API), usable in any guild; it began as the addon of the guild Dragonworld. The addon is in `Dragonworld/`, with its tabs in `Dragonworld/Modules/`. Its owner makes it for their guild and is not a programmer: talk to them in Norwegian, in plain words. In the game the owner is an ordinary member of that guild, not its guild master or an officer, so what only the owner should be able to do in the addon goes through the admin code (`/dw admin`, Admin.lua), never through guild rank.

The addon has three names to keep apart:

- **Dragonworks Guild** is what players see since 2026-11-30: the title in the `.toc`, the project on CurseForge, the GitHub release and the welcome whisper. In running text, chat lines and tooltips it is just "Dragonworks" (`DW.TITLE` in Core.lua). Dragonworks is the owner's name for a series of addons, chosen so that the name follows them and not a guild. No text may call the addon Dragonworld (the tests fail if one does).
- **Dragonworld** is the technical name the addon had before, and it never changes: the folder, `/dw`, `DragonworldDB`, the names of addon messages and frames, the GitHub repository, `Dragonworld.zip`, `Installer-Dragonworld.cmd`, and the program Dragonworld Updater (its shortcut and scheduled task, which the texts still call by that name). An action bar macro made under that name is still found (ActionButton.lua).
- **Dragonworld** is also the name of one guild, which must not be written into code or texts. What the player sees carries their own guild's name (`DW.GuildName()`, `DW.DisplayName()`). The one exception is `FIRST_GUILD` in Core.lua: guild data saved before 0.28 belongs to that guild, and it is the addon's home guild (`DW.IsHomeGuild()`), where the owner alone handles the suggestions, with the admin code. In every other guild the guild master and officers do, and the admin code does nothing.

## Code

- Comments in the code are in English (guild members read the public code). Norwegian names stay: modules and files (Forslag, Ryddesekk, Materialer), saved-data fields, quoted UI text.
- All UI text goes in `Dragonworld/Locales.lua`, in every language in `DW.LANGUAGES`: English, Norwegian, Dutch, German, Danish, Swedish and French (`en`, `nb`, `nl`, `de`, `da`, `sv`, `fr`). The tests fail if a text is missing in one of them or its `%s` placeholders or colour codes differ. Keep placeholders in the same order (`string.format` cannot reorder them), and keep slash commands as they are.
- There is no Norwegian, Dutch, Danish or Swedish WoW client, so those players see the game in English: keep the game's English names for its windows and items there, and the gamer words they use (guild, dungeon, raid, loot). German and French use the terms of Blizzard's German and French clients.
- Guild data is kept per guild ("places", in Core.lua under "Membership and places"): what a guild module saves in its `db`, and the top-level keys in `PLACE_KEYS`, belong to the guild whose data is in use this session. A new top-level key in `DragonworldDB` that holds something about the guild or its members must be added to `PLACE_KEYS`, or it leaks from one guild into the next on accounts with characters in two guilds. Guild modules check `DW.IsMember()`, personal ones (`personal = true`) `DW.HasAccess()`. A guild module with `outsideToo = true` (the chat tab, for the whispers) also has its tab on a character without a guild: its saved data is still a guild's, so it checks `DW.IsMember()` for everything that is the guild's.
- A place can also be a community (a WoW "club") that the character chose with "Switch" in the main window. Then "the guild" everywhere means that community: `DW.GuildName()`, `DW.ReadGuildRoster()` (same fields), the officer functions (the community's roles are the ranks; the owner stands where the Guild Master does), and the guild messages, which go over a chat channel (Comm.lua) and are taken only from members. The character may have no real guild then, or one that is not the place meant, so nothing may read or write a real guild's things (guild chat, bank, calendar, `GUILD_ROSTER_UPDATE`) without asking `DW.IsCommunity()` first: a module that needs a real guild sets `guildOnly = true`, a chat line to the guild goes through `DW.SendChat` (which refuses there), and a member list that changes is heard with `DW.OnCommunityRosterChanged` beside `GUILD_ROSTER_UPDATE`.
- `Dragonworld/Updater/update.ps1` must keep working in PowerShell's Constrained Language Mode: with Smart App Control on, Windows runs it that way (and blocks `Installer-Dragonworld.cmd`; those players paste the line from README.md into a Windows PowerShell window, which works without administrator. Not Windows + R: Windows stopped PowerShell started from there on a test laptop). Use PowerShell's own commands; .NET calls, `Add-Type` and COM only inside `try` with a fallback. Test with Windows PowerShell 5.1 (`powershell.exe`, not `pwsh`) from a session where `$ExecutionContext.SessionState.LanguageMode = 'ConstrainedLanguage'`, against a temporary `-AddOns` folder.

## WoW Forever API

`docs/forever-api.md` lists what is known about the Forever client: where Blizzard's Forever UI source is, how names work (first and last name, no realms: compare people with `DW.SameCharacter`, never `DW.NameKey`), protected calls, and API facts that differ from retail and classic. Read it before using an API the addon does not already use, and add to it when you learn something new in the game.

## Tactic texts

The Tactics tab exports and imports a tactic as one line of text (`!DWT1!...`). `docs/tactic-strings.md` describes the format and how to make a tactic outside the game, for example from a guide the user links: write it as JSON and turn it into a text with `node tools/tactic_string.js encode <plan.json>`.

The addon comes with ready-made tactics (the Tactics tab's "Ready-made tactics"), made from raid guides on the web: the plans are in `tools/presets/*.json`, and `node tools/make_presets.js` turns them into `Dragonworld/Modules/TacticsPresets.lua` and `docs/ready-made-tactics.md`. Change the JSON and run the tool, never the Lua file. Keep each plan's `key`: players' kept copies are remembered by it.

## Tests

- `node tests\run.js Dragonworld` runs the addon against a fake WoW API (`tests\harness.lua`). It must pass with 0 failures.
- The harness's main chunk is at Lua's limit of 200 local variables: put new test sections in `;(function() ... end)()`, and new fake state in globals.

## Testing in the game

Copy the changed files to `D:\wow\World of Warcraft\_forever_\Interface\AddOns\Dragonworld`. Never copy `Version.lua`: its `DW.RELEASE` may only change when a version is released, and the game's copy may have `DW.AUTO_UPDATE = true`. A new file or a changed file list in the `.toc` needs a full restart of the game; otherwise `/reload` is enough.

## Releasing a version

Only when the user asks for it ("legg ut"). Several sessions may work in this folder at once, and the release commits everything in it (`git add -A`): check `git status` first, and ask before releasing work from other sessions that is still in progress.

From PowerShell:

```powershell
& tools\release.ps1 -News @{ en = '...'; nb = '...'; nl = '...'; de = '...'; da = '...'; sv = '...'; fr = '...' } -Notes $notes
```

- `-News` (required): what is new in this version, in a sentence or two for every language in `DW.LANGUAGES` (the script reads the list from Locales.lua and stops if one is missing), at most 220 bytes each and no `|`. Members with an older version see it in the update window in the game ("Nytt i 0.24.0: ..."), and everyone sees it once in chat after updating. Write it for players: what they will notice, not how it is built. Use the names of tabs and buttons as the addon shows them in that language (look them up in Locales.lua, for example `RO_TITLE`: Roster / Medlemmer / Leden).
- `-Notes`: the longer English text for the GitHub release page. Without it, the English news is used.

- `-CoAuthor`: the last line of the commit message, naming the model of the session that releases.

The script runs the tests, writes `Version.lua` (`DW.RELEASE`, `DW.RELEASED_AT`, `DW.RESTART_RELEASE`, `DW.RELEASE_NEWS`), commits, tags, pushes to `main`, creates the GitHub release and installs the version in the game.

If the script stops after "Committer og pusher" (the tag is on GitHub, but `gh release view vX.Y.Z` finds no release), do not run it again: that would make the next version number. Finish by hand with `gh release create vX.Y.Z dist\Dragonworld.zip Installer-Dragonworld.cmd Dragonworld\Updater\update.ps1 --title "Dragonworks Guild X.Y.Z" --notes-file <file>`. Until then nobody gets the version: the updater only looks at the latest release.

From a worktree (`.claude\worktrees\...`): the script stops if GitHub's `main` has work the worktree lacks, which happens when another session released in the meantime. Then run `git merge origin/main`, run the tests and release again; never release around it, or that work disappears from the guild's addon. Set `$env:NODE_PATH` to the main checkout's `tests\node_modules` first (a worktree has none). Afterwards the main checkout's own `main` is behind GitHub: `git pull --ff-only` there when it has no unsaved work.

## CurseForge

The release script also builds `dist\Dragonworld-CurseForge.zip` (`tools\curseforge-zip.ps1`, which can be run alone with `-Ref vX.Y.Z`). The user uploads it by hand at authors.curseforge.com (the project is "Dragonworks-Guild/Community", https://www.curseforge.com/wow/addons/dragonworks-guild-community, approved 2026-12-01; Files > Add File, display name "Dragonworks Guild X.Y.Z" or the file list shows the zip's own name, game version 1.60.1 under Forever, the same news as the release); a release is not on CurseForge until they have. `curseforge\` holds the project page's summary, description and logo: update the description when the addon gets a new tab.

That copy differs in two ways, and both must stay true or CurseForge may reject it:

- No script files. The `Updater` folder is left out, and the script stops on any file type outside its list (`$Allowed`).
- No pointing to downloads outside CurseForge. Its `Version.lua` has `DW.CURSEFORGE = true`, and `DW.IsCurseForge()` (Update.lua) then picks the texts that name the CurseForge app (they end in `_CF` in Locales.lua) instead of Dragonworld Updater and the GitHub link. A new text that mentions the updater, the installer or the download link needs a `_CF` twin.

The addon is under the MIT licence (`LICENSE`, and the licence chosen on the CurseForge project). `Modules\ProfessionData.lua` and `tools\profession_wiki.json` are instead CC BY-SA 4.0 because they build on Warcraft Wiki, which the project page credits. Nothing from Wowhead may go into the addon: its terms allow personal use only, and credit with a link does not change that.

## A new PC

The user works on more than one PC; the code moves through GitHub (`git pull` / `git push`), not by copying folders. On a PC where the repository was just cloned:

- Set the repository's git identity before the first commit, or the user's private email goes into the public repo: `git config user.name Samuron39` and `git config user.email 208341369+Samuron39@users.noreply.github.com`.
- `npm install` in `tests` (node_modules is not in git).
- Releasing needs `gh auth login` (GitHub account Samuron39).
- Find the game folder (`World of Warcraft\_forever_\Interface\AddOns`) on that PC; it may not be on `D:\wow`. Use it wherever this file says `D:\wow\...`. `tools\release.ps1` installs only into `D:\wow\...` and skips that step when the folder does not exist, so copy the release into the game by hand there.
- `intro-page/` and `dist/` are not in git.

## Privacy

The repository is public. Never commit the user's personal email address (git in this folder uses the GitHub noreply address), and never write passwords or codes the user gives you into any file.

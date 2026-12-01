# Dragonworks Guild

A guild addon for World of Warcraft Forever that works in any guild. English, Norsk, Nederlands, Deutsch, Dansk, Svenska, Français.

It was called Dragonworld before. The addon's folder, `/dw`, the files you download and the program Dragonworld Updater still carry that name.

Also on CurseForge: [Dragonworks-Guild/Community](https://www.curseforge.com/wow/addons/dragonworks-guild-community). The CurseForge app keeps that copy updated; a new version gets there a little later than here.

Questions, bugs and wishes: join the [Dragonworks Discord](https://discord.gg/dt5xn7tGN9), or open an [issue](https://github.com/Samuron39/Dragonworld/issues) here.

## English

Dragonworks Guild is a guild addon for World of Warcraft Forever. It works in any guild. The guild tabs show your own guild, under its own name. The personal tabs (Bags & Bank, Professions, Materials, Tidy Bag, Keybinds, Tactics) work on every character, also one without a guild, and so do your whispers.

**Install (first time)**

1. Download `Installer-Dragonworld.cmd` from the [newest release](https://github.com/Samuron39/Dragonworld/releases/latest) (or `Dragonworld.zip`, and open it).
2. Double-click `Installer-Dragonworld.cmd`. It finds World of Warcraft Forever, puts the addon in the right folder, and offers a shortcut **Dragonworld Updater** on your desktop and **automatic updates** (answer **Y** to both).
3. Start the game.

Windows may warn that the file comes from the internet: choose *More info* and *Run anyway*. By hand also works: unzip `Dragonworld.zip` into `World of Warcraft\_forever_\Interface\AddOns`, so that you get `AddOns\Dragonworld\Dragonworld.toc`.

**Does Windows say Smart App Control blocked the file?** Smart App Control (on by default on many new PCs) blocks every script file downloaded with a browser. Install this way instead:

1. Click **Start**, type `powershell` and open **Windows PowerShell**. It does not need to run as administrator.
2. Paste this line into the window and press **Enter**:

   ```
   Set-ExecutionPolicy Bypass -Scope Process -Force; iwr https://github.com/Samuron39/Dragonworld/releases/latest/download/update.ps1 -OutFile $env:TEMP\dragonworld-update.ps1 -UseBasicParsing; & $env:TEMP\dragonworld-update.ps1
   ```

3. Answer **Y** to the shortcut and to automatic updates.

It downloads the same updater and runs it, and everything works as above, automatic updates included. The first part only lets this one window run the updater, until you close it. On such PCs the desktop shortcut gets Windows' standard icon. Don't paste the line into Windows + R: Windows often stops PowerShell started from there.

**Update**

With automatic updates, the newest version is downloaded in the background (checked every 10 minutes, without any window). The game then says "New version ready!": type `/reload`, or restart the game if it says so.

Without them, the addon says "Update Dragonworks!" in the game. Close the game, double-click **Dragonworld Updater** on your desktop, and start the game again.

The updater only downloads the newest `Dragonworld.zip` from this page and replaces the `Dragonworld` folder in your AddOns; your settings are kept. To turn automatic updates off, double-click **Dragonworld Updater** and type **O**. They are a task named "Dragonworld Updater" in Windows' Task Scheduler.

## Norsk

Dragonworks Guild er en guild-addon for World of Warcraft Forever (den het Dragonworld før, og mappen, `/dw`, filene du laster ned og Dragonworld Updater heter fortsatt det). Den virker i alle guilder. Guild-fanene viser din egen guild, under guildens eget navn. De personlige fanene (Bagger og bank, Professions, Materialer, Ryddesekk, Keybinds, Taktikk) virker på alle karakterer, også en uten guild.

**Installere (første gang)**

1. Last ned `Installer-Dragonworld.cmd` fra [siste versjon](https://github.com/Samuron39/Dragonworld/releases/latest) (eller `Dragonworld.zip`, og åpne den).
2. Dobbeltklikk `Installer-Dragonworld.cmd`. Den finner World of Warcraft Forever, legger addonen i riktig mappe og tilbyr en snarvei **Dragonworld Updater** på skrivebordet og **automatisk oppdatering** (svar **J** på begge).
3. Start spillet.

Windows kan advare om at filen kommer fra internett: velg *Mer informasjon* og *Kjør likevel*.

**Sier Windows at Smart App Control har blokkert filen?** Smart App Control (som er på fra start på mange nye PC-er) stopper alle skriptfiler som er lastet ned med nettleseren. Installer slik i stedet:

1. Klikk **Start**, skriv `powershell` og åpne **Windows PowerShell**. Den trenger ikke kjøres som administrator.
2. Lim inn denne linjen i vinduet og trykk **Enter**:

   ```
   Set-ExecutionPolicy Bypass -Scope Process -Force; iwr https://github.com/Samuron39/Dragonworld/releases/latest/download/update.ps1 -OutFile $env:TEMP\dragonworld-update.ps1 -UseBasicParsing; & $env:TEMP\dragonworld-update.ps1
   ```

3. Svar **J** på snarveien og på automatisk oppdatering.

Den laster ned det samme oppdateringsprogrammet og kjører det, og alt virker som over, også automatisk oppdatering. Det første leddet gir bare dette ene vinduet lov til å kjøre oppdateringsprogrammet, til du lukker det. På slike PC-er får snarveien på skrivebordet Windows' vanlige ikon. Ikke lim linjen inn i Windows + R: Windows stopper ofte PowerShell som startes derfra.

**Oppdatere**

Med automatisk oppdatering lastes nyeste versjon ned i bakgrunnen (sjekkes hvert 10. minutt, uten vindu). Spillet sier da "Ny versjon er klar!": skriv `/reload`, eller start spillet på nytt hvis det står det.

Uten sier addonen "Oppdater Dragonworks!" i spillet. Lukk spillet, dobbeltklikk **Dragonworld Updater** på skrivebordet, og start spillet igjen. Automatisk oppdatering slås av ved å dobbeltklikke **Dragonworld Updater** og skrive **A**.

## Nederlands

Dragonworks Guild is een guild-addon voor World of Warcraft Forever (hij heette eerst Dragonworld, en de map, `/dw`, de downloadbestanden en Dragonworld Updater heten nog zo). Hij werkt in elke guild. De guild-tabbladen tonen je eigen guild, onder de naam van die guild. De persoonlijke tabbladen (Tassen en bank, Beroepen, Materialen, Opruimtas, Keybinds, Tactiek) werken op elk personage, ook een zonder guild.

**Installeren (eerste keer)**

1. Download `Installer-Dragonworld.cmd` van de [nieuwste versie](https://github.com/Samuron39/Dragonworld/releases/latest) (of `Dragonworld.zip`, en open hem).
2. Dubbelklik op `Installer-Dragonworld.cmd`. Hij vindt World of Warcraft Forever, zet de addon in de juiste map en biedt een snelkoppeling **Dragonworld Updater** op je bureaublad en **automatische updates** aan (antwoord **J** op beide).
3. Start het spel.

Windows kan waarschuwen dat het bestand van internet komt: kies *Meer info* en *Toch uitvoeren*.

**Zegt Windows dat Smart App Control het bestand heeft geblokkeerd?** Smart App Control (standaard aan op veel nieuwe pc's) blokkeert elk scriptbestand dat met een browser is gedownload. Installeer dan zo:

1. Klik op **Start**, typ `powershell` en open **Windows PowerShell**. Het hoeft niet als administrator.
2. Plak deze regel in het venster en druk op **Enter**:

   ```
   Set-ExecutionPolicy Bypass -Scope Process -Force; iwr https://github.com/Samuron39/Dragonworld/releases/latest/download/update.ps1 -OutFile $env:TEMP\dragonworld-update.ps1 -UseBasicParsing; & $env:TEMP\dragonworld-update.ps1
   ```

3. Antwoord **J** op de snelkoppeling en op automatische updates.

Hij downloadt hetzelfde updateprogramma en voert het uit, en alles werkt zoals hierboven, ook automatische updates. Het eerste deel laat alleen dit ene venster het updateprogramma uitvoeren, tot je het sluit. Op zulke pc's krijgt de snelkoppeling op het bureaublad het standaardpictogram van Windows. Plak de regel niet in Windows + R: Windows houdt PowerShell die daar wordt gestart vaak tegen.

**Bijwerken**

Met automatische updates wordt de nieuwste versie op de achtergrond gedownload (elke 10 minuten gecontroleerd, zonder venster). Het spel zegt dan "Nieuwe versie klaar!": typ `/reload`, of start het spel opnieuw als dat er staat.

Zonder zegt de addon "Werk Dragonworks bij!" in het spel. Sluit het spel, dubbelklik op **Dragonworld Updater** op je bureaublad en start het spel opnieuw. Automatische updates zet je uit door **Dragonworld Updater** te dubbelklikken en **U** te typen.

## For developers

- `Dragonworld/` is the addon. `tests/` runs it against a fake WoW API: `node tests/run.js Dragonworld` (run `npm install` in `tests` first).
- `tools/release.ps1 -News @{ en = '...'; nb = '...'; ... }` publishes a new version: tests, `Version.lua` (with the short news shown in the game's update window), commit, tag, push, GitHub release with `Dragonworld.zip` and `Installer-Dragonworld.cmd`. See `CLAUDE.md`.
- `Installer-Dragonworld.cmd` downloads `Dragonworld/Updater/update.ps1` from this repository and runs it; the updater finds the game, installs the newest release and offers the desktop shortcut.
- `update.ps1` must also work in PowerShell's Constrained Language Mode, which Smart App Control turns on for scripts that aren't signed: only PowerShell's own commands, and .NET or COM only with a fallback (`tar.exe` for the zip, `schtasks.exe` for the task). To test, run it from a session after `$ExecutionContext.SessionState.LanguageMode = 'ConstrainedLanguage'`.
- The addons in the guild tell each other their version over addon messages, since an addon cannot read the internet; the one with an older version gets the update window.
- `tools/curseforge-zip.ps1` builds `dist/Dragonworld-CurseForge.zip`, the copy for CurseForge: the same addon without the `Updater` folder, and with `DW.CURSEFORGE = true` in its `Version.lua`, so it says "update in the CurseForge app" instead of naming the updater and the download link. `tools/release.ps1` runs it for every release; `curseforge/` has the project page's summary, description and logo.
- The wedding banner's tune (`Dragonworld/Media/wedding.mp3`) is made by `tools/make_wedding_tune.js` from the notes alone: the opening of the Bridal Chorus from Wagner's Lohengrin (1850, in the public domain), set as a short fanfare for horns, trumpets, strings, timpani and bells, about eight seconds. Writing an mp3 needs an encoder, which is fetched for that one run and is not part of the repository (the script's header says how).
- The Professions tab's routes (`Dragonworld/Modules/ProfessionData.lua`) are worked out by `tools/make_profession_data.js` from three things: what the addon itself reads in the game, the game client's own tables as [wago.tools](https://wago.tools) publishes them (the skill where a recipe turns yellow, and the recipes of professions we have not opened in the game), and [Warcraft Wiki](https://warcraft.wiki.gg)'s pages of Forever recipes (which recipes a trainer teaches, and at which skill). Because that one file builds on Warcraft Wiki's text, it is licensed under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/): you may copy and change it if you credit Warcraft Wiki and Dragonworks and share it under the same licence. `docs/forever-api.md` ("Profession data") tells how to work the routes out again after a game patch.

## License

Dragonworks Guild is under the [MIT License](LICENSE): you may use, copy and change it, as long as the copyright notice and the licence text follow along.

Two files are not, because they build on [Warcraft Wiki](https://warcraft.wiki.gg)'s text: `Dragonworld/Modules/ProfessionData.lua` and `tools/profession_wiki.json` are under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) (credit Warcraft Wiki and Dragonworks, and share under the same licence).

World of Warcraft, and the names and game data in the addon, belong to Blizzard Entertainment. Dragonworks Guild is a fan-made addon and is not affiliated with Blizzard.

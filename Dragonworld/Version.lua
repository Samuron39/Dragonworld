-- Dragonworld - the released version
--
-- RELEASE is the version the guild members have received, that is, the one
-- last released on GitHub. It is compared with everyone else's in the guild
-- (Update.lua), and whoever has an older one is told to update.
--
-- It is written by tools\release.ps1 when a new version is released. Don't
-- change it by hand: the version in Dragonworld.toc may well be newer while
-- something is being worked on and tested in the game, without the rest of
-- the guild being asked to update to something that doesn't exist yet.

local ADDON_NAME, DW = ...

DW.RELEASE = "0.28.2"

-- When RELEASE was released (seconds since 1970, UTC). With automatic updates
-- it is downloaded a few minutes after this. Written by release.ps1.
DW.RELEASED_AT = 1795961169

-- The newest version that added or removed files or images. With an older
-- one than this, /reload is not enough; the game must be fully restarted.
-- Written by release.ps1.
DW.RESTART_RELEASE = "0.28.0"

-- What is new in RELEASE: a sentence or two per language. Shown in the update
-- window of those who still have an older version (it travels to them over
-- the guild channel, so each text must stay within 220 bytes), and once in
-- chat after updating. Written by release.ps1 from -News.
DW.RELEASE_NEWS = { en = "New under Settings: turn off the addon's shortcuts in the game's windows one by one (by the bags, in Professions, Looking For Group, Legacy and the guild window).", nb = "Nytt under Innstillinger: slå av addonens snarveier i spillets vinduer én og én (ved baggene, i Professions, Looking For Group, Legacy og guild-vinduet).", nl = "Nieuw onder Instellingen: zet de snelkoppelingen van de addon in de spelvensters één voor één uit (bij de tassen, in Professions, Looking For Group, Legacy en het guildvenster).", de = "Neu unter Einstellungen: Die Buttons des Addons in den Fenstern des Spiels lassen sich einzeln abschalten (bei den Taschen, in Berufe, Gruppensuche, Legacy und im Gildenfenster).", da = "Nyt under Indstillinger: slå addonens genveje i spillets vinduer fra én for én (ved taskerne, i Professions, Looking For Group, Legacy og guild-vinduet).", sv = "Nytt under Inställningar: stäng av addonens genvägar i spelets fönster en och en (vid väskorna, i Professions, Looking For Group, Legacy och guild-fönstret).", fr = "Nouveau dans Options : désactive un par un les raccourcis de l'addon dans les fenêtres du jeu (près des sacs, dans Métiers, Recherche de groupe, Legacy et la fenêtre de guilde)." }

-- Set to true by the updater (Updater\update.ps1) on PCs where automatic
-- updates are turned on. Then the addon knows that new versions download by
-- themselves, and only asks for /reload.
DW.AUTO_UPDATE = false

-- Where to get the latest version. Shown in the update window and under Settings.
DW.DOWNLOAD_URL = "https://github.com/Samuron39/Dragonworld/releases/latest"

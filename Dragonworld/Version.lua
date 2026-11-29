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

DW.RELEASE = "0.28.3"

-- When RELEASE was released (seconds since 1970, UTC). With automatic updates
-- it is downloaded a few minutes after this. Written by release.ps1.
DW.RELEASED_AT = 1795964635

-- The newest version that added or removed files or images. With an older
-- one than this, /reload is not enough; the game must be fully restarted.
-- Written by release.ps1.
DW.RESTART_RELEASE = "0.28.0"

-- What is new in RELEASE: a sentence or two per language. Shown in the update
-- window of those who still have an older version (it travels to them over
-- the guild channel, so each text must stay within 220 bytes), and once in
-- chat after updating. Written by release.ps1 from -News.
DW.RELEASE_NEWS = { en = "Bank is now Bags & Bank: everything in bags and bank, what came in last, and Statistics for gold and levels. Materials shows materials only. Click an open tab again to close the tabs under it.", nb = "Bank heter nå Bagger og bank: alt i bagger og bank, det som kom inn sist, og Statistikk for gull og levler. Materialer viser bare materialer. Klikk en åpen fane igjen for å lukke fanene under.", nl = "Bank heet nu Tassen en bank: alles in tassen en bank, wat het laatst binnenkwam, en Statistieken voor goud en levels. Materialen toont alleen materialen. Klik een open tabblad opnieuw om de tabs eronder te sluiten.", de = "Bank heißt jetzt Taschen & Bank: alles in Taschen und Bank, was zuletzt dazukam, und Statistik zu Gold und Stufen. Materialien zeigt nur Materialien. Ein Klick auf einen offenen Tab schließt die Tabs darunter.", da = "Bank hedder nu Tasker og bank: alt i tasker og bank, det der kom ind sidst, og Statistik for guld og levels. Materialer viser kun materialer. Klik på en åben fane igen for at lukke fanerne under den.", sv = "Bank heter nu Väskor och bank: allt i väskor och bank, det som kom in senast, och Statistik för guld och levlar. Material visar bara material. Klicka på en öppen flik igen för att stänga flikarna under.", fr = "Banque devient Sacs et banque : tout dans les sacs et à la banque, les derniers objets reçus, des Statistiques (or, niveaux). Matériaux ne montre que les matériaux. Reclique un onglet ouvert pour replier les siens." }

-- Set to true by the updater (Updater\update.ps1) on PCs where automatic
-- updates are turned on. Then the addon knows that new versions download by
-- themselves, and only asks for /reload.
DW.AUTO_UPDATE = false

-- Where to get the latest version. Shown in the update window and under Settings.
DW.DOWNLOAD_URL = "https://github.com/Samuron39/Dragonworld/releases/latest"

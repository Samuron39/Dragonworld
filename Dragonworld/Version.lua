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

DW.RELEASE = "0.35.1"

-- When RELEASE was released (seconds since 1970, UTC). With automatic updates
-- it is downloaded a few minutes after this. Written by release.ps1.
DW.RELEASED_AT = 1797684774

-- The newest version that added or removed files or images. With an older
-- one than this, /reload is not enough; the game must be fully restarted.
-- Written by release.ps1.
DW.RESTART_RELEASE = "0.35.1"

-- What is new in RELEASE: a sentence or two per language. Shown in the update
-- window of those who still have an older version (it travels to them over
-- the guild channel, so each text must stay within 220 bytes), and once in
-- chat after updating. Written by release.ps1 from -News.
DW.RELEASE_NEWS = { en = "Tactics has Ready-made tactics for every boss of Onyxia, Barrow Deeps and Hyjal Summit: play them or keep a copy. Professions follows the December patch.", nb = "Taktikk har Ferdige taktikker for alle bossene i Onyxia, Barrow Deeps og Hyjal Summit: spill dem av eller behold en kopi. Professions følger desember-patchen.", nl = "Tactiek heeft Kant-en-klare tactieken voor elke boss van Onyxia, Barrow Deeps en Hyjal Summit: speel ze af of bewaar een kopie. Beroepen volgt de patch van december.", de = "Taktik hat Fertige Taktiken für jeden Boss in Onyxia, Barrow Deeps und Hyjal Summit: abspielen oder eine Kopie behalten. Berufe folgt dem Dezember-Patch.", da = "Taktik har Færdige taktikker for alle bosser i Onyxia, Barrow Deeps og Hyjal Summit: afspil dem eller behold en kopi. Professions følger december-patchen.", sv = "Taktik har Färdiga taktiker för alla bossar i Onyxia, Barrow Deeps och Hyjal Summit: spela upp dem eller behåll en kopia. Professions följer decemberpatchen.", fr = "Tactiques a des Tactiques toutes prêtes pour chaque boss d’Onyxia, Barrow Deeps et Hyjal Summit : à jouer ou à copier. Métiers suit le patch de décembre." }

-- Set to true by the updater (Updater\update.ps1) on PCs where automatic
-- updates are turned on. Then the addon knows that new versions download by
-- themselves, and only asks for /reload.
DW.AUTO_UPDATE = false

-- Where to get the latest version. Shown in the update window and under Settings.
DW.DOWNLOAD_URL = "https://github.com/Samuron39/Dragonworld/releases/latest"

-- True only in the copy that CurseForge hands out: tools\curseforge-zip.ps1
-- writes it into that zip, which also has no Updater folder. The CurseForge
-- app updates that copy, so the addon says so instead of pointing to
-- Dragonworld Updater and the download link (DW.IsCurseForge in Update.lua).
-- Always false here in the repository.
DW.CURSEFORGE = false

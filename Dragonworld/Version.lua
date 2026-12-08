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

DW.RELEASE = "0.35.0"

-- When RELEASE was released (seconds since 1970, UTC). With automatic updates
-- it is downloaded a few minutes after this. Written by release.ps1.
DW.RELEASED_AT = 1796765481

-- The newest version that added or removed files or images. With an older
-- one than this, /reload is not enough; the game must be fully restarted.
-- Written by release.ps1.
DW.RESTART_RELEASE = "0.35.0"

-- What is new in RELEASE: a sentence or two per language. Shown in the update
-- window of those who still have an older version (it travels to them over
-- the guild channel, so each text must stay within 220 bytes), and once in
-- chat after updating. Written by release.ps1 from -News.
DW.RELEASE_NEWS = { en = "Forever raids Barrow Deeps and Hyjal Summit are in Dungeons and Tactics, with their bosses. Tactics can be shared as one line of text with Export and Import.", nb = "Forever-raidene Barrow Deeps og Hyjal Summit er med i Dungeons og Taktikk, med bossene. Taktikker kan deles som én tekstlinje med Eksporter og Importer.", nl = "De Forever-raids Barrow Deeps en Hyjal Summit staan in Dungeons en Tactiek, met hun bosses. Tactieken deel je als één regel tekst met Exporteren en Importeren.", de = "Die Forever-Raids Barrow Deeps und Hyjal Summit sind in Dungeons und Taktik, mit ihren Bossen. Taktiken lassen sich mit Exportieren und Importieren als eine Textzeile teilen.", da = "Forever-raidene Barrow Deeps og Hyjal Summit er med i Dungeons og Taktik, med deres bosser. Taktikker kan deles som én tekstlinje med Eksportér og Importér.", sv = "Forever-raiderna Barrow Deeps och Hyjal Summit finns i Dungeons och Taktik, med sina bossar. Taktiker kan delas som en textrad med Exportera och Importera.", fr = "Les raids Forever Barrow Deeps et Hyjal Summit sont dans Donjons et Tactiques, avec leurs boss. Une tactique se partage en une ligne de texte avec Exporter et Importer." }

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

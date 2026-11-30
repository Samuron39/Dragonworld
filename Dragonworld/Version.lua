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

DW.RELEASE = "0.28.6"

-- When RELEASE was released (seconds since 1970, UTC). With automatic updates
-- it is downloaded a few minutes after this. Written by release.ps1.
DW.RELEASED_AT = 1796027404

-- The newest version that added or removed files or images. With an older
-- one than this, /reload is not enough; the game must be fully restarted.
-- Written by release.ps1.
DW.RESTART_RELEASE = "0.28.0"

-- What is new in RELEASE: a sentence or two per language. Shown in the update
-- window of those who still have an older version (it travels to them over
-- the guild channel, so each text must stay within 220 bytes), and once in
-- chat after updating. Written by release.ps1 from -News.
DW.RELEASE_NEWS = { en = "The addon has a new name: Dragonworks Guild. Everything else is as before: /dw, your settings and Dragonworld Updater work the same.", nb = "Addonen har fått nytt navn: Dragonworks Guild. Alt annet er som før: /dw, innstillingene dine og Dragonworld Updater virker som de gjorde.", nl = "De addon heeft een nieuwe naam: Dragonworks Guild. Verder is alles als voorheen: /dw, je instellingen en Dragonworld Updater werken hetzelfde.", de = "Das Addon hat einen neuen Namen: Dragonworks Guild. Sonst bleibt alles wie bisher: /dw, deine Einstellungen und Dragonworld Updater funktionieren wie zuvor.", da = "Addonen har fået nyt navn: Dragonworks Guild. Alt andet er som før: /dw, dine indstillinger og Dragonworld Updater virker som de plejer.", sv = "Addonen har fått ett nytt namn: Dragonworks Guild. Allt annat är som förut: /dw, dina inställningar och Dragonworld Updater fungerar som vanligt.", fr = "L'addon a un nouveau nom : Dragonworks Guild. Tout le reste est comme avant : /dw, tes réglages et Dragonworld Updater fonctionnent pareil." }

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

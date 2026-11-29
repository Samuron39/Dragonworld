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

DW.RELEASE = "0.28.1"

-- When RELEASE was released (seconds since 1970, UTC). With automatic updates
-- it is downloaded a few minutes after this. Written by release.ps1.
DW.RELEASED_AT = 1795957369

-- The newest version that added or removed files or images. With an older
-- one than this, /reload is not enough; the game must be fully restarted.
-- Written by release.ps1.
DW.RESTART_RELEASE = "0.28.0"

-- What is new in RELEASE: a sentence or two per language. Shown in the update
-- window of those who still have an older version (it travels to them over
-- the guild channel, so each text must stay within 220 bytes), and once in
-- chat after updating. Written by release.ps1 from -News.
DW.RELEASE_NEWS = { en = "Fixed: the icons beside the bags could stay on the screen after the bags were closed, until a reload.", nb = "Rettet: ikonene ved baggene kunne bli stående på skjermen etter at baggene var lukket, helt til en reload.", nl = "Opgelost: de pictogrammen bij de tassen konden op het scherm blijven staan nadat de tassen gesloten waren, tot een reload.", de = "Behoben: Die Symbole an den Taschen konnten nach dem Schließen der Taschen auf dem Bildschirm stehen bleiben, bis zum Neuladen.", da = "Rettet: ikonerne ved taskerne kunne blive stående på skærmen, efter at taskerne var lukket, indtil et reload.", sv = "Rättat: ikonerna vid väskorna kunde stå kvar på skärmen efter att väskorna stängts, tills en reload.", fr = "Corrigé : les icônes près des sacs pouvaient rester à l'écran après la fermeture des sacs, jusqu'à un rechargement." }

-- Set to true by the updater (Updater\update.ps1) on PCs where automatic
-- updates are turned on. Then the addon knows that new versions download by
-- themselves, and only asks for /reload.
DW.AUTO_UPDATE = false

-- Where to get the latest version. Shown in the update window and under Settings.
DW.DOWNLOAD_URL = "https://github.com/Samuron39/Dragonworld/releases/latest"

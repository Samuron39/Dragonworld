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

DW.RELEASE = "0.28.0"

-- When RELEASE was released (seconds since 1970, UTC). With automatic updates
-- it is downloaded a few minutes after this. Written by release.ps1.
DW.RELEASED_AT = 1795909513

-- The newest version that added or removed files or images. With an older
-- one than this, /reload is not enough; the game must be fully restarted.
-- Written by release.ps1.
DW.RESTART_RELEASE = "0.28.0"

-- What is new in RELEASE: a sentence or two per language. Shown in the update
-- window of those who still have an older version (it travels to them over
-- the guild channel, so each text must stay within 220 bytes), and once in
-- chat after updating. Written by release.ps1 from -News.
DW.RELEASE_NEWS = { en = "Works in any guild, and in a community (Switch at the top). New Bank tab for all your characters' banks, shortcuts by the bags, Battle.net whispers, and Professions works out its own route.", nb = "Virker i alle guilder, og i et community (Bytt øverst). Ny Bank-fane med banken til alle karakterene dine, snarveier ved baggene, Battle.net-hvisking, og Professions regner ut sin egen rute.", nl = "Werkt in elke guild, en in een community (Wissel bovenaan). Nieuw tabblad Bank voor al je personages, snelkoppelingen bij de tassen, Battle.net-fluisteren, en Beroepen berekent een eigen route.", de = "Läuft in jeder Gilde und in einer Community (Wechseln oben). Neuer Reiter Bank für all deine Charaktere, Symbole an den Taschen, Battle.net-Flüstern, und Berufe berechnet eine eigene Route.", da = "Virker i alle guilds, og i et community (Skift øverst). Ny Bank-fane for alle dine karakterer, genveje ved taskerne, Battle.net-whispers, og Professions regner sin egen rute ud.", sv = "Fungerar i alla guilds, och i ett community (Byt överst). Ny Bank-flik för alla dina karaktärer, genvägar vid väskorna, Battle.net-viskningar, och Professions räknar ut en egen rutt.", fr = "Fonctionne dans toute guilde, et dans une communauté (Changer en haut). Nouvel onglet Banque pour tous tes personnages, raccourcis près des sacs, chuchotements Battle.net, et Métiers calcule son propre itinéraire." }

-- Set to true by the updater (Updater\update.ps1) on PCs where automatic
-- updates are turned on. Then the addon knows that new versions download by
-- themselves, and only asks for /reload.
DW.AUTO_UPDATE = false

-- Where to get the latest version. Shown in the update window and under Settings.
DW.DOWNLOAD_URL = "https://github.com/Samuron39/Dragonworld/releases/latest"

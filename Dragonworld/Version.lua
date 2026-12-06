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

DW.RELEASE = "0.32.0"

-- When RELEASE was released (seconds since 1970, UTC). With automatic updates
-- it is downloaded a few minutes after this. Written by release.ps1.
DW.RELEASED_AT = 1796552488

-- The newest version that added or removed files or images. With an older
-- one than this, /reload is not enough; the game must be fully restarted.
-- Written by release.ps1.
DW.RESTART_RELEASE = "0.32.0"

-- What is new in RELEASE: a sentence or two per language. Shown in the update
-- window of those who still have an older version (it travels to them over
-- the guild channel, so each text must stay within 220 bytes), and once in
-- chat after updating. Written by release.ps1 from -News.
DW.RELEASE_NEWS = { en = "New RP tab with the RP wheel and Voices. Tactics and Raid wheel now lie under Dungeons. Chat & Log shows guild chat from while you were offline, with times.", nb = "Ny RP-fane med RP-hjul og Stemmer. Taktikk og Raidhjul ligger nå under Dungeons. Chat og logg viser guildchat fra mens du var logget av, med klokkeslett.", nl = "Nieuw tabblad RP met RP-wiel en Stemmen. Tactiek en Raidwiel liggen nu onder Dungeons. Chat en log toont guildchat van terwijl je offline was, met tijden.", de = "Neuer Tab RP mit RP-Rad und Stimmen. Taktik und Kampfrad liegen jetzt unter Dungeons. Chat & Protokoll zeigt Gildenchat, während du offline warst, mit Uhrzeit.", da = "Ny RP-fane med RP-hjul og Stemmer. Taktik og Raidhjul ligger nu under Dungeons. Chat og log viser guildchat fra mens du var logget af, med klokkeslæt.", sv = "Ny RP-flik med RP-hjul och Röster. Taktik och Raidhjul ligger nu under Dungeons. Chatt & logg visar guildchatt från när du var utloggad, med tider.", fr = "Nouvel onglet RP avec Roue RP et Voix. Tactiques et Roue de raid sont sous Donjons. Chat & journal montre le canal de guilde écrit pendant ton absence, avec l'heure." }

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

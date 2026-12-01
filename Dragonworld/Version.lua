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

DW.RELEASE = "0.28.8"

-- When RELEASE was released (seconds since 1970, UTC). With automatic updates
-- it is downloaded a few minutes after this. Written by release.ps1.
DW.RELEASED_AT = 1796073617

-- The newest version that added or removed files or images. With an older
-- one than this, /reload is not enough; the game must be fully restarted.
-- Written by release.ps1.
DW.RESTART_RELEASE = "0.28.0"

-- What is new in RELEASE: a sentence or two per language. Shown in the update
-- window of those who still have an older version (it travels to them over
-- the guild channel, so each text must stay within 220 bytes), and once in
-- chat after updating. Written by release.ps1 from -News.
DW.RELEASE_NEWS = { en = "When a guild member without the addon reaches level 20, 30, 40, 50 or 60, everyone now gets the milestone banner at the same time. Before, it could come a minute or two later for some.", nb = "Når et guildmedlem uten addonen når level 20, 30, 40, 50 eller 60, får alle nå milepæl-banneret samtidig. Før kunne det komme et minutt eller to senere hos noen.", nl = "Als een guildlid zonder de addon level 20, 30, 40, 50 of 60 bereikt, krijgt iedereen de mijlpaalbanner nu tegelijk. Eerder kon die bij sommigen een minuut of twee later komen.", de = "Erreicht ein Gildenmitglied ohne das Addon Stufe 20, 30, 40, 50 oder 60, sehen jetzt alle das Meilenstein-Banner gleichzeitig. Bisher kam es bei manchen ein bis zwei Minuten später.", da = "Når et guildmedlem uden addonen når level 20, 30, 40, 50 eller 60, får alle nu milepælsbanneret samtidig. Før kunne det komme et minut eller to senere hos nogle.", sv = "När en guildmedlem utan addonen når level 20, 30, 40, 50 eller 60 får alla nu milstolpsbannern samtidigt. Tidigare kunde den komma en minut eller två senare för vissa.", fr = "Quand un membre de la guilde sans l'addon atteint le niveau 20, 30, 40, 50 ou 60, tout le monde voit désormais la bannière de jalon en même temps. Avant, certains la voyaient une ou deux minutes plus tard." }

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

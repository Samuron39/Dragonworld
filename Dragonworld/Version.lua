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

DW.RELEASE = "0.31.0"

-- When RELEASE was released (seconds since 1970, UTC). With automatic updates
-- it is downloaded a few minutes after this. Written by release.ps1.
DW.RELEASED_AT = 1796507338

-- The newest version that added or removed files or images. With an older
-- one than this, /reload is not enough; the game must be fully restarted.
-- Written by release.ps1.
DW.RESTART_RELEASE = "0.31.0"

-- What is new in RELEASE: a sentence or two per language. Shown in the update
-- window of those who still have an older version (it travels to them over
-- the guild channel, so each text must stay within 220 bytes), and once in
-- chat after updating. Written by release.ps1 from -News.
DW.RELEASE_NEWS = { en = "New Raid wheel tab under Tactics: a round wheel with your callouts and a speech before the pull, sent to chat with a click or a key, also during a fight. The callouts can be read aloud.", nb = "Ny fane Raidhjul under Taktikk: et rundt hjul med beskjedene dine og en tale før pull, sendt til chatten med et trykk eller en tast, også midt i en kamp. Beskjedene kan leses opp.", nl = "Nieuw tabblad Raidwiel onder Tactiek: een rond wiel met je callouts en een toespraak voor de pull, met een klik of toets naar de chat, ook tijdens een gevecht. Callouts kunnen voorgelezen worden.", de = "Neuer Tab Kampfrad unter Taktik: ein rundes Rad mit deinen Ansagen und einer Rede vor dem Pull, per Klick oder Taste in den Chat, auch mitten im Kampf. Die Ansagen können vorgelesen werden.", da = "Ny fane Raidhjul under Taktik: et rundt hjul med dine beskeder og en tale før pull, sendt til chatten med et klik eller en tast, også midt i en kamp. Beskederne kan læses op.", sv = "Ny flik Raidhjul under Taktik: ett runt hjul med dina utrop och ett tal före pull, skickade till chatten med ett klick eller en tangent, även mitt i en strid. Utropen kan läsas upp.", fr = "Nouvel onglet Roue de raid sous Tactiques : une roue avec tes annonces et un discours avant le pull, envoyés au chat d'un clic ou d'une touche, même en combat. Les annonces peuvent être lues." }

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

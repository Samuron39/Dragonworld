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

DW.RELEASE = "0.33.1"

-- When RELEASE was released (seconds since 1970, UTC). With automatic updates
-- it is downloaded a few minutes after this. Written by release.ps1.
DW.RELEASED_AT = 1796595053

-- The newest version that added or removed files or images. With an older
-- one than this, /reload is not enough; the game must be fully restarted.
-- Written by release.ps1.
DW.RESTART_RELEASE = "0.33.0"

-- What is new in RELEASE: a sentence or two per language. Shown in the update
-- window of those who still have an older version (it travels to them over
-- the guild channel, so each text must stay within 220 bytes), and once in
-- chat after updating. Written by release.ps1 from -News.
DW.RELEASE_NEWS = { en = "Roster: in a party or raid, the new button Share in party / Share in raid posts a short invite with the CurseForge link, beside Invite to Dragonworks.", nb = "Medlemmer: i party eller raid kan du nå dele en kort invitasjon med CurseForge-lenken med knappen Del i party / Del i raid, ved siden av Inviter til Dragonworks.", nl = "Leden: in een party of raid plaatst de nieuwe knop Delen in party / Delen in raid een korte uitnodiging met de CurseForge-link, naast Uitnodigen voor Dragonworks.", de = "Mitglieder: In einer Gruppe oder einem Schlachtzug postet der neue Knopf In Gruppe teilen / Im Schlachtzug teilen eine kurze Einladung mit dem CurseForge-Link.", da = "Medlemmer: i party eller raid kan du nu dele en kort invitation med CurseForge-linket med knappen Del i party / Del i raid, ved siden af Inviter til Dragonworks.", sv = "Medlemmar: i party eller raid kan du nu dela en kort inbjudan med CurseForge-länken med knappen Dela i party / Dela i raid, bredvid Bjud in till Dragonworks.", fr = "Membres : en groupe ou en raid, le nouveau bouton Partager au groupe / Partager au raid envoie une courte invitation avec le lien CurseForge." }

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

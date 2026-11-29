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

DW.RELEASE = "0.28.5"

-- When RELEASE was released (seconds since 1970, UTC). With automatic updates
-- it is downloaded a few minutes after this. Written by release.ps1.
DW.RELEASED_AT = 1795994607

-- The newest version that added or removed files or images. With an older
-- one than this, /reload is not enough; the game must be fully restarted.
-- Written by release.ps1.
DW.RESTART_RELEASE = "0.28.0"

-- What is new in RELEASE: a sentence or two per language. Shown in the update
-- window of those who still have an older version (it travels to them over
-- the guild channel, so each text must stay within 220 bytes), and once in
-- chat after updating. Written by release.ps1 from -News.
DW.RELEASE_NEWS = { en = "Nothing new to see for you. The addon has been made ready for CurseForge, where the CurseForge app will keep it updated for those who get it there.", nb = "Ingenting nytt å se for deg. Addonen er gjort klar for CurseForge, der CurseForge-appen holder den oppdatert for dem som henter den der.", nl = "Niets nieuws te zien voor jou. De addon is klaargemaakt voor CurseForge, waar de CurseForge-app hem bijwerkt voor wie hem daar haalt.", de = "Für dich gibt es nichts Neues zu sehen. Das Addon wurde für CurseForge vorbereitet; dort hält die CurseForge-App es für alle aktuell, die es dort holen.", da = "Intet nyt at se for dig. Addonen er gjort klar til CurseForge, hvor CurseForge-appen holder den opdateret for dem, der henter den der.", sv = "Inget nytt att se för dig. Addonen har gjorts klar för CurseForge, där CurseForge-appen håller den uppdaterad för dem som hämtar den där.", fr = "Rien de nouveau à voir pour toi. L'addon a été préparé pour CurseForge, où l'application CurseForge le tient à jour pour ceux qui le prennent là-bas." }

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

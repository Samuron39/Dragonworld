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

DW.RELEASE = "0.33.0"

-- When RELEASE was released (seconds since 1970, UTC). With automatic updates
-- it is downloaded a few minutes after this. Written by release.ps1.
DW.RELEASED_AT = 1796592404

-- The newest version that added or removed files or images. With an older
-- one than this, /reload is not enough; the game must be fully restarted.
-- Written by release.ps1.
DW.RESTART_RELEASE = "0.33.0"

-- What is new in RELEASE: a sentence or two per language. Shown in the update
-- window of those who still have an older version (it travels to them over
-- the guild channel, so each text must stay within 220 bytes), and once in
-- chat after updating. Written by release.ps1 from -News.
DW.RELEASE_NEWS = { en = "New PvP tab: a guild leaderboard, a PvP page on the member card and 38 PvP achievements. A Mini bar at the top of the screen, a calmer look, and a window you can resize.", nb = "Ny PvP-fane: toppliste for guilden, PvP-side på medlemskortet og 38 PvP-prestasjoner. En Minibar øverst på skjermen, et roligere utseende og et vindu du kan gjøre større.", nl = "Nieuw tabblad PvP: een ranglijst van de guild, een PvP-pagina op de ledenkaart en 38 PvP-prestaties. Een Minibalk bovenaan, een rustiger uiterlijk en een venster op maat.", de = "Neuer Tab PvP: Bestenliste der Gilde, PvP-Seite auf der Mitgliedskarte und 38 PvP-Erfolge. Eine Minileiste oben am Bildschirm, ein ruhigeres Aussehen und ein skalierbares Fenster.", da = "Ny PvP-fane: topliste for guilden, PvP-side på medlemskortet og 38 PvP-præstationer. En Minibar øverst på skærmen, et roligere udseende og et vindue, du kan gøre større.", sv = "Ny PvP-flik: topplista för guilden, PvP-sida på medlemskortet och 38 PvP-prestationer. En Minibar högst upp på skärmen, ett lugnare utseende och ett fönster du kan skala.", fr = "Nouvel onglet JcJ : classement de la guilde, page JcJ sur la fiche de membre et 38 hauts faits JcJ. Une Mini-barre en haut de l'écran, un look plus calme et une fenêtre redimensionnable." }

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

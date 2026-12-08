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

DW.RELEASE = "0.34.0"

-- When RELEASE was released (seconds since 1970, UTC). With automatic updates
-- it is downloaded a few minutes after this. Written by release.ps1.
DW.RELEASED_AT = 1796762864

-- The newest version that added or removed files or images. With an older
-- one than this, /reload is not enough; the game must be fully restarted.
-- Written by release.ps1.
DW.RESTART_RELEASE = "0.33.0"

-- What is new in RELEASE: a sentence or two per language. Shown in the update
-- window of those who still have an older version (it travels to them over
-- the guild channel, so each text must stay within 220 bytes), and once in
-- chat after updating. Written by release.ps1 from -News.
DW.RELEASE_NEWS = { en = "Tidy Bag has a new view, Cheapest first, for full bags: grey junk first, with a button that discards the cheapest. The Mini bar can be wide or narrow, with the XP line above or below.", nb = "Ryddesekk har en ny visning, Billigst først, for fulle bagger: grått skrot først, med en knapp som kaster det billigste. Minibaren kan være bred eller smal, med XP-linjen over eller under.", nl = "Opruimtas heeft een nieuwe weergave, Goedkoopste eerst, voor volle tassen: grijze rommel eerst, met een knop die de goedkoopste weggooit. De Minibalk kan breed of smal, met de XP-lijn erboven of eronder.", de = "Taschenputz hat eine neue Ansicht, Billigstes zuerst, für volle Taschen: grauer Plunder zuerst, mit einer Taste, die das Billigste wegwirft. Die Minileiste kann breit oder schmal sein.", da = "Oprydning har en ny visning, Billigst først, til fulde tasker: gråt skrald først, med en knap, der smider det billigste ud. Minibaren kan være bred eller smal, med XP-linjen over eller under.", sv = "Städsäck har en ny vy, Billigast först, för fulla väskor: grått skräp först, med en knapp som slänger det billigaste. Minibaren kan vara bred eller smal, med XP-linjen över eller under.", fr = "Vide-sac a une nouvelle vue, Le moins cher d'abord, pour les sacs pleins : la camelote grise d'abord, avec un bouton qui jette la moins chère. La Mini-barre peut être large ou étroite." }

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

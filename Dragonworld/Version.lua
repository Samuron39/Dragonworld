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

DW.RELEASE = "0.28.4"

-- When RELEASE was released (seconds since 1970, UTC). With automatic updates
-- it is downloaded a few minutes after this. Written by release.ps1.
DW.RELEASED_AT = 1795988108

-- The newest version that added or removed files or images. With an older
-- one than this, /reload is not enough; the game must be fully restarted.
-- Written by release.ps1.
DW.RESTART_RELEASE = "0.28.0"

-- What is new in RELEASE: a sentence or two per language. Shown in the update
-- window of those who still have an older version (it travels to them over
-- the guild channel, so each text must stay within 220 bytes), and once in
-- chat after updating. Written by release.ps1 from -News.
DW.RELEASE_NEWS = { en = "Fixed: when you lead a group, your own group no longer shows twice in Dungeons, the second time as someone else's group with Ask to join.", nb = "Rettet: når du leder en gruppe, står din egen gruppe ikke lenger to ganger i Dungeons, den andre gangen som en annens gruppe med Spør om å bli med.", nl = "Opgelost: als je een groep leidt, staat je eigen groep niet meer twee keer in Dungeons, de tweede keer als de groep van iemand anders met Vragen om mee te doen.", de = "Behoben: Wenn du eine Gruppe leitest, steht deine eigene Gruppe nicht mehr zweimal in Dungeons, beim zweiten Mal als fremde Gruppe mit Beitritt anfragen.", da = "Rettet: når du leder en gruppe, står din egen gruppe ikke længere to gange i Dungeons, anden gang som en andens gruppe med Spørg om at komme med.", sv = "Rättat: när du leder en grupp står din egen grupp inte längre två gånger i Dungeons, andra gången som någon annans grupp med Fråga om att gå med.", fr = "Corrigé : quand tu mènes un groupe, ton propre groupe n'apparaît plus deux fois dans Donjons, la seconde fois comme le groupe d'un autre avec Demander à venir." }

-- Set to true by the updater (Updater\update.ps1) on PCs where automatic
-- updates are turned on. Then the addon knows that new versions download by
-- themselves, and only asks for /reload.
DW.AUTO_UPDATE = false

-- Where to get the latest version. Shown in the update window and under Settings.
DW.DOWNLOAD_URL = "https://github.com/Samuron39/Dragonworld/releases/latest"

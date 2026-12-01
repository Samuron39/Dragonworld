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

DW.RELEASE = "0.29.0"

-- When RELEASE was released (seconds since 1970, UTC). With automatic updates
-- it is downloaded a few minutes after this. Written by release.ps1.
DW.RELEASED_AT = 1796133696

-- The newest version that added or removed files or images. With an older
-- one than this, /reload is not enough; the game must be fully restarted.
-- Written by release.ps1.
DW.RESTART_RELEASE = "0.29.0"

-- What is new in RELEASE: a sentence or two per language. Shown in the update
-- window of those who still have an older version (it travels to them over
-- the guild channel, so each text must stay within 220 bytes), and once in
-- chat after updating. Written by release.ps1 from -News.
DW.RELEASE_NEWS = { en = "New for roleplayers: your member card has an RP page. Click your name in Roster, choose RP and write your character's story. Read aloud reads it to you, and a book in the list marks who has one.", nb = "Nytt for rollespillere: medlemskortet har fått en RP-side. Klikk på navnet ditt i Medlemmer, velg RP og skriv historien til karakteren din. Les opp leser den høyt, og en bok i lista viser hvem som har en.", nl = "Nieuw voor roleplayers: je ledenkaart heeft een RP-pagina. Klik op je naam in Leden, kies RP en schrijf het verhaal van je personage. Voorlezen leest het voor, en een boekje in de lijst toont wie er een heeft.", de = "Neu für Rollenspieler: Deine Karte hat eine RP-Seite. Klick auf deinen Namen in Mitglieder, wähle RP und schreib die Geschichte deines Charakters. Vorlesen liest sie vor, und ein Buch in der Liste zeigt, wer eine hat.", da = "Nyt for rollespillere: medlemskortet har fået en RP-side. Klik på dit navn i Medlemmer, vælg RP og skriv din karakters historie. Læs op læser den højt, og en bog i listen viser hvem der har en.", sv = "Nytt för rollspelare: medlemskortet har fått en RP-sida. Klicka på ditt namn i Medlemmar, välj RP och skriv din karaktärs berättelse. Läs upp läser den högt, och en bok i listan visar vilka som har en.", fr = "Nouveau pour les rôlistes : ta fiche a une page RP. Clique sur ton nom dans Membres, choisis RP et écris l'histoire de ton personnage. Lire à voix haute te la lit, et un livre dans la liste montre qui en a une." }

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

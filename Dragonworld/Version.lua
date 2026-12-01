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

DW.RELEASE = "0.30.0"

-- When RELEASE was released (seconds since 1970, UTC). With automatic updates
-- it is downloaded a few minutes after this. Written by release.ps1.
DW.RELEASED_AT = 1796158535

-- The newest version that added or removed files or images. With an older
-- one than this, /reload is not enough; the game must be fully restarted.
-- Written by release.ps1.
DW.RESTART_RELEASE = "0.30.0"

-- What is new in RELEASE: a sentence or two per language. Shown in the update
-- window of those who still have an older version (it travels to them over
-- the guild channel, so each text must stay within 220 bytes), and once in
-- chat after updating. Written by release.ps1 from -News.
DW.RELEASE_NEWS = { en = "RP page: a family tree under Family. A spouse must confirm, and a wedding gives everyone a banner. Chat & Log can read chat and whispers aloud, and the whisper list has search. New guild achievements for roleplay.", nb = "RP-siden: familietre under Familie. Ektefelle må bekrefte, og bryllup gir banner til alle. Chat og logg kan lese chat og hvisking høyt, og hviskelista har fått søk. Nye guild-prestasjoner for rollespill.", nl = "RP-pagina: een stamboom onder Familie. Een echtgenoot moet bevestigen, en een bruiloft geeft iedereen een banner. Chat en log kan chat en fluisterberichten voorlezen, met zoeken in de lijst. Nieuwe guildprestaties.", de = "RP-Seite: ein Stammbaum unter Familie. Ehepartner müssen bestätigen, und eine Hochzeit gibt allen ein Banner. Chat & Protokoll kann Chat und Flüstern vorlesen, mit Suche in der Liste. Neue Gildenerfolge.", da = "RP-siden: stamtræ under Familie. En ægtefælle skal bekræfte, og et bryllup giver alle et banner. Chat og log kan læse chat og whispers højt, og whisper-listen har fået søgning. Nye guild-præstationer.", sv = "RP-sidan: släktträd under Familj. Make/maka måste bekräfta, och ett bröllop ger alla en banner. Chatt & logg kan läsa chatt och viskningar högt, och visklistan har fått sök. Nya guild-prestationer för rollspel.", fr = "Page RP : un arbre généalogique sous Famille. Le conjoint doit confirmer, et un mariage donne une bannière à tous. Chat & journal peut lire le chat et les chuchotements à voix haute. Nouveaux hauts faits de guilde." }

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

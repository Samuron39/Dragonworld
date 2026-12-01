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

DW.RELEASE = "0.30.1"

-- When RELEASE was released (seconds since 1970, UTC). With automatic updates
-- it is downloaded a few minutes after this. Written by release.ps1.
DW.RELEASED_AT = 1796160778

-- The newest version that added or removed files or images. With an older
-- one than this, /reload is not enough; the game must be fully restarted.
-- Written by release.ps1.
DW.RESTART_RELEASE = "0.30.0"

-- What is new in RELEASE: a sentence or two per language. Shown in the update
-- window of those who still have an older version (it travels to them over
-- the guild channel, so each text must stay within 220 bytes), and once in
-- chat after updating. Written by release.ps1 from -News.
DW.RELEASE_NEWS = { en = "What you write in Chat & Log now has the colour of the chat you are in: green for guild chat, pink for whispers. The intro has a line saying that roleplay is there, and optional.", nb = "Det du skriver i Chat og logg, har nå fargen til chatten du er i: grønn i guild-chat, rosa i hvisking. Introen har fått en linje om at rollespill er med, og valgfritt.", nl = "Wat je in Chat en log typt, heeft nu de kleur van de chat waarin je zit: groen voor guildchat, roze voor fluisteren. De intro zegt nu dat roleplay erbij zit, en niet verplicht is.", de = "Was du in Chat & Protokoll schreibst, hat jetzt die Farbe des Chats, in dem du bist: grün im Gildenchat, rosa beim Flüstern. Das Intro sagt nun, dass Rollenspiel dabei und freiwillig ist.", da = "Det, du skriver i Chat og log, har nu farven fra den chat, du er i: grøn i guildchat, lyserød i whispers. Introen har fået en linje om, at rollespil er med, og frivilligt.", sv = "Det du skriver i Chatt & logg har nu färgen från chatten du är i: grön i guildchatten, rosa i viskningar. Introt har fått en rad om att rollspel finns med, och är frivilligt.", fr = "Ce que tu écris dans Chat & journal a maintenant la couleur du canal où tu es : vert pour la guilde, rose pour les chuchotements. L'intro dit que le jeu de rôle est là, et facultatif." }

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

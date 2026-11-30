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

DW.RELEASE = "0.28.7"

-- When RELEASE was released (seconds since 1970, UTC). With automatic updates
-- it is downloaded a few minutes after this. Written by release.ps1.
DW.RELEASED_AT = 1796035007

-- The newest version that added or removed files or images. With an older
-- one than this, /reload is not enough; the game must be fully restarted.
-- Written by release.ps1.
DW.RESTART_RELEASE = "0.28.0"

-- What is new in RELEASE: a sentence or two per language. Shown in the update
-- window of those who still have an older version (it travels to them over
-- the guild channel, so each text must stay within 220 bytes), and once in
-- chat after updating. Written by release.ps1 from -News.
DW.RELEASE_NEWS = { en = "The addon now has a Discord for questions, bugs and wishes: discord.gg/dt5xn7tGN9. In guilds where suggestions do not reach the addon's maker, the Suggestions tab shows the address.", nb = "Addonen har fått en Discord for spørsmål, feil og ønsker: discord.gg/dt5xn7tGN9. I guilder der forslagene ikke når den som lager addonen, viser Forslag-fanen adressen.", nl = "De addon heeft nu een Discord voor vragen, bugs en wensen: discord.gg/dt5xn7tGN9. In guilds waar suggesties de maker van de addon niet bereiken, toont het tabblad Suggesties het adres.", de = "Das Addon hat jetzt einen Discord für Fragen, Fehler und Wünsche: discord.gg/dt5xn7tGN9. In Gilden, in denen Vorschläge den Entwickler nicht erreichen, zeigt der Tab Vorschläge die Adresse.", da = "Addonen har fået en Discord til spørgsmål, fejl og ønsker: discord.gg/dt5xn7tGN9. I guilder, hvor forslagene ikke når addonens udvikler, viser fanen Forslag adressen.", sv = "Addonen har fått en Discord för frågor, buggar och önskemål: discord.gg/dt5xn7tGN9. I guilder där förslagen inte når den som utvecklar addonen visar fliken Förslag adressen.", fr = "L'addon a maintenant un Discord pour les questions, les bugs et les idées : discord.gg/dt5xn7tGN9. Dans les guildes où les suggestions n'arrivent pas au créateur, l'onglet Suggestions affiche l'adresse." }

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

# Legger ut en ny versjon av Dragonworld til guilden.
#
#   & tools\release.ps1 -News @{ en = '...'; nb = '...'; nl = '...'; de = '...'; da = '...'; sv = '...'; fr = '...' } [-Notes "hva som er nytt"] [-NoInstall]
#
# (Notater som begynner med "-" må gis fra PowerShell: & tools\release.ps1 -Notes $notes)
#
# -News is required: what is new, in a sentence or two for each language the
# addon has (DW.LANGUAGES in Locales.lua), at most 220 bytes each. It goes into Version.lua
# (DW.RELEASE_NEWS) and is shown in the in-game update window of those who
# have an older version, and once in chat after updating. -Notes is the longer
# text on the GitHub release page (English).
#
# Gjør alt i én operasjon, i denne rekkefølgen:
#   1. Versjonen er den i Dragonworld.toc. Er den alt lagt ut (taggen finnes),
#      økes siste tall med én (0.15.0 -> 0.15.1) og skrives tilbake i .toc.
#   2. Kjører testene (node tests\run.js Dragonworld). Feiler de, stopper alt.
#   3. Skriver versjonen i Dragonworld\Version.lua (DW.RELEASE). Det er den
#      addonene sammenligner i spillet; først nå får guilden beskjed om den.
#      Skriver også når den ble lagt ut (DW.RELEASED_AT), og hvis den har nye
#      eller fjernede filer eller bilder siden forrige versjon, at den krever
#      omstart av spillet (DW.RESTART_RELEASE). Ellers holder /reload.
#   4. Committer alt, lager taggen vX.Y.Z og pusher til GitHub (til main, også
#      fra en worktree). Stopper før noe er gjort hvis GitHubs main har arbeid
#      denne mappen mangler: da må "git merge origin/main" kjøres først.
#   5. Lager Dragonworld.zip (mappen Dragonworld fra taggen, pluss
#      Installer-Dragonworld.cmd øverst) og en GitHub release med zip-en og
#      installeringsfilen. Oppdateringsprogrammet henter alltid siste release.
#   6. Kopierer addonen inn i spillet (med mindre -NoInstall).
#   7. Lager dist\Dragonworld-CurseForge.zip (tools\curseforge-zip.ps1): samme
#      addon uten Updater-mappen. Den lastes opp for hånd på CurseForge.
#
# Versjoner som bare testes i spillet underveis trenger ikke dette: de har
# fortsatt forrige DW.RELEASE, så ingen i guilden blir bedt om å oppdatere.

param(
    [hashtable]$News,
    [string]$Notes = '',
    [switch]$NoInstall,
    # The last line of the commit message: the session that releases names its own model.
    [string]$CoAuthor = 'Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>'
)

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
$Addon = Join-Path $Root 'Dragonworld'
$Toc = Join-Path $Addon 'Dragonworld.toc'
$VersionFile = Join-Path $Addon 'Version.lua'
$Dist = Join-Path $Root 'dist'
$Game = 'D:\wow\World of Warcraft\_forever_\Interface\AddOns\Dragonworld'

function Step([string]$text) { Write-Host "==> $text" -ForegroundColor Cyan }

# Kjører et program og stopper hvis det feiler.
function Invoke-Checked([string]$exe, [string[]]$arguments) {
    & $exe @arguments
    if ($LASTEXITCODE -ne 0) { throw "$exe $($arguments -join ' ') feilet (kode $LASTEXITCODE)" }
}

function Read-Utf8([string]$path) { [System.IO.File]::ReadAllText($path, [System.Text.UTF8Encoding]::new($false)) }
function Write-Utf8([string]$path, [string]$text) { [System.IO.File]::WriteAllText($path, $text, [System.Text.UTF8Encoding]::new($false)) }

# Checks -News and turns it into the Lua line for Version.lua. Stops before
# anything is done if a language is missing or a text is too long: the text
# travels between addons in one guild message (max 255 bytes with its header).
function Get-NewsLine([hashtable]$news, [string[]]$languages) {
    $example = ($languages | ForEach-Object { "$_ = '...'" }) -join '; '
    $usage = "Give -News @{ $example }: what is new, in a sentence or two per language (see CLAUDE.md)."
    if (-not $news) { throw "-News is missing. $usage" }
    foreach ($lang in $news.Keys) {
        if ($lang -notin $languages) { throw "-News has '$lang', which is not one of the addon's languages ($($languages -join ', '))." }
    }
    $parts = foreach ($lang in $languages) {
        $text = [string]$news[$lang]
        $text = ($text -replace '\s+', ' ').Trim()
        if (-not $text) { throw "-News has no '$lang' text. $usage" }
        if ($text.Contains('|')) { throw "-News '$lang' must not contain '|' (the game reads it as a colour or link code)." }
        $bytes = [System.Text.Encoding]::UTF8.GetByteCount($text)
        if ($bytes -gt 220) { throw "-News '$lang' is $bytes bytes; at most 220. Make it shorter." }
        $lua = $text.Replace('\', '\\').Replace('"', '\"')
        "$lang = `"$lua`""
    }
    return 'DW.RELEASE_NEWS = { ' + ($parts -join ', ') + ' }'
}
# The addon's languages, from DW.LANGUAGES in Locales.lua.
$Locales = Join-Path (Split-Path -Parent $PSScriptRoot) 'Dragonworld\Locales.lua'
$languages = @([regex]::Matches((Read-Utf8 $Locales), '\{\s*code\s*=\s*"([a-z]{2})"') | ForEach-Object { $_.Groups[1].Value })
if ($languages.Count -lt 2) { throw 'Fant ikke språkene (DW.LANGUAGES) i Locales.lua' }
$newsLine = Get-NewsLine $News $languages

Push-Location $Root
try {
    git remote get-url origin *> $null
    if ($LASTEXITCODE -ne 0) { throw 'Repoet har ingen remote "origin". Opprett GitHub-repoet først.' }

    # 1. Versjonen.
    $tocText = Read-Utf8 $Toc
    if ($tocText -notmatch '(?m)^## Version:\s*(\d+)\.(\d+)\.(\d+)\s*$') { throw 'Fant ikke "## Version: X.Y.Z" i Dragonworld.toc' }
    $major, $minor, $patch = [int]$Matches[1], [int]$Matches[2], [int]$Matches[3]
    Invoke-Checked git @('fetch', '--tags', '--quiet', 'origin')
    # Several sessions work at once, each in its own copy of the repository (a
    # git worktree). A version released from a copy that lacks what is already
    # on GitHub's main would take that work away from the guild again.
    git merge-base --is-ancestor origin/main HEAD
    if ($LASTEXITCODE -ne 0) {
        throw 'GitHub (origin/main) has work that this folder lacks. Run "git merge origin/main" here, run the tests, and release again.'
    }
    while ($true) {
        $version = "$major.$minor.$patch"
        git rev-parse -q --verify "refs/tags/v$version" *> $null
        if ($LASTEXITCODE -ne 0) { break }
        $patch++
    }
    if ($tocText -notmatch "(?m)^## Version:\s*$([regex]::Escape($version))\s*$") {
        Step "v$major.$minor.$($patch - 1) er alt lagt ut; bruker $version"
        $tocText = [regex]::Replace($tocText, '(?m)^## Version:.*$', "## Version: $version")
        Write-Utf8 $Toc $tocText
    }
    Step "Legger ut Dragonworks Guild $version"

    # 2. Testene.
    Step 'Kjører testene'
    Invoke-Checked node @('tests/run.js', 'Dragonworld')

    # 3. Versjonen guilden sammenligner med, når den ble lagt ut, og om den
    #    krever at spillet startes på nytt: /reload leser bare filene som
    #    fantes da spillet startet, så nye eller fjernede filer, endrede
    #    bilder eller en ny fil-liste i .toc krever omstart.
    Invoke-Checked git @('add', '-A')
    $previous = git tag --list 'v*' --sort=-v:refname | Select-Object -First 1
    $restart = $true
    if ($previous) {
        $restart = $false
        foreach ($line in (git diff --cached --name-status $previous -- Dragonworld)) {
            $status, $path = $line -split "`t", 2
            if ($path -like 'Dragonworld/Updater/*') { continue }
            if ($status -notmatch '^M' -or $path -like 'Dragonworld/Media/*') {
                $restart = $true
            } elseif ($path -eq 'Dragonworld/Dragonworld.toc') {
                $files = { $input | ForEach-Object { $_.Trim() } | Where-Object { $_ -and -not $_.StartsWith('#') } }
                $before = (git show "${previous}:Dragonworld/Dragonworld.toc" | & $files) -join '|'
                $after = (Get-Content -LiteralPath $Toc | & $files) -join '|'
                if ($before -ne $after) { $restart = $true }
            }
        }
    }
    Step ($(if ($restart) { 'Krever omstart av spillet (nye filer)' } else { '/reload holder' }))
    $versionText = Read-Utf8 $VersionFile
    $versionText = [regex]::Replace($versionText, 'DW\.RELEASE\s*=\s*"[^"]*"', "DW.RELEASE = `"$version`"")
    $versionText = [regex]::Replace($versionText, 'DW\.RELEASED_AT\s*=\s*\d+', "DW.RELEASED_AT = $([DateTimeOffset]::UtcNow.ToUnixTimeSeconds())")
    $versionText = [regex]::Replace($versionText, 'DW\.AUTO_UPDATE\s*=\s*(true|false)', 'DW.AUTO_UPDATE = false')
    if ($versionText -notmatch '(?m)^DW\.RELEASE_NEWS\s*=.*$') { throw 'Fant ikke "DW.RELEASE_NEWS = ..." i Version.lua' }
    # A function, so "$" in the text is not read as a regex substitution.
    $versionText = [regex]::Replace($versionText, '(?m)^DW\.RELEASE_NEWS\s*=.*$', { param($m) $newsLine })
    if ($restart) {
        $versionText = [regex]::Replace($versionText, 'DW\.RESTART_RELEASE\s*=\s*"[^"]*"', "DW.RESTART_RELEASE = `"$version`"")
    }
    Write-Utf8 $VersionFile $versionText

    # 4. Commit, tag, push.
    Step 'Committer og pusher'
    Invoke-Checked git @('add', '-A')
    git diff --cached --quiet
    if ($LASTEXITCODE -ne 0) {
        Invoke-Checked git @('commit', '--quiet', '-m', "Dragonworks Guild $version", '-m', $CoAuthor)
    }
    Invoke-Checked git @('tag', '-a', "v$version", '-m', "Dragonworks Guild $version")
    # To main, also from a worktree on its own branch: main is where the next
    # session and the other PC get the code from. (Checked above: nothing on
    # GitHub's main is lost by this.)
    Invoke-Checked git @('push', '--quiet', 'origin', 'HEAD:refs/heads/main')
    Invoke-Checked git @('push', '--quiet', 'origin', "v$version")

    # 5. Zip og release.
    Step 'Lager release på GitHub'
    New-Item -ItemType Directory -Force -Path $Dist | Out-Null
    $zip = Join-Path $Dist 'Dragonworld.zip'
    if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip -Force }
    # Zip-en har mappen Dragonworld og installeringsfilen øverst, så den som
    # får zip-en (f.eks. på Discord) bare åpner den og dobbeltklikker filen.
    Invoke-Checked git @('archive', '--format=zip', '-o', $zip, '--prefix=', '--add-file=Installer-Dragonworld.cmd',
        '--prefix=Dragonworld/', "v${version}:Dragonworld")
    $installer = Join-Path $Root 'Installer-Dragonworld.cmd'
    # Installeringsfilen henter oppdateringsprogrammet herfra (GitHubs kopi av
    # main kan henge noen minutter etter etter en push).
    $updater = Join-Path $Addon 'Updater\update.ps1'
    if (-not $Notes) { $Notes = [string]$News['en'] }
    if (-not $Notes.Contains('First time:')) { $Notes += "`n`nFirst time: download Installer-Dragonworld.cmd (or Dragonworld.zip) and double-click Installer-Dragonworld.cmd. In game, the addon tells you when a newer version is out; then double-click Dragonworld Updater on your desktop." }
    # The notes go to gh in a file. As an argument, Windows PowerShell 5.1 splits
    # a text with double quotes in it into several arguments, and gh then fails
    # after the tag is already pushed (0.27.0).
    $notesFile = Join-Path $Dist 'release-notes.md'
    Write-Utf8 $notesFile $Notes
    Invoke-Checked gh @('release', 'create', "v$version", $zip, $installer, $updater, '--title', "Dragonworks Guild $version", '--notes-file', $notesFile)

    # 6. Inn i spillet.
    if (-not $NoInstall -and (Test-Path -LiteralPath (Split-Path -Parent $Game))) {
        Step "Installerer i $Game"
        New-Item -ItemType Directory -Force -Path $Game | Out-Null
        Get-ChildItem -LiteralPath $Addon -Recurse -File | ForEach-Object {
            $relative = $_.FullName.Substring($Addon.Length).TrimStart('\')
            $destination = Join-Path $Game $relative
            New-Item -ItemType Directory -Force -Path (Split-Path -Parent $destination) | Out-Null
            Copy-Item -LiteralPath $_.FullName -Destination $destination -Force
        }
        Get-ChildItem -LiteralPath $Game -Recurse -File | ForEach-Object {
            $relative = $_.FullName.Substring($Game.Length).TrimStart('\')
            if (-not (Test-Path -LiteralPath (Join-Path $Addon $relative))) { Remove-Item -LiteralPath $_.FullName -Force }
        }
    }

    # 7. The copy for CurseForge: no Updater folder, and DW.CURSEFORGE = true
    #    (see curseforge-zip.ps1). It is uploaded by hand. A failure here must
    #    not stop a release that is already out.
    Step 'Lager zip for CurseForge'
    try {
        & (Join-Path $PSScriptRoot 'curseforge-zip.ps1') -Ref "v$version"
    } catch {
        Write-Warning "CurseForge-zip-en ble ikke laget: $($_.Exception.Message)"
    }

    $url = (gh release view "v$version" --json url --jq .url)
    Write-Host ''
    Write-Host "Dragonworks Guild $version er lagt ut: $url" -ForegroundColor Green
} finally {
    Pop-Location
}

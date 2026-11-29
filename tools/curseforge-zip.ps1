# Builds the copy of Dragonworld that goes to CurseForge: dist\Dragonworld-CurseForge.zip.
#
#   & tools\curseforge-zip.ps1 [-Ref v0.28.5]
#
# It is the same addon as Dragonworld.zip, with two differences:
#   * no Updater folder: CurseForge takes no script files (.cmd, .ps1) in an
#     addon, and the CurseForge app does the updating there;
#   * DW.CURSEFORGE = true in Version.lua, so the addon says "update in the
#     CurseForge app" instead of pointing to Dragonworld Updater and the
#     download link (DW.IsCurseForge in Update.lua).
# The zip has only the folder Dragonworld at the top, with Dragonworld.toc in
# it, as CurseForge requires.
#
# -Ref is what to build from: a tag, a branch or a commit. Without it, the tag
# of the version in Version.lua (DW.RELEASE): the version last released.
#
# tools\release.ps1 runs this for every release. The zip is uploaded by hand
# at https://authors.curseforge.com (the project's Files > Add File, with the
# game version Forever and the same text about what is new).

param([string]$Ref = '')

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
$Dist = Join-Path $Root 'dist'
$Stage = Join-Path $Dist 'curseforge'
$Zip = Join-Path $Dist 'Dragonworld-CurseForge.zip'

# What an addon on CurseForge may hold. Anything else stops the build, so a
# new kind of file is looked at before it is sent there.
$Allowed = @('.lua', '.toc', '.xml', '.tga', '.blp', '.png', '.jpg', '.ogg', '.mp3', '.ttf', '.otf', '.txt', '.md')

function Invoke-Checked([string]$exe, [string[]]$arguments) {
    & $exe @arguments
    if ($LASTEXITCODE -ne 0) { throw "$exe $($arguments -join ' ') feilet (kode $LASTEXITCODE)" }
}

function Read-Utf8([string]$path) { [System.IO.File]::ReadAllText($path, [System.Text.UTF8Encoding]::new($false)) }
function Write-Utf8([string]$path, [string]$text) { [System.IO.File]::WriteAllText($path, $text, [System.Text.UTF8Encoding]::new($false)) }

Push-Location $Root
try {
    if (-not $Ref) {
        $current = Read-Utf8 (Join-Path $Root 'Dragonworld\Version.lua')
        if ($current -notmatch 'DW\.RELEASE\s*=\s*"(\d+\.\d+\.\d+)"') { throw 'Fant ikke DW.RELEASE i Version.lua' }
        $Ref = "v$($Matches[1])"
    }
    git rev-parse -q --verify "$Ref^{commit}" *> $null
    if ($LASTEXITCODE -ne 0) { throw "Fant ikke '$Ref' i git (en tag, en gren eller en commit)." }

    if (Test-Path -LiteralPath $Stage) { Remove-Item -LiteralPath $Stage -Recurse -Force }
    New-Item -ItemType Directory -Force -Path $Stage | Out-Null
    if (Test-Path -LiteralPath $Zip) { Remove-Item -LiteralPath $Zip -Force }

    # Version.lua as git puts it in a zip of $Ref, so it has the line endings
    # of the other files there. (Through a zip: text piped between programs in
    # Windows PowerShell 5.1 loses its letters outside ASCII.)
    Invoke-Checked git @('archive', '--format=zip', '-o', 'dist/curseforge/version.zip', "${Ref}:Dragonworld", 'Version.lua')
    Expand-Archive -LiteralPath (Join-Path $Stage 'version.zip') -DestinationPath (Join-Path $Stage 'from-git') -Force
    $text = Read-Utf8 (Join-Path $Stage 'from-git\Version.lua')
    if ($text -notmatch '(?m)^DW\.CURSEFORGE[ \t]*=[ \t]*false\b') {
        throw "Version.lua i '$Ref' har ikke linjen DW.CURSEFORGE = false. Versjoner før CurseForge-utgaven kan ikke pakkes for CurseForge."
    }
    if ($text -notmatch 'DW\.RELEASE\s*=\s*"(\d+\.\d+\.\d+)"') { throw "Fant ikke DW.RELEASE i Version.lua i '$Ref'" }
    $version = $Matches[1]
    $text = [regex]::Replace($text, '(?m)^DW\.CURSEFORGE[ \t]*=[ \t]*false\b', 'DW.CURSEFORGE = true')
    # Automatic updates belong to Dragonworld Updater, which this copy lacks.
    $text = [regex]::Replace($text, 'DW\.AUTO_UPDATE\s*=\s*(true|false)', 'DW.AUTO_UPDATE = false')
    Write-Utf8 (Join-Path $Stage 'Version.lua') $text

    # The folder Dragonworld from $Ref, without Updater, and with the
    # Version.lua made above in place of its own.
    Invoke-Checked git @('archive', '--format=zip', '-o', 'dist/Dragonworld-CurseForge.zip', '--prefix=Dragonworld/',
        '--add-file=dist/curseforge/Version.lua', "${Ref}:Dragonworld", '--', '.', ':(exclude)Updater', ':(exclude)Version.lua')

    # Look at what was made before anyone uploads it.
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $archive = [System.IO.Compression.ZipFile]::OpenRead($Zip)
    try {
        $names = @($archive.Entries | ForEach-Object { $_.FullName })
        $files = @($names | Where-Object { -not $_.EndsWith('/') })
        $problems = @()
        $outside = @($names | Where-Object { -not $_.StartsWith('Dragonworld/') })
        if ($outside.Count) { $problems += "utenfor mappen Dragonworld: $($outside -join ', ')" }
        $updater = @($names | Where-Object { $_ -like 'Dragonworld/Updater*' })
        if ($updater.Count) { $problems += "Updater-mappen er med: $($updater -join ', ')" }
        $odd = @($files | Where-Object { [System.IO.Path]::GetExtension($_).ToLowerInvariant() -notin $Allowed })
        if ($odd.Count) { $problems += "filtyper CurseForge kanskje ikke tar: $($odd -join ', ')" }
        $twice = @($files | Group-Object | Where-Object { $_.Count -gt 1 } | ForEach-Object { $_.Name })
        if ($twice.Count) { $problems += "ligger der to ganger: $($twice -join ', ')" }

        $read = {
            param([string]$name)
            $entry = $archive.GetEntry($name)
            if (-not $entry) { return $null }
            $reader = [System.IO.StreamReader]::new($entry.Open(), [System.Text.UTF8Encoding]::new($false))
            try { return $reader.ReadToEnd() } finally { $reader.Dispose() }
        }
        $toc = & $read 'Dragonworld/Dragonworld.toc'
        if ($null -eq $toc) {
            $problems += 'Dragonworld/Dragonworld.toc mangler'
        } else {
            # Every file the game is told to load must be there.
            foreach ($line in ($toc -split "`r?`n")) {
                $file = $line.Trim()
                if (-not $file -or $file.StartsWith('#')) { continue }
                $name = 'Dragonworld/' + $file.Replace('\', '/')
                if ($name -notin $files) { $problems += "står i .toc, men mangler: $file" }
            }
        }
        $packed = & $read 'Dragonworld/Version.lua'
        if ($null -eq $packed -or $packed -notmatch '(?m)^DW\.CURSEFORGE[ \t]*=[ \t]*true\b') { $problems += 'Version.lua sier ikke DW.CURSEFORGE = true' }
    } finally {
        $archive.Dispose()
    }
    if ($problems.Count) {
        Remove-Item -LiteralPath $Zip -Force
        throw "CurseForge-zip-en ble ikke godkjent: $($problems -join '; ')"
    }

    $size =[math]::Round((Get-Item -LiteralPath $Zip).Length / 1KB)
    Write-Host "CurseForge-utgaven av Dragonworld $version er klar: $Zip ($($files.Count) filer, $size kB)" -ForegroundColor Green
    Write-Host 'Last den opp for hånd på https://authors.curseforge.com (Files > Add File, spillversjon Forever).'
} finally {
    if (Test-Path -LiteralPath $Stage) { Remove-Item -LiteralPath $Stage -Recurse -Force }
    Pop-Location
}

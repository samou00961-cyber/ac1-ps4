<#
.SYNOPSIS
    1-Click Standalone PS4 PKG Builder for Assassin's Creed (Vanilla 60 FPS & Remastered HD 60 FPS).
    Zero compilation, no SDK, no WSL, no Python, and no .NET install required on Windows.

.EXAMPLE
    .\scripts\build_pkg.ps1
    .\scripts\build_pkg.ps1 -Edition both -GamePath "D:\Games\AssassinsCreed.iso" -Lang en
#>
[CmdletBinding()]
param(
    [ValidateSet("", "vanilla", "remastered", "both")]
    [string]$Edition = "",
    [string]$GamePath = "",
    [ValidateSet("", "en", "fr")]
    [string]$Lang = "",
    [string]$Repo = "samou00961-cyber/ac1-ps4",
    [string]$ReleaseTag = "v1.0.0",
    [switch]$SmokeTest
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$RootDir    = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$GameDir    = Join-Path $RootDir "game"
$RuntimeDir = Join-Path $RootDir "runtime"
$WorkDir    = Join-Path $RootDir "work"
$OutputDir  = Join-Path $RootDir "output"
$ConfigDir  = Join-Path $RootDir "config"
$AssetsDir  = Join-Path $RootDir "assets"

New-Item -ItemType Directory -Force -Path $GameDir, $RuntimeDir, $WorkDir, $OutputDir | Out-Null

function Write-Banner {
    Write-Host ""
    Write-Host "==================================================================" -ForegroundColor Cyan
    Write-Host "   Assassin's Creed (PS4) - 1-Click Standalone PKG Builder        " -ForegroundColor White
    Write-Host "   Vanilla 60 FPS (ACRE00001)  |  Remastered HD (ACRE00002)       " -ForegroundColor Gray
    Write-Host "==================================================================" -ForegroundColor Cyan
    Write-Host ""
}

function Ensure-ReleaseAsset {
    param(
        [string]$AssetName,
        [string]$ExtractSubdir
    )
    $targetDir = Join-Path $RuntimeDir $ExtractSubdir
    $stampFile = Join-Path $targetDir ".ready_$ReleaseTag"
    if (Test-Path $stampFile) {
        Write-Host "[OK] Local cache ready: $ExtractSubdir" -ForegroundColor Green
        return $targetDir
    }

    $archivePath = Join-Path $RuntimeDir $AssetName
    if (-not (Test-Path $archivePath)) {
        Write-Host "[DL] Downloading $AssetName ($ReleaseTag)..." -ForegroundColor Yellow
        $ghCmd = Get-Command gh -ErrorAction SilentlyContinue
        $downloaded = $false

        if ($ghCmd) {
            try {
                & gh release download $ReleaseTag -R $Repo -p $AssetName -D $RuntimeDir --clobber
                if ($LASTEXITCODE -eq 0 -and (Test-Path $archivePath)) {
                    $downloaded = $true
                }
            } catch {
                $downloaded = $false
            }
        }

        if (-not $downloaded -and $env:GITHUB_TOKEN) {
            try {
                $headers = @{
                    "Authorization" = "Bearer $($env:GITHUB_TOKEN)"
                    "User-Agent"    = "ac1-ps4-builder"
                    "Accept"        = "application/vnd.github+json"
                }
                $rel = Invoke-RestMethod -Uri "https://api.github.com/repos/$Repo/releases/tags/$ReleaseTag" -Headers $headers
                $asset = $rel.assets | Where-Object { $_.name -eq $AssetName } | Select-Object -First 1
                if ($asset) {
                    $dlHeaders = @{
                        "Authorization" = "Bearer $($env:GITHUB_TOKEN)"
                        "User-Agent"    = "ac1-ps4-builder"
                        "Accept"        = "application/octet-stream"
                    }
                    Invoke-WebRequest -Uri $asset.url -Headers $dlHeaders -OutFile $archivePath -UseBasicParsing
                    $downloaded = (Test-Path $archivePath)
                }
            } catch {
                $downloaded = $false
            }
        }

        if (-not $downloaded) {
            try {
                $url = "https://github.com/$Repo/releases/download/$ReleaseTag/$AssetName"
                Invoke-WebRequest -Uri $url -OutFile $archivePath -UseBasicParsing
                $downloaded = (Test-Path $archivePath)
            } catch {
                $downloaded = $false
            }
        }

        if (-not $downloaded) {
            throw @"
Failed to download '$AssetName' from release '$ReleaseTag' of '$Repo'.
If this repository is private:
  1. Install GitHub CLI (https://cli.github.com) and run: gh auth login
  2. Or set the GITHUB_TOKEN environment variable
  3. Or manually download '$AssetName' from the Releases tab into: $RuntimeDir
"@
        }
    }

    Write-Host "[ZIP] Extracting $AssetName..." -ForegroundColor Yellow
    if (Test-Path $targetDir) { Remove-Item -Recurse -Force $targetDir }
    New-Item -ItemType Directory -Force -Path $targetDir | Out-Null

    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [System.IO.Compression.ZipFile]::ExtractToDirectory($archivePath, $targetDir)
    Set-Content -Path $stampFile -Value $ReleaseTag -Encoding Ascii
    Remove-Item -Force $archivePath -ErrorAction SilentlyContinue
    Write-Host "[OK] Ready: $ExtractSubdir" -ForegroundColor Green
    return $targetDir
}

function Extract-Xbox360Iso {
    param(
        [string]$IsoPath,
        [string]$DestDir
    )
    $marker = Join-Path $DestDir ".iso_extracted"
    $isoInfo = Get-Item $IsoPath
    $sigText = "$($isoInfo.FullName)|$($isoInfo.Length)|$($isoInfo.LastWriteTimeUtc.Ticks)"
    if ((Test-Path $marker) -and ((Get-Content $marker -Raw).Trim() -eq $sigText) -and (Test-Path (Join-Path $DestDir "Data360.forge"))) {
        Write-Host "[OK] Reusing previously extracted ISO: $DestDir" -ForegroundColor Green
        return $DestDir
    }

    Write-Host "[ISO] Extracting Xbox 360 ISO: $($isoInfo.Name)" -ForegroundColor Yellow
    if (Test-Path $DestDir) { Remove-Item -Recurse -Force $DestDir }
    New-Item -ItemType Directory -Force -Path $DestDir | Out-Null

    $fs = [System.IO.File]::OpenRead($IsoPath)
    try {
        $br = New-Object System.IO.BinaryReader($fs)
        $magicTarget = "MICROSOFT*XBOX*MEDIA"
        $partOff = [int64]-1
        $rootSec = [uint32]0
        $rootSz  = [uint32]0

        foreach ($cand in @([int64]0, [int64]0x02080000, [int64]0x0FD90000, [int64]0x18300000)) {
            if ($cand + [int64]0x1001C -gt $fs.Length) { continue }
            $fs.Seek($cand + [int64]0x10000, [System.IO.SeekOrigin]::Begin) | Out-Null
            $sigBytes = $br.ReadBytes(20)
            $sigStr = [System.Text.Encoding]::ASCII.GetString($sigBytes)
            if ($sigStr -eq $magicTarget) {
                $partOff = $cand
                $rootSec = $br.ReadUInt32()
                $rootSz  = $br.ReadUInt32()
                break
            }
        }
        if ($partOff -lt 0) {
            throw "File does not appear to be a valid Xbox 360 ISO (MICROSOFT*XBOX*MEDIA signature not found)."
        }

        $entries = New-Object System.Collections.Generic.List[object]
        $dirQueue = New-Object System.Collections.Generic.Stack[object]
        $dirQueue.Push(@{ Sec = $rootSec; Sz = $rootSz; Prefix = "" })

        while ($dirQueue.Count -gt 0) {
            $d = $dirQueue.Pop()
            if ($d.Sec -eq 0 -or $d.Sz -eq 0) { continue }
            $fs.Seek($partOff + ([int64]$d.Sec * [int64]2048), [System.IO.SeekOrigin]::Begin) | Out-Null
            $buf = $br.ReadBytes([int]$d.Sz)

            $nodeStack = New-Object System.Collections.Generic.Stack[int]
            $nodeStack.Push(0)
            while ($nodeStack.Count -gt 0) {
                $off = $nodeStack.Pop()
                if ($off + 14 -gt $buf.Length) { continue }
                $left  = [BitConverter]::ToUInt16($buf, $off)
                $right = [BitConverter]::ToUInt16($buf, $off + 2)
                $fsec  = [BitConverter]::ToUInt32($buf, $off + 4)
                $fsz   = [BitConverter]::ToUInt32($buf, $off + 8)
                $attr  = $buf[$off + 12]
                $nlen  = $buf[$off + 13]
                if ($left  -ne 0) { $nodeStack.Push([int]$left * 4) }
                if ($right -ne 0) { $nodeStack.Push([int]$right * 4) }
                $name = [System.Text.Encoding]::GetEncoding(28591).GetString($buf, $off + 14, $nlen)
                $rel  = if ($d.Prefix) { "$($d.Prefix)/$name" } else { $name }
                if ($rel -like '$SystemUpdate*') { continue }
                if (($attr -band 0x10) -ne 0) {
                    $dirQueue.Push(@{ Sec = $fsec; Sz = $fsz; Prefix = $rel })
                } else {
                    $entries.Add([PSCustomObject]@{ Rel = $rel; Sec = $fsec; Size = [int64]$fsz })
                }
            }
        }

        $totalBytes = ($entries | Measure-Object -Property Size -Sum).Sum
        Write-Host ("[ISO] Found {0} game files ({1:N2} GB) - extracting..." -f $entries.Count, ($totalBytes / 1GB)) -ForegroundColor Cyan

        $bufSize = 4 * 1024 * 1024
        $copyBuf = New-Object byte[] $bufSize
        $done = 0
        foreach ($e in ($entries | Sort-Object Sec)) {
            $done++
            $outPath = Join-Path $DestDir ($e.Rel -replace '/', '\')
            New-Item -ItemType Directory -Force -Path (Split-Path $outPath -Parent) | Out-Null
            $fs.Seek($partOff + ([int64]$e.Sec * [int64]2048), [System.IO.SeekOrigin]::Begin) | Out-Null
            $outFs = [System.IO.File]::Create($outPath)
            try {
                [int64]$rem = $e.Size
                while ($rem -gt 0) {
                    $toRead = [int][Math]::Min($rem, [int64]$bufSize)
                    $n = $fs.Read($copyBuf, 0, $toRead)
                    if ($n -le 0) { throw "Unexpected EOF while extracting $($e.Rel)" }
                    $outFs.Write($copyBuf, 0, $n)
                    $rem -= $n
                }
            } finally {
                $outFs.Dispose()
            }
            if ($e.Size -ge 100MB -or $done -eq $entries.Count) {
                Write-Host ("  [{0,2}/{1}] {2} ({3:N0} MB)" -f $done, $entries.Count, $e.Rel, ($e.Size / 1MB)) -ForegroundColor DarkGray
            }
        }
    } finally {
        $fs.Dispose()
    }

    Set-Content -Path $marker -Value $sigText -Encoding UTF8
    Write-Host "[OK] ISO extraction complete!" -ForegroundColor Green
    return $DestDir
}

function Find-GameSource {
    param([string]$ExplicitPath)

    if ($ExplicitPath) {
        $p = (Resolve-Path $ExplicitPath).Path
        if (Test-Path $p -PathType Leaf) {
            if ($p -like "*.iso") { return @{ Type = "iso"; Path = $p } }
            throw "Specified file is not an .iso image: $p"
        }
        if (Test-Path (Join-Path $p "Data360.forge")) { return @{ Type = "dir"; Path = $p } }
        $subForge = Get-ChildItem -Path $p -Filter "Data360.forge" -Recurse -Depth 2 -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($subForge) { return @{ Type = "dir"; Path = $subForge.DirectoryName } }
        $subIso = Get-ChildItem -Path $p -Filter "*.iso" -Depth 1 -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($subIso) { return @{ Type = "iso"; Path = $subIso.FullName } }
        throw "Could not find Data360.forge or an Xbox 360 .iso inside: $p"
    }

    if (Test-Path (Join-Path $GameDir "Data360.forge")) { return @{ Type = "dir"; Path = $GameDir } }
    $subForge = Get-ChildItem -Path $GameDir -Filter "Data360.forge" -Recurse -Depth 2 -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($subForge) { return @{ Type = "dir"; Path = $subForge.DirectoryName } }
    $iso = Get-ChildItem -Path $GameDir -Filter "*.iso" -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($iso) { return @{ Type = "iso"; Path = $iso.FullName } }

    Write-Host "No Xbox 360 dump found in '$GameDir'." -ForegroundColor Yellow
    Write-Host "You can either:"
    Write-Host "  - Drag and drop your .iso file (or extracted folder containing Data360.forge) here and press Enter"
    Write-Host "  - Or simply press Enter to open the Windows file picker"
    $typed = (Read-Host "Path to Xbox 360 .iso or game folder").Trim().Trim('"')
    if ($typed) { return (Find-GameSource -ExplicitPath $typed) }

    Add-Type -AssemblyName System.Windows.Forms
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    $dlg.Title = "Select your Assassin's Creed Xbox 360 .iso (or Data360.forge inside your extracted folder)"
    $dlg.Filter = "Xbox 360 Game (*.iso;Data360.forge)|*.iso;Data360.forge|All files (*.*)|*.*"
    if ($dlg.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) {
        throw "Cancelled by user."
    }
    if ($dlg.FileName -like "*.iso") {
        return @{ Type = "iso"; Path = $dlg.FileName }
    }
    return @{ Type = "dir"; Path = (Split-Path $dlg.FileName -Parent) }
}

$ExpectedXexTitleId = [uint32]0x555307D4
$ExpectedXexMediaId = [uint32]0x15C1FA47
$ExpectedXexEntry   = [Convert]::ToUInt32("828E4700", 16)
$ExpectedXexSha256  = "6C1D69D58E5FC0FEEF6D5E48E45EA8B6B529B75E1ECE996359B7A47616316FC3"

function Read-BEUInt32([byte[]]$Buf, [int]$Offset) {
    return (([uint32]$Buf[$Offset] -shl 24) -bor ([uint32]$Buf[$Offset + 1] -shl 16) -bor ([uint32]$Buf[$Offset + 2] -shl 8) -bor [uint32]$Buf[$Offset + 3])
}

function Get-Xex2Info {
    param([string]$XexPath)
    $raw = [System.IO.File]::ReadAllBytes($XexPath)
    if ($raw.Length -lt 24) { return @{ TitleId = $null; MediaId = $null; Entry = $null } }
    $magic = [System.Text.Encoding]::ASCII.GetString($raw, 0, 4)
    if ($magic -ne "XEX2") { return @{ TitleId = $null; MediaId = $null; Entry = $null } }
    $optCnt = [int](Read-BEUInt32 $raw 20)
    $titleId = $null
    $mediaId = $null
    $entry   = $null
    for ($i = 0; $i -lt $optCnt; $i++) {
        $off = 24 + ($i * 8)
        if ($off + 8 -gt $raw.Length) { break }
        $key = Read-BEUInt32 $raw $off
        $val = Read-BEUInt32 $raw ($off + 4)
        if ($key -eq [uint32]0x00010100) {
            $entry = $val
        } elseif ($key -eq [uint32]0x00040006 -and ([int64]$val + 16) -le $raw.Length) {
            $mediaId = Read-BEUInt32 $raw ([int]$val)
            $titleId = Read-BEUInt32 $raw ([int]$val + 12)
        }
    }
    return @{ TitleId = $titleId; MediaId = $mediaId; Entry = $entry }
}

function Verify-ExtractedGame {
    param([string]$Dir, [string]$ChosenLang)

    $required = @(
        "Data360.forge",
        "Data360_Damascus.forge",
        "Data360_Jerusalem.forge",
        "Data360_Acre.forge",
        "Data360_Masyaf.forge",
        "Data360_Kingdom.forge",
        "Data360_StreamedSounds.forge",
        "Videos\DemoIntro.bik",
        "default.xex"
    )
    foreach ($r in $required) {
        if (-not (Test-Path (Join-Path $Dir $r))) {
            throw "Missing Xbox 360 game file: $r in $Dir. Make sure your Assassin's Creed Xbox 360 dump (USA/Europe Rev 1, Title ID 555307D4) is complete."
        }
    }

    $xexPath = Join-Path $Dir "default.xex"
    $info    = Get-Xex2Info -XexPath $xexPath
    $xexSha  = (Get-FileHash -Path $xexPath -Algorithm SHA256).Hash.ToUpper()
    $tidStr  = if ($null -ne $info.TitleId) { $info.TitleId.ToString("X8") } else { "UNKNOWN" }
    $midStr  = if ($null -ne $info.MediaId) { $info.MediaId.ToString("X8") } else { "UNKNOWN" }
    $entStr  = if ($null -ne $info.Entry)   { "0x" + $info.Entry.ToString("X8") } else { "UNKNOWN" }
    if ($xexSha -ne $ExpectedXexSha256 -or $info.Entry -ne $ExpectedXexEntry -or $info.TitleId -ne $ExpectedXexTitleId) {
        throw @"
Unsupported default.xex revision/region (would blackscreen on PS4)!
  Detected : Title ID=$tidStr  Media ID=$midStr  Entry=$entStr  SHA-256=$xexSha
  Expected : Title ID=$($ExpectedXexTitleId.ToString("X8"))  Media ID=$($ExpectedXexMediaId.ToString("X8"))  Entry=0x$($ExpectedXexEntry.ToString("X8"))  SHA-256=$ExpectedXexSha256
  Required : Assassin's Creed (USA, Europe) (En,Fr,De,Es,It) (Rev 1).
"@
    }
    Write-Host ("[OK] Verified default.xex: Title ID={0}, Media ID={1}, Entry={2} (Rev 1)" -f $tidStr, $midStr, $entStr) -ForegroundColor Green

    $langs = @()
    foreach ($pair in @(
        @("EN", "Data360_StreamedSoundsEng.forge"),
        @("FR", "Data360_StreamedSoundsFre.forge"),
        @("DE", "Data360_StreamedSoundsGer.forge"),
        @("IT", "Data360_StreamedSoundsIta.forge"),
        @("ES", "Data360_StreamedSoundsSpa.forge")
    )) {
        if (Test-Path (Join-Path $Dir $pair[1])) { $langs += $pair[0] }
    }
    Write-Host ("[OK] Valid Xbox 360 dump! Detected voice packs: {0}" -f ($langs -join ", ")) -ForegroundColor Green
    if ($ChosenLang -eq "fr" -and ($langs -notcontains "FR")) {
        Write-Host "[WARNING] This dump does not include Data360_StreamedSoundsFre.forge (EN-only disc). French subtitles will still work, with English voices." -ForegroundColor Yellow
    }
}

function Escape-XmlAttr([string]$s) {
    return [System.Security.SecurityElement]::Escape($s)
}

function Render-DirTree {
    param([hashtable]$Tree, [int]$Indent)
    $lines = New-Object System.Collections.Generic.List[string]
    $pad = "`t" * $Indent
    foreach ($k in ($Tree.Keys | Sort-Object)) {
        $child = $Tree[$k]
        $ek = Escape-XmlAttr $k
        if ($child.Count -gt 0) {
            $lines.Add("$pad<dir targ_name=`"$ek`">")
            foreach ($cl in (Render-DirTree -Tree $child -Indent ($Indent + 1))) { $lines.Add($cl) }
            $lines.Add("$pad</dir>")
        } else {
            $lines.Add("$pad<dir targ_name=`"$ek`" />")
        }
    }
    return $lines
}

function Write-Gp4 {
    param(
        [string]$Gp4Path,
        [string]$ContentId,
        [array]$Files
    )
    $ts = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
    $sorted = $Files | Sort-Object Targ

    $tree = @{}
    foreach ($f in $sorted) {
        $parts = $f.Targ.Split('/')
        $cur = $tree
        for ($i = 0; $i -lt $parts.Length - 1; $i++) {
            $seg = $parts[$i]
            if (-not $cur.ContainsKey($seg)) { $cur[$seg] = @{} }
            $cur = $cur[$seg]
        }
    }

    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add('<?xml version="1.0"?>')
    $lines.Add('<psproject xmlns:xsd="http://www.w3.org/2001/XMLSchema" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" fmt="gp4" version="1000">')
    $lines.Add("`t<volume>")
    $lines.Add("`t`t<volume_type>pkg_ps4_app</volume_type>")
    $lines.Add("`t`t<volume_id>PS4VOLUME</volume_id>")
    $lines.Add("`t`t<volume_ts>$ts</volume_ts>")
    $lines.Add("`t`t<package content_id=`"$(Escape-XmlAttr $ContentId)`" passcode=`"00000000000000000000000000000000`"")
    $lines.Add("`t`t`tstorage_type=`"digital50`" app_type=`"full`" />")
    $lines.Add("`t`t<chunk_info chunk_count=`"1`" scenario_count=`"1`">")
    $lines.Add("`t`t`t<chunks>")
    $lines.Add("`t`t`t`t<chunk id=`"0`" layer_no=`"0`" label=`"Chunk #0`" />")
    $lines.Add("`t`t`t</chunks>")
    $lines.Add("`t`t`t<scenarios default_id=`"0`">")
    $lines.Add("`t`t`t`t<scenario id=`"0`" type=`"sp`" initial_chunk_count=`"1`" label=`"Scenario #0`">0</scenario>")
    $lines.Add("`t`t`t</scenarios>")
    $lines.Add("`t`t</chunk_info>")
    $lines.Add("`t</volume>")
    $lines.Add("`t<files img_no=`"0`">")
    foreach ($f in $sorted) {
        $lines.Add("`t`t<file targ_path=`"$(Escape-XmlAttr $f.Targ)`" orig_path=`"$(Escape-XmlAttr $f.Orig)`" />")
    }
    $lines.Add("`t</files>")
    $lines.Add("`t<rootdir>")
    foreach ($dl in (Render-DirTree -Tree $tree -Indent 2)) { $lines.Add($dl) }
    $lines.Add("`t</rootdir>")
    $lines.Add("</psproject>")

    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($Gp4Path, ($lines -join "`n") + "`n", $utf8NoBom)
}

function Build-EditionPkg {
    param(
        [string]$Variant,
        [string]$ExtractedGameDir,
        [string]$PkgToolExe,
        [string]$ChosenLang,
        [bool]$IsSmoke
    )

    if ($Variant -eq "vanilla") {
        $cfg = @{
            TitleId    = "ACRE00001"
            ContentId  = "IV0000-ACRE00001_00-AC1RECOMPPS40000"
            Title      = "Assassin's Creed"
            RuntimeZip = "ac1-ps4-vanilla-runtime-$ReleaseTag.zip"
            RuntimeSub = "vanilla"
            Icon       = (Join-Path $AssetsDir "icon0_vanilla.png")
            Toml       = (Join-Path $ConfigDir "ac1_vanilla.toml")
            OutPkg     = "AC1-PS4-VANILLA-60FPS-COMPLETE.pkg"
            NeedHdTex  = $false
        }
    } else {
        $cfg = @{
            TitleId    = "ACRE00002"
            ContentId  = "IV0000-ACRE00002_00-AC1REMASTERED000"
            Title      = "Assassin's Creed Remastered"
            RuntimeZip = "ac1-ps4-remastered-runtime-$ReleaseTag.zip"
            RuntimeSub = "remastered"
            Icon       = (Join-Path $AssetsDir "icon0_remastered.png")
            Toml       = (Join-Path $ConfigDir "ac1_remastered.toml")
            OutPkg     = "AC1-PS4-HD-REMASTERED-COMPLETE.pkg"
            NeedHdTex  = $true
        }
    }

    Write-Host ""
    Write-Host "------------------------------------------------------------------" -ForegroundColor Cyan
    Write-Host "  Building: $($cfg.Title) ($($cfg.TitleId))" -ForegroundColor White
    Write-Host "------------------------------------------------------------------" -ForegroundColor Cyan

    $rtDir = Ensure-ReleaseAsset -AssetName $cfg.RuntimeZip -ExtractSubdir $cfg.RuntimeSub
    $hdDir = $null
    if ($cfg.NeedHdTex -and (-not $IsSmoke)) {
        $hdDir = Ensure-ReleaseAsset -AssetName "ac1-ps4-hd-textures-pack-$ReleaseTag.zip" -ExtractSubdir "hd_world"
    }

    $stage = Join-Path $WorkDir ("stage_" + $Variant)
    if (Test-Path $stage) { Remove-Item -Recurse -Force $stage }
    New-Item -ItemType Directory -Force -Path (Join-Path $stage "sce_sys") | Out-Null

    $sfo = Join-Path $stage "sce_sys\param.sfo"
    $env:PKG_USE_FILESTREAM = "1"
    & $PkgToolExe sfo_new $sfo | Out-Null
    $sfoEntries = @(
        @("APP_TYPE",           "Integer", "4",   "1"),
        @("APP_VER",            "Utf8",    "8",   "01.00"),
        @("ATTRIBUTE",          "Integer", "4",   "0"),
        @("CATEGORY",           "Utf8",    "4",   "gd"),
        @("CONTENT_ID",         "Utf8",    "48",  $cfg.ContentId),
        @("DOWNLOAD_DATA_SIZE", "Integer", "4",   "0"),
        @("SYSTEM_VER",         "Integer", "4",   "0"),
        @("TITLE",              "Utf8",    "128", $cfg.Title),
        @("TITLE_ID",           "Utf8",    "12",  $cfg.TitleId),
        @("VERSION",            "Utf8",    "8",   "01.00")
    )
    foreach ($e in $sfoEntries) {
        & $PkgToolExe sfo_setentry $sfo $e[0] --type $e[1] --maxsize $e[2] --value $e[3] | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "sfo_setentry failed on $($e[0])" }
    }

    $langNum = if ($ChosenLang -eq "fr") { "4" } else { "1" }
    $tomlText = (Get-Content -Raw -Path $cfg.Toml) -replace "`r`n", "`n"
    $tomlText = [regex]::Replace($tomlText, '(?m)^user_language\s*=\s*\d+', "user_language = $langNum")
    $tomlOut  = Join-Path $stage "ac1.toml"
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($tomlOut, $tomlText, $utf8NoBom)

    $files = New-Object System.Collections.Generic.List[object]
    $files.Add([PSCustomObject]@{ Targ = "eboot.bin";                 Orig = (Join-Path $rtDir "eboot.bin") })
    $files.Add([PSCustomObject]@{ Targ = "sce_sys/param.sfo";         Orig = $sfo })
    $files.Add([PSCustomObject]@{ Targ = "sce_sys/about/right.sprx";  Orig = (Join-Path $rtDir "sce_sys\about\right.sprx") })
    $files.Add([PSCustomObject]@{ Targ = "sce_sys/icon0.png";         Orig = $cfg.Icon })
    $files.Add([PSCustomObject]@{ Targ = "ac1.toml";                  Orig = $tomlOut })
    $files.Add([PSCustomObject]@{ Targ = "pipeline_list.bin";         Orig = (Join-Path $rtDir "cache\pipeline_list.bin") })
    $files.Add([PSCustomObject]@{ Targ = "cache/renut_pipelines.bin"; Orig = (Join-Path $rtDir "cache\renut_pipelines.bin") })

    foreach ($f in (Get-ChildItem -Path (Join-Path $rtDir "sce_module") -File | Sort-Object Name)) {
        $files.Add([PSCustomObject]@{ Targ = "sce_module/$($f.Name)"; Orig = $f.FullName })
    }
    foreach ($f in (Get-ChildItem -Path (Join-Path $rtDir "mods\subtitles") -File | Sort-Object Name)) {
        $files.Add([PSCustomObject]@{ Targ = "mods/subtitles/$($f.Name)"; Orig = $f.FullName })
    }
    foreach ($f in (Get-ChildItem -Path (Join-Path $rtDir "mods\textures\ui_ps4") -Filter "*.dds" -File | Sort-Object Name)) {
        $files.Add([PSCustomObject]@{ Targ = "mods/textures/ui_ps4/$($f.Name)"; Orig = $f.FullName })
    }

    if ($hdDir) {
        $hdFiles = Get-ChildItem -Path $hdDir -Filter "*.dds" -Recurse -File | Sort-Object Name
        foreach ($f in $hdFiles) {
            $files.Add([PSCustomObject]@{ Targ = "mods/textures/hd_world/$($f.Name)"; Orig = $f.FullName })
        }
    }

    if ($IsSmoke) {
        $files.Add([PSCustomObject]@{ Targ = "game/Videos/FR/Warning_Disclaimer.bik"; Orig = (Join-Path $ExtractedGameDir "Videos\FR\Warning_Disclaimer.bik") })
    } else {
        $baseLen = $ExtractedGameDir.TrimEnd('\', '/').Length + 1
        foreach ($f in (Get-ChildItem -Path $ExtractedGameDir -Recurse -File | Sort-Object FullName)) {
            if ($f.Name -eq ".iso_extracted") { continue }
            $rel = $f.FullName.Substring($baseLen) -replace '\\', '/'
            if ($rel -like '$SystemUpdate*') { continue }
            $files.Add([PSCustomObject]@{ Targ = "game/$rel"; Orig = $f.FullName })
        }
    }

    $gp4Path = Join-Path $stage "pkg.gp4"
    Write-Gp4 -Gp4Path $gp4Path -ContentId $cfg.ContentId -Files $files.ToArray()
    Write-Host ("[PKG] Packaging {0} files via PkgTool.Core (takes ~10-20 min on SSD)..." -f $files.Count) -ForegroundColor Yellow

    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    & $PkgToolExe pkg_build $gp4Path $stage
    if ($LASTEXITCODE -ne 0) { throw "PkgTool.Core pkg_build failed (exit code $LASTEXITCODE)." }

    $builtPkg = Join-Path $stage ($cfg.ContentId + ".pkg")
    if (-not (Test-Path $builtPkg)) { throw "Expected PKG not found: $builtPkg" }

    Write-Host "[VAL] Verifying PS4 package integrity (pkg_validate --verbose)..." -ForegroundColor Yellow
    $valOut = & $PkgToolExe pkg_validate --verbose $builtPkg 2>&1 | Out-String
    $okCnt   = ([regex]::Matches($valOut, '\[OK\]')).Count
    $failCnt = ([regex]::Matches($valOut, '\[FAIL\]|\[ERROR\]')).Count
    if ($failCnt -gt 0 -or $okCnt -lt 28) {
        Write-Host $valOut -ForegroundColor Red
        throw "PKG validation failed (OK=$okCnt, FAIL=$failCnt)."
    }

    $destName = if ($IsSmoke) { "SMOKE-$($cfg.OutPkg)" } else { $cfg.OutPkg }
    $finalPkg = Join-Path $OutputDir $destName
    if (Test-Path $finalPkg) { Remove-Item -Force $finalPkg }
    Move-Item -Path $builtPkg -Destination $finalPkg
    Remove-Item -Recurse -Force $stage -ErrorAction SilentlyContinue

    $sw.Stop()
    $sz  = (Get-Item $finalPkg).Length
    $sha = (Get-FileHash -Path $finalPkg -Algorithm SHA256).Hash
    Write-Host ""
    Write-Host ("[SUCCESS] {0} is ready!" -f $destName) -ForegroundColor Green
    Write-Host ("  File    : {0}" -f $finalPkg)
    Write-Host ("  Size    : {0:N2} GB ({1:N0} bytes)" -f ($sz / 1GB), $sz)
    Write-Host ("  Check   : {0}/{0} [OK] | Time: {1:N1} s" -f $okCnt, $sw.Elapsed.TotalSeconds)
    Write-Host ("  SHA-256 : {0}" -f $sha)
}

# ==============================================================================
# Main flow
# ==============================================================================
Write-Banner

if (-not $Edition) {
    Write-Host "Which edition do you want to build?" -ForegroundColor White
    Write-Host "  [1] Assassin's Creed - Vanilla 60 FPS (ACRE00001, ~6.65 GB)"
    Write-Host "  [2] Assassin's Creed Remastered - HD 60 FPS (ACRE00002, ~7.89 GB)"
    Write-Host "  [3] Both editions (2 separate icons on PS4)"
    $ch = (Read-Host "Your choice [1/2/3, default 3]").Trim()
    $Edition = switch ($ch) {
        "1" { "vanilla" }
        "2" { "remastered" }
        default { "both" }
    }
}

if (-not $Lang) {
    Write-Host ""
    Write-Host "Default launch language:" -ForegroundColor White
    Write-Host "  [1] English (EN voices + menus + subtitles)"
    Write-Host "  [2] French  (FR voices + menus + subtitles)"
    $lch = (Read-Host "Your choice [1/2, default 1]").Trim()
    $Lang = if ($lch -eq "2") { "fr" } else { "en" }
}

$src = Find-GameSource -ExplicitPath $GamePath
$extractedDir = if ($src.Type -eq "iso") {
    Extract-Xbox360Iso -IsoPath $src.Path -DestDir (Join-Path $WorkDir "extracted_game")
} else {
    $src.Path
}
Verify-ExtractedGame -Dir $extractedDir -ChosenLang $Lang

$pkgToolDir = Ensure-ReleaseAsset -AssetName "pkgtool-win-x64-$ReleaseTag.zip" -ExtractSubdir "pkgtool-win"
$pkgToolExe = Join-Path $pkgToolDir "PkgTool.Core.exe"
if (-not (Test-Path $pkgToolExe)) { throw "PkgTool.Core.exe not found in $pkgToolDir" }

$targets = switch ($Edition) {
    "vanilla"    { @("vanilla") }
    "remastered" { @("remastered") }
    "both"       { @("vanilla", "remastered") }
}

foreach ($t in $targets) {
    Build-EditionPkg -Variant $t -ExtractedGameDir $extractedDir -PkgToolExe $pkgToolExe -ChosenLang $Lang -IsSmoke ([bool]$SmokeTest)
}

Write-Host ""
Write-Host "Done! Copy your .pkg file(s) from '$OutputDir' to an exFAT USB drive" -ForegroundColor Green
Write-Host "and install them via GoldHEN -> Package Installer on your PS4." -ForegroundColor Green

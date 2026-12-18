<#
.SYNOPSIS
    Backs up Claude Code and Claude Desktop data (sessions, memory, settings) on Windows.

.DESCRIPTION
    Copies every Claude data folder that exists for the current Windows user into one
    self-contained backup folder, together with restore-claude.ps1 and a manifest.json.
    Paths are stored relative to the user's folders (%USERPROFILE%, %APPDATA%, ...),
    so the backup can be restored on any other Windows machine.

    Nothing is deleted or changed on this machine. Running it again only copies what changed.

.PARAMETER Destination
    Folder to write the backup into. Default: .\ClaudeBackup in the current folder.

.PARAMETER IncludeCaches
    Also copy caches and downloads Claude rebuilds by itself (can add 1-2 GB).

.EXAMPLE
    .\backup-claude.ps1
.EXAMPLE
    .\backup-claude.ps1 -Destination D:\Backups\ClaudeBackup
#>
[CmdletBinding()]
param(
    [string]$Destination = (Join-Path (Get-Location).Path 'ClaudeBackup'),
    [switch]$IncludeCaches
)

$ErrorActionPreference = 'Stop'
$ToolVersion = '1.0.0'

# ---------- helpers ----------
function Write-Log([string]$Message) {
    Write-Host $Message
    Add-Content -Path $script:LogFile -Value $Message -Encoding Unicode
}

# Turn an absolute path into a portable template such as {LOCALAPPDATA}\Claude-Data
function ConvertTo-PathTemplate([string]$Path) {
    $roots = [ordered]@{
        '{LOCALAPPDATA}' = $env:LOCALAPPDATA
        '{APPDATA}'      = $env:APPDATA
        '{USERPROFILE}'  = $env:USERPROFILE
        '{PROGRAMDATA}'  = $env:ProgramData
        '{PROGRAMFILES}' = $env:ProgramFiles
    }
    foreach ($token in $roots.Keys) {
        $root = $roots[$token].TrimEnd('\')
        if ($Path -eq $root) { return $token }
        if ($Path.StartsWith("$root\", [StringComparison]::OrdinalIgnoreCase)) {
            return $token + $Path.Substring($root.Length)
        }
    }
    return $Path   # outside all known roots: keep as is
}

function Test-IsInside([string]$Child, [string]$Parent) {
    $c = [IO.Path]::GetFullPath($Child).TrimEnd('\') + '\'
    $p = [IO.Path]::GetFullPath($Parent).TrimEnd('\') + '\'
    return $c.StartsWith($p, [StringComparison]::OrdinalIgnoreCase)
}

# ---------- what to back up ----------
$cacheDirs = @('vm_bundles', 'Cache', 'Code Cache', 'GPUCache', 'GPUPersistentCache', 'DawnGraphiteCache',
               'DawnWebGPUCache', 'GrShaderCache', 'ShaderCache', 'Crashpad', 'TempState')
# Cookies are locked while Claude runs and are encrypted to this machine: useless elsewhere.
$alwaysSkipFiles = @('Cookies', 'Cookies-journal', 'lockfile')

$configDir = if ($env:CLAUDE_CONFIG_DIR) { $env:CLAUDE_CONFIG_DIR } else { Join-Path $env:USERPROFILE '.claude' }

$items = [System.Collections.Generic.List[object]]::new()
function Add-Item($Key, $Path, $Kind, $Description, [switch]$Managed) {
    if (Test-Path -LiteralPath $Path) {
        $items.Add([pscustomobject]@{ Key = $Key; Path = $Path; Kind = $Kind; Description = $Description; Managed = [bool]$Managed })
    }
}

Add-Item 'claude-code-config'   $configDir 'dir' 'Claude Code: session transcripts, memory, plans, settings, plugins, skills'
Add-Item 'claude-code-json'     (Join-Path $env:USERPROFILE '.claude.json') 'file' 'Claude Code: main config file'
Add-Item 'claude-code-json-bak' (Join-Path $env:USERPROFILE '.claude.json.backup') 'file' 'Claude Code: config backup'
Add-Item 'desktop-roaming'      (Join-Path $env:APPDATA 'Claude') 'dir' 'Claude Desktop (installer version): settings'
Add-Item 'desktop-data'         (Join-Path $env:LOCALAPPDATA 'Claude-Data') 'dir' 'Claude Desktop (Store/MSIX version): sessions list, settings, workspaces'
$pkgRoot = Join-Path $env:LOCALAPPDATA 'Packages'
if (Test-Path $pkgRoot) {
    Get-ChildItem $pkgRoot -Directory -Filter 'Claude_*' | ForEach-Object {
        Add-Item "store-package-$($_.Name)" $_.FullName 'dir' 'Claude Desktop (Store/MSIX version): package data'
    }
}
Add-Item 'managed-programfiles' (Join-Path $env:ProgramFiles 'ClaudeCode') 'dir' 'Admin-managed Claude Code settings' -Managed
Add-Item 'managed-programdata'  (Join-Path $env:ProgramData 'ClaudeCode') 'dir' 'Admin-managed Claude Code settings' -Managed

if ($items.Count -eq 0) { throw 'No Claude data found for this Windows user.' }

# ---------- safety checks ----------
$Destination = [IO.Path]::GetFullPath($Destination)
foreach ($it in $items | Where-Object Kind -eq 'dir') {
    if ((Test-IsInside $Destination $it.Path) -or (Test-IsInside $it.Path $Destination)) {
        throw "Destination '$Destination' overlaps with '$($it.Path)'. Choose a folder outside your Claude data, e.g. -Destination D:\ClaudeBackup"
    }
}
New-Item -ItemType Directory -Force -Path (Join-Path $Destination 'data') | Out-Null
$script:LogFile = Join-Path $Destination ("backup-log_{0}.txt" -f (Get-Date -Format 'yyyy-MM-dd_HH-mm-ss'))

Write-Log "Claude backup $ToolVersion -> $Destination"
if (Get-Process -Name 'claude' -ErrorAction SilentlyContinue) {
    Write-Log 'NOTE: Claude is running. The copy works, but the newest messages of open sessions may be missing.'
    Write-Log '      For a final backup, quit Claude completely (also from the tray) and run this again.'
}

# ---------- copy ----------
$failed = @()
$manifestItems = @()
$i = 0
foreach ($it in $items) {
    $i++
    $safeName = ('{0:D2}-{1}' -f $i, $it.Key) -replace '[^\w\.-]', '_'
    $target = Join-Path (Join-Path $Destination 'data') $safeName
    Write-Log ''
    Write-Log "[$i/$($items.Count)] $($it.Description)"
    Write-Log "    $($it.Path)"

    if ($it.Kind -eq 'file') {
        New-Item -ItemType Directory -Force -Path $target | Out-Null
        try { Copy-Item -LiteralPath $it.Path -Destination $target -Force; Write-Log '    ok' }
        catch { $failed += $it.Path; Write-Log "    FAILED: $($_.Exception.Message)" }
    }
    else {
        $rc = @($it.Path, $target, '/E', '/COPY:DAT', '/DCOPY:DAT', '/R:1', '/W:1', '/XJ', '/NP', '/NFL', '/NDL',
                "/UNILOG+:$script:LogFile", '/XF') + $alwaysSkipFiles
        if (-not $IncludeCaches) { $rc += '/XD'; $rc += $cacheDirs }
        robocopy @rc | Out-Null
        if ($LASTEXITCODE -ge 8) { $failed += $it.Path; Write-Log "    FAILED (robocopy exit $LASTEXITCODE) - details in the log" }
        else { Write-Log '    ok' }
    }

    $manifestItems += [ordered]@{
        key         = $it.Key
        kind        = $it.Kind
        description = $it.Description
        managed     = $it.Managed
        backupPath  = "data\$safeName"
        restoreTo   = ConvertTo-PathTemplate $it.Path
    }
}

# ---------- manifest + restore script ----------
$manifest = [ordered]@{
    tool          = 'claude-backup'
    version       = $ToolVersion
    created       = (Get-Date).ToString('s')
    sourceUser    = $env:USERNAME
    sourceProfile = $env:USERPROFILE
    items         = $manifestItems
}
$manifest | ConvertTo-Json -Depth 5 | Set-Content (Join-Path $Destination 'manifest.json') -Encoding UTF8

foreach ($f in 'restore-claude.ps1', 'backup-claude.ps1') {
    $src = Join-Path $PSScriptRoot $f
    if (Test-Path $src) { Copy-Item $src $Destination -Force }
}

$sizeMB = (Get-ChildItem (Join-Path $Destination 'data') -Recurse -Force -File | Measure-Object Length -Sum).Sum / 1MB
Write-Log ''
if ($failed.Count) {
    Write-Log ("Finished WITH ERRORS ({0:N0} MB). Not copied:" -f $sizeMB)
    $failed | ForEach-Object { Write-Log "    $_" }
    Write-Log 'Quit Claude completely and run the backup again.'
    exit 1
}
Write-Log ("Backup complete: {0:N0} MB in $Destination" -f $sizeMB)
Write-Log 'To restore on another PC: copy this whole folder there and run restore-claude.ps1 from it.'

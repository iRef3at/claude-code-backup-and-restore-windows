<#
.SYNOPSIS
    Restores a backup made by backup-claude.ps1 on this (new) Windows machine.

.DESCRIPTION
    Reads manifest.json from the backup folder and copies each item back to the matching
    folder of the CURRENT Windows user (%USERPROFILE%, %APPDATA%, %LOCALAPPDATA%, ...).
    Files that already exist are overwritten by the backup; nothing else is deleted.

    Before running: install Claude, do not sign in, and quit it completely (also from the tray).

.PARAMETER Source
    The backup folder (the one containing manifest.json). Default: the folder this script is in.

.PARAMETER IncludeManaged
    Also restore admin-managed settings (Program Files / ProgramData). Needs an admin PowerShell.

.PARAMETER WhatIf
    Show what would be copied, without changing anything.

.EXAMPLE
    .\restore-claude.ps1
.EXAMPLE
    .\restore-claude.ps1 -WhatIf
#>
[CmdletBinding()]
param(
    [string]$Source,
    [switch]$IncludeManaged,
    [switch]$WhatIf
)

$ErrorActionPreference = 'Stop'
if (-not $Source) { $Source = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path } }

$manifestPath = Join-Path $Source 'manifest.json'
if (-not (Test-Path $manifestPath)) {
    $nested = Join-Path (Join-Path $Source 'ClaudeBackup') 'manifest.json'
    if (Test-Path $nested) { $Source = Join-Path $Source 'ClaudeBackup'; $manifestPath = $nested }
    else { throw "No manifest.json in '$Source'. Pass the backup folder with -Source." }
}
$manifest = Get-Content $manifestPath -Raw | ConvertFrom-Json

if (-not $WhatIf -and (Get-Process -Name 'claude' -ErrorAction SilentlyContinue)) {
    throw 'Claude is running. Quit it completely (also from the system tray) and run this again.'
}

Write-Host "Restoring Claude backup from $($manifest.created)"
if ($WhatIf) { Write-Host '(WhatIf: nothing will be changed)' }

if ($manifest.sourceUser -and $manifest.sourceUser -ne $env:USERNAME) {
    Write-Warning ("The backup was made by user '{0}', you are '{1}'." -f $manifest.sourceUser, $env:USERNAME)
    Write-Warning ("Everything is restored, but sessions whose project folder was inside '{0}' will not" -f $manifest.sourceProfile)
    Write-Warning 'show up for the new folder path. Projects on other drives (e.g. D:\work) are not affected.'
}

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)

$tokens = @{
    '{LOCALAPPDATA}' = $env:LOCALAPPDATA
    '{APPDATA}'      = $env:APPDATA
    '{USERPROFILE}'  = $env:USERPROFILE
    '{PROGRAMDATA}'  = $env:ProgramData
    '{PROGRAMFILES}' = $env:ProgramFiles
}

$failed = @()
foreach ($it in $manifest.items) {
    $target = $it.restoreTo
    foreach ($t in $tokens.Keys) {
        if ($target.StartsWith($t)) { $target = $tokens[$t] + $target.Substring($t.Length) }
    }
    # Claude Code honours CLAUDE_CONFIG_DIR; restore its config there if it is set on this machine
    if ($it.key -eq 'claude-code-config' -and $env:CLAUDE_CONFIG_DIR) { $target = $env:CLAUDE_CONFIG_DIR }

    $from = Join-Path $Source $it.backupPath
    Write-Host ''
    Write-Host "- $($it.description)"
    Write-Host "  -> $target"

    if ($it.managed -and -not $IncludeManaged) { Write-Host '  skipped (admin-managed; use -IncludeManaged)'; continue }
    if ($it.managed -and -not $isAdmin -and -not $WhatIf) { Write-Host '  skipped (needs an admin PowerShell)'; $failed += $target; continue }
    if (-not (Test-Path $from)) { Write-Host '  missing in backup, skipped'; continue }

    if ($it.kind -eq 'file') {
        $file = Get-ChildItem $from -File | Select-Object -First 1
        if ($WhatIf) { Write-Host "  would copy $($file.Name)"; continue }
        New-Item -ItemType Directory -Force -Path (Split-Path $target) | Out-Null
        Copy-Item $file.FullName $target -Force
        Write-Host '  ok'
    }
    else {
        $rc = @($from, $target, '/E', '/COPY:DAT', '/DCOPY:DAT', '/R:1', '/W:1', '/XJ', '/NP', '/NFL', '/NDL')
        if ($WhatIf) { $rc += '/L' }
        robocopy @rc | Out-Null
        if ($LASTEXITCODE -ge 8) { $failed += $target; Write-Host "  FAILED (robocopy exit $LASTEXITCODE)" }
        else { Write-Host '  ok' }
    }
}

Write-Host ''
if ($failed.Count) {
    Write-Warning 'Some items were not restored:'
    $failed | ForEach-Object { Write-Warning "  $_" }
    exit 1
}
if ($WhatIf) { Write-Host 'WhatIf finished. Run again without -WhatIf to restore.' }
else { Write-Host 'Restore complete. Start Claude and sign in again if asked (sign-ins do not move between PCs).' }

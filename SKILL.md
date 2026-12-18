---
name: claude-backup
description: Back up or restore Claude Code and Claude Desktop data on Windows (session history, memory, plans, settings, plugins, skills), for example before moving to a new PC or virtual machine, reinstalling Windows, or freeing disk space. Use when the user asks to back up, export, migrate, move or restore their Claude sessions or Claude data on Windows.
---

# Claude backup (Windows)

Two PowerShell scripts in `scripts/` do the work. Read `README.md` next to this file for what is copied and why.

## Back up

1. Ask the user where the backup should go if they have not said. It must be a folder **outside** their Claude data
   (not inside `%USERPROFILE%\.claude`, `%APPDATA%\Claude`, `%LOCALAPPDATA%\Claude-Data` or `%LOCALAPPDATA%\Packages\Claude_*`).
   A second drive, a USB drive or a network share is best. If they give none, use `ClaudeBackup` in their Documents folder.
2. Check there is enough free space on that drive (the backup is usually 0.2-2 GB).
3. Run, from this skill's folder:
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File "<skill folder>\scripts\backup-claude.ps1" -Destination "<backup folder>"
   ```
   Allow up to 10 minutes. Exit code 0 means success; 1 means some items were not copied (listed at the end of the output).
4. Report the size, the folder, and any items that failed.
5. Tell the user: because Claude is running while you do this, the newest messages of open sessions (including this one)
   may be missing. For the final backup before switching machines, they should quit Claude completely (also from the
   tray) and run the same command themselves in PowerShell. Give them the exact command.

## Restore

Claude must not be running while restoring, so you cannot run the restore yourself. Give the user these steps:

1. On the new PC, sign in to Windows with the **same user name** as on the old one, if possible (see README).
2. Put project folders back at the same drive letters and paths as before.
3. Install Claude Desktop and/or Claude Code. Do not sign in. Quit Claude completely.
4. Copy the backup folder to the new PC and run, in PowerShell:
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File "<backup folder>\restore-claude.ps1"
   ```
   (Add `-WhatIf` first to preview.)
5. Start Claude and sign in again.

## Notes

- Never pass `-IncludeCaches` unless the user asks; caches are rebuilt automatically.
- Sign-ins are encrypted to the old machine and are not restored. This is expected.
- Windows only. On macOS/Linux, the equivalent is copying `~/.claude`, `~/.claude.json` and the Claude Desktop folder.

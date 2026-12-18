# claude-backup

Back up and restore your **Claude Code** and **Claude Desktop** data on Windows: session history, memory,
plans, settings, plugins and skills. Use it to move to a new PC or virtual machine, or before reinstalling Windows.

It works as a **Claude Code skill** (ask Claude to "back up my Claude data") or as two plain PowerShell scripts.

## What exactly it does

### Backup (`backup-claude.ps1`)

1. Looks for each Claude data folder below **for the current Windows user** and skips the ones that don't exist.
2. Copies them with `robocopy` into one backup folder (default: `.\ClaudeBackup` in the current folder).
3. Writes `manifest.json`, which records where each item belongs, as a path relative to your user folders
   (for example `{LOCALAPPDATA}\Claude-Data`), so it can be restored under any user on any PC.
4. Copies `restore-claude.ps1` into the backup folder, so the backup is self-contained.
5. Writes a log file (`backup-log_<date>.txt`) in the backup folder.

**It never deletes or changes anything on your PC.** Running it again into the same folder only copies what changed.

| What | Where (on any PC) | Notes |
|---|---|---|
| Claude Code data: session transcripts, memory, plans, settings, plugins, skills | `%USERPROFILE%\.claude` (or `%CLAUDE_CONFIG_DIR%` if set) | the most important part |
| Claude Code config | `%USERPROFILE%\.claude.json` and `.claude.json.backup` | |
| Claude Desktop, installer version | `%APPDATA%\Claude` | |
| Claude Desktop, Microsoft Store / MSIX version | `%LOCALAPPDATA%\Claude-Data` | Code-tab sessions list, settings, workspaces |
| Claude Desktop package data | `%LOCALAPPDATA%\Packages\Claude_*` | found automatically |
| Admin-managed settings (only if they exist) | `%ProgramFiles%\ClaudeCode`, `%ProgramData%\ClaudeCode` | restored only with `-IncludeManaged` |

**Not copied:**
- The Claude programs themselves (in `Program Files\WindowsApps` or `%LOCALAPPDATA%`). You reinstall them on the new PC.
- Caches and downloads Claude rebuilds by itself (`Cache`, `GPUCache`, `vm_bundles`, â€¦). Add `-IncludeCaches` if you want them.
- Browser cookies and lock files. They are encrypted to the old PC and can't be used elsewhere.
- **Your project files.** Copy those yourself.

### Restore (`restore-claude.ps1`)

1. Reads `manifest.json` from the backup folder.
2. Refuses to run while Claude is open.
3. Warns you if your Windows user name is different from the one in the backup (see below).
4. Copies each item to the matching folder of the **current** user. Existing files with the same name are overwritten;
   nothing else is deleted.
5. Skips admin-managed settings unless you add `-IncludeManaged` and run PowerShell as administrator.

Add `-WhatIf` to see what would be copied without changing anything.

## Requirements

- Windows 10 or 11.
- Windows PowerShell 5.1 (built in) or PowerShell 7. `robocopy` is built into Windows.
- No admin rights, except to restore admin-managed settings.
- Free space for the backup, usually 0.2â€“2 GB. Put it **outside** your Claude folders (the script refuses otherwise),
  ideally on another drive, a USB drive or a network share.
- For a complete backup, **quit Claude completely** (including from the system tray) before running it.
  You can run it while Claude is open, but the newest messages of open sessions may be missing.

## Does the new PC need the same Windows user name?

**Recommended, but not required.**

Claude Code files each session under the full path of the project folder it was started in. For example,
`C:\Users\alice\projects\app` is stored as `C--Users-alice-projects-app`. Claude Desktop also remembers each session's folder.

- **Same user name, same drive letters and folders:** everything shows up exactly as before.
- **Different user name:** everything is still restored, and the restore script warns you. Sessions for projects
  *inside* your user folder (`C:\Users\<name>\â€¦`) won't appear when you open the project at its new path.
  Projects outside your user folder, such as `D:\work\app`, are not affected as long as the drive letter is the same.

Put your project folders back at the **same paths** as on the old PC as well.

## Usage

### As plain scripts

On the **old** PC, in PowerShell:

```powershell
cd D:\Backups
powershell -ExecutionPolicy Bypass -File <path-to-repo>\scripts\backup-claude.ps1
```

This creates `D:\Backups\ClaudeBackup`. Or choose the folder yourself:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\backup-claude.ps1 -Destination D:\Backups\ClaudeBackup
```

On the **new** PC:

1. Sign in to Windows with the same user name, if you can.
2. Copy your project folders to the same paths as before.
3. Install Claude Desktop and/or Claude Code. **Don't sign in.** Quit Claude completely, including from the tray.
4. Copy the `ClaudeBackup` folder to the new PC, then run:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\ClaudeBackup\restore-claude.ps1 -WhatIf
   powershell -ExecutionPolicy Bypass -File .\ClaudeBackup\restore-claude.ps1
   ```

5. Start Claude and sign in again. Saved sign-ins are encrypted to the old PC and don't carry over.

### As a Claude Code skill

Clone this repository into your personal skills folder (use the URL from the green **Code** button on GitHub):

```powershell
git clone <this-repository-url> "$env:USERPROFILE\.claude\skills\claude-backup"
```

Then ask Claude: *"Back up my Claude data to D:\Backups"*. Claude runs the backup and tells you how to finish
the restore on the new PC. The restore has to run while Claude is closed, so you run that part yourself.

## Files

```
SKILL.md                    instructions Claude follows when used as a skill
README.md                   this file
scripts/backup-claude.ps1   makes the backup
scripts/restore-claude.ps1  restores it (also copied into every backup)
LICENSE                     MIT license
```

A backup folder looks like this:

```
ClaudeBackup/
  manifest.json             what was backed up and where it goes back
  restore-claude.ps1
  backup-claude.ps1
  backup-log_<date>.txt
  data/01-claude-code-config/ â€¦
```

`manifest.json` contains the Windows user name and profile path of the PC the backup was made on. It's used only for
the "different user name" warning. The backup also contains your full session history. **Treat the backup as private
and don't upload it anywhere.**

## Limitations

- Windows only.
- Sign-ins are not transferred. Sign in again after restoring.
- Session history isn't rewritten for a different user name or new project paths (see above).

## License

MIT. Free to use, change and share. See [LICENSE](LICENSE).

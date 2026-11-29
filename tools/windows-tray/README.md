# Windows tray helper

A small tray icon for running the Windows release without a console window.
It uses only what ships with Windows (PowerShell 5.1 and WinForms), so there
is nothing extra to install.

## What it does

- Starts `newsletterr.exe` hidden in the background
- Shows a status dot on the tray icon: green running, yellow starting, red stopped
- Right-click menu: Open newsletterr, Restart, Stop/Start, View log, Start with Windows, Exit
- Checks every 30 seconds and restarts newsletterr if it stopped unexpectedly
  (gives up after 5 tries in a row and shows a notification)
- "Start with Windows" adds or removes a shortcut in your Startup folder

## Setup

1. Unzip the Windows release as usual, for example to `C:\newsletterr`.
2. Copy this `windows-tray` folder into it, so you have
   `C:\newsletterr\windows-tray\Start newsletterr tray.vbs` next to `C:\newsletterr\newsletterr.exe`.
3. Double-click `Start newsletterr tray.vbs`.
4. Right-click the tray icon and tick **Start with Windows** if you want it to come up after a reboot.

The script looks for `newsletterr.exe` in its own folder first, then the parent
folder. To point it somewhere else, run
`newsletterr-tray.ps1 -ExeDir "D:\path\to\newsletterr"`. Use `-Port` if you run
on a port other than 6397.

## Notes

- Start with Windows runs at sign-in, not at boot. If the machine sits at the
  login screen after a reboot, newsletterr starts once someone signs in.
- Stop and Exit pause scheduled sends until newsletterr is started again.
- If newsletterr is already running when the tray starts, the tray adopts it
  instead of starting a second copy.

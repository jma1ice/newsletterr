# newsletterr Windows tray helper
#
# Runs newsletterr.exe hidden (no console window), shows its status in the
# system tray, restarts it if it stops unexpectedly, and offers a right-click
# menu: Open, Restart, Stop/Start, View log, Start with Windows, Exit.
#
# Uses only what ships with Windows (PowerShell 5.1 + WinForms). See README.md
# in this folder for setup.

param(
  # Folder that holds newsletterr.exe. Defaults to this script's folder, then
  # its parent, so the tray folder can sit inside or next to the release.
  [string]$ExeDir = '',
  [int]$Port = 6397
)

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

# ---- single instance ---------------------------------------------------------
$created = $false
$mutex = New-Object System.Threading.Mutex($true, 'Local\NewsletterrTray', [ref]$created)
if (-not $created) { exit }

# ---- locate the release ------------------------------------------------------
$Here = Split-Path -Parent $MyInvocation.MyCommand.Path
if (-not $ExeDir) {
  foreach ($candidate in @($Here, (Split-Path -Parent $Here))) {
    if (Test-Path (Join-Path $candidate 'newsletterr.exe')) { $ExeDir = $candidate; break }
  }
}
$Exe = if ($ExeDir) { Join-Path $ExeDir 'newsletterr.exe' } else { '' }
if (-not $Exe -or -not (Test-Path $Exe)) {
  [System.Windows.Forms.MessageBox]::Show("Couldn't find newsletterr.exe.`n`nPut this tray folder inside (or next to) the newsletterr release folder, or pass -ExeDir.", 'newsletterr', 'OK', 'Error') | Out-Null
  exit 1
}

$PidFile    = Join-Path $ExeDir 'newsletterr-tray.pid'
$LogFile    = Join-Path $ExeDir 'database\newsletterr.log'
$Url        = "http://localhost:$Port"
$StartupLnk = Join-Path ([Environment]::GetFolderPath('Startup')) 'newsletterr tray.lnk'
$Launcher   = Join-Path $Here 'Start newsletterr tray.vbs'

$IconRunning  = New-Object System.Drawing.Icon (Join-Path $Here 'tray-running.ico')
$IconStopped  = New-Object System.Drawing.Icon (Join-Path $Here 'tray-stopped.ico')
$IconStarting = New-Object System.Drawing.Icon (Join-Path $Here 'tray-starting.ico')

$script:UserStopped = $false
$script:FailCount   = 0

# ---- helpers ---------------------------------------------------------------
function Test-Up {
  try { $c = New-Object Net.Sockets.TcpClient; $c.Connect('127.0.0.1', $Port); $c.Close(); return $true } catch { return $false }
}

function Stop-Server {
  if (Test-Path $PidFile) {
    $id = Get-Content $PidFile -ErrorAction SilentlyContinue
    if ($id) { Stop-Process -Id $id -Force -ErrorAction SilentlyContinue }
    Remove-Item $PidFile -ErrorAction SilentlyContinue
  }
  # also catch a copy started outside the tray (double-clicked exe)
  Get-Process newsletterr -ErrorAction SilentlyContinue |
    Where-Object { $_.Path -eq $Exe } |
    Stop-Process -Force -ErrorAction SilentlyContinue
  for ($i = 0; $i -lt 10 -and (Test-Up); $i++) { Start-Sleep -Milliseconds 300 }
}

function Start-Server {
  if (Test-Up) { return $true }
  $env:PORT = "$Port"
  $p = Start-Process -FilePath $Exe -WorkingDirectory $ExeDir -WindowStyle Hidden -PassThru
  $p.Id | Set-Content $PidFile
  for ($i = 0; $i -lt 60 -and -not (Test-Up); $i++) { Start-Sleep -Milliseconds 500 }
  return (Test-Up)
}

function Set-Startup([bool]$on) {
  if ($on) {
    $ws  = New-Object -ComObject WScript.Shell
    $lnk = $ws.CreateShortcut($StartupLnk)
    $lnk.TargetPath       = "$env:WINDIR\System32\wscript.exe"
    $lnk.Arguments        = "`"$Launcher`""
    $lnk.WorkingDirectory = $Here
    $lnk.IconLocation     = (Join-Path $Here 'tray-running.ico')
    $lnk.Description      = 'newsletterr tray'
    $lnk.Save()
  } else {
    Remove-Item $StartupLnk -ErrorAction SilentlyContinue
  }
}

# ---- tray UI ---------------------------------------------------------------
$tray = New-Object System.Windows.Forms.NotifyIcon
$tray.Icon    = $IconStarting
$tray.Text    = 'newsletterr: starting'
$tray.Visible = $true

$menu      = New-Object System.Windows.Forms.ContextMenuStrip
$miStatus  = $menu.Items.Add('newsletterr: starting'); $miStatus.Enabled = $false
$menu.Items.Add('-') | Out-Null
$miOpen    = $menu.Items.Add('Open newsletterr')
$miRestart = $menu.Items.Add('Restart')
$miToggle  = $menu.Items.Add('Stop')
$menu.Items.Add('-') | Out-Null
$miLog     = $menu.Items.Add('View log')
$miStartup = New-Object System.Windows.Forms.ToolStripMenuItem 'Start with Windows'
$miStartup.CheckOnClick = $true
$menu.Items.Add($miStartup) | Out-Null
$menu.Items.Add('-') | Out-Null
$miExit    = $menu.Items.Add('Exit (stops newsletterr)')
$tray.ContextMenuStrip = $menu
$miOpen.Font = New-Object System.Drawing.Font($miOpen.Font, [System.Drawing.FontStyle]::Bold)

function Update-Ui {
  if (Test-Up) {
    $tray.Icon = $IconRunning; $tray.Text = 'newsletterr: running'
    $miStatus.Text = 'Status: running'; $miToggle.Text = 'Stop'; $miOpen.Enabled = $true
  } elseif ($script:UserStopped) {
    $tray.Icon = $IconStopped; $tray.Text = 'newsletterr: stopped (scheduled sends paused)'
    $miStatus.Text = 'Status: stopped'; $miToggle.Text = 'Start'; $miOpen.Enabled = $false
  } else {
    $tray.Icon = $IconStopped; $tray.Text = 'newsletterr: down, restarting'
    $miStatus.Text = 'Status: down (restarting)'; $miToggle.Text = 'Start'; $miOpen.Enabled = $false
  }
}

function Invoke-Start {
  $script:UserStopped = $false
  $tray.Icon = $IconStarting; $tray.Text = 'newsletterr: starting'
  if (Start-Server) { $script:FailCount = 0 }
  else { $tray.ShowBalloonTip(8000, 'newsletterr', "Couldn't start. Right-click the tray icon > View log.", [System.Windows.Forms.ToolTipIcon]::Error) }
  Update-Ui
}

$miOpen.add_Click({ Start-Process $Url })
$tray.add_DoubleClick({ if (Test-Up) { Start-Process $Url } })
$miRestart.add_Click({
  $tray.Icon = $IconStarting; $tray.Text = 'newsletterr: restarting'
  Stop-Server; Invoke-Start
})
$miToggle.add_Click({
  if (Test-Up) {
    $r = [System.Windows.Forms.MessageBox]::Show("Stop newsletterr?`n`nScheduled emails won't send while it's stopped.", 'newsletterr', 'YesNo', 'Warning')
    if ($r -eq 'Yes') { $script:UserStopped = $true; Stop-Server; Update-Ui }
  } else { Invoke-Start }
})
$miLog.add_Click({ if (Test-Path $LogFile) { Start-Process notepad.exe $LogFile } })
$miStartup.add_Click({ Set-Startup $miStartup.Checked })
$miExit.add_Click({
  $r = [System.Windows.Forms.MessageBox]::Show("Stop newsletterr and close the tray icon?", 'newsletterr', 'YesNo', 'Question')
  if ($r -eq 'Yes') {
    $timer.Stop(); Stop-Server
    $tray.Visible = $false; $tray.Dispose()
    [System.Windows.Forms.Application]::Exit()
  }
})

# ---- watchdog: every 30s, restart if it died (up to 5 tries in a row) ---------
$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 30000
$timer.add_Tick({
  if (-not (Test-Up) -and -not $script:UserStopped) {
    $script:FailCount++
    if ($script:FailCount -le 5) {
      Start-Server | Out-Null
      if (Test-Up) { $tray.ShowBalloonTip(5000, 'newsletterr', 'newsletterr had stopped and was restarted.', [System.Windows.Forms.ToolTipIcon]::Warning) }
    } elseif ($script:FailCount -eq 6) {
      $tray.ShowBalloonTip(10000, 'newsletterr', 'Keeps failing to start. Right-click the tray icon > View log.', [System.Windows.Forms.ToolTipIcon]::Error)
    }
  } elseif (Test-Up) { $script:FailCount = 0 }
  Update-Ui
})

# ---- go ----------------------------------------------------------------------
$miStartup.Checked = (Test-Path $StartupLnk)
Invoke-Start
$timer.Start()

$ctx = New-Object System.Windows.Forms.ApplicationContext
[System.Windows.Forms.Application]::Run($ctx)
$mutex.ReleaseMutex()

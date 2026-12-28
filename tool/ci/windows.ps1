# Uses the installer and the app the way a person does, and saves pictures.
$ErrorActionPreference = 'Stop'
. $PSScriptRoot\ui.ps1
New-Item -ItemType Directory -Force shots | Out-Null
$app = "$env:LOCALAPPDATA\Programs\IngUn Desk\IngUnDesk.exe"
function Fail($why) { Shot 'error'; throw $why }
function Screen { Get-Process IngUnDesk -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 -and $_.Path -ne $app } | Select-Object -First 1 }
function Mine { Get-Process IngUnDesk -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $app } }
function Front($p) { (New-Object -ComObject WScript.Shell).AppActivate($p.Id) | Out-Null; Start-Sleep 1 }

$setup = Start-Process dist\IngUn-Desk-Setup.exe -PassThru
for ($i = 0; $i -lt 60 -and -not (Screen); $i++) { Start-Sleep 1 }
$ui = Screen; if (-not $ui) { Fail 'The installer did not appear' }
Start-Sleep 5; Front $ui; Shot 'setup-1-welcome'
[Ui]::Press(0, 13); Start-Sleep -Milliseconds 1200; Shot 'setup-2-installing'
Start-Sleep 14; Shot 'setup-3-done'
if (-not (Test-Path $app)) { Fail 'Nothing was installed' }
if (-not (Test-Path (Join-Path ([Environment]::GetFolderPath('Desktop')) 'IngUn Desk.lnk'))) { Fail 'No shortcut on the desktop' }
[Ui]::Press(0, 13); Start-Sleep 9
if (-not (Mine)) { Fail 'The installed app did not open' }
if (-not $setup.HasExited) { Fail 'The installer is still running' }
Shot '1-home'
$m = Mine; $a = $m.TotalProcessorTime.TotalSeconds; Start-Sleep 10; $m = Mine
"At rest: {0:N1}% of one processor, {1:N0} MB" -f (($m.TotalProcessorTime.TotalSeconds - $a) * 10), ($m.WorkingSet64 / 1MB) | Tee-Object shots\rest.txt
# Closing the window leaves the app beside the clock; a second start brings it back.
Front $m; [Ui]::CloseFront(); Start-Sleep 2; Shot '2-closed'
if (-not (Mine)) { Fail 'Closing the window ended the app' }
Start-Process $app; Start-Sleep 5; Shot '2-back'
if (@(Mine).Count -ne 1) { Fail 'Two copies run' }
Mine | Stop-Process; Start-Sleep 1

# Everything once, against itself.
$env:INGUN_DESK_DATA = "$env:RUNNER_TEMP\check"
$p = Start-Process $app "--check=$PWD\shots\check.json" -PassThru
Start-Sleep 14; Shot '3-connected'
if (-not $p.WaitForExit(240000)) { Get-Content shots\check.json; Fail 'The check did not end' }
Get-Content shots\check.json
if ($p.ExitCode -ne 0) { Fail 'The check found something' }

# The app updates itself.
$env:INGUN_DESK_DATA = "$env:RUNNER_TEMP\update"
$server = Start-Process python 'tool\ci\releases.py', '8123', 'dist\IngUn-Desk-Setup.exe' -PassThru -WindowStyle Hidden
# The app looks for updates once as it opens, so the server has to be up by then.
for ($i = 0; $i -lt 60 -and -not (Test-NetConnection 127.0.0.1 -Port 8123 -InformationLevel Quiet -WarningAction SilentlyContinue); $i++) { Start-Sleep 1 }
$env:INGUN_UPDATES = 'http://127.0.0.1:8123'
$before = (Get-Item $app).CreationTimeUtc, (Get-Item "$(Split-Path $app)\unins000.dat").LastWriteTimeUtc
$old = Start-Process $app -PassThru; Start-Sleep 14; Front $old; Shot 'update-1-found'
Keys '{TAB}' 1; Keys '{TAB}' 1; Keys '{ENTER}' 4; Shot 'update-2-downloading'
for ($i = 0; $i -lt 60 -and -not (Get-ChildItem $env:INGUN_DESK_DATA -Recurse -Filter IngUn-Desk-Setup.exe); $i++) { Start-Sleep 1 }
Start-Sleep 3; Shot 'update-3-ready'
Keys '{TAB}' 1; Keys '{TAB}' 1; Keys '{ENTER}' 6; Shot 'update-4-installing'
for ($i = 0; $i -lt 60 -and (Get-Item "$(Split-Path $app)\unins000.dat" -ErrorAction SilentlyContinue).LastWriteTimeUtc -eq $before[1]; $i++) { Start-Sleep 1 }
Start-Sleep 12; Shot 'update-5-opened'
if (-not $old.HasExited) { Fail 'The old version is still open' }
if ((Get-Item "$(Split-Path $app)\unins000.dat").LastWriteTimeUtc -eq $before[1]) { Fail 'The app was not replaced' }
if (-not (Mine)) { Fail 'The new version did not open' }
Mine | Stop-Process; Stop-Process $server; Start-Sleep 1
Start-Process "$(Split-Path $app)\unins000.exe" '/VERYSILENT' -Wait; Start-Sleep 3
if (Test-Path $app) { Fail 'Uninstalling left the app' }

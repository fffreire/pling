# Installs Pling for the current Windows user. Run from the repo folder:
#   powershell -ExecutionPolicy Bypass -File windows\install.ps1
$ErrorActionPreference = 'Stop'
$Repo = Split-Path -Parent $PSScriptRoot
$Support = Join-Path $env:LOCALAPPDATA 'Pling'
$BuiltIn = Join-Path $Support 'Sounds\Built-in'

New-Item -ItemType Directory -Force -Path $BuiltIn | Out-Null
Copy-Item (Join-Path $Repo 'sounds\builtin\*.wav') $BuiltIn -Force
Copy-Item (Join-Path $PSScriptRoot 'Pling.ps1') $Support -Force
Copy-Item (Join-Path $Repo 'assets\Pling.ico') $Support -Force

$Startup = [Environment]::GetFolderPath('Startup')
$Shell = New-Object -ComObject WScript.Shell
$Shortcut = $Shell.CreateShortcut((Join-Path $Startup 'Pling.lnk'))
$Shortcut.TargetPath = (Get-Command powershell.exe).Source
$Shortcut.Arguments = "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$Support\Pling.ps1`""
$Shortcut.IconLocation = "$Support\Pling.ico"
$Shortcut.Save()

Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe'" |
  Where-Object { $_.CommandLine -like '*Pling.ps1*' } |
  ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
Start-Process -FilePath $Shortcut.TargetPath -ArgumentList $Shortcut.Arguments -WindowStyle Hidden

Write-Host 'Pling is installed and running. Look for its icon in the system tray (you may need to click ^ to see it).'

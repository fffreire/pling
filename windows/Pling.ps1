#Requires -Version 5.1
# Runs in the system tray. Reads notification popups through Windows UI Automation;
# needs no special permission and makes no network calls except when you click "Get" on a free sound.

Remove-TypeData System.Array -ErrorAction SilentlyContinue
Add-Type -AssemblyName System.Windows.Forms, System.Drawing, Microsoft.VisualBasic, PresentationCore, UIAutomationClient, UIAutomationTypes

$LibraryBaseUrl = 'https://raw.githubusercontent.com/fffreire/pling/main/sounds/library/'
$LibrarySounds = @('Kalimba', 'Glass rim', 'Pop', 'Bright chord', 'Blip', 'Harp run')
$AudioExtensions = @('.mp3', '.wav', '.m4a', '.wma', '.aac')

$Support = Join-Path $env:LOCALAPPDATA 'Pling'
$Sounds = Join-Path $Support 'Sounds'
$ConfigPath = Join-Path $Support 'config.json'
$LogPath = Join-Path $Support 'Pling.log'
New-Item -ItemType Directory -Force -Path (Join-Path $Sounds 'Built-in'), (Join-Path $Sounds 'Yours'), (Join-Path $Sounds 'Downloaded') | Out-Null

function Write-Log([string]$Message) {
  Add-Content -Path $LogPath -Value ("{0:s} {1}" -f (Get-Date), $Message)
}

function Read-Config {
  $config = [pscustomobject]@{ enabled = $true; sound = 'Built-in/Pling.wav'; volume = 0.8; shuffle = $false }
  if (Test-Path $ConfigPath) {
    try {
      $saved = Get-Content $ConfigPath -Raw | ConvertFrom-Json
      foreach ($name in 'enabled', 'sound', 'volume', 'shuffle') {
        if ($null -ne $saved.$name) { $config.$name = $saved.$name }
      }
      if ($null -ne $saved.apps) {
        $apps = @($saved.apps | Where-Object { $_.name -is [string] -and $_.name.Trim() })
        $config | Add-Member -NotePropertyName apps -NotePropertyValue $apps
      }
    } catch { Write-Log "could not read settings: $_" }
  }
  $config
}

$Config = Read-Config
function Get-AppSounds {
  if ($Config.PSObject.Properties['apps']) { return @($Config.apps) }
  @([pscustomobject]@{ name = 'Discord' })
}
function Save-Config {
  try {
    $Config | ConvertTo-Json -Depth 5 | Set-Content -Path $ConfigPath -Encoding UTF8 -ErrorAction Stop
  } catch {
    Write-Log "could not save settings: $_"
    $Tray.ShowBalloonTip(2000, 'Pling', "Couldn't save settings", [System.Windows.Forms.ToolTipIcon]::Warning)
  }
}

function Get-SoundList([string]$Folder) {
  Get-ChildItem -Path (Join-Path $Sounds $Folder) -File -ErrorAction SilentlyContinue |
    Where-Object { $AudioExtensions -contains $_.Extension.ToLower() } |
    Sort-Object Name |
    ForEach-Object { "$Folder/$($_.Name)" }
}

function Get-AllSounds { @(Get-SoundList 'Built-in') + @(Get-SoundList 'Downloaded') + @(Get-SoundList 'Yours') }

$Player = New-Object System.Windows.Media.MediaPlayer
function Play-Sound([string]$Sound) {
  $path = Join-Path $Sounds ($Sound -replace '/', '\')
  if (-not (Test-Path $path)) { Write-Log "missing sound: $path"; return }
  $Player.Open([Uri]$path)
  $Player.Volume = [double]$Config.volume
  $Player.Position = [TimeSpan]::Zero
  $Player.Play()
}

function Play-ForNotification($App) {
  if (-not $Config.enabled) { return }
  $sound = if ($App.sound) { $App.sound } else { $Config.sound }
  if ($sound -and -not (Test-Path (Join-Path $Sounds ($sound -replace '/', '\')))) { $sound = $Config.sound }
  if ($Config.shuffle) { $sound = Get-AllSounds | Get-Random }
  if (-not $sound) { return }
  Play-Sound $sound
  Write-Log "$($App.name) notification appeared, played $sound"
}

# --- Notification detection -------------------------------------------------
$Root = [System.Windows.Automation.AutomationElement]::RootElement
$ToastCondition = New-Object System.Windows.Automation.PropertyCondition(
  [System.Windows.Automation.AutomationElement]::ClassNameProperty, 'Windows.UI.Core.CoreWindow')
$TextCondition = New-Object System.Windows.Automation.PropertyCondition(
  [System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::Text)
$Seen = @{}

function Find-MatchingApp($Toast) {
  try {
    $names = @($Toast.FindAll([System.Windows.Automation.TreeScope]::Descendants, $TextCondition) | ForEach-Object { $_.Current.Name })
    foreach ($app in Get-AppSounds) {
      foreach ($name in $names) {
        if ($name -eq $app.name -or $name.StartsWith("$($app.name),", [StringComparison]::OrdinalIgnoreCase)) { return $app }
      }
    }
  } catch {
    if (-not $script:MatchErrorLogged) { Write-Log "could not read a notification: $_"; $script:MatchErrorLogged = $true }
  }
  $null
}

function Find-Toasts {
  $found = @{}
  try {
    foreach ($window in $Root.FindAll([System.Windows.Automation.TreeScope]::Children, $ToastCondition)) {
      $name = $window.Current.Name
      if ($name -match 'notification') {
        $key = ($window.GetRuntimeId() -join '.')
        $found[$key] = $window
      }
    }
  } catch {}
  $found
}

foreach ($key in (Find-Toasts).Keys) { $Seen[$key] = $true }

$Timer = New-Object System.Windows.Forms.Timer
$Timer.Interval = 250
$Timer.Add_Tick({
  $current = Find-Toasts
  foreach ($key in $current.Keys) {
    if ($Seen.ContainsKey($key)) { continue }
    $app = Find-MatchingApp $current[$key]
    if ($app) { Play-ForNotification $app }
  }
  $script:Seen = @{}
  foreach ($key in $current.Keys) { $script:Seen[$key] = $true }
})

# --- Tray menu --------------------------------------------------------------
$Tray = New-Object System.Windows.Forms.NotifyIcon
$IconPath = Join-Path $PSScriptRoot 'Pling.ico'
$Tray.Icon = if (Test-Path $IconPath) { New-Object System.Drawing.Icon($IconPath) } else { [System.Drawing.SystemIcons]::Information }
$Tray.Text = 'Pling'
$Menu = New-Object System.Windows.Forms.ContextMenuStrip
$Tray.ContextMenuStrip = $Menu

function Show-Message([string]$Text) { $Tray.ShowBalloonTip(2000, 'Pling', $Text, [System.Windows.Forms.ToolTipIcon]::None) }

function New-Item-With([string]$Text, [scriptblock]$OnClick) {
  $item = New-Object System.Windows.Forms.ToolStripMenuItem($Text)
  if ($OnClick) { $item.Add_Click($OnClick) }
  $item
}

function Set-Apps($Apps) {
  $Config | Add-Member -NotePropertyName apps -NotePropertyValue @($Apps | Where-Object { $_ }) -Force
  Save-Config
}

function Add-AppsMenu {
  $appsMenu = New-Item-With 'Apps' $null
  $allSounds = Get-AllSounds
  foreach ($app in Get-AppSounds) {
    $appItem = New-Item-With ($app.name -replace '&', '&&') $null
    $current = if ($app.sound) { $app.sound } else { $Config.sound }
    foreach ($sound in $allSounds) {
      $item = New-Item-With ([IO.Path]::GetFileNameWithoutExtension($sound)) {
        $name, $path = $this.Tag
        Set-Apps (Get-AppSounds | ForEach-Object {
          if ($_.name -eq $name) { [pscustomobject]@{ name = $_.name; sound = $path } } else { $_ }
        })
        Play-Sound $path
      }
      $item.Tag = @($app.name, $sound)
      $item.Checked = ($current -eq $sound)
      [void]$appItem.DropDownItems.Add($item)
    }
    [void]$appItem.DropDownItems.Add((New-Object System.Windows.Forms.ToolStripSeparator))
    $remove = New-Item-With "Stop playing a sound for $($app.name)" {
      $name = $this.Tag
      Set-Apps (Get-AppSounds | Where-Object { $_.name -ne $name })
    }
    $remove.Tag = $app.name
    [void]$appItem.DropDownItems.Add($remove)
    [void]$appsMenu.DropDownItems.Add($appItem)
  }
  [void]$appsMenu.DropDownItems.Add((New-Object System.Windows.Forms.ToolStripSeparator))
  [void]$appsMenu.DropDownItems.Add((New-Item-With 'Add app…' {
    $name = [Microsoft.VisualBasic.Interaction]::InputBox('App name as it appears on its notifications, for example Slack', 'Add app').Trim()
    if (-not $name) { return }
    if (-not (Get-AppSounds | Where-Object { $_.name -eq $name })) {
      Set-Apps (@(Get-AppSounds) + [pscustomobject]@{ name = $name })
    }
    Show-Message "Pick a sound for $name under Apps"
  }))
  [void]$Menu.Items.Add($appsMenu)
}

function Select-Sound([string]$Sound) {
  $Config.sound = $Sound
  Save-Config
  Play-Sound $Sound
}

function Add-SoundRows($Parent, [string[]]$List) {
  foreach ($sound in $List) {
    $item = New-Item-With ([IO.Path]::GetFileNameWithoutExtension($sound)) { Select-Sound $this.Tag }
    $item.Tag = $sound
    $item.Checked = ($Config.sound -eq $sound)
    [void]$Parent.DropDownItems.Add($item)
  }
}

function Get-FreeSound([string]$Name) {
  $target = Join-Path (Join-Path $Sounds 'Downloaded') "$Name.wav"
  try {
    Invoke-WebRequest -UseBasicParsing -Uri ($LibraryBaseUrl + [Uri]::EscapeDataString("$Name.wav")) -OutFile $target
    $true
  } catch {
    Show-Message "Couldn't download $Name. Try again later."
    $false
  }
}

function Build-Menu {
  $Menu.Items.Clear()
  $names = @(Get-AppSounds | ForEach-Object { $_.name })
  $status = if (-not $Config.enabled) { 'Paused' } elseif ($names) { 'Listening for ' + ($names -join ', ') } else { 'No apps selected' }
  $header = New-Item-With "Pling · $status" $null
  $header.Enabled = $false
  [void]$Menu.Items.Add($header)

  $on = New-Item-With 'On' { $Config.enabled = -not $Config.enabled; Save-Config }
  $on.Checked = [bool]$Config.enabled
  [void]$Menu.Items.Add($on)
  [void]$Menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))

  Add-AppsMenu

  $soundsMenu = New-Item-With 'Default sound' $null
  Add-SoundRows $soundsMenu (@(Get-SoundList 'Built-in') + @(Get-SoundList 'Downloaded'))
  [void]$soundsMenu.DropDownItems.Add((New-Object System.Windows.Forms.ToolStripSeparator))
  [void]$soundsMenu.DropDownItems.Add((New-Item-With 'Surprise me' {
    $pick = Get-AllSounds | Where-Object { $_ -ne $Config.sound } | Get-Random
    if ($pick) { Select-Sound $pick }
  }))
  [void]$Menu.Items.Add($soundsMenu)

  $yoursMenu = New-Item-With 'Your sounds' $null
  Add-SoundRows $yoursMenu (Get-SoundList 'Yours')
  [void]$yoursMenu.DropDownItems.Add((New-Item-With 'Add MP3, WAV or M4A…' {
    $dialog = New-Object System.Windows.Forms.OpenFileDialog
    $dialog.Filter = 'Sound files|*.mp3;*.wav;*.m4a;*.wma;*.aac'
    if ($dialog.ShowDialog() -eq 'OK') {
      $name = [IO.Path]::GetFileName($dialog.FileName)
      Copy-Item $dialog.FileName (Join-Path (Join-Path $Sounds 'Yours') $name) -Force
      Select-Sound "Yours/$name"
      Show-Message "$name is now your sound"
    }
  }))
  [void]$Menu.Items.Add($yoursMenu)

  $freeMenu = New-Item-With 'More free sounds' $null
  $have = Get-SoundList 'Downloaded' | ForEach-Object { [IO.Path]::GetFileNameWithoutExtension($_) }
  foreach ($name in $LibrarySounds) {
    $item = New-Item-With $(if ($have -contains $name) { "$name (added)" } else { "Get $name" }) {
      if (Get-FreeSound $this.Tag) { Show-Message "$($this.Tag) added to Sounds" }
    }
    $item.Tag = $name
    $item.Enabled = -not ($have -contains $name)
    [void]$freeMenu.DropDownItems.Add($item)
  }
  [void]$freeMenu.DropDownItems.Add((New-Object System.Windows.Forms.ToolStripSeparator))
  [void]$freeMenu.DropDownItems.Add((New-Item-With 'Get 3 at random' {
    $fresh = $LibrarySounds | Where-Object { -not ((Get-SoundList 'Downloaded') -match [regex]::Escape($_)) } | Get-Random -Count 3
    if (-not $fresh) { Show-Message 'You have all the free sounds'; return }
    $added = @($fresh | Where-Object { Get-FreeSound $_ })
    if ($added) { Show-Message "Added $($added -join ', ')" }
  }))
  [void]$Menu.Items.Add($freeMenu)

  $volumeMenu = New-Item-With 'Volume' $null
  foreach ($level in 25, 50, 75, 100) {
    $item = New-Item-With "$level%" { $Config.volume = $this.Tag / 100; Save-Config }
    $item.Tag = $level
    $item.Checked = ([math]::Round($Config.volume * 100) -eq $level)
    [void]$volumeMenu.DropDownItems.Add($item)
  }
  [void]$Menu.Items.Add($volumeMenu)

  $shuffle = New-Item-With 'Play a random sound for every app' { $Config.shuffle = -not $Config.shuffle; Save-Config }
  $shuffle.Checked = [bool]$Config.shuffle
  [void]$Menu.Items.Add($shuffle)

  [void]$Menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
  [void]$Menu.Items.Add((New-Item-With 'Test' {
    $sound = if ($Config.shuffle) { Get-AllSounds | Get-Random } else { $Config.sound }
    Play-Sound $sound
  }))
  [void]$Menu.Items.Add((New-Item-With 'Quit' { $Tray.Visible = $false; [System.Windows.Forms.Application]::Exit() }))
}

$Menu.Add_Opening({ Build-Menu })
Build-Menu
$Tray.Visible = $true
$Timer.Start()
Write-Log 'watching notifications'
[System.Windows.Forms.Application]::Run()

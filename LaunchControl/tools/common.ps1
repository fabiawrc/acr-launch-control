# Shared by Setup and the helper: files and settings
$script:Version = '1.0.0'
$script:Root = [IO.Path]::GetDirectoryName($PSScriptRoot)
$script:UserDir = Join-Path $Root 'user'
$script:ButtonFile = Join-Path $UserDir 'buttons.txt'
$script:SettingsFile = Join-Path $UserDir 'settings.txt'
$script:Functions = 'launch', 'cycle', 'asphalt', 'gravel', 'snow'
[void][IO.Directory]::CreateDirectory($UserDir)
# All file commands use -LiteralPath: a game folder such as "D:\Games [SSD]" must work too.
try { [Console]::OutputEncoding = New-Object Text.UTF8Encoding $false } catch { }

$script:Settings = [ordered]@{ autostart = '0'; key_launch = 'F7'; key_mode = 'F6'; key_gauge = 'F5'; key_dump = 'F8'; key_test = 'F9' }
if (Test-Path -LiteralPath $SettingsFile) {
  foreach ($l in Get-Content -LiteralPath $SettingsFile) { $k, $v = $l.Split([char[]]'=', 2); if ($v -and $Settings.Contains($k.Trim())) { $Settings[$k.Trim()] = $v.Trim() } }
}
. (Join-Path $PSScriptRoot 'texts.ps1')

function Save-Settings { $Settings.Keys | ForEach-Object { "$_=$($Settings[$_])" } | Set-Content -LiteralPath $SettingsFile -Encoding ASCII }

# buttons.txt: one line per button "function;VID:PID;number" (number counted from 0)
# returns press "VID:PID;number" -> function
function Read-Buttons {
  $b = [ordered]@{}
  if (Test-Path -LiteralPath $ButtonFile) {
    foreach ($l in @(Get-Content -LiteralPath $ButtonFile)) {
      if ($l -match '^\s*(\w+)\s*;\s*([0-9A-Fa-f]{4}:[0-9A-Fa-f]{4})\s*;\s*(\d+)\s*$' -and $Functions -contains $matches[1]) {
        $press = $matches[2].ToUpper() + ';' + $matches[3]; if (-not $b.Contains($press)) { $b[$press] = $matches[1] }
      }
    }
  }
  return $b
}
function Save-Buttons($b) { [IO.File]::WriteAllLines($ButtonFile, [string[]]@(foreach ($k in $b.Keys) { "$($b[$k]);$k" })) } # also writes an empty list

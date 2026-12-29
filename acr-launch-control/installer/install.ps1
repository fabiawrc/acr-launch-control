# Installer of Launch Control for Assetto Corsa Rally. Run it with Install.cmd or Uninstall.cmd.
# It finds the game, adds UE4SS only when it is missing and copies the mod. Nothing outside the game folder is changed.
param([switch]$Uninstall)
$ErrorActionPreference = 'Stop'
$script:Package = [IO.Path]::GetDirectoryName($PSScriptRoot)
$script:Win64 = Join-Path (Join-Path 'acr' 'Binaries') 'Win64'
$script:StockMods = 'ActorDumperMod', 'BPML_GenericFunctions', 'BPModLoaderMod', 'CheatManagerEnablerMod', 'ConsoleCommandsMod', 'ConsoleEnablerMod', 'Keybinds', 'LineTraceMod', 'SplitScreenMod', 'jsbLuaProfilerMod', 'shared'

function Say($text, $color = 'Gray') { Write-Host $text -ForegroundColor $color }
function Ask($text) { while ($true) { $a = Read-Host "$text [Y/N]"; if ($a -match '^\s*y') { return $true }; if ($a -match '^\s*n') { return $false } } }
function Stop-Install($text) { throw "STOP:$text" }
function Has($path) { Test-Path -LiteralPath $path }

function Get-SteamFolders {
  foreach ($r in @('HKCU:\Software\Valve\Steam', 'SteamPath'), @('HKLM:\SOFTWARE\WOW6432Node\Valve\Steam', 'InstallPath'), @('HKLM:\SOFTWARE\Valve\Steam', 'InstallPath')) {
    try { $v = (Get-ItemProperty -LiteralPath $r[0] -ErrorAction Stop).($r[1]); if ($v) { $v } } catch { }
  }
}
# folder -> its acr\Binaries\Win64, or nothing. Accepts the game folder and every folder down to Win64.
function Get-Win64($folder) {
  if (-not $folder) { return }
  foreach ($c in $folder, (Join-Path $folder 'Win64'), (Join-Path (Join-Path $folder 'Binaries') 'Win64'), (Join-Path $folder $Win64)) {
    try { if (Has (Join-Path $c 'acr.exe')) { return (Get-Item -LiteralPath $c).FullName } } catch { }
  }
}
function Find-Games {
  $found = @()
  foreach ($steam in Get-SteamFolders) {
    $libs = @($steam); $vdf = Join-Path (Join-Path $steam 'steamapps') 'libraryfolders.vdf'
    try {
      if (Has $vdf) { foreach ($l in Get-Content -LiteralPath $vdf -Encoding UTF8) { if ($l -match '^\s*"path"\s+"(.+)"\s*$') { $libs += $matches[1].Replace('\\', '\') } } }
    } catch { }
    foreach ($lib in $libs) {
      $w = Get-Win64 (Join-Path (Join-Path (Join-Path $lib 'steamapps') 'common') 'Assetto Corsa Rally')
      if ($w -and $found -notcontains $w) { $found += $w }
    }
  }
  return $found
}
function Select-Game {
  $g = @(Find-Games)
  if ($g.Count -eq 1) { return $g[0] }
  if ($g.Count -gt 1) {
    Say 'The game was found in several folders:'; for ($i = 0; $i -lt $g.Count; $i++) { Say "  $($i + 1)  $($g[$i])" }
    while ($true) { $n = 0; if ([int]::TryParse((Read-Host 'Your choice'), [ref]$n) -and $n -ge 1 -and $n -le $g.Count) { return $g[$n - 1] } }
  }
  Say 'The game was not found automatically.' Yellow
  Say 'In Steam, right-click Assetto Corsa Rally > Manage > Browse local files. Copy the address of that folder and paste it here.'
  while ($true) {
    $p = (Read-Host 'Game folder (empty = cancel)').Trim().Trim('"'); if (-not $p) { Stop-Install 'Cancelled, nothing was changed.' }
    $w = Get-Win64 $p; if ($w) { return $w }; Say 'acr.exe was not found there. Try again.' Yellow
  }
}
function Test-GameRunning { [bool](Get-Process -Name 'acr' -ErrorAction SilentlyContinue) }

# where UE4SS is: State = none, ok, off (dwmapi.dll is missing) or other (dwmapi.dll of another mod)
function Get-Loader($w) {
  $new = Join-Path $w 'ue4ss'; $proxy = Has (Join-Path $w 'dwmapi.dll')
  $state = if ($proxy) { 'ok' } else { 'off' }
  if (Has (Join-Path $new 'UE4SS.dll')) { return @{ State = $state; Mods = Join-Path $new 'Mods' } }
  if (Has (Join-Path $w 'UE4SS.dll')) { return @{ State = $state; Mods = Join-Path $w 'Mods' } }
  if ($proxy) { return @{ State = 'other' } }
  return @{ State = 'none'; Mods = Join-Path $new 'Mods' }
}
# copies the content of a folder; files named in $keep are not overwritten
function Copy-Tree($from, $to, $keep = @()) {
  [void][IO.Directory]::CreateDirectory($to)
  foreach ($i in Get-ChildItem -LiteralPath $from -Force) {
    $t = Join-Path $to $i.Name
    if ($i.PSIsContainer) { Copy-Tree $i.FullName $t $keep; continue }
    if ($keep -contains $i.Name -and (Has $t)) { continue }
    [IO.File]::Copy($i.FullName, $t, $true)
    try { Unblock-File -LiteralPath $t } catch { }
  }
}

function Install-Mod {
  $ue = Join-Path (Join-Path $Package 'UE4SS') $Win64
  $src = Join-Path (Join-Path (Join-Path (Join-Path (Join-Path $Package 'Launch Control') $Win64) 'ue4ss') 'Mods') 'LaunchControl'
  foreach ($f in (Join-Path $ue 'dwmapi.dll'), (Join-Path (Join-Path $ue 'ue4ss') 'UE4SS.dll'), (Join-Path (Join-Path $src 'Scripts') 'main.lua'), (Join-Path $src 'Setup.cmd')) {
    if (-not (Has $f)) { Stop-Install "A file of the package is missing:`n$f`nExtract the whole zip first. If you did, your antivirus may have removed the file." }
  }
  $w = Select-Game
  while (Test-GameRunning) { Say 'The game is running. Close it first.' Yellow; [void](Read-Host 'Then press Enter') }
  $loader = Get-Loader $w; $added = $false
  if ($loader.State -eq 'other') {
    Stop-Install "There is a dwmapi.dll in the game folder that does not belong to UE4SS. Another mod uses it (for example ACR Rewind) and both cannot be there.`nRemove that mod first, then run the installer again. Nothing was changed."
  }
  if ($loader.State -eq 'none') {
    Say 'Adding UE4SS (mod loader)...'
    Copy-Tree $ue $w @('mods.txt', 'UE4SS-settings.ini'); $added = $true
  } elseif ($loader.State -eq 'off') {
    Say 'UE4SS is installed, but its file dwmapi.dll is missing, so it does not start.' Yellow
    if (Ask 'Add the file? All your UE4SS mods will work again') { [IO.File]::Copy((Join-Path $ue 'dwmapi.dll'), (Join-Path $w 'dwmapi.dll')); try { Unblock-File -LiteralPath (Join-Path $w 'dwmapi.dll') } catch { } }
  }

  $dst = Join-Path $loader.Mods 'LaunchControl'; $update = Has (Join-Path $dst 'Scripts')
  if ($update) { # old files go; "user" and the keys chosen in ACR Launcher stay
    Get-ChildItem -LiteralPath $dst -Force | Where-Object { $_.Name -notin 'user', 'keys-user.txt' } | ForEach-Object { Remove-Item -LiteralPath $_.FullName -Recurse -Force }
  }
  Copy-Tree $src $dst
  if ($added) { Set-Content -LiteralPath (Join-Path (Join-Path $dst 'user') 'ue4ss_added.txt') -Value 'UE4SS was added by the installer of Launch Control.' -Encoding ASCII }
  Say $(if ($update) { 'Launch Control was updated, your buttons stay.' } else { 'Launch Control was installed.' }) Green
  if (-not (Has (Join-Path (Join-Path $dst 'user') 'settings.txt'))) { Write-Host ''; Start-ModSetup $dst }
  elseif (Ask 'Change the buttons?') { Write-Host ''; Start-ModSetup $dst '-Buttons' }
  Say "`nDone. Start the game from Steam. Use the mod offline only." Cyan
  Say "To change the buttons later, run Install.cmd again. More options: Setup.cmd in`n$dst"
}
function Start-ModSetup($dst, $option) {
  $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path (Join-Path $dst 'tools') 'setup.ps1')); if ($option) { $a += $option }
  & powershell $a
}

function Uninstall-Mod {
  $w = Select-Game; Say "Game: $w" Green
  while (Test-GameRunning) { Say 'The game is running. Close it first.' Yellow; [void](Read-Host 'Then press Enter') }
  $loader = Get-Loader $w; if ($loader.Mods) { $dst = Join-Path $loader.Mods 'LaunchControl' }
  if (-not $dst -or -not (Has $dst)) { Stop-Install 'Launch Control is not installed.' }
  if (-not (Ask 'Delete Launch Control with its buttons and settings?')) { Stop-Install 'Cancelled, nothing was changed.' }
  $added = Has (Join-Path (Join-Path $dst 'user') 'ue4ss_added.txt')
  Remove-Item -LiteralPath $dst -Recurse -Force; Say 'Launch Control was removed.' Green
  $others = @(Get-ChildItem -LiteralPath $loader.Mods -Force | Where-Object { $_.PSIsContainer -and $StockMods -notcontains $_.Name })
  if ($added -and -not $others.Count -and (Ask 'UE4SS was added with this mod and no other mod uses it. Remove it too?')) {
    $proxy = Join-Path $w 'dwmapi.dll'; if (Has $proxy) { Remove-Item -LiteralPath $proxy -Force }
    Remove-Item -LiteralPath (Join-Path $w 'ue4ss') -Recurse -Force; Say 'UE4SS was removed.' Green
  } else { Say 'UE4SS and other mods stay.' }
}

function Start-Installer {
  Say "Launch Control for Assetto Corsa Rally`n" Cyan
  try { if ($Uninstall) { Uninstall-Mod } else { Install-Mod } }
  catch {
    $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }
    if ($e.Message.StartsWith('STOP:')) { Say $e.Message.Substring(5) Yellow }
    elseif ($e -is [UnauthorizedAccessException]) { Say "Windows does not allow writing to the game folder.`nRight-click Install.cmd (or Uninstall.cmd) and choose `"Run as administrator`"." Yellow }
    else { Say "Something went wrong: $($e.Message)`nClose the game and the helper window and try again." Red }
  }
  [void](Read-Host "`nPress Enter to close")
}
if ($MyInvocation.InvocationName -ne '.') { Start-Installer }

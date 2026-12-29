# Passes data to the mod: reads the shared memory of the game (read only) and the wheel buttons
# and writes one line to Scripts\telemetry.txt. No network access, nothing outside this folder is changed.
param([switch]$Auto) # -Auto = started by the mod, ends after the game
. (Join-Path $PSScriptRoot 'common.ps1')
$first = $false; $mutex = New-Object Threading.Mutex($true, 'Local\ACRLaunchControlHelper', [ref]$first)
if (-not $first) { Write-Host (T 'h_running'); exit 0 }
. (Join-Path $PSScriptRoot 'wheel.ps1')
$inv = [Globalization.CultureInfo]::InvariantCulture
$out = Join-Path $Root 'Scripts\telemetry.txt'; $aliveFile = Join-Path $Root 'Scripts\alive.txt'
$codes = @{ cycle = 0; asphalt = 1; gravel = 2; snow = 3 }
$presses = 0; $seq = 0; $mode = 0; $heldNow = 0 # heldNow = mode whose button is down right now (0 = none)
$pending = New-Object System.Collections.Queue; $hold = [DateTime]::MinValue
$started = [DateTime]::UtcNow; $nextCheck = [DateTime]::MinValue; $stamp = $null; $buttons = @{}; $fixed = @()

# every 2 s: changes from Setup are used without a restart
function Update-Buttons {
  $now = if (Test-Path -LiteralPath $ButtonFile) { (Get-Item -LiteralPath $ButtonFile).LastWriteTimeUtc } else { [DateTime]::MinValue }
  if ($now -eq $script:stamp) { return }
  $script:stamp = $now; $script:buttons = Read-Buttons
  $script:fixed = @($script:buttons.Keys | Where-Object { $codes[$script:buttons[$_]] -gt 0 })
  if ($script:buttons.Count) { Write-Host "`n$(T 'h_count' $script:buttons.Count)" } else { Write-Host "`n$(T 'h_nobuttons')" }
}
# The game is the process whose exe lies in a folder above this mod (...\Win64\Mods\LaunchControl or ...\Win64\ue4ss\Mods\LaunchControl).
$gameDirs = @(); $x = $Root; for ($i = 0; $i -lt 4 -and $x; $i++) { $x = [IO.Path]::GetDirectoryName($x); if ($x) { $gameDirs += $x } }
$game = $null; $gameSeen = $false; $goneAt = $null
function Find-Game {
  foreach ($p in Get-Process) {
    if ($p.Id -eq $PID) { continue }
    $path = $null; try { $path = $p.Path } catch { }
    if ($path -and $gameDirs -contains [IO.Path]::GetDirectoryName($path)) { return $p }
  }
}
# true once the game has ended. Follows the game process; if it cannot be found (for example a game
# started as administrator), falls back to alive.txt, which the mod refreshes every 5 s.
function Test-GameOver {
  if ($script:game) { try { if (-not $script:game.HasExited) { return $false } } catch { }; $script:game = $null }
  if ($script:gameSeen -or ([DateTime]::UtcNow - $started).TotalSeconds -lt 60) {
    $script:game = Find-Game
    if ($script:game) { $script:gameSeen = $true; $script:goneAt = $null; return $false }
  }
  if ($script:gameSeen) { # the launcher may hand over to another exe, so wait 10 s before giving up
    if (-not $script:goneAt) { $script:goneAt = [DateTime]::UtcNow }
    return ([DateTime]::UtcNow - $script:goneAt).TotalSeconds -ge 10
  }
  if (([DateTime]::UtcNow - $started).TotalMinutes -lt 5) { return $false }
  return -not (Test-Path -LiteralPath $aliveFile) -or ([DateTime]::UtcNow - (Get-Item -LiteralPath $aliveFile).LastWriteTimeUtc).TotalMinutes -gt 5
}
function Read-Name($v, $offset) {
  $raw = New-Object byte[] 66; [void]$v.ReadArray($offset, $raw, 0, 66)
  return ([Text.Encoding]::Unicode.GetString($raw).Split([char]0)[0] -replace '[^ -~]', '_' -replace ';', ' ').Trim()
}
$fs = [IO.File]::Open($out, 'Create', 'Write', 'ReadWrite')
$view = $null; $map = $null; $n = 0; $car = ''; $track = ''; $tyre = ''
try {
  while ($true) {
    if ([DateTime]::UtcNow -gt $nextCheck) {
      $nextCheck = [DateTime]::UtcNow.AddSeconds(2); Update-Buttons
      if (($Auto -or $view) -and (Test-GameOver)) {
        Write-Host "`n$(T 'h_end')"; if ($Auto) { break }
        # started by hand: let go of the game's memory and wait for the next game
        if ($view) { $view.Dispose(); $map.Dispose(); $view = $null; $map = $null }
        $started = [DateTime]::UtcNow; $gameSeen = $false; $goneAt = $null
      }
    }
    if (-not $view) {
      try {
        $map = [IO.MemoryMappedFiles.MemoryMappedFile]::OpenExisting('Local\acpmf_physics', 'Read'); $view = $map.CreateViewAccessor(0, 0, 'Read')
        Write-Host (T 'h_found'); if ($buttons.Count) { [void]@(Get-Presses) } # drop presses from before
      } catch { Write-Host (T 'h_wait'); Start-Sleep 2; continue }
    }
    if ($buttons.Count) {
      foreach ($p in @(Get-Presses)) { $c = $buttons[$p]; if ($c -eq 'launch') { $presses++ } elseif ($c) { $pending.Enqueue($codes[$c]) } }
      # one change per 50 ms so that the game sees every click of a rotary
      if ($pending.Count -gt 0 -and [DateTime]::UtcNow -gt $hold) { $mode = $pending.Dequeue(); $seq++; $hold = [DateTime]::UtcNow.AddMilliseconds(50) }
      $down = @(foreach ($k in $fixed) { if (Test-Held $k) { $codes[$buttons[$k]] } })
      if ($down.Count -eq 0) { $heldNow = 0 } elseif ($down -notcontains $heldNow) { $heldNow = $down[0] }
    } else { $heldNow = 0 }
    if ($n % 100 -eq 0) { # names of the car, stage and tyres
      try {
        $sm = [IO.MemoryMappedFiles.MemoryMappedFile]::OpenExisting('Local\acpmf_static', 'Read'); $sv = $sm.CreateViewAccessor(0, 0, 'Read')
        try { $car = Read-Name $sv 68; $track = Read-Name $sv 134; $tyre = Read-Name $sv 604 } finally { $sv.Dispose(); $sm.Dispose() }
      } catch { }
    }
    $boost = $view.ReadSingle(276)
    $p = $view.ReadInt32(0); $gas = $view.ReadSingle(4); $gear = $view.ReadInt32(16); $rpm = $view.ReadInt32(20); $kmh = $view.ReadSingle(28)
    $line = [string]::Format($inv, '{0};{1};{2:F1};{3};{4:F2};{5};{6:F2};{7};{8};{9};{10};{11};{12};E', $p, $rpm, $kmh, $gear, $gas, $presses, $boost, $car, $track, $tyre, $seq, $mode, $heldNow).PadRight(260) + "`n"
    $b2 = [Text.Encoding]::ASCII.GetBytes($line); $fs.Position = 0; $fs.Write($b2, 0, $b2.Length); $fs.Flush()
    if (++$n % 60 -eq 0) { Write-Host ("`r{0,6} rpm {1,6:F1} km/h  gear {2}  throttle {3:F2}  buttons {4}+{5}  {6} | {7}   " -f $rpm, $kmh, $gear, $gas, $presses, $seq, $car, $track) -NoNewline }
    Start-Sleep -Milliseconds 5
  }
} finally { if ($view) { $view.Dispose() }; if ($map) { $map.Dispose() }; $fs.Dispose(); $mutex.Dispose() }

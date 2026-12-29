# Setup: buttons, keys, test and diagnostic report. Changes only files in the folder "user".
param([switch]$Buttons) # -Buttons = only the two presses, used by the installer to change the buttons
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'common.ps1')
. (Join-Path $PSScriptRoot 'wheel.ps1')
if ($WheelOk) { [LC.Wheel]::ReadNames = $true }

function Read-Key { return [Console]::ReadKey($true) }
function Test-Key { return [Console]::KeyAvailable }
function Say($text, $color = 'Gray') { Write-Host $text -ForegroundColor $color }
function Ask($question) {
  Write-Host "$question $(T 'yn') " -NoNewline -ForegroundColor White
  while ($true) {
    $c = "$((Read-Key).KeyChar)".ToUpper()
    if ($c -eq 'N') { Write-Host $c; return $false }
    if ($c -eq 'Y') { Write-Host $c; return $true }
  }
}
function Pick($max) {
  Write-Host (T 'choose') -NoNewline -ForegroundColor White
  while ($true) { $c = "$((Read-Key).KeyChar)"; if ($c -match '^\d$' -and [int]$c -le $max) { Write-Host $c; return [int]$c } }
}
function Show-Press($press) {
  $id, $b = $press.Split(';'); $name = Get-DeviceName $id; if (-not $name) { $name = $id }
  return (T 'button' $name ([int]$b + 1))
}
function Show-Devices {
  $d = @(Get-Devices)
  if (-not $d.Count) { Say (T 'nodevice') Yellow; return }
  Say (T 'devices')
  foreach ($x in $d) { $id, $name, $count, $way = $x.Split('|'); Say "  $id  $name  $(if ($way -eq 'HID') { T 'nobuttons' $count } else { T 'fallback' })" }
}
function Show-Buttons {
  $b = Read-Buttons; Say (T 'current')
  if (-not $b.Count) { Say (T 'none') }
  foreach ($f in $Functions) { foreach ($k in $b.Keys) { if ($b[$k] -eq $f) { Say "  $(T $f): $(Show-Press $k)" } } }
}

# Waits for a press; returns @{ press; kind } or $null after a key on the keyboard.
# kind: position = stays down (rotary in a fixed position), pulse = under 60 ms (rotary), button = the rest
# A rotary turned by several clicks passes other positions on the way, so the press is chosen
# only after 250 ms without a new one: the last one that is still down, otherwise the last one.
function Wait-Press {
  if (-not $WheelOk) { Say (T 'blockedkeys') Yellow; return $null }
  [void]@(Get-Presses)
  while ($true) {
    if (Test-Key) { $script:lastKey = "$((Read-Key).Key)"; return $null }
    $p = @(Get-Presses)
    if ($p.Count) {
      $w = [Diagnostics.Stopwatch]::StartNew(); $order = @(); $from = @{}; $to = @{}; $last = 0
      while ($true) {
        foreach ($x in $p) { if (-not $from.ContainsKey($x)) { $order += $x }; $order = @($order | Where-Object { $_ -ne $x }) + $x; $from[$x] = $w.ElapsedMilliseconds; $to.Remove($x); $last = $w.ElapsedMilliseconds }
        foreach ($x in $order) { if (-not $to.ContainsKey($x) -and -not (Test-Held $x)) { $to[$x] = $w.ElapsedMilliseconds } }
        if ($w.ElapsedMilliseconds - $last -ge 250 -or $w.ElapsedMilliseconds -ge 3000) { break }
        Start-Sleep -Milliseconds 5; $p = @(Get-Presses)
      }
      $down = @($order | Where-Object { -not $to.ContainsKey($_) })
      if ($down.Count) {
        $t = $down[-1]
        while ((Test-Held $t) -and $w.ElapsedMilliseconds - $from[$t] -lt 1500) { Start-Sleep -Milliseconds 5; [void]@(Get-Presses) }
        $kind = if (Test-Held $t) { 'position' } else { 'button' }
      } else { $t = $order[-1]; $kind = if ($to[$t] - $from[$t] -lt 60) { 'pulse' } else { 'button' } }
      return @{ press = $t; kind = $kind }
    }
    Start-Sleep -Milliseconds 5
  }
}
# Assigns buttons to one function; adds them to $new, $taken = buttons that cannot be used
function Set-Function($name, $prompt, $new, $taken, [bool]$positions) {
  while ($true) {
    Say (T $prompt (T $name)) White
    $r = Wait-Press; if (-not $r) { return }
    $owner = if ($new.Contains($r.press)) { $new[$r.press] } else { $taken[$r.press] }
    if ($owner) {
      if ($positions -and $r.kind -eq 'pulse' -and $new.Contains($r.press) -and $owner -ne $name) { Say (T 'usedenc') Yellow }
      else { Say (T 'used' (Show-Press $r.press) (T $owner)) Yellow }
      continue
    }
    if ($r.kind -eq 'position' -and -not $positions) { Say (T 'isposition') Yellow; continue }
    $new[$r.press] = $name; $script:kinds += $r.kind
    Say "$(T 'ok' (Show-Press $r.press)) ($(T "kind_$($r.kind)"))" Green
    if ($r.kind -eq 'position' -or -not (Ask (T 'another'))) { return }
  }
}
# $names = functions that are being set again, @(name, prompt, may be a fixed position)
function Set-Group($replace, $steps) {
  $taken = @{}; $keep = [ordered]@{}; $new = [ordered]@{}; $script:kinds = @()
  $old = Read-Buttons; foreach ($k in $old.Keys) { if ($replace -notcontains $old[$k]) { $taken[$k] = $old[$k]; $keep[$k] = $old[$k] } }
  Say (T 'presskey')
  foreach ($s in $steps) { Set-Function $s[0] $s[1] $new $taken $s[2] }
  if (-not $new.Count) { Say (T 'unchanged'); return }
  foreach ($k in $new.Keys) { $keep[$k] = $new[$k] }
  Save-Buttons $keep; Say (T 'saved') Green
  if ($steps[-1][2] -and @($script:kinds | Where-Object { $_ -eq 'pulse' }).Count -ge 2) { Say (T 'pulsehint') Yellow }
}
function Set-Launch { Set-Group @('launch') @(, @('launch', 'press', $false)) }
function Set-Modes {
  Say (T 'modehow'); $c = Pick 3; if ($c -eq 0) { return }
  $one = , @('cycle', 'turnone', $false); $own = @('asphalt', 'turnpos', $true), @('gravel', 'turnpos', $true), @('snow', 'turnpos', $true)
  $steps = switch ($c) { 1 { , $one } 2 { , $own } 3 { , ($one + $own) } }
  Set-Group @('cycle', 'asphalt', 'gravel', 'snow') $steps
}
function Test-Buttons {
  $b = Read-Buttons; Say (T 'testintro') White; [void]@(Get-Presses)
  while (-not (Test-Key)) {
    foreach ($p in @(Get-Presses)) { if ($b.Contains($p)) { Say "  $(Show-Press $p) -> $(T $b[$p])" Green } else { Say "  $(Show-Press $p) ($(T 'nofunction'))" } }
    Start-Sleep -Milliseconds 10
  }
  [void](Read-Key)
}
function Set-Autostart {
  $Settings.autostart = if (Ask (T 'autoq')) { '1' } else { '0' }; Save-Settings
  Say (T $(if ($Settings.autostart -eq '1') { 'autoon' } else { 'autooff' })) Green
}
function Set-Keys {
  $names = 'key_launch', 'key_mode', 'key_gauge', 'key_dump', 'key_test'; $changed = $false
  while ($true) {
    Say (T 'keyintro'); for ($i = 0; $i -lt 5; $i++) { Say "  $($i + 1)  $(T $names[$i]): $($Settings[$names[$i]])" }
    $c = Pick 5; if ($c -eq 0) { break }
    $n = $names[$c - 1]; Write-Host (T 'newkey' (T $n)) -NoNewline -ForegroundColor White
    $k = "$((Read-Key).Key)"; Write-Host $k
    if ($k -eq 'Delete') { $k = 'off' } elseif ($k -notmatch '^F([1-9]|1[0-2])$') { Say (T 'keybad') Yellow; continue }
    if ($k -ne 'off' -and @($names | Where-Object { $_ -ne $n -and $Settings[$_] -eq $k }).Count) { Say (T 'keyused') Yellow; continue }
    $Settings[$n] = $k; Save-Settings; $changed = $true
  }
  if ($changed) { Say (T 'restart') Yellow }
}
# Diagnostic report. Leaves out player names and the Windows user name.
function Save-Report {
  $r = New-Object Collections.Generic.List[string]
  $r.Add("Launch Control $Version, $([DateTime]::Now.ToString('yyyy-MM-dd HH:mm'))")
  $r.Add("Windows $([Environment]::OSVersion.Version), PowerShell $($PSVersionTable.PSVersion), $($ExecutionContext.SessionState.LanguageMode)")
  $r.Add(''); $r.Add('DEVICES (id | name | buttons | way of reading)'); if (-not $WheelOk) { $r.Add('wheel reader could not start') }; Get-Devices | ForEach-Object { $r.Add($_) }; Get-Failed | ForEach-Object { $r.Add("skipped: $_") }
  $r.Add(''); $r.Add('BUTTONS'); $b = Read-Buttons; foreach ($k in $b.Keys) { $r.Add("$($b[$k]);$k") }
  $r.Add(''); $r.Add('SETTINGS'); foreach ($k in $Settings.Keys) { $r.Add("$k=$($Settings[$k])") }
  $r.Add("own config.lua: $(Test-Path -LiteralPath (Join-Path $UserDir 'config.lua'))")
  Say (T 'reportpress') White; $r.Add(''); $r.Add('PRESSES (ms;device;number from 0)'); [void]@(Get-Presses)
  $w = [Diagnostics.Stopwatch]::StartNew()
  while ($w.ElapsedMilliseconds -lt 10000) { foreach ($p in @(Get-Presses)) { $r.Add("$($w.ElapsedMilliseconds);$p"); Say "  $(Show-Press $p)" }; Start-Sleep -Milliseconds 5 }
  $r.Add(''); $r.Add('GAME')
  foreach ($m in 'physics', 'graphics', 'static') {
    try {
      $map = [IO.MemoryMappedFiles.MemoryMappedFile]::OpenExisting("Local\acpmf_$m", 'Read'); $v = $map.CreateViewAccessor(0, 0, 'Read')
      $x = switch ($m) {
        'physics' { "packet $($v.ReadInt32(0)), throttle $($v.ReadSingle(4)), gear $($v.ReadInt32(16)), rpm $($v.ReadInt32(20))" }
        'graphics' { "status $($v.ReadInt32(4)), session $($v.ReadInt32(8))" }
        'static' { "sessions $($v.ReadInt32(60)), cars $($v.ReadInt32(64))" }
      }
      $r.Add("${m}: $x"); $v.Dispose(); $map.Dispose()
    } catch { $r.Add("${m}: not available") }
  }
  $f = Join-Path $Root 'Scripts\telemetry.txt'; if (Test-Path -LiteralPath $f) { $r.Add("line: $("$(Get-Content -LiteralPath $f -TotalCount 1)".Trim())"); $r.Add("written: $((Get-Item -LiteralPath $f).LastWriteTime.ToString('HH:mm:ss'))") }
  $r.Add(''); $r.Add('UE4SS.log'); $dir = $Root
  for ($i = 0; $i -lt 4 -and $dir; $i++) {
    $f = Join-Path $dir 'UE4SS.log'
    if (Test-Path -LiteralPath $f) {
      $log = @(Get-Content -LiteralPath $f); $log | Where-Object { $_ -match 'UE4SS - v|Engine Version|EngineVersion' } | Select-Object -First 3 | ForEach-Object { $r.Add($_) }
      $log | Where-Object { $_ -match '\[LaunchControl\]|LaunchControl.*(error|\.lua)' } | Select-Object -Last 150 | ForEach-Object { $r.Add($_) }; break
    }
    $dir = [IO.Path]::GetDirectoryName($dir)
  }
  $u = $env:USERNAME
  $text = foreach ($l in $r) { if ($u) { $l -replace "(?i)(\\Users\\)$([regex]::Escape($u))", '$1<user>' } else { $l } }
  $f = Join-Path $UserDir 'report.txt'; $text | Set-Content -LiteralPath $f -Encoding UTF8; Say (T 'reportdone' $f) Green
}

# First run and "change the buttons" of the installer: two presses and done.
# A wheel button or F1 to F12 can be pressed; the menu for everything else opens when Setup is started again.
function Get-Assigned($f, $buttons) {
  $r = @(foreach ($k in $buttons.Keys) { if (($buttons[$k] -eq 'launch') -eq ($f -eq 'launch')) { Show-Press $k } })
  $key = $Settings[$(if ($f -eq 'launch') { 'key_launch' } else { 'key_mode' })]; if ($key -ne 'off') { $r += T 'keyboard' $key }
  return ($r -join ' + ')
}
function Start-Quick([bool]$again) {
  $old = Read-Buttons; $b = [ordered]@{}
  if (-not $again -and $old.Count) { $b = $old }
  else {
    if (-not $WheelOk) { Say (T 'blocked') Yellow } elseif (-not @(Get-Devices).Count) { Say (T 'nodevice') Yellow }
    foreach ($s in @('launch', 'quick1', 'key_launch'), @('cycle', 'quick2', 'key_mode')) {
      while ($true) {
        Say (T $s[1] (Get-Assigned $s[0] $old)) White
        $script:lastKey = ''
        if ($WheelOk) { $r = Wait-Press } else { $r = $null; $script:lastKey = "$((Read-Key).Key)" }
        if ($r) {
          if ($b.Contains($r.press)) { Say (T 'used' (Show-Press $r.press) (T $b[$r.press])) Yellow; continue }
          if ($r.kind -eq 'position') { Say (T 'quickpos') Yellow; continue }
          $b[$r.press] = $s[0]; Say (T 'ok' (Show-Press $r.press)) Green; break
        }
        if ($lastKey -eq 'Enter') { # the function keeps what it has
          foreach ($k in @($old.Keys)) { if (($old[$k] -eq 'launch') -eq ($s[0] -eq 'launch') -and -not $b.Contains($k)) { $b[$k] = $old[$k] } }
          break
        }
        if ($lastKey -notmatch '^F([1-9]|1[0-2])$') { Say (T 'quickkey') Yellow; continue }
        if ($s[0] -eq 'cycle' -and $Settings.key_launch -eq $lastKey) { Say (T 'keyused') Yellow; continue }
        # a key used by another function: the two functions swap their keys
        foreach ($k in 'key_launch', 'key_mode', 'key_gauge', 'key_dump', 'key_test') { if ($k -ne $s[2] -and $Settings[$k] -eq $lastKey) { $Settings[$k] = $Settings[$s[2]] } }
        $Settings[$s[2]] = $lastKey; Say (T 'ok' (T 'keyboard' $lastKey)) Green; break
      }
    }
    Save-Buttons $b
  }
  if (-not $again) { $Settings.autostart = '1' }; Save-Settings
  Say (T 'done' (Get-Assigned 'launch' $b) (Get-Assigned 'cycle' $b)) Cyan
}
function Start-Setup {
  $isNew = -not (Test-Path -LiteralPath $SettingsFile)
  [void]@(Get-Presses); Start-Sleep -Milliseconds 500; [void]@(Get-Presses)
  if (Test-Path -LiteralPath (Join-Path $Root 'keys-user.txt')) { Say (T 'launcherkeys') Yellow }
  if ($isNew -or $Buttons) { Start-Quick (-not $isNew); return }
  Say "$(T 'title') $Version" Cyan; Show-Devices
  while ($true) {
    Write-Host ''; Show-Buttons; Say (T 'menu')
    switch (Pick 7) {
      0 { return } 1 { Set-Launch } 2 { Set-Modes } 3 { Show-Devices; Test-Buttons } 4 { Set-Keys } 5 { Set-Autostart } 6 { Save-Report }
      7 { if (Ask (T 'sure')) { Save-Buttons @{}; Say (T 'saved') Green } }
    }
  }
}
if ($MyInvocation.InvocationName -ne '.') { Start-Setup }

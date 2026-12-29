-- Launch Control for Assetto Corsa Rally (UE4SS Lua mod)
-- Buttons and keys are set in Setup.cmd. Your own values go to user\config.lua.
local VERSION = "1.2"
local here = debug.getinfo(1, "S").source:gsub("^@", ""):match("^(.*[/\\])") or ""
local user = here .. "../user/"
local function log(s) print("[LaunchControl] " .. tostring(s) .. "\n") end
local function read(path) local f = io.open(path, "r"); if not f then return end; local s = f:read("a"); f:close(); return s end

-- default settings + user\config.lua + user\settings.txt
local cfg, logic = dofile(here .. "config.lua"), dofile(here .. "logic.lua")
if read(user .. "config.lua") then
  local good, own = pcall(dofile, user .. "config.lua")
  if good and type(own) == "table" then
    local cars = {}
    for _, c in ipairs(own.cars or {}) do cars[#cars + 1] = c end
    for _, c in ipairs(cfg.cars) do cars[#cars + 1] = c end
    for name, s in pairs(own.surfaces or {}) do if cfg.surfaces[name] then for k, v in pairs(s) do cfg.surfaces[name][k] = v end end end
    local control = {} -- like cars: the player's entries come before the built-in ones
    for _, c in ipairs(own.control or {}) do control[#control + 1] = c end
    for _, c in ipairs(cfg.control or {}) do control[#control + 1] = c end
    for k, v in pairs(own) do if k ~= "cars" and k ~= "surfaces" and k ~= "control" then cfg[k] = v end end
    cfg.cars, cfg.control = cars, control; log("user\\config.lua loaded")
  else log("user\\config.lua is not valid and was ignored: " .. tostring(own)) end
end
local set = { autostart = "0", key_launch = "F7", key_mode = "F6", key_gauge = "F5", key_dump = "F8", key_test = "F9" }
for k, v in (read(user .. "settings.txt") or ""):gmatch("([%w_]+)%s*=%s*([%w_]+)") do set[k] = v end

-- Keys: a choice made in ACR Launcher wins, then the one from Setup.cmd, then the default
local keys = dofile(here .. "keys.lua")
local function chosen(name) return set[name] == "off" and "NONE" or set[name] end
keys.setup("LaunchControl", {
  { "launch", chosen("key_launch"), "Launch control on/off" },
  { "mode", chosen("key_mode"), "Next mode: asphalt, gravel, snow" },
  { "asphalt", "NONE", "Asphalt mode" },
  { "gravel", "NONE", "Gravel mode" },
  { "snow", "NONE", "Snow mode" },
  { "gear_search", chosen("key_gauge"), "Search the gear display, only if L does not appear" },
  { "details", chosen("key_dump"), "Write details to UE4SS.log" },
  { "throttle_test", chosen("key_test"), "Throttle test: full throttle in neutral, the revs drop for 2 s" },
}, true)

local lc, test_until, last = logic.new(cfg), 0, os.clock()
-- user\learned.txt: throttle that held the launch rpm of a car last time, "car and rpm=throttle". The first launch after a game start begins with it.
local learned_saved = {}
for k, v in (read(user .. "learned.txt") or ""):gmatch("([^\r\n=]+)=([%d%.]+)") do
  local n = tonumber(v); if n and n > 0.05 and n < 0.95 then lc.learned[k], learned_saved[k] = n, n end
end
local function save_learned()
  local changed = false
  for k, v in pairs(lc.learned) do if math.abs(v - (learned_saved[k] or 0)) > 0.004 then changed = true end end
  if not changed then return end
  local keys = {}; for k in pairs(lc.learned) do if not k:find("[=\r\n]") then keys[#keys + 1] = k end end; table.sort(keys)
  local f = io.open(user .. "learned.txt", "w"); if not f then return end
  for _, k in ipairs(keys) do f:write(string.format("%s=%.3f\n", k, lc.learned[k])); learned_saved[k] = lc.learned[k] end
  f:close()
end
local overlay = dofile(here .. "debug.lua").new(here, VERSION, read(user .. "config.lua") ~= nil)
local told = {}
local function complain(e) e = tostring(e); if not told[e] then told[e] = true; log("error: " .. e) end end -- each error only once
local gear = dofile(here .. "gear.lua").new(user .. "gauges.txt", log)
local function ok(o) return o ~= nil and o:IsValid() end
local function live(class)
  for _, o in ipairs(FindAllOf(class) or {}) do if ok(o) and not o:GetFullName():find("Default__") then return o end end
end

local action, subsystem, said
local function find()
  if not ok(subsystem) then subsystem = live("EnhancedInputLocalPlayerSubsystem") end
  if not ok(action) then
    action = nil
    for _, a in ipairs(FindAllOf("InputAction") or {}) do if ok(a) and a:GetFName():ToString() == cfg.action then action = a; break end end
  end
  return ok(subsystem) and ok(action)
end

-- Cutting the throttle: the action is switched to adding up its inputs and a negative value is added to the pedal.
local original
local function restore()
  if original == nil then return end
  if ok(action) then pcall(function() action.AccumulationBehavior = original end) end
  original = nil
end
local function reduce(v)
  if not find() then if not said then said = true; log("not found: input subsystem or " .. cfg.action) end; return end
  local vec = { X = -v, Y = 0.0, Z = 0.0 }
  local good, e = pcall(function()
    if original == nil then original = action.AccumulationBehavior end
    if action.AccumulationBehavior ~= 1 then action.AccumulationBehavior = 1 end -- 1 = Cumulative; checked every frame, without it the cut does nothing
    subsystem:InjectInputVectorForAction(action, vec, {}, {})
  end)
  if not good then -- the function belongs to an interface, try to call it directly
    good, e = pcall(function()
      StaticFindObject("/Script/EnhancedInput.EnhancedInputSubsystemInterface:InjectInputVectorForAction")(subsystem, action, vec, {}, {})
    end)
  end
  if not good and not said then said = true; log("cutting the throttle failed: " .. tostring(e)) end
end

-- true in a network session. Leaderboard events run as a normal offline world, so they cannot be recognised here.
local function online()
  if cfg.offline_only == false then return false end
  local good, alone = pcall(function() return StaticFindObject("/Script/Engine.Default__KismetSystemLibrary"):IsStandalone(live("PlayerController")) end)
  if not good or type(alone) ~= "boolean" then complain("online check not available: " .. tostring(alone)); return false end
  return not alone
end

-- handbrake position as the game shows it (0 = released), nil = cannot be read
local race, race_at = nil, -10
local pulled, released = false, nil -- pulled when arming; time when it was released
local function handbrake(now)
  local good, v = pcall(function()
    if not ok(race) then
      race = nil; if now - race_at < 1 then return end
      race_at = now
      for _, o in ipairs(FindAllOf("ViewmodelRace") or {}) do if ok(o) and o:GetFullName():find("UIViewmodelManager", 1, true) then race = o; break end end
    end
    return race and race.Handbrake
  end)
  return good and tonumber(v) or nil
end

local function telemetry()
  local f = io.open(here .. "telemetry.txt", "r"); if not f then return end
  local l = f:read("l"); f:close(); return logic.parse(l)
end
local alive_at = -100
local function alive(now) -- tells the helper that the game is still running
  if now - alive_at < 5 then return end
  alive_at = now; local f = io.open(here .. "alive.txt", "w"); if f then f:write(os.time()); f:close() end
end

local was, pressed, want, test_now = "off", logic.button(), false, false
local preset, meter, car = logic.presets(cfg), logic.meter(), nil
local order = { "asphalt", "gravel", "snow" }
local permitted = false
local mode_pressed = logic.button("seq")
local manual, next_mode, surface, track = nil, false, nil, nil
local key_mode = false -- mode asked for by a key: 0 next, 1 to 3 a given mode
local flash, flash_until = nil, 0 -- short message on the dash
local function show(text, now, time) flash, flash_until = text, now + time end
-- picks the settings for the car and mode; not called while holding rpm or launching
-- asked = 0 next mode, 1 to 3 a given mode, false = no change
local function choose(d, now, asked)
  if d.track ~= track then track = d.track; if cfg.auto_surface ~= false then manual = nil end end
  if order[d.held] then -- a rotary in a fixed position wins over the stage name and the keyboard
    asked = order[d.held] ~= surface and d.held or false; manual = order[d.held]
  end
  if asked then
    if asked == 0 then
      for i, n in ipairs(order) do if n == surface then asked = i % #order + 1; break end end
    end
    manual = order[asked] or order[1]
  end
  local s, why = logic.surface(cfg, d.track, d.tyre)
  if manual then s, why = manual, "manual"
  elseif cfg.auto_surface == false then s, why = cfg.default_surface, "default" end
  if asked or d.car ~= car or s ~= surface then
    car, surface = d.car, s
    local m = preset(car, s)
    permitted = m ~= nil or cfg.only_listed == false
    if not permitted then log("car: " .. car .. ", not in the list of cars with launch control, stays off"); return end
    log("car: " .. car .. " (" .. (m and "preset " .. m or "common values") .. "), mode: " .. s .. " (" .. why .. "), launch at "
      .. cfg.target_rpm .. " rpm, gear " .. table.concat(cfg.gears, " or "))
    if asked then show(cfg.letter, now, 2) end
  end
end

-- user\starts.csv
local used = {} -- mode and rpm the start began with
local head = { "date", "car", "target rpm", "average rpm", "min", "max", "boost", "0-50 km/h", "0-100 km/h", "mode", "gear", "stage" }
local function csv(r, d)
  local function row(fields)
    local out = {}
    for i, v in ipairs(fields) do
      v = v:gsub("^(%d+),(%d+)$", "%1.%2")
      out[i] = v:gsub(",", " ")
    end
    return table.concat(out, ",") .. "\n"
  end
  local old = read(user .. "starts.csv")
  if not old or old:match("^[^\n]*\n?") ~= row(head) then -- new file or one of an older version
    local out, first, sep = { row(head) }, true, nil
    for l in (old or ""):gmatch("[^\r\n]+") do
      if first then first = false; sep = l:find(";", 1, true) and ";" or ","
      else local t = {}; for v in (l .. sep):gmatch("(.-)" .. sep) do t[#t + 1] = v end; out[#out + 1] = row(t) end
    end
    local f = io.open(user .. "starts.csv", "w"); if not f then return end
    f:write(table.concat(out)); f:close()
  end
  local f = io.open(user .. "starts.csv", "a"); if not f then return end
  local function n(x, k) return x and string.format("%." .. k .. "f", x) or "" end
  f:write(row({ os.date("%Y-%m-%d %H:%M:%S"), d.car, n(used.rpm, 0), n(r.rpm, 0), n(r.lo, 0), n(r.hi, 0), n(r.boost, 2), n(r.t50, 2), n(r.t100, 2), used.surface or "", n(r.gear - cfg.gear_offset, 0), d.track })); f:close()
end
local function label(d) -- gear from the telemetry as the display shows it
  local n = d.gear - cfg.gear_offset
  return n < 0 and "R" or n == 0 and "N" or tostring(math.floor(n))
end
-- The same wheel button can be set in Setup (read by the helper) and in ACR Launcher (read by the game).
-- One press then arrives twice: the second one, from the other source, is ignored.
local last_press = {}
local function twice(what, source, now)
  local p = last_press[what]
  if p and p.source ~= source and now - p.at < 0.3 then return true end
  last_press[what] = { source = source, at = now }; return false
end
-- The cut is added to the pedal in every frame. If this code ran twice in one frame, the throttle would be cut twice, so a second run is skipped.
local lib, frame_was, frame_at, repeats, no_frames = nil, nil, 0, 0, false
local function repeated(now)
  if no_frames then return false end
  local good, n = pcall(function() lib = ok(lib) and lib or StaticFindObject("/Script/Engine.Default__KismetSystemLibrary"); return tonumber(lib:GetFrameCount()) end)
  if not good or not n then no_frames = true; log("frame counter not available: " .. tostring(n)); return false end
  if n ~= frame_was then frame_was, frame_at = n, now; return false end
  if now - frame_at > 0.5 then no_frames = true; log("frame counter stands still, not used"); return false end
  repeats = repeats + 1; if repeats == 1 or repeats == 1000 then log("the mod was called " .. repeats .. "x again in the same frame, skipped") end
  return true
end
-- Only one Launch Control may work: the one started last. An older one (a copy of the folder, mods loaded again) stops.
local me, given_way = tostring(os.time()) .. "-" .. tostring(math.random(1000000)) .. "-" .. tostring({}), false
local function shared(value)
  local good, v = pcall(function()
    if value then ModRef:SetSharedVariable("ACRLaunchControlOwner", value) end
    return ModRef:GetSharedVariable("ACRLaunchControlOwner")
  end)
  if not good and value then log("check for a second copy not available: " .. tostring(v)) end
  return good and v or nil
end
do local before = shared(); if before then log("another Launch Control was already loaded, it stops now") end; shared(me) end
local owner_at = 0
local names = { off = "off", armed = "ARMED, waiting for full throttle", hold = "full throttle, holding rpm", go = "launching, limit rising" }
local function frame()
  local now = os.clock()
  if given_way or repeated(now) then return end
  if now - owner_at > 0.5 then
    owner_at = now; local owner = shared()
    if owner and owner ~= me then given_way = true; restore(); log("a newer copy of Launch Control is running, this one (" .. here .. ") stopped"); return end
  end
  local dt = math.min(now - last, 0.1); last = now
  alive(now)
  local d = telemetry()
  if key_mode then
    if not twice("mode", "key", now) then next_mode = key_mode end
    key_mode = false
  end
  if mode_pressed(d) and not twice("mode", "helper", now) then next_mode = d.cmd end
  if lc.state == "off" or lc.state == "armed" then -- during a start the choice waits until it ends
    local asked = next_mode; next_mode = false
    if d and d.car ~= "" then choose(d, now, asked) end
    if lc.state == "armed" and not permitted then lc:toggle() end
  end
  local by_key, by_helper = want, pressed(d); want = false
  if by_key and twice("launch", "key", now) then by_key = false end
  if by_helper and twice("launch", "helper", now) then by_helper = false end
  if by_key or by_helper then
    said = false
    local why
    if lc.state == "off" and d and not permitted then why = "this car is not in the list of cars with launch control"
    elseif lc.state == "off" and online() then why = "network session, launch control works offline only"
    elseif lc.state == "off" and cfg.need_handbrake ~= false then
      local h = handbrake(now); log("handbrake: " .. (h and string.format("%.2f", h) or "cannot be read, not required"))
      pulled, released = h ~= nil and h >= cfg.handbrake_on, nil
      if h and not pulled then why = "pull the handbrake first" end
    end
    if why then show("-", now, 1) else why = lc:toggle(d) end
    if why then log("cannot arm: " .. why) end
  end
  if test_now then
    test_now, said = false, false
    if d and d.gas >= cfg.full_gas and d.speed < cfg.move_kmh then test_until = now + 2; log("test: cutting throttle, rpm " .. d.rpm)
    else log("test: hold full throttle in neutral first (the game reports throttle " .. (d and d.gas or "nothing") .. ")") end
  end
  -- armed, but not at full throttle: releasing the handbrake cancels; at full throttle it is the start itself
  if lc.state == "armed" and pulled and cfg.need_handbrake ~= false then
    local h = handbrake(now)
    if h and h < cfg.handbrake_on / 2 then
      released = released or now
      if now - released > 0.2 and d and d.gas < cfg.full_gas then lc:toggle(); log("handbrake released before the start") end
    else released = nil end
  else released = nil end
  local cut = lc:step(d, dt)
  if lc.state == "hold" and was ~= "hold" then used = { rpm = cfg.target_rpm, surface = surface } end
  if lc.state ~= was then
    if was == "hold" then local g, e = pcall(save_learned); if not g then complain(e) end end
    was = lc.state; log(names[was])
  end
  local r = meter(lc.state, d, now)
  if r then
    log(string.format("start: %.0f rpm, boost %.2f, 0-50 in %.2f s, 0-100 in %s", r.rpm, r.boost, r.t50, r.t100 and string.format("%.2f s", r.t100) or "-"))
    local g, e = pcall(csv, r, d); if not g then complain(e) end
  end
  if now < test_until then cut = 0.5; if d and d.gas < 0.2 then test_until = 0; cut = nil end
  elseif test_until > 0 then log("test: done, rpm " .. (d and d.rpm or "?")); test_until = 0 end
  if lc.measured then
    log(string.format("throttle test: a cut of 50 %% worked %.2f times%s", lc.measured, lc.k ~= 1 and ", the cut is divided by it" or "")); lc.measured = nil
  end
  if cut then reduce(cut / (lc.state == "off" and 1 or lc.k)) else restore() end
  do local g, e = pcall(overlay, now, lc, d, cut, cfg, surface, repeats); if not g then complain(e) end end
  -- the display comes after the rpm control, so an error in it cannot stop the control
  local sign = cfg.gear_label
  if lc.state == "hold" and (cfg.blink_hz or 0) > 0 and (now * cfg.blink_hz) % 1 >= 0.5 then sign = " " end
  local flashing = now < flash_until and (lc.state == "off" or lc.state == "armed")
  local g, e = pcall(gear.show, gear, flashing and flash or lc.state ~= "off" and sign or nil, d and label(d)); if not g then complain(e) end
  if d and d.car ~= "" and lc.state == "off" and not flashing then
    local g, e = pcall(gear.auto, gear, d.car, label(d), d.speed < 1, now); if not g then complain(e) end
  end
end
local function safe() local g, e = pcall(frame); if not g then pcall(restore); complain(e) end end

local function dump()
  for _, c in ipairs({ "InputAction", "EnhancedInputLocalPlayerSubsystem", "EnhancedPlayerInput", "PlayerController", "GameModeBase", "GameStateBase" }) do
    for _, o in ipairs(FindAllOf(c) or {}) do if ok(o) then log(c .. ": " .. o:GetFullName()) end end
  end
  log("network session: " .. tostring(online()))
  pcall(gear.dump, gear)
  local d = telemetry(); log(d and ("telemetry: " .. d.rpm .. " rpm, " .. d.speed .. " km/h, gear " .. d.gear .. ", throttle " .. d.gas .. ", boost " .. d.boost .. ", car " .. d.car .. ", stage " .. d.track .. ", tyres " .. (d.tyre ~= "" and d.tyre or "not reported")) or "telemetry: nothing")
end
keys.bind("launch", function() want = true end)
keys.bind("mode", function() key_mode = 0 end)
for i, name in ipairs(order) do keys.bind(name, function() key_mode = i end) end
keys.bind("gear_search", function() ExecuteInGameThread(function() local g, e = pcall(gear.learn, gear); if not g then complain(e) end end) end)
keys.bind("details", function() ExecuteInGameThread(function() local g, e = pcall(dump); if not g then complain(e) end end) end)
keys.bind("throttle_test", function() test_now = true end)
log("keys: launch control " .. keys.label("launch") .. ", mode " .. keys.label("mode"))

if LoopInGameThreadAfterFrames then LoopInGameThreadAfterFrames(1, safe)
else
  local busy = false
  LoopAsync(12, function()
    if not busy then busy = true; ExecuteInGameThread(function() safe(); busy = false end) end
    return false
  end)
end
log("loaded, version " .. VERSION)
if set.autostart == "1" then -- chosen by the player in Setup.cmd; a second helper closes itself
  local g, e = pcall(os.execute, 'start "ACR Launch Control" /min powershell -NoProfile -ExecutionPolicy Bypass -File "' .. (here .. "../tools/helper.ps1"):gsub("/", "\\") .. '" -Auto')
  log(g and "helper started" or "helper could not be started, use Start helper.cmd: " .. tostring(e))
else log("automatic start is off, run Start helper.cmd before driving") end

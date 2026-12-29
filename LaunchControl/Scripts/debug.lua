-- Data for the mod DebugOverlay: written into debug.txt only while the overlay runs. It only reads, the control of the revs does not depend on it.
local M = {}
function M.new(here, version, own_config)
  local on, look_at, write_at, race, race_at = false, 0, 0, nil, -10
  local was, breaks, note, last_cut = "off", 0, "-", 0
  local function ok(o) return o ~= nil and o:IsValid() end
  local function shown(k) -- a value the game shows, -1 = cannot be read
    local good, v = pcall(function() return race and race[k] end)
    return good and tonumber(v) or -1
  end
  local function find(now)
    if ok(race) then return end
    race = nil; if now - race_at < 1 then return end
    race_at = now
    for _, o in ipairs(FindAllOf("ViewmodelRace") or {}) do if ok(o) and o:GetFullName():find("UIViewmodelManager", 1, true) then race = o; return end end
  end
  -- called at the end of every frame, after the throttle was cut
  return function(now, lc, d, cut, cfg, surface, repeats)
    if now >= look_at then
      look_at = now + 2; local f = io.open(here .. "../../DebugOverlay/on.txt", "r"); on = f ~= nil; if f then f:close() end
    end
    if not on then was = lc.state; return end
    if lc.state ~= was then -- why did the holding end?
      if was == "off" then breaks, note = 0, "-"
      elseif was == "hold" and lc.state == "armed" then
        breaks = breaks + 1; note = string.format("released? gas %.2f + cut %.2f", d and d.gas or -1, last_cut)
      elseif was == "hold" and lc.state == "off" then note = "switched off while holding"
      elseif was == "hold" and lc.state == "go" then note = string.format("start, the car moves at %.1f km/h", d and d.speed or -1) end
      was = lc.state
    end
    last_cut = cut or 0
    if not d or now < write_at then return end
    write_at = now + 0.03; find(now)
    local f = io.open(here .. "debug.txt", "w"); if not f then return end
    f:write(string.format("%s;%.0f;%.0f;%.3f;%.3f;%d;%.3f;%.0f;%d;%.1f;%s;%s;%s;%.2f;%.2f;%.2f;%d;%s;E\n", lc.state, d.rpm, cfg.target_rpm, d.gas, cut or 0, lc.near and 1 or 0,
      lc.learned[(d.car or "") .. cfg.target_rpm] or 0, lc.rate or 0, d.gear, d.speed, string.format("%s cut x%.2f%s%s", version, lc.k or 1, (repeats or 0) > 0 and " 2 calls" or "", own_config and " own" or ""), tostring(surface or "?"), ((d.car or "?"):gsub(";", " ")),
      shown("Handbrake"), shown("ControlStatusClutch"), shown("ControlStatusBrake"), breaks, note)); f:close()
  end
end
return M

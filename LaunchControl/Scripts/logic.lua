-- Pure logic, no game calls.
-- off, armed = waiting for full throttle, hold = full throttle, rpm held at the target,
-- go = launching, the rpm limit rises until off_kmh
local M = {}
function M.new(c)
  local s = { state = "off", i = 0, stale = 0, time = 0, cuts = {}, rate = 0, since = 0, learned = {} }
  local function allowed(d) for _, g in ipairs(c.gears) do if d.gear == g + c.gear_offset then return true end end return false end
  local function free() s.i, s.cuts, s.near, s.calm = 0, {}, nil, 0 end
  -- remembers the throttle cut of the last 0.15 s (at least 5 frames), the game reports throttle with a delay
  local function remember(cut)
    table.insert(s.cuts, { at = s.time, cut = cut })
    while #s.cuts > 5 and s.time - s.cuts[1].at > 0.15 do table.remove(s.cuts, 1) end
  end
  -- returns the reason for refusing, or nil
  function s:toggle(d)
    if self.state ~= "off" then self.state = "off"; free(); return nil end
    if not d then return "no telemetry, is the helper running? (Start helper.cmd)" end
    if not allowed(d) then return "the selected gear is not allowed for this mode (the game reports " .. d.gear .. ")" end
    if d.speed > c.move_kmh then return "the car is moving" end
    self.state, self.stale, self.last, self.d, self.out = "armed", 0, d.packet, d, 0; free()
  end
  -- returns how much throttle to cut (0..1), or nil = do nothing
  function s:step(d, dt)
    if self.state == "off" then return nil end
    self.time = self.time + dt
    self.since = self.since + dt
    if not d or d.packet == self.last then self.stale = self.stale + dt
    else -- rate = how fast the revs change, rpm per second
      if self.d and self.since < 0.2 then self.rate = self.rate + ((d.rpm - self.d.rpm) / self.since - self.rate) * 0.5 else self.rate = 0 end
      self.stale, self.last, self.d, self.since = 0, d.packet, d, 0
    end
    d = self.d
    local moving = d.speed > c.move_kmh
    if self.state == "armed" and not moving and not allowed(d) then -- a gear change passes through neutral for a moment
      self.out = self.out + dt
      if self.out < 0.6 and self.stale <= 0.3 then return nil end
    else self.out = 0 end
    local shifted = self.state == "go" and d.gear ~= self.gear
    if self.stale > 0.3 or shifted or not allowed(d) or d.speed >= c.off_kmh or (moving and self.state == "armed") then self.state = "off"; free(); return nil end
    if self.state == "armed" then
      if d.gas < c.full_gas then return nil end
      self.state = "hold"; free()
    end
    -- the game reports throttle after the cut; real pedal = reported throttle + recent cut
    local cut = 0; for _, v in ipairs(self.cuts) do cut = math.max(cut, v.cut) end
    if d.gas + cut < c.release_gas then self.state = moving and "off" or "armed"; free(); return nil end
    if moving then
      if self.state == "hold" then self.state, self.t, self.gear = "go", 0, d.gear end
      self.t = self.t + dt
      if self.t > c.go_seconds then self.state = "off"; free(); return nil end
      -- full throttle below the limit so the engine does not bog down, cut above it
      local limit = c.target_rpm + (c.end_rpm - c.target_rpm) * (d.speed - c.move_kmh) / (c.off_kmh - c.move_kmh)
      local u = math.max(0, math.min(1, 1 - (d.rpm - (limit - 200)) / 1000))
      remember(1 - u)
      return 1 - u
    end
    self.state = "hold"
    self.clock = (self.clock or 0) + dt
    local e = c.target_rpm - d.rpm
    -- full throttle until the revs are about to reach the target, then the controller takes over;
    -- it starts with the throttle that held these revs last time, so the revs do not overshoot into the limiter
    local key = (d.car or "") .. c.target_rpm
    if not self.near and d.rpm + self.rate * c.lead >= c.target_rpm then self.near = 0; self.i = (self.learned[key] or math.max(0.2, math.min(0.9, (c.target_rpm - 1200) / c.free_rpm))) - c.base_gas end
    local u = 1
    if self.near then
      self.near = self.near + dt
      local p = c.base_gas + e * c.kp - self.rate * c.kd
      local ki = self.near < c.settle and c.ki_fast or c.ki
      -- the correction waits while the revs are still on their way to the target
      local coming = e * self.rate > 0 and math.abs(self.rate) > c.coming
      if not coming and (p + self.i < 1 or e < 0) and (p + self.i > 0 or e > 0) then self.i = math.max(-c.base_gas, math.min(1 - c.base_gas, self.i + e * ki * dt)) end
      u = math.max(0, math.min(1, p + self.i))
      self.calm = math.abs(e) < 40 and self.calm + dt or 0
      if self.calm > 0.3 then self.learned[key] = c.base_gas + self.i end
    end
    if (c.pulse or 0) > 0 and math.abs(e) < 400 then -- limiter pulsing
      u = math.max(0, math.min(1, u + ((self.clock * c.pulse_hz) % 1 < 0.5 and c.pulse or -c.pulse)))
    end
    remember(1 - u)
    return 1 - u
  end
  return s
end
function M.parse(line)
  local p, r, v, g, a, n, b, car, track, tyre, seq, cmd, held = (line or ""):match("^(%-?%d+);(%-?%d+);(%-?[%d%.]+);(%-?%d+);(%-?[%d%.]+);(%d+);(%-?[%d%.]+);([^;]*);([^;]*);([^;]*);(%d+);(%d+);(%d*);?E")
  if p then return { packet = tonumber(p), rpm = tonumber(r), speed = tonumber(v), gear = tonumber(g), gas = tonumber(a), presses = tonumber(n), boost = tonumber(b), car = car, track = track, tyre = tyre, seq = tonumber(seq), cmd = tonumber(cmd), held = tonumber(held) or 0 } end
end
-- surface from the fitted tyres (if the game reports them), otherwise from the stage name; returns surface and reason
function M.surface(c, track, tyre)
  tyre, track = (tyre or ""):lower(), (track or ""):lower()
  if tyre:find("gravel") then return "gravel", "tyres " .. tyre end
  if tyre:find("snow") then return "snow", "tyres " .. tyre end
  if tyre:find("tarmac") then return "asphalt", "tyres " .. tyre end
  for name, s in pairs(c.surfaces) do
    for _, t in ipairs(s.tracks) do if track:find(t, 1, true) then return name, "stage " .. track end end
  end
  return c.default_surface, "unknown stage '" .. track .. "'"
end
-- applies the values for a car and surface; returns the matched car, or nil = common values
function M.presets(c)
  local base = {}; for k, v in pairs(c) do base[k] = v end
  local function car(name)
    for k in pairs(c) do c[k] = nil end
    for k, v in pairs(base) do c[k] = v end
    for _, p in ipairs(base.cars or {}) do
      if name:lower():find(p.match) then for k, v in pairs(p) do if k ~= "match" then c[k] = v end end; return p.match end
    end
  end
  return function(name, surface)
    local m, s = car(name), base.surfaces[surface]
    for k, v in pairs(s) do if k ~= "rpm_add" and k ~= "end_add" and k ~= "tracks" then c[k] = v end end
    if c.rpm and c.rpm[surface] then c.target_rpm = c.rpm[surface] -- the car has its own rpm for this surface
    else c.target_rpm, c.end_rpm = c.target_rpm + s.rpm_add, c.end_rpm + s.end_add end
    return m
  end
end
-- measures a start: average held rpm, boost and 0-50 / 0-100 times from the first movement
-- only a start that went through the launch phase (go) counts
function M.meter()
  local function empty() return { k = 0, sum = 0, boost = 0 } end
  local m = empty()
  return function(state, d, now)
    if not d then return end
    if state == "armed" or (state == "off" and not m.went) then m = empty(); return end
    if state == "go" and m.at then m.went = true end
    if state == "hold" and d.speed <= 1 then
      if m.went then m = empty() end
      m.from = m.from or now
      if now - m.from >= 1 then -- leave out the first second (rpm rising)
        m.k, m.sum = m.k + 1, m.sum + d.rpm
        m.lo, m.hi = math.min(m.lo or d.rpm, d.rpm), math.max(m.hi or d.rpm, d.rpm)
      end
      m.last, m.boost, m.gear, m.at = d.rpm, d.boost, d.gear, now
      return
    end
    if not m.went then return end
    local t = now - m.at
    if d.speed >= 50 and not m.t50 then m.t50 = t end
    if d.speed >= 100 or t > 15 or (m.t50 and d.speed < 30) then
      local r = m; m = empty()
      r.t100 = d.speed >= 100 and t or nil
      if r.t50 then r.rpm = r.k > 0 and r.sum / r.k or r.last; return r end
    end
  end
end
-- true when a button press was added since the last read; the first read does not count
function M.button(field)
  field = field or "presses"
  local seen
  return function(d)
    if not d then return false end
    local hit = seen ~= nil and d[field] > seen
    seen = d[field]
    return hit
  end
end
return M

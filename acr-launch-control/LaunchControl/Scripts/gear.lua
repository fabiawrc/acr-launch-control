-- Shows "L" instead of the gear. The gear text fields are found automatically:
-- 1) when arming, by the name WB_Gauge<Car>_C/...Gear... if the field shows N, R or a digit
--    (elsewhere the name must contain "gear" and the text must match the telemetry),
-- 2) when shifting while standing, by the text that changed exactly like the gear in the telemetry.
-- The manual search key (F5) is a fallback.
local M = {}
function M.new(file, log)
  local g, known, first, shown = {}, {}, nil, nil
  local function ok(o) return o ~= nil and o:IsValid() end
  local function text(o) local good, t = pcall(function() return o:GetText():ToString() end); return good and t or nil end
  local function key(o)
    local good, k = pcall(function() return o:GetOuter():GetOuter():GetClass():GetFName():ToString() .. "/" .. o:GetFName():ToString() end)
    return good and k or nil
  end
  local function each(fn)
    for _, o in ipairs(FindAllOf("TextBlock") or {}) do if ok(o) then local k = key(o); if k then fn(o, k) end end end
  end
  local f = io.open(file, "r"); if f then for l in f:lines() do known[l:gsub("%s+$", "")] = true end; f:close() end

  local function save()
    local w = io.open(file, "w"); if w then for k in pairs(known) do w:write(k .. "\n") end; w:close() end
  end
  local function add(k, how) if not known[k] then known[k] = true; log("gear display found " .. how .. ": " .. k); return true end end

  -- automatic search; label = gear from the telemetry (R, N, 1, 2...), standing = the car is not moving
  local a = { car = nil }
  function g:auto(car, label_now, standing, now)
    if car ~= a.car then a = { car = car, scans = 0, shifts = 0 } end
    if a.done then return end
    if not standing then a.before, a.gear = nil, nil; return end
    if label_now ~= a.gear then a.gear, a.since, a.fresh = label_now, now, true; return end
    if not a.fresh or now - a.since < 0.5 then return end -- wait for the display to settle
    a.fresh = false; a.scans = a.scans + 1
    local before, cockpit, new = a.before, false, false
    a.before = {} -- fields that show the current gear now
    if before then a.shifts = a.shifts + 1 end
    each(function(o, k)
      if text(o) ~= label_now then return end
      local id = o:GetFullName(); a.before[id] = true
      if before and a.short[id] == a.last then
        if add(k, "while shifting") then new = true end
        if not k:find("GaugeCircle") then cockpit = true end
      end
    end)
    a.short = {}; for id in pairs(a.before) do a.short[id] = label_now end
    a.last = label_now
    if new then save() end
    if cockpit then a.done = true
    elseif a.shifts >= 3 or a.scans >= 8 then a.done = true; log("no display found for " .. car .. ", details:"); pcall(g.dump, g) end
  end

  -- 1st press: remembers short texts, 2nd press in another gear: picks those that changed
  function g:learn()
    if not first then
      first = {}; local n = 0
      each(function(o, k) local t = text(o); if t and #t >= 1 and #t <= 3 then first[o:GetFullName()] = t; n = n + 1 end end)
      log("step 1: " .. n .. " short texts. Now select another gear and press the key again."); return
    end
    local found, n = {}, 0
    each(function(o, k)
      local a, b = first[o:GetFullName()], text(o)
      if a and b and a ~= b and a:match("^[%dNR]$") and b:match("^[%dNR]$") and not found[k] then found[k] = true; n = n + 1; log("found: " .. k .. " (" .. a .. " -> " .. b .. ")") end
    end)
    first = nil
    if n == 0 then log("step 2: no text field with the gear, the display is probably not text"); return end
    local total = 0; for k in pairs(found) do known[k] = true end; for _ in pairs(known) do total = total + 1 end -- keep the fields of earlier cars
    save()
    log("step 2: fields found " .. n .. ", saved in total " .. total)
  end

  -- writes a text into a field and remembers what the game showed there
  local function put(s, what)
    if not ok(s.o) then return end
    local t = text(s.o)
    if t and t ~= s.mine then s.was = t end -- changed by the game
    if t and t ~= what then pcall(function() s.o:SetText(FText(what)) end); s.mine = what end
  end
  local function back(list)
    for _, s in ipairs(list) do if ok(s.o) and s.was and text(s.o) == s.mine then pcall(function() s.o:SetText(FText(s.was)) end) end end
  end

  -- called every frame; what = text instead of the gear, nil = show the gear
  function g:show(what, label_now)
    if what then
      if not shown then
        shown = {}; local new = false
        each(function(o, k)
          local t = text(o)
          local gauge = k:find("^WB_Gauge[^/]*/.*Gear") and t and t:match("^%s*[%dNR]%s*$")
          if not known[k] and (gauge or k:lower():find("/.*gear") and t == label_now) then new = add(k, "by name") or new end
          if known[k] then shown[#shown + 1] = { o = o, class = k:match("^[^/]+") } end
        end)
        if new then save() end
        if #shown == 0 then log("no gear display to overwrite") end
      end
      for _, s in ipairs(shown) do put(s, what) end
    elseif shown then back(shown); shown = nil end
  end

  function g:dump()
    each(function(o, k) if k:find("^WB_Gauge") then log("dash: " .. k .. " = " .. tostring(text(o))) end end)
    each(function(o, k) local t = text(o); if t and t:match("^[%dNR]$") then log("text: " .. k .. " = " .. t) end end)
    for _, class in ipairs({ "Image", "ProgressBar", "WidgetSwitcher", "RichTextBlock" }) do
      for _, o in ipairs(FindAllOf(class) or {}) do if ok(o) then local k = key(o); if k and k:lower():find("gear") then log(class .. ": " .. k) end end end
    end
    local seen = {}
    for _, o in ipairs(FindAllOf("UserWidget") or {}) do if ok(o) then
      local good, n = pcall(function() return o:GetClass():GetFName():ToString() end)
      if good and not seen[n] and (n:lower():find("gauge") or n:lower():find("dash")) then seen[n] = true; log("gauge: " .. n) end
    end end
    for _, c in ipairs(FindAllOf("WidgetComponent") or {}) do if ok(c) then log("display: " .. c:GetFullName()) end end
    for _, m in ipairs(FindAllOf("MaterialInstanceDynamic") or {}) do pcall(function()
      m.ScalarParameterValues:ForEach(function(_, e)
        local p = e:get(); local n = p.ParameterInfo.Name:ToString()
        if n:lower():find("gear") then log("material: " .. m:GetFullName() .. " " .. n .. " = " .. p.ParameterValue) end
      end)
    end) end
  end
  return g
end
return M

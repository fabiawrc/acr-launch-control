-- Changeable keys for ACR Launcher. The block is the one its author gives to mod makers;
-- one word was added ("local line" in keys_setup) so that it also runs in Lua 5.5.
-- It writes keys.txt for the launcher and reads the player's choice from keys-user.txt.
-- ===== ACR Launcher keys: start =====
local KEYS_VK = {SHIFT = 0x10, CONTROL = 0x11, ALT = 0x12}   -- UE4SS has these only as modifiers
local keys_bound = {}                                        -- action id -> its keys

local function keys_trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end

-- "CONTROL+F7, F8" -> list of keys; "NONE" -> empty list; nil + reason if a name is wrong
local function keys_parse(spec, wheel)
    spec = keys_trim(spec or "")
    if spec:upper() == "NONE" then return {} end
    local out = {}
    for combo in spec:gmatch("[^,]+") do
        local button = wheel and keys_trim(combo):match("^GenericUSBController_Button%d+_%x%x%x%x_%x%x%x%x$")
        if button then
            out[#out + 1] = {wheel = true, name = button, mods = {}}
        else
            local parts = {}
            for p in combo:gmatch("[^+]+") do parts[#parts + 1] = keys_trim(p):upper() end
            if #parts == 0 then return nil, "empty key" end
            local name, mods = parts[#parts], {}
            for i = 1, #parts - 1 do
                if not KEYS_VK[parts[i]] then return nil, "not a modifier: " .. parts[i] end
                mods[#mods + 1] = parts[i]
            end
            local key = KEYS_VK[name]
            if key == nil then
                local ok, value = pcall(function() return Key[name] end)
                if ok then key = value end
            end
            if key == nil then return nil, "unknown key: " .. name end
            out[#out + 1] = {key = key, name = name, mods = mods}
        end
    end
    if #out == 0 then return nil, "no key" end
    return out
end

-- Reads the player's keys, then writes keys.txt for the launcher. wheel = true: wheel buttons can be chosen too.
local function keys_setup(mod_name, actions, wheel)
    local source = (debug.getinfo(1, "S").source or ""):gsub("^@", "")
    local dir = source:match("^(.*)[/\\][Ss]cripts[/\\][^/\\]+$")
    dir = dir and (dir .. "/") or ("ue4ss/Mods/" .. mod_name .. "/")

    local user = {}
    local f = io.open(dir .. "keys-user.txt", "r")
    if f then
        for line in f:lines() do
            local line = line:gsub("\r$", "")
            if not line:match("^%s*#") then
                local id, spec = line:match("^%s*([%w_%.]+)%s*=%s*(.-)%s*$")
                if id then user[id] = spec end
            end
        end
        f:close()
    end

    local out = {"# " .. mod_name .. " keys, written by the mod at every game start: do not edit.",
        "# id | default keys | what it does"}
    if wheel then table.insert(out, 2, "# wheel: yes") end
    for _, a in ipairs(actions) do
        local id, default, text = a[1], a[2], a[3]
        local combos, why = keys_parse(default)
        if not combos then
            print("[" .. mod_name .. "] default key of " .. id .. ": " .. why .. "\n")
            combos = {}
        end
        if user[id] then
            local mine, bad = keys_parse(user[id], wheel)
            if mine then combos = mine
            else print("[" .. mod_name .. "] keys-user.txt, " .. id .. ": " .. bad .. ", default kept\n") end
        end
        keys_bound[id] = combos
        out[#out + 1] = id .. " | " .. default .. " | " .. text
    end
    local w = io.open(dir .. "keys.txt", "w")
    if w then w:write(table.concat(out, "\n") .. "\n"); w:close() end
end

-- UE4SS can't bind wheel buttons, so they are read about 60 times a second, and only if the player chose one.
local wheel_watch = {}   -- {key, fn, held}

local function wheel_frame()
    local pc
    for _, c in ipairs(FindAllOf("PlayerController") or {}) do
        if c:IsValid() and c:IsLocalPlayerController() then pc = c break end
    end
    for _, w in ipairs(wheel_watch) do
        if not pc then
            w.held = true                      -- a button already held when reading starts is not a press
        else
            local down = pc:IsInputKeyDown(w.key)
            local pressed = down and not w.held
            w.held = down
            if pressed then
                local ok, err = pcall(w.fn)
                if not ok then print("[keys] wheel button: " .. tostring(err) .. "\n") end
            end
        end
    end
end

local function wheel_bind(name, fn)
    wheel_watch[#wheel_watch + 1] = {key = {KeyName = FName(name)}, fn = fn, held = true}
    if #wheel_watch > 1 then return end        -- the loop already runs
    local queued
    LoopAsync(16, function()
        local now = os.clock()
        if not queued or now - queued > 0.5 then
            queued = now
            ExecuteInGameThread(function()
                queued = nil
                local ok, err = pcall(wheel_frame)
                if not ok and not wheel_watch.warned then
                    wheel_watch.warned = true
                    print("[keys] wheel buttons can't be read: " .. tostring(err) .. "\n")
                end
            end)
        end
        return false
    end)
end

-- Use this instead of RegisterKeyBind.
local function keys_bind(id, fn)
    for _, c in ipairs(keys_bound[id] or {}) do
        local ok, err = pcall(function()
            if c.wheel then wheel_bind(c.name, fn) return end
            local mods = {}
            for _, m in ipairs(c.mods) do mods[#mods + 1] = ModifierKey[m] end
            if #mods > 0 then RegisterKeyBind(c.key, mods, fn) else RegisterKeyBind(c.key, fn) end
            if KEYS_VK[c.name] then   -- Shift, Ctrl or Alt used as the key itself
                mods[#mods + 1] = ModifierKey[c.name]
                RegisterKeyBind(c.key, mods, fn)
            end
        end)
        if not ok then print("[keys] " .. id .. " could not be bound: " .. tostring(err) .. "\n") end
    end
end

-- The keys in use as text, for your on-screen messages: "CONTROL+F7 / F8"
local function keys_label(id)
    local list = {}
    for _, c in ipairs(keys_bound[id] or {}) do
        local name = c.wheel and ("wheel button " .. c.name:match("Button(%d+)")) or c.name
        list[#list + 1] = table.concat(c.mods, "+") .. (#c.mods > 0 and "+" or "") .. name
    end
    return #list > 0 and table.concat(list, " / ") or "no key"
end
-- ===== ACR Launcher keys: end =====
return { setup = keys_setup, bind = keys_bind, label = keys_label }

-- Profiles: named sets of settings, one active per character, and a one-line
-- string to export a profile and import it again (or share it).
--
-- Export format:  TI1:<key>=<value>;<key>=<value>...:<checksum>
--   * only settings that differ from the defaults are written, so the line
--     stays short; importing starts from the defaults and applies them;
--   * a value is written by the type of its default: numbers as numbers,
--     booleans as 1/0, choices as their name, colours as r/g/b[/a];
--   * the checksum (hex) catches a line that was cut or mistyped.
local _, ns = ...

local PREFIX = "TI1"
local MAX_NAME = 32

-------------------------------------------------------------------------------
-- Character and active profile
-------------------------------------------------------------------------------
-- A stable key for this character (its GUID), or nil before it is known.
function ns.CharKey()
    if not UnitGUID then return nil end
    local ok, guid = pcall(UnitGUID, "player")
    if ok and type(guid) == "string" and not ns.IsSecret(guid) and guid ~= "" then return guid end
    return nil
end

-- The profile this character uses (Default when it has none yet).
function ns.ProfileForChar()
    local root = ns.root
    local key = ns.CharKey()
    local name = key and root.chars[key]
    if name and root.profiles[name] then return name end
    if root.profiles[ns.DEFAULT_PROFILE] then return ns.DEFAULT_PROFILE end
    return (next(root.profiles))
end

-- Makes `name` the active settings (without remembering it for the character).
function ns.SelectProfile(name)
    local root = ns.root
    if not root.profiles[name] then
        name = ns.DEFAULT_PROFILE
        root.profiles[name] = root.profiles[name] or {}
    end
    ns.profile = name
    ns.db = ns.FillDefaults(root.profiles[name])
end

function ns.ProfileNames()
    local list = {}
    for name in pairs(ns.root.profiles) do list[#list + 1] = name end
    table.sort(list, function(a, b) return a:lower() < b:lower() end)
    return list
end

local function cleanName(name)
    if type(name) ~= "string" then return nil end
    name = name:gsub("[%c:;=]", ""):match("^%s*(.-)%s*$")
    if name == "" then return nil end
    return name:sub(1, MAX_NAME)
end
ns.CleanProfileName = cleanName

-- Switches this character to profile `name`. Returns true on success.
function ns.UseProfile(name)
    if not ns.root.profiles[name] then return false end
    ns.SelectProfile(name)
    local key = ns.CharKey()
    if key then ns.root.chars[key] = name end
    ns:Fire("SETTINGS_CHANGED")
    return true
end

-- Creates profile `name` as a copy of `from` (default: the active one) and
-- switches to it. Returns the name, or nil and a reason.
function ns.CreateProfile(name, from)
    name = cleanName(name)
    if not name then return nil, "name" end
    if ns.root.profiles[name] then return nil, "exists" end
    local src = ns.root.profiles[from or ns.profile] or {}
    ns.root.profiles[name] = ns.FillDefaults(ns.Copy(src))
    ns.UseProfile(name)
    return name
end

-- Deletes profile `name` (not the last one). Characters that used it go back
-- to Default (recreated if needed).
function ns.DeleteProfile(name)
    local root = ns.root
    if not root.profiles[name] then return false end
    local count = 0
    for _ in pairs(root.profiles) do count = count + 1 end
    if count <= 1 then return false end
    root.profiles[name] = nil
    for key, n in pairs(root.chars) do
        if n == name then root.chars[key] = nil end
    end
    if ns.profile == name then
        if not root.profiles[ns.DEFAULT_PROFILE] then root.profiles[ns.DEFAULT_PROFILE] = ns.FillDefaults({}) end
        ns.UseProfile(ns.DEFAULT_PROFILE)
    else
        ns:Fire("SETTINGS_CHANGED")
    end
    return true
end

-------------------------------------------------------------------------------
-- Export / import
-------------------------------------------------------------------------------
local function num(v)
    local s = string.format("%.3f", v):gsub("0+$", ""):gsub("%.$", "")
    if s == "-0" then s = "0" end
    return s
end

local function same(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then
        if type(a) == "number" then return math.abs(a - b) < 0.0005 end
        return a == b
    end
    if #a ~= #b then return false end
    for i = 1, #a do if math.abs(a[i] - b[i]) >= 0.0005 then return false end end
    return true
end

local function encodeValue(v)
    local t = type(v)
    if t == "boolean" then return v and "1" or "0" end
    if t == "number" then return num(v) end
    if t == "table" then
        local parts = {}
        for i = 1, #v do parts[i] = num(v[i]) end
        return table.concat(parts, "/")
    end
    return tostring(v)
end

local function decodeValue(key, s)
    local d = ns.DEFAULTS[key]
    local t = type(d)
    if t == "boolean" then
        if s == "1" then return true elseif s == "0" then return false end
        return nil
    end
    if t == "number" then return tonumber(s) end
    if t == "table" then
        local out = {}
        for part in s:gmatch("[^/]+") do
            local n = tonumber(part)
            if not n then return nil end
            out[#out + 1] = n
        end
        if #out ~= #d then return nil end
        return out
    end
    return s
end

local function checksum(s)
    local a, b = 1, 0
    for i = 1, #s do
        a = (a + s:byte(i)) % 65521
        b = (b + a) % 65521
    end
    return string.format("%x", (b * 65536 + a) % 4294967296)
end

-- The export line for profile `name` (default: the active one).
function ns.ExportProfile(name)
    local p = ns.root.profiles[name or ns.profile] or ns.db
    local keys = {}
    for k in pairs(ns.DEFAULTS) do keys[#keys + 1] = k end
    table.sort(keys)
    local parts = {}
    for _, k in ipairs(keys) do
        if p[k] ~= nil and not same(p[k], ns.DEFAULTS[k]) then
            parts[#parts + 1] = k .. "=" .. encodeValue(p[k])
        end
    end
    local body = table.concat(parts, ";")
    return PREFIX .. ":" .. body .. ":" .. checksum(body)
end

-- Reads an export line. Returns a full settings table (defaults + the line's
-- values) and the number of values skipped; or nil and a reason.
function ns.ParseExport(line)
    if type(line) ~= "string" then return nil, "empty" end
    line = line:gsub("%s+", "")
    if line == "" then return nil, "empty" end
    local prefix, body, sum = line:match("^(%w+):(.*):(%x+)$")
    if not prefix then return nil, "format" end
    if prefix ~= PREFIX then return nil, "version" end
    if checksum(body) ~= sum:lower() then return nil, "checksum" end
    local p = ns.FillDefaults({})
    local skipped = 0
    for pair in body:gmatch("[^;]+") do
        local k, s = pair:match("^([%w_]+)=(.*)$")
        local v = k and ns.DEFAULTS[k] ~= nil and decodeValue(k, s)
        if v ~= nil and ns.Valid(k, v) ~= nil then p[k] = v else skipped = skipped + 1 end
    end
    if p.midAt >= p.highAt then p.midAt, p.highAt = ns.DEFAULTS.midAt, ns.DEFAULTS.highAt end
    return p, skipped
end

-- Imports a line into profile `name`: the active one when name is nil, else a
-- new profile of that name (switched to). Returns true, skipped; or nil, reason.
function ns.ImportProfile(line, name)
    local p, skipped = ns.ParseExport(line)
    if not p then return nil, skipped end
    if name then
        local made, why = ns.CreateProfile(name)
        if not made then return nil, why end
    end
    local target = ns.root.profiles[ns.profile]
    for k in pairs(target) do target[k] = nil end
    for k, v in pairs(p) do target[k] = v end
    ns.db = target
    ns:Fire("SETTINGS_CHANGED")
    return true, skipped
end

-- Resets the active profile to the defaults.
function ns.Reset()
    local p = ns.root.profiles[ns.profile]
    for k in pairs(p) do p[k] = nil end
    ns.db = ns.FillDefaults(p)
    ns:Fire("SETTINGS_CHANGED")
end

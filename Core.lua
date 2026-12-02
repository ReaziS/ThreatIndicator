-- Threat Indicator: a thin capsule under (or over) every enemy nameplate you have
-- threat on, filled with your threat and coloured green / yellow / red.
--
-- Rules this addon keeps on WoW Forever (1.60.1, interface 16001):
--   * Threat values can arrive as "secret" values in combat. They are never
--     compared or used in arithmetic: they are handed to StatusBar:SetValue
--     and FontString:SetFormattedText, and the game does the comparing
--     (see Bar.lua for how colours are picked that way).
--   * Nothing is written onto Blizzard's nameplate frames. Our frames live in
--     our own tables and are only anchored to the game's health bar.
--   * Every call that the client may refuse goes through pcall.
local ADDON, ns = ...

ns.NAME = ADDON
ns.TITLE = "Threat Indicator"
ns.VERSION = "0.1.0"
ns.MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Media\\"

-------------------------------------------------------------------------------
-- Defaults. Every key a setting may have; the saved table is filled from here.
-------------------------------------------------------------------------------
ns.DEFAULTS = {
    enabled = true,

    -- Colours: "g2r" low threat green -> high red (damage / healer view),
    -- "r2g" low red -> high green (tank view), "adaptive" picks by your role.
    colorMode = "adaptive",
    role = "auto",            -- auto | tank | dps   (used by "adaptive")
    fillMode = "zones",       -- zones (3 colours) | gradient (smooth steps)
    gradientSteps = 12,       -- colour steps in gradient mode (4..20)
    midAt = 70,               -- the middle (yellow) zone starts at this threat %
    highAt = 100,             -- the last zone starts here (100 = the enemy is on you)
    colorGreen = { 0.20, 0.86, 0.33 },
    colorYellow = { 1.00, 0.80, 0.10 },
    colorRed = { 0.95, 0.22, 0.20 },
    tankStatus = true,        -- tank view: yellow while the hold is insecure, green when solid
    zoneTint = true,          -- the empty track shows each zone in a faint shade of its colour
    zoneTintAlpha = 0.30,
    dividers = true,          -- lines where the middle and the last zone begin
    dividerWidth = 1,
    dividerColor = { 0, 0, 0, 0.90 },

    -- When to show.
    onlyCombat = false,
    onlyGroup = false,
    hideHeld = false,         -- hide on enemies that are on you (for tanks who only want trouble)
    skipTrivial = false,
    tankMargin = true,        -- tank: on enemies you hold, the bar shows your margin over the closest player
    tankUntouched = true,     -- tank: show enemies fighting your group that you have no threat on
    targetFirst = true,       -- read the target/focus by their own token (the game says more)
    updateRate = 0.15,        -- seconds between refreshes

    -- Position and size.
    anchor = "below",         -- below | above (the health bar)
    offsetX = 0,
    offsetY = 2,              -- gap between the health bar and the line
    widthPct = 100,           -- of the health bar's width
    widthAdd = 0,             -- extra pixels (may be negative)
    heightMode = "auto",      -- auto (health bar height / heightDiv) | fixed
    heightDiv = 1.5,
    height = 6,               -- fixed height, and the fallback when the health bar cannot be measured
    strataUp = 5,             -- frame levels above the nameplate

    -- Look.
    shape = "capsule",        -- capsule | rect
    fillStyle = "cylinder",   -- cylinder | flat
    gloss = true,
    glossAlpha = 0.55,
    bgColor = { 0.05, 0.05, 0.06, 0.70 },
    border = true,
    borderSize = 1,
    borderColor = { 0, 0, 0, 0.90 },
    alpha = 1,
    shadow = true,            -- soft shadow around the bar
    shadowSize = 4,           -- how far it spreads, in pixels
    shadowOffsetY = -1,       -- negative = a little below the bar
    shadowColor = { 0, 0, 0, 0.65 },
    spark = true,
    smooth = true,

    -- Text.
    showText = false,
    textPos = "right",        -- right | left | center
    fontSize = 9,
    fontOutline = "OUTLINE",  -- OUTLINE | THICKOUTLINE | NONE
    textColor = { 1, 1, 1 },
    textLead = true,          -- on enemies you hold: your lead over the next player, when readable

    -- Warning pulse.
    pulse = true,
    pulseAt = 90,             -- damage view: pulse from this threat % until the enemy turns to you
    pulseColor = { 1, 0.25, 0.15 },
}

ns.CHOICES = {
    colorMode = { "adaptive", "g2r", "r2g" },
    role = { "auto", "tank", "dps" },
    fillMode = { "zones", "gradient" },
    anchor = { "below", "above" },
    heightMode = { "auto", "fixed" },
    shape = { "capsule", "rect" },
    fillStyle = { "cylinder", "flat" },
    textPos = { "right", "left", "center" },
    fontOutline = { "OUTLINE", "THICKOUTLINE", "NONE" },
}

ns.RANGES = {
    gradientSteps = { 4, 20 }, midAt = { 1, 99 }, highAt = { 2, 100 },
    zoneTintAlpha = { 0, 1 }, dividerWidth = { 0.5, 4 },
    updateRate = { 0.05, 1 },
    offsetX = { -100, 100 }, offsetY = { -60, 60 }, widthPct = { 20, 200 }, widthAdd = { -100, 100 },
    heightDiv = { 1, 6 }, height = { 1, 30 }, strataUp = { 0, 50 },
    glossAlpha = { 0, 1 }, borderSize = { 0, 4 }, alpha = { 0.1, 1 },
    shadowSize = { 1, 12 }, shadowOffsetY = { -6, 6 },
    fontSize = { 6, 24 }, pulseAt = { 10, 100 },
}

-------------------------------------------------------------------------------
-- Small helpers
-------------------------------------------------------------------------------
function ns.IsSecret(v)
    local f = issecretvalue
    return f ~= nil and f(v) and true or false
end

function ns.Print(msg)
    print("|cff4fd16bThreat|r |cffffcc1aIndi|r|cffef3833cator|r: " .. tostring(msg))
end

local function copy(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = copy(x) end
    return t
end
ns.Copy = copy

-- A value of the right shape for `key`, or nil.
local function valid(key, v)
    local d = ns.DEFAULTS[key]
    if type(v) ~= type(d) then return nil end
    if type(d) == "table" then
        if #v < 3 then return nil end
        for i = 1, #d do if type(v[i]) ~= "number" then return nil end end
        return v
    end
    local choices = ns.CHOICES[key]
    if choices then
        for _, c in ipairs(choices) do if c == v then return v end end
        return nil
    end
    local range = ns.RANGES[key]
    if range and (v < range[1] or v > range[2]) then return nil end
    return v
end
ns.Valid = valid

-------------------------------------------------------------------------------
-- Tiny event bus between files: ns:On(name, fn), ns:Fire(name, ...)
-------------------------------------------------------------------------------
local listeners = {}
function ns:On(name, fn)
    listeners[name] = listeners[name] or {}
    table.insert(listeners[name], fn)
end
function ns:Fire(name, ...)
    for _, fn in ipairs(listeners[name] or {}) do
        local ok, err = pcall(fn, ...)
        if not ok and ns.debugErrors then ns.Print("error in " .. name .. ": " .. tostring(err)) end
    end
end

-------------------------------------------------------------------------------
-- Settings
-------------------------------------------------------------------------------
-- Saved data (ThreatIndicatorDB):
--   profiles  name -> settings table (the keys of ns.DEFAULTS)
--   chars     character GUID -> name of the profile it uses
--   diag      notes about blocked actions
-- ns.db is the active profile's settings; ns.root the whole table.
ns.DEFAULT_PROFILE = "Default"

-- Fills missing or broken values of a settings table from the defaults.
function ns.FillDefaults(p)
    for k, d in pairs(ns.DEFAULTS) do
        if valid(k, p[k]) == nil then p[k] = copy(d) end
    end
    for k in pairs(p) do
        if ns.DEFAULTS[k] == nil then p[k] = nil end
    end
    if p.midAt >= p.highAt then p.midAt, p.highAt = ns.DEFAULTS.midAt, ns.DEFAULTS.highAt end
    return p
end

function ns.LoadDB()
    local root = ThreatIndicatorDB
    if type(root) ~= "table" then root = {} end
    if type(root.profiles) ~= "table" then
        -- First run, or version 0.1.0 which kept one flat set of settings:
        -- that set becomes the "Default" profile.
        local flat = root
        root = { profiles = {}, chars = {} }
        if type(flat.diag) == "table" then root.diag = flat.diag end
        local p = {}
        for k in pairs(ns.DEFAULTS) do p[k] = flat[k] end
        root.profiles[ns.DEFAULT_PROFILE] = p
    end
    if type(root.chars) ~= "table" then root.chars = {} end
    for name, p in pairs(root.profiles) do
        if type(name) ~= "string" or name == "" or type(p) ~= "table" then root.profiles[name] = nil end
    end
    if next(root.profiles) == nil then root.profiles[ns.DEFAULT_PROFILE] = {} end
    for key, name in pairs(root.chars) do
        if type(name) ~= "string" or not root.profiles[name] then root.chars[key] = nil end
    end
    ThreatIndicatorDB = root
    ns.root = root
    ns.SelectProfile(ns.ProfileForChar())
    return ns.db
end

function ns.Set(key, value)
    if ns.DEFAULTS[key] == nil then return false end
    local v = valid(key, value)
    if v == nil then return false end
    ns.db[key] = copy(v)
    -- The middle zone must start below the last one.
    if key == "midAt" and ns.db.midAt >= ns.db.highAt then ns.db.highAt = math.min(100, ns.db.midAt + 1) end
    if key == "highAt" and ns.db.midAt >= ns.db.highAt then ns.db.midAt = math.max(1, ns.db.highAt - 1) end
    ns:Fire("SETTINGS_CHANGED", key)
    return true
end


-------------------------------------------------------------------------------
-- Role: are we looking at threat as a tank?
-------------------------------------------------------------------------------
local tankAt, tankNow = -10, false

-- Tank by class form or stance, for clients without a group role.
local function tankByForm()
    local _, class = UnitClass("player")
    if ns.IsSecret(class) then return false end
    if class == "WARRIOR" or class == "DRUID" or class == "DEATHKNIGHT" then
        if not GetShapeshiftForm then return false end
        local ok, form = pcall(GetShapeshiftForm)
        if not ok or ns.IsSecret(form) or not form or form == 0 then return false end
        if not GetShapeshiftFormInfo then return false end
        local ok2, _, _, _, spellID = pcall(GetShapeshiftFormInfo, form)
        if not ok2 or ns.IsSecret(spellID) then return false end
        -- Defensive Stance; Bear / Dire Bear Form; Frost Presence (Wrath tanking presence).
        return spellID == 71 or spellID == 5487 or spellID == 9634 or spellID == 48263
    end
    if class == "PALADIN" and C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
        local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, 25780) -- Righteous Fury
        return ok and aura ~= nil and not ns.IsSecret(aura)
    end
    return false
end

local function detectTank()
    ns.Trace("role detect")
    if PlayerUtil and PlayerUtil.IsPlayerEffectivelyTank then
        local ok, v = pcall(PlayerUtil.IsPlayerEffectivelyTank)
        if ok and not ns.IsSecret(v) and v then return true end
    end
    if UnitGroupRolesAssigned then
        local ok, r = pcall(UnitGroupRolesAssigned, "player")
        if ok and not ns.IsSecret(r) and r == "TANK" then return true end
    end
    if GetSpecialization and GetSpecializationRole then
        local ok, spec = pcall(GetSpecialization)
        if ok and spec and not ns.IsSecret(spec) then
            local ok2, r = pcall(GetSpecializationRole, spec)
            if ok2 and not ns.IsSecret(r) and r == "TANK" then return true end
        end
    end
    return tankByForm()
end

function ns.IsTank()
    local role = ns.db and ns.db.role or "auto"
    if role == "tank" then return true end
    if role == "dps" then return false end
    local now = GetTime and GetTime() or 0
    if now - tankAt < 1 and now >= tankAt then return tankNow end
    tankAt, tankNow = now, detectTank()
    return tankNow
end

function ns.ForgetRole() tankAt = -10 end

-- "g2r" or "r2g": the direction the colours run in right now.
function ns.Direction()
    local m = ns.db.colorMode
    if m == "adaptive" then return ns.IsTank() and "r2g" or "g2r" end
    return m
end

-------------------------------------------------------------------------------
-- Diagnostics: if the client blocks something we did, note what and when.
-- ns.Trace marks the step the addon is in; the block event fires during the
-- offending call, so the last mark names it. Kept in ThreatIndicatorDB.diag.
-------------------------------------------------------------------------------
ns.trace = "load"
function ns.Trace(step) ns.trace = step end

local function noteBlocked(event, addon, func)
    if addon ~= ADDON then return end
    local db = ns.root or ThreatIndicatorDB
    local entry = {
        event = event, func = tostring(func), step = ns.trace,
        combat = InCombatLockdown and InCombatLockdown() or false,
        when = date and date("%Y-%m-%d %H:%M:%S") or "",
        version = ns.VERSION,
    }
    if type(db) == "table" then
        db.diag = type(db.diag) == "table" and db.diag or {}
        table.insert(db.diag, 1, entry)
        while #db.diag > 10 do table.remove(db.diag) end
    end
    ns.Print(string.format("|cffff5555blocked:|r %s (step: %s, combat: %s)", entry.func, entry.step, tostring(entry.combat)))
end

local watch = CreateFrame("Frame")
for _, e in ipairs({ "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN" }) do pcall(watch.RegisterEvent, watch, e) end
watch:SetScript("OnEvent", function(_, event, addon, func) noteBlocked(event, addon, func) end)

-------------------------------------------------------------------------------
-- Boot
-------------------------------------------------------------------------------
local boot = CreateFrame("Frame")
boot:RegisterEvent("ADDON_LOADED")
boot:RegisterEvent("PLAYER_LOGIN")
boot:SetScript("OnEvent", function(self, event, name)
    if event == "ADDON_LOADED" and name == ADDON then
        ns.Trace("load db")
        ns.LoadDB()
        ns:Fire("DB_READY")
    elseif event == "PLAYER_LOGIN" then
        ns.Trace("login")
        -- The character may only be known now: use its own profile.
        local name = ns.ProfileForChar()
        if name ~= ns.profile then ns.SelectProfile(name) ns:Fire("SETTINGS_CHANGED") end
        ns:Fire("LOGIN")
    end
end)

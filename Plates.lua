-- Nameplates: a bar for every enemy nameplate, anchored to its health bar,
-- refreshed on threat events and on a short ticker.
local _, ns = ...

local IsSecret = ns.IsSecret

local bars = {}        -- nameplate frame -> bar (kept for reuse)
local active = {}      -- unit token -> bar
ns.activeBars = active
ns.report = { plates = 0, forbidden = 0, noHealthBar = 0, secretReads = 0, plainReads = 0 }

-- The game's health bar of a nameplate, or nil when the plate is not ours to use.
local function healthBarOf(plate)
    if plate.IsForbidden and plate:IsForbidden() then return nil end
    local uf = plate.UnitFrame
    if not uf then return nil end
    if uf.IsForbidden and uf:IsForbidden() then return nil end
    local c = uf.HealthBarsContainer
    local hb = (c and c.healthBar) or uf.healthBar or uf.HealthBar
    return hb
end
ns.HealthBarOf = healthBarOf

local function plateOf(unit)
    if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return nil end
    local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
    if not ok or IsSecret(plate) or type(plate) ~= "table" then return nil end
    return plate
end

local function readable(v)
    return type(v) == "number" and not IsSecret(v) and v > 0 and v
end

-- Size and position of `bar` against health bar `hb` (any frame).
function ns.LayoutBar(bar, hb)
    local db = ns.db
    local root = bar.root
    local okH, hbH = pcall(hb.GetHeight, hb)
    local okW, hbW = pcall(hb.GetWidth, hb)
    hbH = okH and readable(hbH)
    hbW = okW and readable(hbW)

    local h = db.height
    if db.heightMode == "auto" and hbH then h = hbH / db.heightDiv end
    h = math.max(1, math.floor(h * 2 + 0.5) / 2)

    local below = db.anchor ~= "above"
    local vy = below and -db.offsetY or db.offsetY
    local pt, rpt = below and "TOP" or "BOTTOM", below and "BOTTOM" or "TOP"
    root:ClearAllPoints()
    if db.widthPct == 100 or not hbW then
        local add = db.widthAdd / 2
        root:SetPoint(pt .. "LEFT", hb, rpt .. "LEFT", db.offsetX - add, vy)
        root:SetPoint(pt .. "RIGHT", hb, rpt .. "RIGHT", db.offsetX + add, vy)
        root:SetHeight(h)
    else
        root:SetPoint(pt, hb, rpt, db.offsetX, vy)
        root:SetSize(math.max(h, hbW * db.widthPct / 100 + db.widthAdd), h)
    end
    bar:Apply(h)
end

local function layout(bar)
    ns.Trace("layout")
    local hb = bar.hb
    if not hb then return false end
    local parentLevel = bar.root:GetParent():GetFrameLevel() or 1
    bar.root:SetFrameLevel(parentLevel + ns.db.strataUp)
    ns.LayoutBar(bar, hb)
    return true
end

-------------------------------------------------------------------------------
-- Test mode: sample readings on every enemy nameplate, no combat needed.
-------------------------------------------------------------------------------
ns.SAMPLES = {
    { "plain", 25, 0, false },
    { "plain", 62, 0, false },
    { "plain", 88, 1, false },
    { "plain", 100, 2, true, 112 },
    { "plain", 100, 3, true, 165 },
}

local sampleCount = 0
local function sampleFor(bar)
    if not bar.sample then
        sampleCount = sampleCount + 1
        bar.sample = (sampleCount - 1) % #ns.SAMPLES + 1
    end
    return unpack(ns.SAMPLES[bar.sample])
end

-------------------------------------------------------------------------------
-- Updates
-------------------------------------------------------------------------------
local function update(unit)
    ns.Trace("update")
    local bar = active[unit]
    if not bar then return end
    if not ns.db.enabled then return bar:Hide() end
    if ns.testing then return bar:Show(sampleFor(bar)) end
    if not ns.Allowed(unit) then return bar:Hide() end
    local mode, value, status, isTanking, lead, margin = ns.ReadThreat(unit, bar.plate)
    local r = ns.report
    if mode == "secret" then r.secretReads = r.secretReads + 1
    elseif mode == "plain" then r.plainReads = r.plainReads + 1 end
    bar:Show(mode, value, status, isTanking, lead, margin)
end
ns.UpdateUnit = update

function ns.UpdateAll()
    for unit in pairs(active) do update(unit) end
end

local function added(unit)
    ns.Trace("plate added")
    local plate = plateOf(unit)
    if not plate then return end
    local hb = healthBarOf(plate)
    if not hb then
        ns.report.forbidden = ns.report.forbidden + 1
        return
    end
    local bar = bars[plate]
    if not bar then
        bar = ns.NewBar(plate)
        bar.plate = plate
        bars[plate] = bar
        ns.report.plates = ns.report.plates + 1
    end
    for u, b in pairs(active) do if b == bar then active[u] = nil end end
    bar.hb = hb
    bar.fresh = true
    active[unit] = bar
    layout(bar)
    update(unit)
end

local function removed(unit)
    local bar = active[unit]
    if bar then bar:Hide() end
    active[unit] = nil
end

-- Settings changed: lay every bar out again.
function ns.Relayout()
    for _, bar in pairs(active) do layout(bar) end
    ns.UpdateAll()
end

function ns.ScanPlates()
    ns.Trace("scan plates")
    for unit in pairs(active) do removed(unit) end
    if not (C_NamePlate and C_NamePlate.GetNamePlates) then return end
    local ok, plates = pcall(C_NamePlate.GetNamePlates)
    if not ok or type(plates) ~= "table" then return end
    for _, p in ipairs(plates) do
        local unit = p.namePlateUnitToken
        if type(unit) == "string" and not IsSecret(unit) then added(unit) end
    end
end

function ns.SetTesting(on)
    ns.testing = on and true or false
    ns.UpdateAll()
end

-------------------------------------------------------------------------------
-- Events and ticker
-------------------------------------------------------------------------------
local events = CreateFrame("Frame")
local ticker

local function startTicker()
    if ticker then ticker:Cancel() end
    if C_Timer and C_Timer.NewTicker then
        ticker = C_Timer.NewTicker(ns.db.updateRate, ns.UpdateAll)
    end
end

local function reg(event)
    pcall(events.RegisterEvent, events, event)
end

events:SetScript("OnEvent", function(_, event, unit)
    ns.Trace(event)
    if event == "NAME_PLATE_UNIT_ADDED" then
        added(unit)
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        removed(unit)
    elseif event == "UNIT_THREAT_LIST_UPDATE" or event == "UNIT_THREAT_SITUATION_UPDATE" then
        if type(unit) == "string" and not IsSecret(unit) and active[unit] then update(unit)
        else ns.UpdateAll() end
    elseif event == "PLAYER_REGEN_DISABLED" then
        ns.inCombat = true
        ns.UpdateAll()
    elseif event == "PLAYER_REGEN_ENABLED" then
        ns.inCombat = false
        ns.UpdateAll()
    elseif event == "PLAYER_ENTERING_WORLD" then
        ns.inCombat = InCombatLockdown and InCombatLockdown() or false
        ns.ForgetRole()
        ns.ScanPlates()
    elseif event == "PLAYER_TARGET_CHANGED" or event == "PLAYER_FOCUS_CHANGED" then
        ns.UpdateAll()
    elseif event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" then
        ns.Relayout()
    else
        -- Role may have changed (stance, form, group role, spec): re-tint.
        ns.ForgetRole()
        ns.UpdateAll()
    end
end)

ns:On("LOGIN", function()
    for _, e in ipairs({
        "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED",
        "UNIT_THREAT_LIST_UPDATE", "UNIT_THREAT_SITUATION_UPDATE",
        "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD",
        "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED", "GROUP_ROSTER_UPDATE",
        "PLAYER_ROLES_ASSIGNED", "UPDATE_SHAPESHIFT_FORM", "PLAYER_SPECIALIZATION_CHANGED",
        "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED",
    }) do reg(e) end
    startTicker()
    ns.ScanPlates()
end)

ns:On("SETTINGS_CHANGED", function(key)
    if key == "updateRate" then startTicker() end
    if key == "role" or key == "colorMode" then ns.ForgetRole() end
    ns.Relayout()
end)

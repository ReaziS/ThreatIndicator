-- /threatindicator (also /ti): settings, test samples, reset, on/off, debug report.
local _, ns = ...
local L = ns.L

local function yes(v) return v and "yes" or "NO" end

-- The name of the colour a readable reading gets (for the debug report).
function ns.ColorName(value, status, isTanking)
    local db, dir = ns.db, ns.Direction()
    local zone = (value >= db.highAt and 3) or (value >= db.midAt and 2) or 1
    if dir == "r2g" and db.tankStatus and isTanking then
        if status == 2 then zone = 2 elseif status == 3 then zone = 3 end
    end
    if dir == "r2g" then zone = 4 - zone end
    return L["COLOR_NAME_" .. zone]
end

-- Once after login: which role was detected and which way the colours run.
function ns.AnnounceRole()
    ns.Trace("role announce")
    local role = ns.IsTank() and L.ROLE_tank or L.ROLE_dps
    ns.Print(string.format(L.ROLE_ANNOUNCE, role, L["DIR_" .. ns.Direction()]))
end

ns:On("LOGIN", function()
    if C_Timer and C_Timer.After then C_Timer.After(4, ns.AnnounceRole) else ns.AnnounceRole() end
end)

-- What the client offers and what has been seen: for checking Forever in game.
local function debugReport()
    local r = ns.report
    local active = 0
    for _ in pairs(ns.activeBars) do active = active + 1 end
    ns.Print(string.format("v%s, interface %s", ns.VERSION, tostring(select(4, GetBuildInfo()))))
    ns.Print("UnitDetailedThreatSituation: " .. yes(UnitDetailedThreatSituation)
        .. ", UnitThreatPercentageOfLead: " .. yes(UnitThreatPercentageOfLead)
        .. ", issecretvalue: " .. yes(issecretvalue))
    local probe = CreateFrame("Frame")
    ns.Print("SetAlphaFromBoolean: " .. yes(probe.SetAlphaFromBoolean)
        .. ", SetClipsChildren: " .. yes(probe.SetClipsChildren)
        .. ", interpolation: " .. yes(Enum and Enum.StatusBarInterpolation))
    ns.Print(string.format("plates with a bar: %d (made %d), refused plates: %d",
        active, r.plates, r.forbidden))
    ns.Print(string.format("threat reads: %d readable, %d secret; in combat: %s; tank: %s; colors: %s",
        r.plainReads, r.secretReads, tostring(ns.inCombat), tostring(ns.IsTank()), ns.Direction()))
    if UnitExists("target") then
        local ok, isTanking, status, scaled, raw = pcall(UnitDetailedThreatSituation, "player", "target")
        local function show(v)
            if ns.IsSecret(v) then return "secret" end
            return tostring(v)
        end
        ns.Print(string.format("target: ok=%s tanking=%s status=%s scaled=%s raw=%s",
            tostring(ok), show(isTanking), show(status), show(scaled), show(raw)))
        if ok and type(scaled) == "number" and not ns.IsSecret(scaled) and not ns.IsSecret(status) then
            ns.Print(string.format(L.EXPECTED, ns.ColorName(scaled, status, isTanking)))
        end
        local plate = C_NamePlate and C_NamePlate.GetNamePlateForUnit and C_NamePlate.GetNamePlateForUnit("target")
        if plate then
            local hb = ns.HealthBarOf(plate)
            local w, h = hb and hb:GetWidth(), hb and hb:GetHeight()
            ns.Print("target health bar: " .. (hb and (show(w) .. " x " .. show(h)) or "not reachable"))
        else
            ns.Print("target nameplate: none")
        end
    end
    -- One line per enemy with a bar: what it reads and, for a tank, who is closest.
    local n = 0
    for unit, bar in pairs(ns.activeBars) do
        if n >= 6 then break end
        n = n + 1
        local mode, value, status, isTanking, _, margin = ns.ReadThreat(unit, bar.plate)
        local top, _, who = ns.GroupThreat(unit)
        local function show(v)
            if ns.IsSecret(v) then return "secret" end
            if type(v) == "number" then return string.format("%.0f", v) end
            return tostring(v)
        end
        local okN, name = pcall(UnitName, unit)
        if not okN or ns.IsSecret(name) then name = "?" end
        local whoName = who
        if who then
            local okW, wn = pcall(UnitName, who)
            if okW and type(wn) == "string" and not ns.IsSecret(wn) then whoName = wn end
        end
        ns.Print(string.format("%s %s: %s value=%s status=%s tanking=%s margin=%s closest=%s %s",
            unit, tostring(name), mode, show(value), show(status), show(isTanking), tostring(margin or false),
            tostring(whoName or "-"), show(top)))
    end
end

SLASH_THREATINDICATOR1 = "/threatindicator"
SLASH_THREATINDICATOR2 = "/ti"
SlashCmdList.THREATINDICATOR = function(msg)
    ns.Trace("slash " .. tostring(msg))
    local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    cmd = (cmd or ""):lower()
    if cmd == "" or cmd == "config" or cmd == "options" then
        ns.OpenOptions()
    elseif cmd == "test" then
        ns.SetTesting(not ns.testing)
        ns.Print(ns.testing and L.TEST_ON or L.TEST_OFF)
    elseif cmd == "reset" then
        ns.Reset()
        ns.Print(L.RESET_DONE)
    elseif cmd == "on" or cmd == "off" then
        ns.Set("enabled", cmd == "on")
        ns.Print(cmd == "on" and L.ON or L.OFF)
    elseif cmd == "debug" then
        debugReport()
    elseif cmd == "profile" or cmd == "profiles" then
        -- No name: list. A name: switch to it, or create it (copy of the current one).
        if rest == "" then
            ns.Print(string.format(L.MSG_LIST, table.concat(ns.ProfileNames(), ", "), ns.profile))
        elseif ns.root.profiles[rest] then
            ns.UseProfile(rest)
            ns.Print(string.format(L.MSG_SWITCHED, rest))
        else
            local made, why = ns.CreateProfile(rest)
            if made then ns.Print(string.format(L.MSG_CREATED, made))
            else ns.Print(L["ERR_" .. tostring(why)]) end
        end
    elseif cmd == "export" then
        ns.OpenOptions("profiles")
    elseif cmd == "import" then
        local ok, info = ns.ImportProfile(rest)
        if not ok then
            ns.Print(L["ERR_" .. tostring(info)])
        else
            local text = string.format(L.MSG_IMPORTED, ns.profile)
            if info and info > 0 then text = text .. string.format(L.MSG_SKIPPED, info) end
            ns.Print(text)
        end
    else
        ns.Print(L.HELP)
    end
end

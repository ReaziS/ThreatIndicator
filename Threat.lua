-- Reading your threat on one enemy.
--
-- UnitDetailedThreatSituation("player", unit) returns
--   isTanking  the enemy is attacking you
--   status     0 low, 1 above the tank, 2 tanking but not highest, 3 tanking securely; nil = not on its list
--   scaled     0..100, where 100 is the point the enemy turns to you (it allows for the
--              110% melee / 130% ranged rule); 100 while you hold it
--   raw        your threat as a percentage of the current tank's
-- In combat Forever may hand these back as secret values: then nothing is
-- compared here and the caller passes them on to the game to draw.
local _, ns = ...

local IsSecret = ns.IsSecret

-- Is this nameplate the one of `token` ("target", "focus")? Frames are compared,
-- not units, which the game may hide.
local function plateIs(plate, token)
    if not (plate and C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return false end
    local ok, p = pcall(C_NamePlate.GetNamePlateForUnit, token)
    return ok and p ~= nil and p == plate
end
ns.PlateIs = plateIs


-------------------------------------------------------------------------------
-- The rest of the group: their threat on an enemy, for the tank view.
-------------------------------------------------------------------------------
local roster, rosterAt = {}, nil

-- Party members and their pets, your pet; in a raid the raid members (their
-- pets are left out to keep it cheap). Rebuilt at most once per frame.
local function groupUnits()
    local now = GetTime and GetTime() or 0
    if rosterAt == now then return roster end
    rosterAt = now
    for i = #roster, 1, -1 do roster[i] = nil end
    if IsInRaid and IsInRaid() then
        local n = GetNumGroupMembers and GetNumGroupMembers() or 0
        for i = 1, n do roster[#roster + 1] = "raid" .. i end
    elseif IsInGroup and IsInGroup() then
        for i = 1, 4 do
            roster[#roster + 1] = "party" .. i
            roster[#roster + 1] = "partypet" .. i
        end
    end
    roster[#roster + 1] = "pet"
    return roster
end

local function isPlayer(u)
    if not UnitIsUnit then return false end
    local ok, same = pcall(UnitIsUnit, u, "player")
    return ok and not IsSecret(same) and same and true or false
end

-- Returns the highest threat (0..100, 100 = pulls it) any other member of the
-- group has on `unit`, or nil when nobody else is on its list; whether anyone
-- of the group is on its list at all; and which unit has that highest threat.
-- Secret answers are left out. A member the enemy is attacking is skipped too:
-- while you hold it that can only be you (in a raid you are one of raidN).
local function groupThreat(unit)
    local top, onList, who = nil, false, nil
    for _, m in ipairs(groupUnits()) do
        local okE, exists = pcall(UnitExists, m)
        if okE and not IsSecret(exists) and exists and not isPlayer(m) then
            local ok, tanking, status, scaled = pcall(UnitDetailedThreatSituation, m, unit)
            if ok and not IsSecret(tanking) and not IsSecret(status) and not IsSecret(scaled) and status ~= nil then
                onList = true
                if not tanking and type(scaled) == "number" and (top == nil or scaled > top) then
                    top, who = scaled, m
                end
            end
        end
    end
    return top, onList, who
end
ns.GroupThreat = groupThreat

local function read(unit)
    local ok, isTanking, status, scaled = pcall(UnitDetailedThreatSituation, "player", unit)
    if not ok then return "hide" end
    if IsSecret(isTanking) or IsSecret(status) or IsSecret(scaled) then
        return "secret", scaled, status, isTanking
    end
    if status == nil then return "hide" end               -- not on its threat list: not ours
    if type(scaled) ~= "number" then scaled = isTanking and 100 or 0 end
    return "plain", scaled, status, isTanking and true or false
end

-- Returns mode, value, status, isTanking, lead, margin
--   mode  "hide"   no threat on it (or it cannot be attacked / is dead)
--         "plain"  readable numbers
--         "secret" the game hides them; value/status/isTanking may be secret
--   lead  your lead over the next player in % (only plain, only while you hold
--         it, only when the game tells it: usually just for target and focus)
--   margin  true when value is not your threat but your margin on an enemy you
--         hold (tank view): 100 minus the threat of the closest other player,
--         so 100 = nobody near, 0 = someone is about to take it
function ns.ReadThreat(unit, plate)
    if not UnitDetailedThreatSituation then return "hide" end
    local okA, canAttack = pcall(UnitCanAttack, "player", unit)
    if okA and not IsSecret(canAttack) and not canAttack then return "hide" end
    local okD, dead = pcall(UnitIsDead, unit)
    if okD and not IsSecret(dead) and dead then return "hide" end

    -- The game answers more fully for "target" and "focus" than for a nameplate token.
    local token = unit
    if ns.db.targetFirst and plate then
        if plateIs(plate, "target") then token = "target"
        elseif plateIs(plate, "focus") then token = "focus" end
    end
    local mode, value, status, isTanking = read(token)
    if mode == "hide" and token ~= unit then mode, value, status, isTanking = read(unit) end
    if mode == "secret" then return mode, value, status, isTanking end

    local tank = ns.IsTank()
    if mode == "hide" or (value <= 0 and not isTanking) then
        -- Tank: an enemy fighting your group that you have no threat on is the
        -- one to grab first. Shown as an empty bar.
        if tank and ns.db.tankUntouched then
            local _, onList = groupThreat(unit)
            if onList then return "plain", 0, 0, false end
        end
        return "hide"
    end

    local lead
    if isTanking and UnitThreatPercentageOfLead then
        local ok, l = pcall(UnitThreatPercentageOfLead, "player", token)
        if ok and type(l) == "number" and not IsSecret(l) and l > 0 then lead = l end
    end

    -- Tank holding it: how close the rest of the group is, on every enemy (the
    -- game gives the lead only for target and focus).
    local margin
    if isTanking and tank and ns.db.tankMargin then
        local top = groupThreat(unit)
        value = math.max(0, math.min(100, 100 - (top or 0)))
        margin = true
    end
    return mode, value, status, isTanking, lead, margin
end

-- What the show rules say about this nameplate right now.
function ns.Allowed(unit)
    local db = ns.db
    if not db.enabled then return false end
    if db.onlyGroup and not (IsInGroup and IsInGroup()) then return false end
    if db.onlyCombat and not ns.inCombat then return false end
    if db.skipTrivial and UnitIsTrivial then
        local ok, trivial = pcall(UnitIsTrivial, unit)
        if ok and not IsSecret(trivial) and trivial then return false end
    end
    return true
end

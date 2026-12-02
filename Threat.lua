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

-- Returns mode, value, status, isTanking, lead
--   mode  "hide"   no threat on it (or it cannot be attacked / is dead)
--         "plain"  readable numbers
--         "secret" the game hides them; value/status/isTanking may be secret
--   lead  your lead over the next player in % (only plain, only while you hold
--         it, only when the game tells it: usually just for target and focus)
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
    if mode ~= "plain" then return mode, value, status, isTanking end
    if value <= 0 and not isTanking then return "hide" end

    local lead
    if isTanking and UnitThreatPercentageOfLead then
        local ok, l = pcall(UnitThreatPercentageOfLead, "player", token)
        if ok and type(l) == "number" and not IsSecret(l) and l > 0 then lead = l end
    end
    return mode, value, status, isTanking, lead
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

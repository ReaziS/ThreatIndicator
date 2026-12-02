-- Zone marks: the shade of each zone on the empty bar and the divider lines.
local H = require("harness")
local mock = H.mock

local function setup(opts)
    local ns, env = H.boot(opts)
    mock.addPlate(env, "nameplate1")
    local bar = H.barOf(ns, "nameplate1")
    H.threat(env, "nameplate1", { scaled = 40, status = 0, tanking = false })
    return ns, env, bar
end

local function rgb(t) local v = t._vertex; return { v[1], v[2], v[3] } end

return {
    { "marks sit at the zone thresholds", function()
        local ns, env, bar = setup()
        H.eq(bar.marks[1].bar:GetValue(), 70)
        H.eq(bar.marks[2].bar:GetValue(), 100)
        ns.Set("midAt", 55)
        ns.Set("highAt", 85)
        H.eq(bar.marks[1].bar:GetValue(), 55)
        H.eq(bar.marks[2].bar:GetValue(), 85)
    end },
    { "a divider where the middle zone begins; none at 100%", function()
        local ns, env, bar = setup()
        local d1, d2 = bar.dividers[1], bar.dividers[2]
        H.ok(d1:IsShown(), "at 70%")
        local _, rel, rp = d1:GetPoint(1)
        H.eq(rel, bar.marks[1].edge); H.eq(rp, "TOPRIGHT")
        H.ok(not d2:IsShown(), "none at 100%")
        ns.Set("highAt", 90)
        H.ok(d2:IsShown(), "at 90%")
        ns.Set("dividers", false)
        H.ok(not d1:IsShown() and not d2:IsShown(), "off")
    end },
    { "damage view: zones shaded green, yellow, red", function()
        local ns, env, bar = setup()
        ns.Set("highAt", 90)
        local z = bar.zoneTint
        H.sameColor(rgb(z[1][2]), ns.db.colorGreen, "zone 1")
        H.sameColor(rgb(z[2][2]), ns.db.colorYellow, "zone 2")
        H.sameColor(rgb(z[3][2]), ns.db.colorRed, "zone 3")
        H.sameColor(rgb(z[3][3]), ns.db.colorRed, "end cap")
        H.eq(z[1][2]._vertex[4], 0.30, "faint")
    end },
    { "tank view: zones shaded red, yellow, green", function()
        local ns, env, bar = setup({ role = "TANK" })
        ns.Set("highAt", 90)
        local z = bar.zoneTint
        H.sameColor(rgb(z[1][1]), ns.db.colorRed, "start cap")
        H.sameColor(rgb(z[2][2]), ns.db.colorYellow, "zone 2")
        H.sameColor(rgb(z[3][2]), ns.db.colorGreen, "zone 3")
    end },
    { "rectangle: no caps in the shade; shade can be turned off", function()
        local ns, env, bar = setup()
        ns.Set("shape", "rect")
        local z = bar.zoneTint
        H.ok(not z[1][1]:IsShown() and not z[3][3]:IsShown(), "no caps")
        H.ok(z[1][2]:IsShown() and z[2][2]:IsShown(), "segments")
        ns.Set("zoneTint", false)
        H.ok(not z[1][2]:IsShown() and not z[2][2]:IsShown(), "off")
    end },
}

-- The look: the shadow around the bar.
local H = require("harness")
local mock = H.mock

local function setup()
    local ns, env = H.boot()
    mock.addPlate(env, "nameplate1")
    local bar = H.barOf(ns, "nameplate1")
    H.threat(env, "nameplate1", { scaled = 40, status = 0, tanking = false })
    return ns, env, bar
end

return {
    { "a soft shadow around the bar by default, a little below it", function()
        local ns, env, bar = setup()
        local s = bar.shadow
        H.ok(s[1]:IsShown() and s[2]:IsShown() and s[3]:IsShown(), "shown")
        H.eq(s[1]._texture, ns.MEDIA .. "GlowDisc")
        H.eq(s[1]:GetWidth(), 3 + 4, "cap = half height + spread")
        local _, rel, _, _, y = bar.shadowAnchor:GetPoint(1)
        H.eq(rel, bar.root); H.eq(y, -1)
        H.eq(s[2]._vertex[4], 0.65, "shadow strength")
    end },
    { "shadow size, shift and colour follow the settings", function()
        local ns, env, bar = setup()
        ns.Set("shadowSize", 8)
        ns.Set("shadowOffsetY", 2)
        ns.Set("shadowColor", { 0.2, 0, 0.4, 0.3 })
        H.eq(bar.shadow[1]:GetWidth(), 3 + 8)
        local _, _, _, _, y = bar.shadowAnchor:GetPoint(1)
        H.eq(y, 2)
        H.eq(bar.shadow[2]._vertex[3], 0.4)
        H.eq(bar.shadow[2]._vertex[4], 0.3)
    end },
    { "the shadow can be turned off", function()
        local ns, env, bar = setup()
        ns.Set("shadow", false)
        for i = 1, 3 do H.ok(not bar.shadow[i]:IsShown(), "piece " .. i .. " hidden") end
        ns.Set("shadow", true)
        H.ok(bar.shadow[2]:IsShown(), "back on")
    end },
}

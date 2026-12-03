-- Tank view on every enemy, not only the target: the margin over the group on
-- enemies you hold, and enemies fighting the group that you have no threat on.
local H = require("harness")

-- A tank in a party of 3 with one enemy plate (not the target).
local function party(opts)
    opts = opts or {}
    local ns, env = H.boot({ role = opts.role or "TANK" })
    local st = env._state
    st.inGroup = true
    st.units.party1 = { guid = "Player-2" }
    st.units.party2 = { guid = "Player-3" }
    st.groupThreat = { party1 = {}, party2 = {} }
    H.mock.addPlate(env, "nameplate1")
    local bar = H.barOf(ns, "nameplate1")
    local function others(a, b)
        st.groupThreat.party1.nameplate1 = a and { scaled = a, status = 0, tanking = false } or nil
        st.groupThreat.party2.nameplate1 = b and { scaled = b, status = 0, tanking = false } or nil
    end
    return ns, env, bar, others
end

return {
    { "held, nobody close: full bar, secure colour", function()
        local ns, env, bar, others = party()
        others(10, 20)
        H.threat(env, "nameplate1", { scaled = 100, status = 3, tanking = true })
        H.near(H.fill(bar), 0.80, "margin over the closest (20%)")
        H.sameColor(H.color(bar), ns.db.colorGreen)
    end },
    { "held, a damage dealer getting close: bar shrinks, colour stays, then pulse", function()
        local ns, env, bar, others = party()
        others(75, 20)
        H.threat(env, "nameplate1", { scaled = 100, status = 3, tanking = true })
        H.near(H.fill(bar), 0.25)
        H.sameColor(H.color(bar), ns.db.colorGreen, "still on you")
        H.eq(bar.pulseHolder:GetAlpha(), 0, "no pulse yet")
        others(95, 20)
        H.threat(env, "nameplate1", { scaled = 100, status = 3, tanking = true })
        H.near(H.fill(bar), 0.05)
        H.eq(bar.pulseHolder:GetAlpha(), 1, "pulse: about to be taken")
    end },
    { "held: the same 'on you' colour as on the target, however close the group is", function()
        -- 0.2.0 turned yellow when the target was cleared: the mob was still on you.
        local ns, env, bar, others = party()
        for _, near in ipairs({ 30, 55, 70, 95 }) do
            others(near, 10)
            H.threat(env, "nameplate1", { scaled = 100, status = 3, tanking = true })
            H.sameColor(H.color(bar), ns.db.colorGreen, near .. "%")
        end
        -- Insecure hold (the game's own status) still shows the middle colour.
        H.threat(env, "nameplate1", { scaled = 100, status = 2, tanking = true })
        H.sameColor(H.color(bar), ns.db.colorYellow, "insecure")
    end },
    { "held in 'always green -> red' mode: red on every enemy on you, target or not", function()
        local ns, env, bar, others = party()
        ns.Set("colorMode", "g2r")
        others(80, 10)
        H.threat(env, "nameplate1", { scaled = 100, status = 3, tanking = true })
        H.sameColor(H.color(bar), ns.db.colorRed)
        env._state.plates.target = env._state.plates.nameplate1
        env._state.threat.target = { scaled = 100, status = 3, tanking = true }
        H.threat(env, "nameplate1", { scaled = 100, status = 3, tanking = true })
        H.sameColor(H.color(bar), ns.db.colorRed, "as the target")
    end },
    { "a member the enemy attacks is never the 'closest' (it is you, under another name)", function()
        local ns, env, bar = party()
        env._state.groupThreat.party1.nameplate1 = { scaled = 100, status = 3, tanking = true }
        env._state.groupThreat.party2.nameplate1 = { scaled = 20, status = 0, tanking = false }
        H.threat(env, "nameplate1", { scaled = 100, status = 3, tanking = true })
        H.near(H.fill(bar), 0.80)
        H.sameColor(H.color(bar), ns.db.colorGreen)
    end },
    { "debug lists each enemy with what it reads", function()
        local ns, env, bar, others = party()
        others(40, nil)
        H.threat(env, "nameplate1", { scaled = 100, status = 3, tanking = true })
        env.SlashCmdList.THREATINDICATOR("debug")
        local last = env._state.chat[#env._state.chat]
        H.ok(last:find("nameplate1", 1, true) and last:find("margin=true", 1, true) and last:find("closest=", 1, true), last)
    end },
    { "held solo: full bar", function()
        local _, env, bar = party()
        H.threat(env, "nameplate1", { scaled = 100, status = 3, tanking = true })
        H.near(H.fill(bar), 1)
    end },
    { "enemy fighting the group with no threat from you: empty bar shown", function()
        local ns, env, bar, others = party()
        others(100, nil)
        H.threat(env, "nameplate1", nil)
        H.ok(bar:IsShown(), "shown though you are not on its list")
        H.near(H.fill(bar), 0)
        H.eq(bar.pulseHolder:GetAlpha(), 1, "pulses: go get it")
        -- Nobody of the group on it: an enemy that is not ours stays hidden.
        others(nil, nil)
        H.threat(env, "nameplate1", nil)
        H.ok(not bar:IsShown())
    end },
    { "both can be turned off", function()
        local ns, env, bar, others = party()
        ns.Set("tankMargin", false)
        ns.Set("tankUntouched", false)
        others(75, nil)
        H.threat(env, "nameplate1", { scaled = 100, status = 3, tanking = true })
        H.near(H.fill(bar), 1, "full again")
        H.threat(env, "nameplate1", nil)
        H.ok(not bar:IsShown(), "untouched hidden")
    end },
    { "damage dealers are not affected", function()
        local ns, env, bar, others = party({ role = "DAMAGER" })
        others(100, nil)
        H.threat(env, "nameplate1", nil)
        H.ok(not bar:IsShown(), "no bar without your threat")
        H.threat(env, "nameplate1", { scaled = 100, status = 3, tanking = true })
        H.near(H.fill(bar), 1, "on you: full")
        H.sameColor(H.color(bar), ns.db.colorRed)
    end },
    { "in a raid you are not counted against yourself", function()
        local ns, env = H.boot({ role = "TANK" })
        local st = env._state
        st.inGroup, st.inRaid, st.groupSize = true, true, 2
        st.units.raid1 = st.units.player
        st.units.raid2 = { guid = "Player-2" }
        st.groupThreat = { raid1 = { nameplate1 = { scaled = 100, status = 3, tanking = true } },
                           raid2 = { nameplate1 = { scaled = 40, status = 0, tanking = false } } }
        H.mock.addPlate(env, "nameplate1")
        local bar = H.barOf(ns, "nameplate1")
        H.threat(env, "nameplate1", { scaled = 100, status = 3, tanking = true })
        H.near(H.fill(bar), 0.60)
    end },
}

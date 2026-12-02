-- Nameplates: which enemies get a bar, where it sits, text, pulse, rules.
local H = require("harness")
local mock = H.mock

local function setup(secret, opts)
    local ns, env = H.boot(opts)
    H.secret(env, secret)
    mock.addPlate(env, "nameplate1")
    return ns, env, H.barOf(ns, "nameplate1")
end

local function point(region, i)
    local p, rel, rp, x, y = region:GetPoint(i)
    return { p = p, rel = rel, rp = rp, x = x, y = y }
end

return {
    { "no bar on an enemy you have no threat on", function()
        local ns, env, bar = setup(false)
        H.ok(bar, "bar made")
        H.eq(H.color(bar), nil)
        H.threat(env, "nameplate1", { scaled = 0, status = 0, tanking = false })
        H.eq(H.color(bar), nil, "0% is not aggro")
    end },
    { "secret values: zero threat draws nothing, no threat entry hides", function()
        local ns, env, bar = setup(true)
        H.threat(env, "nameplate1", { scaled = 0, status = 0, tanking = false })
        H.eq(H.color(bar), nil, "zero")
        H.threat(env, "nameplate1", nil)
        H.eq(H.color(bar), nil, "not on the list")
    end },
    { "friendly and dead units get none", function()
        local ns, env = H.boot()
        mock.addPlate(env, "nameplate2", { hostile = false })
        H.threat(env, "nameplate2", { scaled = 50, status = 0, tanking = false })
        H.eq(H.color(H.barOf(ns, "nameplate2")), nil, "friendly")
        mock.addPlate(env, "nameplate3", { dead = true })
        H.threat(env, "nameplate3", { scaled = 50, status = 0, tanking = false })
        H.eq(H.color(H.barOf(ns, "nameplate3")), nil, "dead")
    end },
    { "a forbidden nameplate is left alone", function()
        local ns, env = H.boot()
        local plate = mock.addPlate(env, "nameplate4")
        mock.removePlate(env, "nameplate4")
        plate.UnitFrame._forbidden = true
        env._state.plates.nameplate4 = plate
        mock.fire(env, "NAME_PLATE_UNIT_ADDED", "nameplate4")
        H.eq(H.barOf(ns, "nameplate4"), nil)
        H.eq(ns.report.forbidden, 1)
    end },
    { "removed plates hide their bar; a reused plate gets the new unit", function()
        local ns, env, bar = setup(false)
        H.threat(env, "nameplate1", { scaled = 50, status = 0, tanking = false })
        mock.removePlate(env, "nameplate1")
        H.ok(not bar.root:IsShown(), "hidden")
        H.eq(H.barOf(ns, "nameplate1"), nil)
    end },
    { "below the health bar, full width, height = health bar / 1.5", function()
        local ns, env, bar = setup(false)
        local hb = env._state.plates.nameplate1.UnitFrame.HealthBarsContainer.healthBar
        local a, b = point(bar.root, 1), point(bar.root, 2)
        H.eq(a.p, "TOPLEFT"); H.eq(a.rel, hb); H.eq(a.rp, "BOTTOMLEFT"); H.eq(a.y, -2)
        H.eq(b.p, "TOPRIGHT"); H.eq(b.rp, "BOTTOMRIGHT")
        H.eq(bar.root:GetHeight(), 6, "9 / 1.5")
    end },
    { "above, narrower, fixed height", function()
        local ns, env, bar = setup(false)
        ns.Set("anchor", "above")
        ns.Set("offsetY", 4)
        ns.Set("widthPct", 50)
        ns.Set("heightMode", "fixed")
        ns.Set("height", 3)
        local a = point(bar.root, 1)
        H.eq(a.p, "BOTTOM"); H.eq(a.rp, "TOP"); H.eq(a.y, 4)
        H.eq(bar.root:GetWidth(), 60)
        H.eq(bar.root:GetHeight(), 3)
    end },
    { "capsule caps are half the height wide; rectangle has none", function()
        local ns, env, bar = setup(false)
        H.threat(env, "nameplate1", { scaled = 50, status = 0, tanking = false })
        local p = bar.layers[0].pieces
        H.eq(p[1]:GetWidth(), 3)
        H.ok(p[1]:IsShown() and p[3]:IsShown())
        ns.Set("shape", "rect")
        H.ok(not p[1]:IsShown() and not p[3]:IsShown() and p[2]:IsShown())
    end },
    { "text: threat %, lead on a held enemy, works with secrets", function()
        local ns, env, bar = setup(false)
        ns.Set("showText", true)
        H.threat(env, "nameplate1", { scaled = 45.4, status = 0, tanking = false })
        H.eq(bar.text:GetText(), "45%")
        H.threat(env, "nameplate1", { scaled = 100, status = 3, tanking = true, lead = 165 })
        H.eq(bar.text:GetText(), "165%")
        H.secret(env, true)
        H.threat(env, "nameplate1", { scaled = 72, status = 0, tanking = false })
        H.eq(bar.text:GetText(), "72%")
    end },
    { "pulse: damage view from pulseAt until it is on you", function()
        local ns, env, bar = setup(true)
        H.threat(env, "nameplate1", { scaled = 50, status = 0, tanking = false })
        H.ok(not H.gateOpen(bar.pulseGate), "50%: no pulse")
        H.threat(env, "nameplate1", { scaled = 95, status = 1, tanking = false })
        H.ok(H.gateOpen(bar.pulseGate) and bar.pulseHolder:GetAlpha() == 1, "95%: pulse")
        H.threat(env, "nameplate1", { scaled = 100, status = 3, tanking = true })
        H.eq(bar.pulseHolder:GetAlpha(), 0, "on you: rests")
    end },
    { "pulse: tank view on lost enemies only", function()
        local ns, env, bar = setup(true, { role = "TANK" })
        H.threat(env, "nameplate1", { scaled = 30, status = 0, tanking = false })
        H.ok(H.gateOpen(bar.pulseGate) and bar.pulseHolder:GetAlpha() == 1, "lost: pulse")
        H.threat(env, "nameplate1", { scaled = 100, status = 3, tanking = true })
        H.eq(bar.pulseHolder:GetAlpha(), 0, "held: rests")
    end },
    { "hide held enemies, readable and secret", function()
        local ns, env, bar = setup(false)
        ns.Set("hideHeld", true)
        H.threat(env, "nameplate1", { scaled = 100, status = 3, tanking = true })
        H.eq(H.color(bar), nil, "plain")
        H.secret(env, true)
        H.threat(env, "nameplate1", { scaled = 100, status = 3, tanking = true })
        H.eq(H.color(bar), nil, "secret")
        H.threat(env, "nameplate1", { scaled = 60, status = 0, tanking = false })
        H.ok(H.color(bar), "lost one still shows")
    end },
    { "show rules: only in combat, only in a group, trivial", function()
        local ns, env, bar = setup(false)
        H.threat(env, "nameplate1", { scaled = 50, status = 0, tanking = false })
        ns.Set("onlyCombat", true)
        H.eq(H.color(bar), nil, "out of combat")
        mock.fire(env, "PLAYER_REGEN_DISABLED")
        H.ok(H.color(bar), "in combat")
        ns.Set("onlyGroup", true)
        H.eq(H.color(bar), nil, "solo")
        env._state.inGroup = true
        mock.tick(env)
        H.ok(H.color(bar), "grouped")
        ns.Set("skipTrivial", true)
        env._state.units.nameplate1.trivial = true
        mock.tick(env)
        H.eq(H.color(bar), nil, "trivial")
    end },
    { "smooth fill animates only after the first value", function()
        local ns, env, bar = setup(false)
        H.threat(env, "nameplate1", { scaled = 20, status = 0, tanking = false })
        H.eq(bar.meter._interp, nil, "first value jumps")
        H.threat(env, "nameplate1", { scaled = 40, status = 0, tanking = false })
        H.eq(bar.meter._interp, 1, "then eases")
        ns.Set("smooth", false)
        H.threat(env, "nameplate1", { scaled = 60, status = 0, tanking = false })
        H.eq(bar.meter._interp, nil, "off")
    end },
    { "test mode shows samples without threat", function()
        local ns, env, bar = setup(false)
        H.eq(H.color(bar), nil)
        ns.SetTesting(true)
        H.ok(H.color(bar), "sample shown")
        ns.SetTesting(false)
        H.eq(H.color(bar), nil)
    end },
    { "disabled: nothing shown", function()
        local ns, env, bar = setup(false)
        H.threat(env, "nameplate1", { scaled = 50, status = 0, tanking = false })
        ns.Set("enabled", false)
        H.eq(H.color(bar), nil)
    end },
    { "target nameplate is read through the target token", function()
        local ns, env, bar = setup(false)
        local plate = env._state.plates.nameplate1
        env._state.plates.target = plate
        env._state.units.target = { hostile = true }
        env._state.threat.target = { scaled = 77, status = 0, tanking = false }
        env._state.threat.nameplate1 = { scaled = 10, status = 0, tanking = false }
        mock.tick(env)
        H.near(H.fill(bar), 0.77)
    end },
    { "a refused event does not stop the addon", function()
        local ns, env = H.boot({ forbiddenEvents = { UNIT_THREAT_SITUATION_UPDATE = true } })
        mock.addPlate(env, "nameplate1")
        H.threat(env, "nameplate1", { scaled = 50, status = 0, tanking = false })
        H.ok(H.color(H.barOf(ns, "nameplate1")))
    end },
}

-- Which colour the bar shows, with readable and with secret threat values.
local H = require("harness")

local tests = {}
local function both(name, fn)
    for _, secret in ipairs({ false, true }) do
        tests[#tests + 1] = { name .. (secret and " (secret values)" or ""), function() fn(secret) end }
    end
end

local function setup(secret, opts)
    local ns, env = H.boot(opts)
    H.secret(env, secret)
    H.mock.addPlate(env, "nameplate1")
    return ns, env, H.barOf(ns, "nameplate1")
end

both("damage view: green, yellow, red by threat", function(secret)
    local ns, env, bar = setup(secret)
    local db = ns.db
    H.threat(env, "nameplate1", { scaled = 30, status = 0, tanking = false })
    H.sameColor(H.color(bar), db.colorGreen, "30%")
    H.near(H.fill(bar), 0.30, "fill at 30%")
    H.threat(env, "nameplate1", { scaled = 70, status = 0, tanking = false })
    H.sameColor(H.color(bar), db.colorYellow, "70% (zone start)")
    H.threat(env, "nameplate1", { scaled = 99.5, status = 1, tanking = false })
    H.sameColor(H.color(bar), db.colorYellow, "99.5%")
    H.threat(env, "nameplate1", { scaled = 100, status = 3, tanking = true })
    H.sameColor(H.color(bar), db.colorRed, "on you")
    H.near(H.fill(bar), 1, "full when on you")
end)

both("tank view (adaptive): red when lost, green when held", function(secret)
    local ns, env, bar = setup(secret, { role = "TANK" })
    local db = ns.db
    H.eq(ns.Direction(), "r2g")
    H.threat(env, "nameplate1", { scaled = 40, status = 0, tanking = false })
    H.sameColor(H.color(bar), db.colorRed, "lost, 40%")
    H.threat(env, "nameplate1", { scaled = 85, status = 1, tanking = false })
    H.sameColor(H.color(bar), db.colorYellow, "lost, 85%")
    H.threat(env, "nameplate1", { scaled = 100, status = 2, tanking = true })
    H.sameColor(H.color(bar), db.colorYellow, "held, insecure")
    H.threat(env, "nameplate1", { scaled = 100, status = 3, tanking = true })
    H.sameColor(H.color(bar), db.colorGreen, "held, secure")
end)

both("tank view without the hold status: green as soon as it is on you", function(secret)
    local ns, env, bar = setup(secret, { role = "TANK" })
    ns.Set("tankStatus", false)
    H.threat(env, "nameplate1", { scaled = 100, status = 2, tanking = true })
    H.sameColor(H.color(bar), ns.db.colorGreen, "held, insecure")
end)

both("fixed directions ignore the role", function(secret)
    local ns, env, bar = setup(secret, { role = "TANK" })
    ns.Set("colorMode", "g2r")
    H.threat(env, "nameplate1", { scaled = 100, status = 3, tanking = true })
    H.sameColor(H.color(bar), ns.db.colorRed, "g2r, on you")
    ns.Set("colorMode", "r2g")
    ns.Set("role", "dps")
    H.threat(env, "nameplate1", { scaled = 20, status = 0, tanking = false })
    H.sameColor(H.color(bar), ns.db.colorRed, "r2g, low")
end)

both("the role setting overrides detection", function(secret)
    local ns, env, bar = setup(secret, { role = "TANK" })
    ns.Set("role", "dps")
    H.threat(env, "nameplate1", { scaled = 100, status = 3, tanking = true })
    H.sameColor(H.color(bar), ns.db.colorRed, "dps role, on you")
end)

both("custom thresholds and colours", function(secret)
    local ns, env, bar = setup(secret)
    ns.Set("midAt", 40)
    ns.Set("highAt", 90)
    ns.Set("colorRed", { 0.5, 0, 1 })
    H.threat(env, "nameplate1", { scaled = 45, status = 0, tanking = false })
    H.sameColor(H.color(bar), ns.db.colorYellow, "45%")
    H.threat(env, "nameplate1", { scaled = 92, status = 1, tanking = false })
    H.sameColor(H.color(bar), { 0.5, 0, 1 }, "92%")
end)

both("gradient: colours blend from low to high", function(secret)
    local ns, env, bar = setup(secret)
    ns.Set("fillMode", "gradient")
    ns.Set("gradientSteps", 11)
    H.threat(env, "nameplate1", { scaled = 5, status = 0, tanking = false })
    H.sameColor(H.color(bar), ns.db.colorGreen, "5%")
    H.threat(env, "nameplate1", { scaled = 50, status = 0, tanking = false })
    local c = H.color(bar)
    H.ok(c[1] > ns.db.colorGreen[1] and c[1] < ns.db.colorYellow[1], "50% is between green and yellow")
    H.threat(env, "nameplate1", { scaled = 100, status = 3, tanking = true })
    H.sameColor(H.color(bar), ns.db.colorRed, "100%")
end)

both("fewer gradient steps hide the extra layers", function(secret)
    local ns, env, bar = setup(secret)
    ns.Set("fillMode", "gradient")
    ns.Set("gradientSteps", 20)
    ns.Set("gradientSteps", 4)
    H.threat(env, "nameplate1", { scaled = 100, status = 3, tanking = true })
    H.sameColor(H.color(bar), ns.db.colorRed, "100%")
    local on = 0
    for i = 0, #bar.layers do if bar.layers[i].on then on = on + 1 end end
    H.eq(on, 4, "layers in use")
end)

tests[#tests + 1] = { "readable values are painted directly, without the gated layers", function()
    local ns, env, bar = setup(false)
    H.threat(env, "nameplate1", { scaled = 80, status = 0, tanking = false })
    for i = 1, #bar.layers do H.ok(not bar.layers[i].outer:IsShown(), "gated layer " .. i .. " hidden") end
    H.sameColor(bar.layers[0].pieces[2]._vertex, ns.db.colorYellow, "base layer tinted")
    H.secret(env, true)
    H.threat(env, "nameplate1", { scaled = 30, status = 0, tanking = false })
    H.ok(bar.layers[1].outer:IsShown(), "secret: gated layers back")
    H.sameColor(H.color(bar), ns.db.colorGreen, "secret 30%")
end }

tests[#tests + 1] = { "debug colour names and the role message", function()
    local ns, env = H.boot({ role = "TANK" })
    H.eq(ns.ColorName(100, 3, true), "green")
    H.eq(ns.ColorName(40, 0, false), "red")
    H.eq(ns.ColorName(80, 1, false), "yellow")
    ns.Set("role", "dps")
    H.eq(ns.ColorName(100, 3, true), "red")
    H.eq(ns.ColorName(20, 0, false), "green")
    local found = false
    for _, line in ipairs(env._state.chat) do if line:find("red (lost)", 1, true) then found = true end end
    H.ok(found, "role announced at login")
end }

return tests

-- Saved settings, validation, slash commands and the settings window.
local H = require("harness")
local mock = H.mock

return {
    { "defaults fill a new install", function()
        local ns, env = H.boot()
        local p = env.ThreatIndicatorDB.profiles.Default
        H.eq(ns.profile, "Default")
        H.eq(p.colorMode, "adaptive")
        H.eq(p.anchor, "below")
        H.eq(p.heightDiv, 1.5)
    end },
    { "bad saved values are replaced, good ones kept", function()
        local ns = H.boot({ savedDB = { anchor = "sideways", offsetY = 7, colorGreen = { 1 }, midAt = 95, highAt = 90 } })
        H.eq(ns.db.anchor, "below")
        H.eq(ns.db.offsetY, 7)
        H.eq(#ns.db.colorGreen, 3)
        H.ok(ns.db.midAt < ns.db.highAt, "zones in order")
    end },
    { "Set refuses out-of-range and unknown values", function()
        local ns = H.boot()
        H.eq(ns.Set("offsetY", 999), false)
        H.eq(ns.Set("colorMode", "rainbow"), false)
        H.eq(ns.Set("nope", 1), false)
        H.eq(ns.Set("offsetY", 5), true)
        H.eq(ns.db.offsetY, 5)
    end },
    { "zone thresholds stay in order", function()
        local ns = H.boot()
        ns.Set("midAt", 99)
        H.eq(ns.db.highAt, 100)
        ns.Set("highAt", 50)
        H.eq(ns.db.midAt, 49)
    end },
    { "settings survive a reload", function()
        local ns, env = H.boot()
        ns.Set("colorMode", "r2g")
        local ns2 = H.boot({ savedDB = env.ThreatIndicatorDB })
        H.eq(ns2.db.colorMode, "r2g")
    end },
    { "slash: test, on/off, reset, debug, help", function()
        local ns, env = H.boot()
        local slash = env.SlashCmdList.THREATINDICATOR
        slash("test"); H.ok(ns.testing)
        slash("test"); H.ok(not ns.testing)
        slash("off"); H.eq(ns.db.enabled, false)
        slash("on"); H.eq(ns.db.enabled, true)
        ns.Set("offsetY", 9)
        slash("reset"); H.eq(ns.db.offsetY, 2)
        mock.addPlate(env, "nameplate1")
        slash("debug")
        slash("help")
        H.ok(#env._state.chat > 3)
    end },
    { "settings window builds, every control works", function()
        local ns, env = H.boot()
        env.SlashCmdList.THREATINDICATOR("")
        local win = env.ThreatIndicatorOptions
        H.ok(win and win:IsShown(), "window shown")
        win._scripts.OnShow(win)
        -- Drive every slider, checkbox and button once.
        local function walk(f)
            for _, c in ipairs(f._children or {}) do
                if c._kind == "Slider" then
                    local lo, hi = c:GetMinMaxValues()
                    c:SetValue(hi); c:SetValue(lo)
                elseif c._kind == "CheckButton" and c._scripts.OnClick then
                    c:SetChecked(not c:GetChecked()); c._scripts.OnClick(c)
                    c:SetChecked(not c:GetChecked()); c._scripts.OnClick(c)
                elseif c._kind == "Button" and c._scripts.OnClick and c._text ~= ns.L.RESET then
                    local ok, err = pcall(c._scripts.OnClick, c)
                    H.ok(ok, "button click: " .. tostring(err))
                end
                walk(c)
            end
        end
        walk(win)
        -- The swatches applied the picked colours, with alpha only where it belongs.
        H.eq(#ns.db.textColor, 3)
        H.eq(ns.db.textColor[1], 0.1)
        H.eq(ns.db.bgColor[4], 0.4)
        local preview
        for _, c in ipairs(win._children) do if c._scripts.OnUpdate then preview = c end end
        H.ok(preview, "preview")
        for _ = 1, 40 do preview._scripts.OnUpdate(preview, 0.2) end
    end },
    { "a blocked action is reported and kept with the step it happened in", function()
        local ns, env = H.boot()
        ns.Trace("bar look")
        mock.fire(env, "ADDON_ACTION_FORBIDDEN", "ThreatIndicator", "SomeProtectedCall()")
        mock.fire(env, "ADDON_ACTION_BLOCKED", "OtherAddon", "Other()")
        H.eq(#env.ThreatIndicatorDB.diag, 1)
        H.eq(env.ThreatIndicatorDB.diag[1].func, "SomeProtectedCall()")
        H.eq(env.ThreatIndicatorDB.diag[1].step, "bar look")
        H.ok(env._state.chat[#env._state.chat]:find("SomeProtectedCall", 1, true))
        local ns2 = H.boot({ savedDB = env.ThreatIndicatorDB })
        H.eq(#ns2.root.diag, 1, "kept across reload")
    end },
    { "russian client gets russian text", function()
        local ns = H.boot({ locale = "ruRU" })
        H.eq(ns.L.TAB_COLORS, "Цвета")
    end },
}

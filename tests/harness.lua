-- Test helpers: boots the addon in a fresh mock client, the way the game does
-- (files in TOC order, SavedVariables, ADDON_LOADED, PLAYER_LOGIN), and reads
-- back what a bar actually shows.
local mock = require("wowmock")

local H = { mock = mock }
H.DIR = (ROOT_DIR or ".") .. "/"
local NAME = "ThreatIndicator"

local function tocFiles()
    local files = {}
    for line in io.lines(H.DIR .. NAME .. ".toc") do
        line = line:gsub("\r", "")
        if line ~= "" and not line:match("^##") and line:match("%.lua$") then files[#files + 1] = line end
    end
    return files
end

-- opts: savedDB, locale, forbiddenEvents, role ("TANK"), class
function H.boot(opts)
    opts = opts or {}
    local env = mock.new(opts)
    env._state.units.player = { class = opts.class or "MAGE", guid = opts.guid or "Player-1" }
    env._state.role = opts.role
    local ns = {}
    for _, file in ipairs(tocFiles()) do
        local chunk = assert(loadfile(H.DIR .. file))
        setfenv(chunk, env)
        chunk(NAME, ns)
    end
    env.ThreatIndicatorDB = opts.savedDB
    mock.fire(env, "ADDON_LOADED", NAME)
    mock.fire(env, "PLAYER_LOGIN")
    return ns, env
end

-- Sets your threat on `unit`: { scaled =, status =, tanking =, lead = }.
function H.threat(env, unit, t)
    env._state.threat[unit] = t
    mock.fire(env, "UNIT_THREAT_LIST_UPDATE", unit)
end

function H.secret(env, on) env._state.secretThreat = on end

-------------------------------------------------------------------------------
-- Reading a bar the way the screen would show it
-------------------------------------------------------------------------------
local function gateOpen(g)
    local f = g:_fraction()
    assert(f == 0 or f == 1, "a gate is half open: " .. tostring(f))
    return f == 1
end
H.gateOpen = gateOpen

-- The fill colour on screen ({r,g,b}), or nil when nothing is drawn.
function H.color(bar)
    if not bar.root:IsShown() or bar.root:GetAlpha() == 0 then return nil end
    if not gateOpen(bar.vis) then return nil end
    if bar.meter:_fraction() <= 0 then return nil end
    local best, bestLevel
    local function consider(layer)
        if not (layer and layer.on and layer.outer:IsShown()) then return end
        if layer.gate and not gateOpen(layer.gate) then return end
        local lvl = layer.outer:GetFrameLevel()
        if not bestLevel or lvl > bestLevel then best, bestLevel = layer, lvl end
    end
    for i = 0, #bar.layers do consider(bar.layers[i]) end
    for s = 2, 3 do consider(bar.statusLayers[s]) end
    if not best then return nil end
    return best.pieces[2]._vertex
end

function H.fill(bar) return bar.meter:_fraction() end

function H.barOf(ns, unit) return ns.activeBars[unit] end

-------------------------------------------------------------------------------
-- Assertions
-------------------------------------------------------------------------------
function H.eq(a, b, msg)
    if a ~= b then error((msg or "values differ") .. ": expected " .. tostring(b) .. ", got " .. tostring(a), 2) end
end
function H.ok(v, msg) if not v then error(msg or "expected true", 2) end end
function H.near(a, b, msg)
    if math.abs(a - b) > 1e-6 then error((msg or "not near") .. ": expected " .. b .. ", got " .. a, 2) end
end
function H.sameColor(c, ref, msg)
    if not c then error((msg or "color") .. ": nothing drawn", 2) end
    for i = 1, 3 do
        if math.abs(c[i] - ref[i]) > 1e-6 then
            error(string.format("%s: expected %.2f,%.2f,%.2f got %.2f,%.2f,%.2f", msg or "color",
                ref[1], ref[2], ref[3], c[1], c[2], c[3]), 2)
        end
    end
end

return H

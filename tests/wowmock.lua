-- A small mock of the WoW: Forever client: frames, status bars, nameplates,
-- threat API and secret values. Only what Threat Indicator touches.
--
-- Secret values are userdata that raise an error on comparison, arithmetic,
-- concatenation and tostring, as the real ones do for addon code. The mock's
-- own "game side" (StatusBar:SetValue, SetFormattedText, SetAlphaFromBoolean)
-- unwraps them, as the client does.
local M = {}

-------------------------------------------------------------------------------
-- Secret values
-------------------------------------------------------------------------------
local secretOf = setmetatable({}, { __mode = "k" })
local function refuse() error("attempt to use a secret value", 2) end

function M.secret(v)
    local s = newproxy(true)
    local mt = getmetatable(s)
    mt.__lt, mt.__le, mt.__add, mt.__sub, mt.__mul, mt.__div = refuse, refuse, refuse, refuse, refuse, refuse
    mt.__concat, mt.__unm, mt.__len, mt.__tostring = refuse, refuse, refuse, refuse
    mt.__index = refuse
    secretOf[s] = { v }
    return s
end
local function isSecret(v) return type(v) == "userdata" and secretOf[v] ~= nil end
local function unwrap(v)
    if isSecret(v) then return secretOf[v][1] end
    return v
end
M.unwrap, M.isSecret = unwrap, isSecret

-------------------------------------------------------------------------------
-- Frames
-------------------------------------------------------------------------------
local function newRegion(kind, parent)
    local r = { _kind = kind, _parent = parent, _shown = true, _points = {}, _alpha = 1, _w = 0, _h = 0 }
    function r:SetPoint(p, rel, rp, x, y)
        if type(rel) == "number" then rel, rp, x, y = nil, p, rel, rp end
        table.insert(self._points, { p, rel, rp, x or 0, y or 0 })
    end
    function r:ClearAllPoints() self._points = {} end
    function r:SetAllPoints(rel) self._points = { { "ALL", rel or self._parent } } end
    function r:GetPoint(i) local p = self._points[i or 1]; if p then return unpack(p) end end
    function r:GetNumPoints() return #self._points end
    function r:SetSize(w, h) self._w, self._h = w, h end
    function r:SetWidth(w) self._w = w end
    function r:SetHeight(h) self._h = h end
    function r:GetWidth() return self._w end
    function r:GetHeight() return self._h end
    function r:Show() self._shown = true end
    function r:Hide() self._shown = false end
    function r:SetShown(v) self._shown = v and true or false end
    function r:IsShown() return self._shown end
    function r:IsVisible()
        local f = self
        while f do
            if not f._shown then return false end
            f = f._parent
        end
        return true
    end
    function r:SetAlpha(a) self._alpha = a end
    function r:GetAlpha() return self._alpha end
    function r:GetParent() return self._parent end
    function r:IsForbidden() return self._forbidden or false end
    -- textures
    function r:SetTexture(t) self._texture = t end
    function r:SetColorTexture(r1, g, b, a) self._texture = "color"; self._color = { r1, g, b, a } end
    function r:SetTexCoord(...) self._coords = { ... } end
    function r:SetVertexColor(r1, g, b, a) self._vertex = { r1, g, b, a or 1 } end
    function r:SetBlendMode(m) self._blend = m end
    function r:SetAtlas(a) self._texture = a end
    function r:SetDrawLayer() end
    -- font strings
    function r:SetFont(f, size, flags) self._font = { f, size, flags }; return true end
    function r:SetText(t) self._text = t end
    function r:GetText() return self._text end
    function r:SetFormattedText(fmt, ...)
        local args = { ... }
        for i = 1, select("#", ...) do args[i] = unwrap(args[i]) end
        self._text = string.format(fmt, unpack(args, 1, select("#", ...)))
    end
    function r:SetTextColor(...) self._textColor = { ... } end
    function r:SetJustifyH() end
    function r:SetJustifyV() end
    function r:SetWordWrap() end
    function r:GetStringHeight() return 12 end
    function r:GetStringWidth() return 40 end
    return r
end

local frameMethods = {}
function frameMethods:CreateTexture(_, layer, _, sub)
    local t = newRegion("Texture", self)
    t._layer, t._sub = layer, sub
    table.insert(self._regions, t)
    return t
end
function frameMethods:CreateFontString(_, layer)
    local t = newRegion("FontString", self)
    t._layer = layer
    table.insert(self._regions, t)
    return t
end
function frameMethods:SetFrameLevel(l) self._level = l end
function frameMethods:GetFrameLevel() return self._level end
function frameMethods:SetFrameStrata(s) self._strata = s end
function frameMethods:SetClipsChildren(v) self._clips = v end
function frameMethods:EnableMouse() end
function frameMethods:EnableMouseWheel() end
function frameMethods:SetMovable() end
function frameMethods:SetToplevel() end
function frameMethods:SetClampedToScreen() end
function frameMethods:RegisterForDrag() end
function frameMethods:StartMoving() end
function frameMethods:StopMovingOrSizing() end
function frameMethods:SetScript(name, fn) self._scripts[name] = fn end
function frameMethods:GetScript(name) return self._scripts[name] end
function frameMethods:SetBackdrop() end
function frameMethods:SetBackdropColor() end
function frameMethods:SetBackdropBorderColor() end
function frameMethods:SetEnabled(v) self._enabled = v end
function frameMethods:SetChecked(v) self._checked = v and true or false end
function frameMethods:GetChecked() return self._checked end
function frameMethods:SetText(t) self._text = t end
function frameMethods:GetText() return self._text or "" end
-- EditBox
function frameMethods:SetAutoFocus() end
function frameMethods:SetMaxLetters() end
function frameMethods:SetFocus() self._focus = true end
function frameMethods:ClearFocus() self._focus = false end
function frameMethods:HighlightText() self._highlight = true end
function frameMethods:SetCursorPosition() end
function frameMethods:SetScale(s) self._scale = s end
function frameMethods:GetEffectiveScale() return 1 end
function frameMethods:SetAlphaFromBoolean(b, t, f)
    self._alpha = unwrap(b) and t or f
end
function frameMethods:RegisterEvent(e)
    if self._env._state.forbiddenEvents[e] then error("forbidden event " .. e) end
    self._events[e] = true
    self._env._state.listeners[self] = true
end
function frameMethods:UnregisterEvent(e) self._events[e] = nil end
-- Slider
function frameMethods:SetMinMaxValues(a, b) self._min, self._max = a, b end
function frameMethods:GetMinMaxValues() return self._min, self._max end
function frameMethods:SetValueStep() end
function frameMethods:SetObeyStepOnDrag() end
function frameMethods:SetOrientation() end
function frameMethods:SetThumbTexture() end
function frameMethods:GetValue() return self._value end
function frameMethods:SetValue(v, interp)
    if self._kind == "StatusBar" then
        v = unwrap(v)
        if type(v) ~= "number" then error("SetValue: bad argument") end
        self._interp = interp
    end
    self._value = v
    if self._kind == "Slider" and self._scripts.OnValueChanged then self._scripts.OnValueChanged(self, v) end
end
-- StatusBar
function frameMethods:SetStatusBarTexture(t)
    if type(t) ~= "table" then t = self:CreateTexture(); end
    self._barTexture = t
end
function frameMethods:GetStatusBarTexture() return self._barTexture end
function frameMethods:SetStatusBarColor(...) self._barColor = { ... } end
-- Fraction of a status bar's fill, from what the game knows.
function frameMethods:_fraction()
    local v, lo, hi = self._value or 0, self._min or 0, self._max or 1
    if hi <= lo then return v >= hi and 1 or 0 end
    return math.max(0, math.min(1, (v - lo) / (hi - lo)))
end
function frameMethods:CreateAnimationGroup()
    local g = { _playing = false }
    function g:SetLooping() end
    function g:CreateAnimation()
        local a = {}
        function a:SetFromAlpha() end
        function a:SetToAlpha() end
        function a:SetDuration() end
        function a:SetOrder() end
        return a
    end
    function g:Play() self._playing = true end
    function g:Stop() self._playing = false end
    function g:IsPlaying() return self._playing end
    return g
end

function M.newFrame(env, kind, name, parent)
    local f = newRegion(kind or "Frame", parent)
    f._env = env
    f._regions, f._scripts, f._events, f._children = {}, {}, {}, {}
    f._level = parent and ((parent._level or 0) + 1) or 0
    for k, fn in pairs(frameMethods) do f[k] = fn end
    if parent and parent._children then table.insert(parent._children, f) end
    if kind == "StatusBar" then f._min, f._max, f._value = 0, 1, 0 end
    if name then env[name] = f end
    return f
end

-------------------------------------------------------------------------------
-- Environment
-------------------------------------------------------------------------------
function M.new(opts)
    opts = opts or {}
    local env = {}
    setmetatable(env, { __index = _G })
    local state = {
        units = {}, threat = {}, plates = {}, chat = {}, listeners = {}, tickers = {},
        forbiddenEvents = opts.forbiddenEvents or {}, time = 0, inGroup = false, locale = opts.locale or "enUS",
        secretThreat = false,
    }
    env._state = state
    env.issecretvalue = isSecret
    env.print = function(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
        table.insert(state.chat, table.concat(parts, " "))
    end
    env.CreateFrame = function(kind, name, parent) return M.newFrame(env, kind, name, parent) end
    env.UIParent = M.newFrame(env, "Frame", "UIParent")
    env.UISpecialFrames = {}
    env.tinsert = table.insert
    env.STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
    env.GetLocale = function() return state.locale end
    env.GetTime = function() return state.time end
    env.GetBuildInfo = function() return "1.60.1", "1", "Nov 1 2026", 16001 end
    env.InCombatLockdown = function() return state.inCombat or false end
    env.IsInGroup = function() return state.inGroup end
    env.UnitExists = function(u) return state.units[u] ~= nil end
    env.UnitGUID = function(u) local d = state.units[u]; return d and d.guid end
    env.UnitClass = function(u) local d = state.units[u]; return d and d.class, d and d.class end
    env.UnitCanAttack = function(_, u) local d = state.units[u]; return d ~= nil and d.hostile ~= false end
    env.UnitIsDead = function(u) local d = state.units[u]; return d and d.dead or false end
    env.UnitIsTrivial = function(u) local d = state.units[u]; return d and d.trivial or false end
    env.UnitGroupRolesAssigned = function() return state.role or "NONE" end
    env.Enum = { StatusBarInterpolation = { Immediate = 0, ExponentialEaseOut = 1 } }
    env.C_Timer = {
        NewTicker = function(sec, fn)
            local t = { sec = sec, fn = fn }
            function t:Cancel() self.cancelled = true end
            table.insert(state.tickers, t)
            return t
        end,
        After = function(_, fn) fn() end,
    }
    env.IsInRaid = function() return state.inRaid or false end
    env.GetNumGroupMembers = function() return state.groupSize or 0 end
    env.UnitIsUnit = function(a, b)
        local da, db = state.units[a], state.units[b]
        return da ~= nil and da == db
    end
    -- Threat of `who` on `u`: the player's from state.threat, others' from
    -- state.groupThreat[who][u].
    env.UnitDetailedThreatSituation = function(who, u)
        local t
        if who == "player" then t = state.threat[u]
        else t = state.groupThreat and state.groupThreat[who] and state.groupThreat[who][u] end
        if not t then return nil end
        if state.secretThreat then
            return M.secret(t.tanking), M.secret(t.status), M.secret(t.scaled), M.secret(t.raw or t.scaled)
        end
        return t.tanking, t.status, t.scaled, t.raw or t.scaled
    end
    env.UnitThreatPercentageOfLead = function(_, u)
        local t = state.threat[u]
        if state.secretThreat then return M.secret(t and t.lead or 0) end
        return t and t.lead or 0
    end
    env.C_NamePlate = {
        GetNamePlateForUnit = function(u) return state.plates[u] end,
        GetNamePlates = function()
            local list = {}
            for _, p in pairs(state.plates) do table.insert(list, p) end
            return list
        end,
    }
    env.SlashCmdList = {}
    env.Settings = {
        RegisterCanvasLayoutCategory = function(frame, name) return { frame = frame, name = name, GetID = function() return 1 end } end,
        RegisterAddOnCategory = function() end,
    }
    -- The colour picker "picks" state.pick ({r, g, b, a}) at once.
    local picker = M.newFrame(env, "Frame", nil)
    state.pick = { 0.1, 0.2, 0.3, 0.4 }
    function picker:SetupColorPickerAndShow(info)
        self.info = info
        info.swatchFunc()
        if info.hasOpacity then info.opacityFunc() end
    end
    function picker:GetColorRGB() return state.pick[1], state.pick[2], state.pick[3] end
    function picker:GetColorAlpha() return state.pick[4] end
    env.ColorPickerFrame = picker
    return env
end

-- Fires an event on every frame registered for it.
function M.fire(env, event, ...)
    for f in pairs(env._state.listeners) do
        if f._events[event] and f._scripts.OnEvent then f._scripts.OnEvent(f, event, ...) end
    end
end

function M.tick(env)
    for _, t in ipairs(env._state.tickers) do
        if not t.cancelled then t.fn() end
    end
end

-- A nameplate for `unit`, with the default health bar (w x h).
function M.addPlate(env, unit, data, w, h)
    local plate = M.newFrame(env, "Frame", nil, env.UIParent)
    plate.namePlateUnitToken = unit
    local uf = M.newFrame(env, "Frame", nil, plate)
    plate.UnitFrame = uf
    uf.HealthBarsContainer = { healthBar = M.newFrame(env, "StatusBar", nil, uf) }
    uf.HealthBarsContainer.healthBar:SetSize(w or 120, h or 9)
    env._state.plates[unit] = plate
    env._state.units[unit] = data or { hostile = true }
    M.fire(env, "NAME_PLATE_UNIT_ADDED", unit)
    return plate
end

function M.removePlate(env, unit)
    M.fire(env, "NAME_PLATE_UNIT_REMOVED", unit)
    env._state.plates[unit] = nil
end

return M

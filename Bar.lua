-- The capsule bar: one per nameplate (and one in the options preview).
--
-- How it works without ever comparing a threat value in Lua
-- ---------------------------------------------------------
-- In combat the threat numbers may be secret: Lua may not compare them or do
-- arithmetic on them, but the game's own widgets may draw them. So:
--
--   * meter  - a StatusBar (0..100) with an invisible fill. Its fill texture's
--              right edge is where the threat fill ends.
--   * gate   - a StatusBar with a tiny range (t - 0.001 .. t). Given the threat,
--              it is full when threat >= t and empty below. A "clip" frame from
--              the gate's left edge to its fill's right edge is therefore the
--              whole bar or nothing. The game made the comparison.
--   * layer  - a colour of the fill: a clip frame (gate) holding the fill's
--              capsule pieces in that colour, whose middle ends and right cap
--              starts at the meter's fill edge (so the fill is rounded at both
--              ends). Layers are stacked: the topmost open gate is the colour.
--   * vis    - the same trick around everything: no threat, nothing drawn.
--
-- With readable numbers the very same calls are made, so there is one path.
local _, ns = ...

local IsSecret = ns.IsSecret
local M = ns.MEDIA
local WHITE = "Interface\\Buttons\\WHITE8X8"
local EPS = 0.001
local MARGIN = 140            -- room around the bar for the text and the glow

local Bar = {}
Bar.__index = Bar
ns.BarClass = Bar

local function pinFull(f, area, out)
    out = out or 0
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", area, "TOPLEFT", -out, out)
    f:SetPoint("BOTTOMRIGHT", area, "BOTTOMRIGHT", out, -out)
end

-- A gate: returns the StatusBar and the clip frame that is either the gate's
-- whole rectangle (value >= max) or nothing (value <= min).
local function newGate(parent, area, out)
    local g = CreateFrame("StatusBar", nil, parent)
    pinFull(g, area, out)
    local t = g:CreateTexture(nil, "ARTWORK")
    t:SetColorTexture(1, 1, 1, 0)
    g:SetStatusBarTexture(t)
    g:SetMinMaxValues(0, 1)
    g:SetValue(0)
    local clip = CreateFrame("Frame", nil, parent)
    clip:SetPoint("TOPLEFT", g, "TOPLEFT")
    clip:SetPoint("BOTTOMRIGHT", g:GetStatusBarTexture() or t, "BOTTOMRIGHT")
    if clip.SetClipsChildren then clip:SetClipsChildren(true) end
    return g, clip
end

-- The three pieces of a capsule: left cap, stretched middle, right cap.
local function newPieces(frame, layer, sub)
    return {
        frame:CreateTexture(nil, layer, nil, sub),
        frame:CreateTexture(nil, layer, nil, sub),
        frame:CreateTexture(nil, layer, nil, sub),
    }
end

local function skinPieces(p, disc, mid, blend)
    p[1]:SetTexture(disc); p[1]:SetTexCoord(0, 0.5, 0, 1)
    p[2]:SetTexture(mid); p[2]:SetTexCoord(0, 1, 0, 1)
    p[3]:SetTexture(disc); p[3]:SetTexCoord(0.5, 1, 0, 1)
    for i = 1, 3 do
        if p[i].SetBlendMode then p[i]:SetBlendMode(blend or "BLEND") end
    end
end

-- Lays the pieces over `area`, grown by `out` on every side. h = area height.
local function placePieces(p, area, h, out, rect)
    local l, m, r = p[1], p[2], p[3]
    l:ClearAllPoints(); m:ClearAllPoints(); r:ClearAllPoints()
    if rect then
        l:Hide(); r:Hide()
        pinFull(m, area, out)
        m:Show()
        return
    end
    local cap = h / 2 + out
    l:SetPoint("TOPLEFT", area, "TOPLEFT", -out, out)
    l:SetPoint("BOTTOMLEFT", area, "BOTTOMLEFT", -out, -out)
    l:SetWidth(cap)
    r:SetPoint("TOPRIGHT", area, "TOPRIGHT", out, out)
    r:SetPoint("BOTTOMRIGHT", area, "BOTTOMRIGHT", out, -out)
    r:SetWidth(cap)
    m:SetPoint("TOPLEFT", l, "TOPRIGHT")
    m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT")
    l:Show(); m:Show(); r:Show()
end

-- The fill as a capsule of its own: left cap at the bar's start, the middle up
-- to the meter's fill edge, the right cap just past it. The meter is inset by
-- half the height on both sides, so at 100% the right cap ends at the bar's end.
local function placeFill(p, area, edge, h, rect)
    local l, m, r = p[1], p[2], p[3]
    l:ClearAllPoints(); m:ClearAllPoints(); r:ClearAllPoints()
    if rect then
        l:Hide(); r:Hide()
        m:SetPoint("TOPLEFT", area, "TOPLEFT")
        m:SetPoint("BOTTOMRIGHT", edge, "BOTTOMRIGHT")
        m:Show()
        return
    end
    local cap = h / 2
    l:SetPoint("TOPLEFT", area, "TOPLEFT")
    l:SetPoint("BOTTOMLEFT", area, "BOTTOMLEFT")
    l:SetWidth(cap)
    m:SetPoint("TOPLEFT", l, "TOPRIGHT")
    m:SetPoint("BOTTOMRIGHT", edge, "BOTTOMRIGHT")
    r:SetPoint("TOPLEFT", edge, "TOPRIGHT")
    r:SetPoint("BOTTOMLEFT", edge, "BOTTOMRIGHT")
    r:SetWidth(cap)
    l:Show(); m:Show(); r:Show()
end

local function tintPieces(p, c, a)
    for i = 1, 3 do p[i]:SetVertexColor(c[1], c[2], c[3], a or c[4] or 1) end
end

-- frame:SetAlphaFromBoolean(b, ifTrue, ifFalse), which also takes a secret boolean.
local function alphaFromBool(frame, b, ifTrue, ifFalse)
    if frame.SetAlphaFromBoolean and pcall(frame.SetAlphaFromBoolean, frame, b, ifTrue, ifFalse) then
        return true
    end
    if IsSecret(b) then frame:SetAlpha(ifFalse) return false end
    frame:SetAlpha(b and ifTrue or ifFalse)
    return true
end
ns.AlphaFromBool = alphaFromBool

-- Smooth fill, when the client offers interpolation on SetValue.
local function interpolation()
    local e = Enum and Enum.StatusBarInterpolation
    return e and (e.ExponentialEaseOut or e.Linear) or nil
end

-------------------------------------------------------------------------------
-- Construction
-------------------------------------------------------------------------------
function ns.NewBar(parent)
    ns.Trace("bar create")
    local self = setmetatable({}, Bar)
    local root = CreateFrame("Frame", nil, parent)
    root:SetSize(100, 6)
    root:Hide()
    if root.EnableMouse then root:EnableMouse(false) end
    self.root = root

    -- Everything is inside the visibility gate.
    self.vis, self.holder = newGate(root, root, MARGIN)
    self.vis:SetMinMaxValues(0, EPS)
    local holder = self.holder

    -- Warning glow, behind the bar.
    self.pulseGate, self.pulseClip = newGate(holder, root, MARGIN)
    self.pulseHolder = CreateFrame("Frame", nil, self.pulseClip)
    self.pulseHolder:SetAllPoints(root)
    self.glow = newPieces(self.pulseHolder, "BACKGROUND", -8)
    skinPieces(self.glow, M .. "GlowDisc", M .. "GlowMid", "ADD")
    local ag = self.pulseHolder.CreateAnimationGroup and self.pulseHolder:CreateAnimationGroup()
    if ag then
        ag:SetLooping("REPEAT")
        local a1 = ag:CreateAnimation("Alpha")
        a1:SetFromAlpha(1); a1:SetToAlpha(0.15); a1:SetDuration(0.5); a1:SetOrder(1)
        local a2 = ag:CreateAnimation("Alpha")
        a2:SetFromAlpha(0.15); a2:SetToAlpha(1); a2:SetDuration(0.5); a2:SetOrder(2)
        self.pulseAnim = ag
    end

    -- Border and empty track.
    self.back = CreateFrame("Frame", nil, holder)
    self.back:SetAllPoints(root)
    -- Soft shadow around the bar: the halo pieces, dark, under everything else,
    -- around an anchor that can sit a little lower than the bar.
    self.shadowAnchor = CreateFrame("Frame", nil, self.back)
    self.shadow = newPieces(self.back, "BACKGROUND", -6)
    skinPieces(self.shadow, M .. "GlowDisc", M .. "GlowMid")
    self.border = newPieces(self.back, "BACKGROUND", 0)
    self.bg = newPieces(self.back, "BACKGROUND", 2)
    skinPieces(self.border, M .. "Disc", WHITE)
    skinPieces(self.bg, M .. "Disc", WHITE)

    -- The fill's extent.
    self.meter = CreateFrame("StatusBar", nil, holder)
    self.meter:SetAllPoints(root)
    local mt = self.meter:CreateTexture(nil, "ARTWORK")
    mt:SetColorTexture(1, 1, 1, 0)
    self.meter:SetStatusBarTexture(mt)
    self.meter:SetMinMaxValues(0, 100)
    self.meter:SetValue(0)
    self.meterFill = self.meter:GetStatusBarTexture() or mt

    -- Zone marks: two status bars over the meter's span, set to the zone
    -- thresholds (plain numbers from the settings). Their fill edges are where
    -- the middle and the last zone begin: no width needs to be measured.
    self.marks = {}
    for i = 1, 2 do
        local s = CreateFrame("StatusBar", nil, holder)
        local t = s:CreateTexture(nil, "ARTWORK")
        t:SetColorTexture(1, 1, 1, 0)
        s:SetStatusBarTexture(t)
        s:SetMinMaxValues(0, 100)
        s:SetValue(0)
        self.marks[i] = { bar = s, edge = s:GetStatusBarTexture() or t }
    end
    -- Zone tint on the empty track: low (with the left cap), middle, last (with the right cap).
    self.zoneTint = {
        newPieces(self.back, "BACKGROUND", 4),   -- [1] cap, [2] middle part of zone 1
        newPieces(self.back, "BACKGROUND", 4),   -- [2] zone 2
        newPieces(self.back, "BACKGROUND", 4),   -- [2] middle part, [3] cap of zone 3
    }

    self.layers = {}          -- [0] base colour, [1..n] colour steps by threat %
    self.statusLayers = {}    -- [2], [3]: tank hold insecure / secure

    -- Gloss over the whole tube, spark at the fill edge, text on top.
    self.top = CreateFrame("Frame", nil, holder)
    self.top:SetAllPoints(root)
    self.gloss = newPieces(self.top, "OVERLAY", 1)
    skinPieces(self.gloss, M .. "GlossDisc", M .. "GlossMid")
    self.sparkHolder = CreateFrame("Frame", nil, self.top)
    self.sparkHolder:SetAllPoints(root)
    self.spark = self.sparkHolder:CreateTexture(nil, "OVERLAY", nil, 3)
    self.spark:SetTexture(M .. "Spark")
    if self.spark.SetBlendMode then self.spark:SetBlendMode("ADD") end
    self.spark:SetPoint("CENTER", self.meterFill, "RIGHT", 0, 0)
    self.text = self.top:CreateFontString(nil, "OVERLAY")
    self.text:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
    -- Divider lines at the zone thresholds, over the fill too.
    self.dividers = {
        self.top:CreateTexture(nil, "OVERLAY", nil, 2),
        self.top:CreateTexture(nil, "OVERLAY", nil, 2),
    }
    for i = 1, 2 do self.dividers[i]:SetTexture(WHITE) end

    self.fresh = true
    return self
end

-- A colour layer: gate clip > fill clip > pieces. Created on demand.
function Bar:Layer(list, i, withGate)
    local layer = list[i]
    if layer then return layer end
    layer = {}
    local outer
    if withGate then
        layer.gate, outer = newGate(self.holder, self.root, 0)
    else
        outer = CreateFrame("Frame", nil, self.holder)
        outer:SetAllPoints(self.root)
    end
    layer.outer = outer
    local fill = CreateFrame("Frame", nil, outer)
    fill:SetAllPoints(self.root)
    layer.fill = fill
    layer.pieces = newPieces(fill, "ARTWORK", 0)
    list[i] = layer
    return layer
end

-------------------------------------------------------------------------------
-- Colours
-------------------------------------------------------------------------------
local function lerp(a, b, t)
    return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
end

-- low, mid, high colours for a direction.
function ns.ZoneColors(dir)
    local db = ns.db
    if dir == "r2g" then return db.colorRed, db.colorYellow, db.colorGreen end
    return db.colorGreen, db.colorYellow, db.colorRed
end

-- The colour of threat t, blended between the three zone colours.
function ns.GradientColor(t, dir)
    local db = ns.db
    local low, mid, high = ns.ZoneColors(dir)
    if t <= 0 then return { low[1], low[2], low[3] } end
    if t < db.midAt then return lerp(low, mid, t / db.midAt) end
    if t < db.highAt then return lerp(mid, high, (t - db.midAt) / (db.highAt - db.midAt)) end
    return { high[1], high[2], high[3] }
end

-- The colour steps: list of { threshold, colour }, the first at 0.
function ns.Steps(dir)
    local db = ns.db
    local low, mid, high = ns.ZoneColors(dir)
    if db.fillMode ~= "gradient" then
        return { { 0, low }, { db.midAt, mid }, { db.highAt, high } }
    end
    local n = db.gradientSteps
    local steps = {}
    for i = 0, n - 1 do
        local t = db.highAt * i / (n - 1)
        steps[#steps + 1] = { t, ns.GradientColor(t, dir) }
    end
    return steps
end

-------------------------------------------------------------------------------
-- Zone marks: tint of each zone on the empty track, and divider lines.
-------------------------------------------------------------------------------
function Bar:ApplyZones(h, rect, inset, dir, disc, mid)
    ns.Trace("bar zones")
    local db = ns.db
    local root = self.root
    local thresholds = { db.midAt, db.highAt }
    for i = 1, 2 do
        local m = self.marks[i]
        m.bar:ClearAllPoints()
        m.bar:SetPoint("TOPLEFT", root, "TOPLEFT", inset, 0)
        m.bar:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", -inset, 0)
        m.bar:SetValue(thresholds[i])
    end
    local e1, e2 = self.marks[1].edge, self.marks[2].edge

    -- Tint: zone 1 from the bar's start to mark 1, zone 2 between the marks,
    -- zone 3 from mark 2 to the bar's end. Caps belong to the outer zones.
    local z = self.zoneTint
    for _, p in ipairs(z) do
        skinPieces(p, disc, mid)
        for i = 1, 3 do p[i]:ClearAllPoints(); p[i]:Hide() end
    end
    if db.zoneTint and db.zoneTintAlpha > 0 then
        local low, midC, high = ns.ZoneColors(dir)
        local a = db.zoneTintAlpha
        local cap = h / 2
        -- zone 1
        local l, m1 = z[1][1], z[1][2]
        if rect then
            m1:SetPoint("TOPLEFT", root, "TOPLEFT")
        else
            l:SetPoint("TOPLEFT", root, "TOPLEFT")
            l:SetPoint("BOTTOMLEFT", root, "BOTTOMLEFT")
            l:SetWidth(cap)
            l:SetVertexColor(low[1], low[2], low[3], a)
            l:Show()
            m1:SetPoint("TOPLEFT", l, "TOPRIGHT")
        end
        m1:SetPoint("BOTTOMRIGHT", e1, "BOTTOMRIGHT")
        m1:SetVertexColor(low[1], low[2], low[3], a)
        m1:Show()
        -- zone 2
        local m2 = z[2][2]
        m2:SetPoint("TOPLEFT", e1, "TOPRIGHT")
        m2:SetPoint("BOTTOMRIGHT", e2, "BOTTOMRIGHT")
        m2:SetVertexColor(midC[1], midC[2], midC[3], a)
        m2:Show()
        -- zone 3
        local m3, r = z[3][2], z[3][3]
        m3:SetPoint("TOPLEFT", e2, "TOPRIGHT")
        if rect then
            m3:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT")
        else
            r:SetPoint("TOPRIGHT", root, "TOPRIGHT")
            r:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT")
            r:SetWidth(cap)
            r:SetVertexColor(high[1], high[2], high[3], a)
            r:Show()
            m3:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT")
        end
        m3:SetVertexColor(high[1], high[2], high[3], a)
        if db.highAt < 100 then m3:Show() end
    end

    -- Divider lines (none at 100%: that is the bar's end).
    local c = db.dividerColor
    for i = 1, 2 do
        local d = self.dividers[i]
        d:ClearAllPoints()
        if db.dividers and thresholds[i] < 100 then
            d:SetPoint("TOP", self.marks[i].edge, "TOPRIGHT", 0, 0)
            d:SetPoint("BOTTOM", self.marks[i].edge, "BOTTOMRIGHT", 0, 0)
            d:SetWidth(db.dividerWidth)
            d:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
            d:Show()
        else
            d:Hide()
        end
    end
end

-------------------------------------------------------------------------------
-- Look (from the settings). Height h is in pixels of the bar's own scale.
-------------------------------------------------------------------------------
function Bar:Apply(h)
    ns.Trace("bar look")
    local db = ns.db
    h = math.max(1, h or self.h or db.height)
    self.h = h
    local rect = db.shape == "rect"
    local root = self.root

    local cyl = db.fillStyle == "cylinder"
    local disc, mid = cyl and (M .. "CylDisc") or (M .. "Disc"), cyl and (M .. "CylMid") or WHITE

    -- Shadow.
    if db.shadow and db.shadowSize > 0 then
        local a = self.shadowAnchor
        a:ClearAllPoints()
        a:SetPoint("TOPLEFT", root, "TOPLEFT", 0, db.shadowOffsetY)
        a:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", 0, db.shadowOffsetY)
        placePieces(self.shadow, a, h, db.shadowSize, rect)
        tintPieces(self.shadow, db.shadowColor)
    else
        for i = 1, 3 do self.shadow[i]:Hide() end
    end

    -- Border and track.
    if db.border and db.borderSize > 0 then
        placePieces(self.border, root, h, db.borderSize, rect)
        tintPieces(self.border, db.borderColor)
    else
        for i = 1, 3 do self.border[i]:Hide() end
    end
    placePieces(self.bg, root, h, 0, rect)
    tintPieces(self.bg, db.bgColor)

    -- The meter spans the bar minus the fill's round caps.
    local inset = rect and 0 or h / 2
    self.meter:ClearAllPoints()
    self.meter:SetPoint("TOPLEFT", root, "TOPLEFT", inset, 0)
    self.meter:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", -inset, 0)

    local dir = ns.Direction()
    self.dir = dir
    self:ApplyZones(h, rect, inset, dir, disc, mid)

    -- Colour layers.
    local steps = ns.Steps(dir)
    local level = self.holder:GetFrameLevel() + 2
    self.back:SetFrameLevel(level)
    for i, step in ipairs(steps) do
        local layer = self:Layer(self.layers, i - 1, i > 1)
        level = level + 2
        layer.outer:SetFrameLevel(level)
        layer.fill:SetFrameLevel(level + 1)
        if layer.gate then
            layer.gate:SetFrameLevel(level)
            layer.gate:SetMinMaxValues(step[1] - EPS, step[1])
        end
        skinPieces(layer.pieces, disc, mid)
        placeFill(layer.pieces, root, self.meterFill, h, rect)
        tintPieces(layer.pieces, step[2], 1)
        layer.outer:Show()
        layer.on = true
    end
    for i = #steps, #self.layers do
        local layer = self.layers[i]
        if layer then layer.outer:Hide(); layer.on = false end
    end

    -- Tank: hold insecure (status 2) in the middle colour, secure (3) in the high one.
    local low, midC, high = ns.ZoneColors(dir)
    local useStatus = dir == "r2g" and db.tankStatus
    for s = 2, 3 do
        local layer = self:Layer(self.statusLayers, s, true)
        level = level + 2
        layer.outer:SetFrameLevel(level)
        layer.fill:SetFrameLevel(level + 1)
        layer.gate:SetFrameLevel(level)
        layer.gate:SetMinMaxValues(s - EPS, s)
        skinPieces(layer.pieces, disc, mid)
        placeFill(layer.pieces, root, self.meterFill, h, rect)
        tintPieces(layer.pieces, s == 2 and midC or high, 1)
        layer.on = useStatus
        if useStatus then layer.outer:Show() else layer.outer:Hide() end
    end
    self.useStatus = useStatus
    self.steps = steps
    self.holdColors = { midC, high }
    self.painted = nil

    -- Gloss, spark, text.
    self.top:SetFrameLevel(level + 3)
    self.sparkHolder:SetFrameLevel(level + 4)
    if db.gloss and db.glossAlpha > 0 then
        placePieces(self.gloss, root, h, 0, rect)
        tintPieces(self.gloss, { 1, 1, 1 }, db.glossAlpha)
    else
        for i = 1, 3 do self.gloss[i]:Hide() end
    end
    self.spark:SetSize(math.max(4, h * 0.9), h * 2.2)
    self.spark:SetVertexColor(1, 1, 1, 0.85)
    if db.spark then self.spark:Show() else self.spark:Hide() end

    local font = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
    local outline = db.fontOutline ~= "NONE" and db.fontOutline or ""
    if not self.text:SetFont(font, db.fontSize, outline) then
        self.text:SetFont("Fonts\\FRIZQT__.TTF", db.fontSize, outline)
    end
    self.text:SetTextColor(db.textColor[1], db.textColor[2], db.textColor[3])
    self.text:ClearAllPoints()
    if db.textPos == "left" then
        self.text:SetPoint("RIGHT", root, "LEFT", rect and -3 or -2, 0)
    elseif db.textPos == "center" then
        self.text:SetPoint("CENTER", root, "CENTER", 0, 0)
    else
        self.text:SetPoint("LEFT", root, "RIGHT", rect and 3 or 2, 0)
    end
    if db.showText then self.text:Show() else self.text:Hide() end

    -- Warning glow.
    self.pulseClip:SetFrameLevel(self.holder:GetFrameLevel() + 1)
    self.pulseHolder:SetFrameLevel(self.holder:GetFrameLevel() + 1)
    placePieces(self.glow, root, h, math.max(3, h * 0.9), rect)
    tintPieces(self.glow, db.pulseColor, 0.9)

    root:SetAlpha(db.alpha)
end

-------------------------------------------------------------------------------
-- Showing a threat reading
-------------------------------------------------------------------------------
local function setGate(g, v)
    if not pcall(g.SetValue, g, v) then g:SetValue(0) return false end
    return true
end

-- mode, value, status, isTanking, lead as returned by ns.ReadThreat.
function Bar:Show(mode, value, status, isTanking, lead, margin)
    local db = ns.db
    if mode == "hide" then return self:Hide() end
    -- Only readable values are looked at; secret ones go straight to the game.
    if mode == "plain" and (value == nil or (db.hideHeld and isTanking)) then return self:Hide() end
    if ns.Direction() ~= self.dir then self:Apply() end

    local root = self.root
    -- Visibility: plain readings are known to be on the list; secret ones show
    -- only when the game finds threat above zero.
    if mode == "plain" then
        self.vis:SetMinMaxValues(0, 1)
        self.vis:SetValue(1)
    else
        self.vis:SetMinMaxValues(0, EPS)
        if not setGate(self.vis, value) then return self:Hide() end
    end

    local interp = db.smooth and not self.fresh and interpolation() or nil
    local ok
    if interp then ok = pcall(self.meter.SetValue, self.meter, value, interp) end
    if not ok and not pcall(self.meter.SetValue, self.meter, value) then return self:Hide() end
    self.fresh = false

    if mode == "plain" then
        self:PaintPlain(value, status, isTanking, margin)
    else
        self:PaintSecret(value, status)
    end

    -- Held enemies: optional hiding; the spark rests on them (the bar is full).
    if db.hideHeld then
        alphaFromBool(root, isTanking, 0, db.alpha)
    else
        root:SetAlpha(db.alpha)
    end
    if db.spark then
        if mode == "plain" then
            self.sparkHolder:SetAlpha((isTanking and value >= 100) and 0 or 1)
        else
            alphaFromBool(self.sparkHolder, isTanking, 0, 1)
        end
    end

    -- Warning pulse. Damage view: from pulseAt until the enemy turns to you.
    -- Tank view: on every enemy you have lost.
    if db.pulse and mode == "plain" then
        -- Readable: decided here, no gate needed.
        -- Tank margin: also when someone is within (100 - pulseAt)% of taking it.
        local on = (not isTanking and (self.dir == "r2g" or value >= db.pulseAt))
            or (margin and value <= 100 - db.pulseAt) or false
        self.pulseGate:SetMinMaxValues(0, 1)
        self.pulseGate:SetValue(1)
        self.pulseHolder:SetAlpha(on and 1 or 0)
        self.pulseClip:Show()
        if self.pulseAnim and not self.pulseAnim:IsPlaying() then self.pulseAnim:Play() end
    elseif db.pulse then
        if self.dir == "r2g" then
            self.pulseGate:SetMinMaxValues(0, 1)
            self.pulseGate:SetValue(1)
        else
            self.pulseGate:SetMinMaxValues(db.pulseAt - EPS, db.pulseAt)
            setGate(self.pulseGate, value)
        end
        alphaFromBool(self.pulseHolder, isTanking, 0, 1)
        self.pulseClip:Show()
        if self.pulseAnim and not self.pulseAnim:IsPlaying() then self.pulseAnim:Play() end
    else
        self.pulseClip:Hide()
        if self.pulseAnim then self.pulseAnim:Stop() end
    end

    if db.showText then
        local shown = (mode == "plain" and db.textLead and lead) or value
        if pcall(self.text.SetFormattedText, self.text, "%.0f%%", shown) then
            self.text:Show()
        else
            self.text:Hide()
        end
    end
    root:Show()
end

-- The colour of a readable reading: the last step reached; for a tank holding
-- the enemy, the hold status decides (insecure = middle, secure = high).
function Bar:PlainColor(value, status, isTanking, margin)
    -- Tank margin on an enemy you hold: secure colour until the closest player
    -- reaches the first threshold (midAt % of what pulls it, as in the damage
    -- view), middle colour from there (or when the game says the hold is insecure).
    if margin then
        if (self.useStatus and status == 2) or value <= 100 - ns.db.midAt then return self.holdColors[1] end
        return self.holdColors[2]
    end
    local c = self.steps[1][2]
    for _, step in ipairs(self.steps) do
        if value >= step[1] then c = step[2] end
    end
    if self.useStatus and isTanking then
        if status == 2 then c = self.holdColors[1]
        elseif status == 3 then c = self.holdColors[2] end
    end
    return c
end

-- Readable values: one layer, tinted from Lua. The gated layers stay hidden,
-- so nothing depends on the gate trick when it is not needed.
function Bar:PaintPlain(value, status, isTanking, margin)
    local base = self.layers[0]
    tintPieces(base.pieces, self:PlainColor(value, status, isTanking, margin), 1)
    if self.painted ~= "plain" then
        for i = 1, #self.layers do self.layers[i].outer:Hide() end
        for s = 2, 3 do self.statusLayers[s].outer:Hide() end
        self.painted = "plain"
    end
end

-- Secret values: the stacked layers, each opened by the game through its gate.
function Bar:PaintSecret(value, status)
    if self.painted ~= "secret" then
        tintPieces(self.layers[0].pieces, self.steps[1][2], 1)
        for i = 1, #self.layers do
            local layer = self.layers[i]
            if layer.on then layer.outer:Show() else layer.outer:Hide() end
        end
        for s = 2, 3 do
            local layer = self.statusLayers[s]
            if self.useStatus then layer.outer:Show() else layer.outer:Hide() end
        end
        self.painted = "secret"
    end
    for i = 1, #self.layers do
        local layer = self.layers[i]
        if layer.on then setGate(layer.gate, value) end
    end
    if self.useStatus then
        for s = 2, 3 do setGate(self.statusLayers[s].gate, status) end
    end
end

function Bar:Hide()
    self.root:Hide()
    self.fresh = true
    if self.pulseAnim then self.pulseAnim:Stop() end
end

function Bar:IsShown() return self.root:IsShown() end

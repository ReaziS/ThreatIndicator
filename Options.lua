-- Settings window: a live preview on top, the settings in five tabs below.
-- Every control applies at once and is saved. Opened with /threatindicator, or
-- from Esc > Options > AddOns > Threat Indicator.
local _, ns = ...
local L = ns.L

local win
local refreshers = {}
local function onRefresh(fn) refreshers[#refreshers + 1] = fn end
local function refreshAll()
    for _, fn in ipairs(refreshers) do pcall(fn) end
end

local function S() return ns.db end
local function set(key, v) ns.Set(key, v) end

local PAGE_W = 600
local COL2 = 310

-------------------------------------------------------------------------------
-- Controls
-------------------------------------------------------------------------------
local function label(parent, x, y, text, font)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormal")
    fs:SetPoint("TOPLEFT", x, y)
    fs:SetJustifyH("LEFT")
    fs:SetText(text)
    return fs
end

local function checkbox(parent, x, y, text, key)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb:SetPoint("TOPLEFT", x, y)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("LEFT", cb, "RIGHT", 3, 0)
    fs:SetWidth(COL2 - 50)
    fs:SetJustifyH("LEFT")
    fs:SetText(text)
    cb:SetScript("OnClick", function(self) set(key, self:GetChecked() and true or false) end)
    onRefresh(function() cb:SetChecked(S()[key]) end)
    return cb
end

local sliderN = 0
local function slider(parent, x, y, text, key, step, fmt)
    local range = ns.RANGES[key]
    sliderN = sliderN + 1
    local name = "ThreatIndicatorSlider" .. sliderN
    local ok, s = pcall(CreateFrame, "Slider", name, parent, "OptionsSliderTemplate")
    if not ok or not s then
        s = CreateFrame("Slider", name, parent)
        s:SetOrientation("HORIZONTAL")
        s:SetHeight(16)
        s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
        local bg = s:CreateTexture(nil, "BACKGROUND")
        bg:SetPoint("LEFT"); bg:SetPoint("RIGHT"); bg:SetHeight(6)
        bg:SetColorTexture(1, 1, 1, 0.2)
    end
    for _, suffix in ipairs({ "Low", "High", "Text" }) do
        local r = _G[name .. suffix]
        if r then r:SetText("") end
    end
    s:SetWidth(200)
    s:SetPoint("TOPLEFT", x + 4, y - 18)
    s:SetMinMaxValues(range[1], range[2])
    s:SetValueStep(step)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    label(parent, x + 4, y, text, "GameFontNormalSmall")
    local value = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    value:SetPoint("LEFT", s, "RIGHT", 8, 0)
    local busy = false
    s:SetScript("OnValueChanged", function(_, v)
        v = math.floor(v / step + 0.5) * step
        if step < 1 then v = tonumber(string.format("%.2f", v)) end
        value:SetText(string.format(fmt or "%d", v))
        if not busy and S()[key] ~= v then set(key, v) end
    end)
    s:EnableMouseWheel(true)
    s:SetScript("OnMouseWheel", function(self, d) self:SetValue(self:GetValue() + d * step) end)
    onRefresh(function()
        busy = true
        s:SetValue(S()[key])
        value:SetText(string.format(fmt or "%d", S()[key]))
        busy = false
    end)
    return s
end

local function button(parent, text, w)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w or 120, 22)
    b:SetText(text)
    return b
end

-- "< value >" selector (no dropdown API, which differs between clients).
local function choice(parent, x, y, text, key, prefix)
    label(parent, x + 4, y, text, "GameFontNormalSmall")
    local prev = button(parent, "<", 24)
    prev:SetPoint("TOPLEFT", x + 2, y - 14)
    local value = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    value:SetPoint("LEFT", prev, "RIGHT", 6, 0)
    value:SetWidth(200)
    local nextB = button(parent, ">", 24)
    nextB:SetPoint("LEFT", value, "RIGHT", 6, 0)
    local function step(d)
        local items, idx = ns.CHOICES[key], 1
        for i, v in ipairs(items) do if v == S()[key] then idx = i end end
        set(key, items[(idx - 1 + d) % #items + 1])
    end
    prev:SetScript("OnClick", function() step(-1) end)
    nextB:SetScript("OnClick", function() step(1) end)
    onRefresh(function() value:SetText(L[prefix .. tostring(S()[key])]) end)
end

-- A colour swatch; with alpha when the setting has 4 parts.
local function openPicker(c, hasAlpha, apply)
    local old = { c[1], c[2], c[3], c[4] }
    local function current()
        local r, g, b = ColorPickerFrame:GetColorRGB()
        local a = old[4]
        if hasAlpha then
            if ColorPickerFrame.GetColorAlpha then a = ColorPickerFrame:GetColorAlpha()
            elseif OpacitySliderFrame then a = 1 - OpacitySliderFrame:GetValue() end
        end
        return { r, g, b, a }
    end
    local info = {
        r = c[1], g = c[2], b = c[3],
        hasOpacity = hasAlpha, opacity = hasAlpha and c[4] or nil,
        swatchFunc = function() apply(current()) end,
        opacityFunc = function() apply(current()) end,
        cancelFunc = function() apply(old) end,
    }
    if ColorPickerFrame.SetupColorPickerAndShow then
        ColorPickerFrame:SetupColorPickerAndShow(info)
    else
        -- Older picker API.
        ColorPickerFrame.hasOpacity = hasAlpha
        ColorPickerFrame.opacity = hasAlpha and (1 - c[4]) or nil
        ColorPickerFrame.func = info.swatchFunc
        ColorPickerFrame.opacityFunc = info.opacityFunc
        ColorPickerFrame.cancelFunc = info.cancelFunc
        ColorPickerFrame:SetColorRGB(c[1], c[2], c[3])
        ColorPickerFrame:Hide()
        ColorPickerFrame:Show()
    end
end

local function swatch(parent, x, y, text, key)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(18, 18)
    b:SetPoint("TOPLEFT", x + 4, y)
    local edge = b:CreateTexture(nil, "BACKGROUND")
    edge:SetAllPoints()
    edge:SetColorTexture(0.8, 0.8, 0.8, 1)
    local fill = b:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMRIGHT", -1, 1)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("LEFT", b, "RIGHT", 6, 0)
    fs:SetText(text)
    b:SetScript("OnClick", function()
        local c = S()[key]
        openPicker(c, #ns.DEFAULTS[key] == 4, function(v)
            if #ns.DEFAULTS[key] == 3 then v = { v[1], v[2], v[3] } end
            set(key, v)
        end)
    end)
    onRefresh(function()
        local c = S()[key]
        fill:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
    end)
    return b
end

-------------------------------------------------------------------------------
-- Preview: a fake nameplate with the real bar, cycling through a fight.
-------------------------------------------------------------------------------
local PHASES = {   -- seconds, from, to, status, tanking
    { 3.0, 0, 100, 0, false },
    { 1.2, 100, 100, 2, true },
    { 1.6, 100, 100, 3, true },
    { 1.6, 78, 40, 0, false },
}

local function buildPreview(parent)
    local box = CreateFrame("Frame", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    box:SetPoint("TOPLEFT", 16, -52)
    box:SetPoint("TOPRIGHT", -16, -52)
    box:SetHeight(92)
    if box.SetBackdrop then
        box:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
        box:SetBackdropColor(0.08, 0.09, 0.11, 0.95)
        box:SetBackdropBorderColor(0.25, 0.25, 0.3, 1)
    end
    label(box, 8, -6, L.PREVIEW, "GameFontDisableSmall")

    local hb = CreateFrame("StatusBar", nil, box)
    hb:SetSize(140, 12)
    hb:SetPoint("CENTER", box, "CENTER", -40, 4)
    hb:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    hb:SetStatusBarColor(0.78, 0.12, 0.10)
    hb:SetMinMaxValues(0, 1)
    hb:SetValue(0.82)
    local hbBg = hb:CreateTexture(nil, "BACKGROUND")
    hbBg:SetPoint("TOPLEFT", -1, 1)
    hbBg:SetPoint("BOTTOMRIGHT", 1, -1)
    hbBg:SetColorTexture(0, 0, 0, 0.85)
    local name = hb:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    name:SetPoint("BOTTOM", hb, "TOP", 0, 3)
    name:SetText(L.PREVIEW_NAME)

    local bar = ns.NewBar(box)
    bar.root:SetFrameLevel(hb:GetFrameLevel() + 3)
    local info = box:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    info:SetPoint("LEFT", hb, "RIGHT", 70, -4)
    info:SetJustifyH("LEFT")

    local t = 0
    box:SetScript("OnUpdate", function(_, elapsed)
        t = t + elapsed
        local total = 0
        for _, p in ipairs(PHASES) do total = total + p[1] end
        local at = t % total
        for _, p in ipairs(PHASES) do
            if at <= p[1] then
                local v = p[2] + (p[3] - p[2]) * (at / p[1])
                local lead = p[5] and (p[4] == 3 and 160 or 108) or nil
                bar:Show("plain", v, p[4], p[5], lead)
                local text = string.format(L.PREVIEW_THREAT, v)
                if p[5] then
                    text = text .. "\n" .. string.format(L.PREVIEW_HOLD, p[4] == 3 and L.PREVIEW_SECURE or L.PREVIEW_INSECURE)
                end
                info:SetText(text)
                return
            end
            at = at - p[1]
        end
    end)
    onRefresh(function()
        bar.fresh = true
        ns.LayoutBar(bar, hb)
    end)
    return box
end

-------------------------------------------------------------------------------
-- Tabs
-------------------------------------------------------------------------------
local function roleText()
    return string.format(L.ROLE_NOW, ns.IsTank() and L.ROLE_tank or L.ROLE_dps)
end

local TABS = {
    { "TAB_GENERAL", function(p)
        checkbox(p, 0, 0, L.ENABLED, "enabled")
        choice(p, 0, -34, L.COLOR_MODE, "colorMode", "MODE_")
        choice(p, 0, -80, L.ROLE, "role", "ROLE_")
        local now = label(p, 4, -122, "", "GameFontDisableSmall")
        onRefresh(function() now:SetText(roleText()) end)
        slider(p, 0, -150, L.UPDATE_RATE, "updateRate", 0.05, "%.2f")

        checkbox(p, COL2, 0, L.ONLY_COMBAT, "onlyCombat")
        checkbox(p, COL2, -28, L.ONLY_GROUP, "onlyGroup")
        checkbox(p, COL2, -56, L.HIDE_HELD, "hideHeld")
        checkbox(p, COL2, -84, L.SKIP_TRIVIAL, "skipTrivial")
        checkbox(p, COL2, -112, L.TARGET_FIRST, "targetFirst")
        checkbox(p, COL2, -140, L.TANK_MARGIN, "tankMargin")
        checkbox(p, COL2, -168, L.TANK_UNTOUCHED, "tankUntouched")
    end },
    { "TAB_COLORS", function(p)
        choice(p, 0, 0, L.FILL_MODE, "fillMode", "FILL_")
        slider(p, 0, -50, L.STEPS, "gradientSteps", 1)
        slider(p, 0, -96, L.MID_AT, "midAt", 1)
        slider(p, 0, -142, L.HIGH_AT, "highAt", 1)
        local note = label(p, 4, -186, L.ZONES_NOTE, "GameFontDisableSmall")
        note:SetWidth(280)

        swatch(p, COL2, 0, L.COLOR_GREEN, "colorGreen")
        swatch(p, COL2, -28, L.COLOR_YELLOW, "colorYellow")
        swatch(p, COL2, -56, L.COLOR_RED, "colorRed")
        swatch(p, COL2, -84, L.BG_COLOR, "bgColor")
        checkbox(p, COL2, -116, L.TANK_STATUS, "tankStatus")
        checkbox(p, COL2, -144, L.ZONE_TINT, "zoneTint")
        slider(p, COL2, -172, L.ZONE_TINT_ALPHA, "zoneTintAlpha", 0.05, "%.2f")
        checkbox(p, COL2, -218, L.DIVIDERS, "dividers")
        slider(p, COL2, -246, L.DIVIDER_WIDTH, "dividerWidth", 0.5, "%.1f")
        swatch(p, COL2, -292, L.DIVIDER_COLOR, "dividerColor")
    end },
    { "TAB_SIZE", function(p)
        choice(p, 0, 0, L.ANCHOR, "anchor", "ANCHOR_")
        slider(p, 0, -50, L.OFFSET_Y, "offsetY", 1)
        slider(p, 0, -96, L.OFFSET_X, "offsetX", 1)
        slider(p, 0, -142, L.STRATA, "strataUp", 1)

        slider(p, COL2, 0, L.WIDTH_PCT, "widthPct", 1)
        slider(p, COL2, -46, L.WIDTH_ADD, "widthAdd", 1)
        choice(p, COL2, -92, L.HEIGHT_MODE, "heightMode", "HEIGHT_")
        slider(p, COL2, -142, L.HEIGHT_DIV, "heightDiv", 0.1, "%.1f")
        slider(p, COL2, -188, L.HEIGHT, "height", 0.5, "%.1f")
    end },
    { "TAB_LOOK", function(p)
        choice(p, 0, 0, L.SHAPE, "shape", "SHAPE_")
        choice(p, 0, -46, L.FILL_STYLE, "fillStyle", "FILLSTYLE_")
        checkbox(p, 0, -94, L.GLOSS, "gloss")
        slider(p, 0, -124, L.GLOSS_ALPHA, "glossAlpha", 0.05, "%.2f")
        slider(p, 0, -170, L.ALPHA, "alpha", 0.05, "%.2f")

        checkbox(p, COL2, 0, L.BORDER, "border")
        slider(p, COL2, -30, L.BORDER_SIZE, "borderSize", 0.5, "%.1f")
        swatch(p, COL2, -78, L.BORDER_COLOR, "borderColor")
        checkbox(p, COL2, -106, L.SPARK, "spark")
        checkbox(p, COL2, -134, L.SMOOTH, "smooth")
        checkbox(p, COL2, -162, L.SHADOW, "shadow")
        slider(p, COL2, -190, L.SHADOW_SIZE, "shadowSize", 1)
        slider(p, COL2, -236, L.SHADOW_OFFSET, "shadowOffsetY", 1)
        swatch(p, COL2, -282, L.SHADOW_COLOR, "shadowColor")
    end },
    { "TAB_TEXT", function(p)
        checkbox(p, 0, 0, L.SHOW_TEXT, "showText")
        choice(p, 0, -34, L.TEXT_POS, "textPos", "TEXTPOS_")
        slider(p, 0, -82, L.FONT_SIZE, "fontSize", 1)
        choice(p, 0, -126, L.OUTLINE, "fontOutline", "OUTLINE_")
        swatch(p, 0, -174, L.TEXT_COLOR, "textColor")
        checkbox(p, 0, -198, L.TEXT_LEAD, "textLead")

        checkbox(p, COL2, 0, L.PULSE, "pulse")
        slider(p, COL2, -30, L.PULSE_AT, "pulseAt", 1)
        swatch(p, COL2, -78, L.PULSE_COLOR, "pulseColor")
        local note = label(p, COL2 + 4, -104, L.PULSE_NOTE, "GameFontDisableSmall")
        note:SetWidth(270)
    end },
    { "TAB_PROFILES", function(p) ns.BuildProfilesTab(p) end },
}

-------------------------------------------------------------------------------
-- Profiles tab: switch, create, delete; export and import one line.
-------------------------------------------------------------------------------
local function editBox(parent, x, y, w)
    local ok, e = pcall(CreateFrame, "EditBox", nil, parent, "InputBoxTemplate")
    if not ok or not e then
        -- No template on this client: a plain box with a dark background.
        e = CreateFrame("EditBox", nil, parent)
        if e.SetFontObject then e:SetFontObject("ChatFontNormal") end
        local bg = e:CreateTexture(nil, "BACKGROUND")
        bg:SetPoint("TOPLEFT", -4, 2)
        bg:SetPoint("BOTTOMRIGHT", 4, -2)
        bg:SetColorTexture(0, 0, 0, 0.6)
    end
    e:SetSize(w, 20)
    e:SetPoint("TOPLEFT", x + 8, y)
    e:SetAutoFocus(false)
    if e.SetMaxLetters then e:SetMaxLetters(0) end
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    return e
end

function ns.BuildProfilesTab(p)
    local status = label(p, COL2 + 4, -168, "", "GameFontHighlightSmall")
    status:SetWidth(280)
    local function report(msg)
        status:SetText(msg)
        ns.Print(msg)
    end
    local function fail(reason) report("|cffff6666" .. (L["ERR_" .. tostring(reason)] or tostring(reason)) .. "|r") end

    -- Active profile: < name >
    label(p, 4, 0, L.PROFILE_ACTIVE, "GameFontNormalSmall")
    local prev = button(p, "<", 24)
    prev:SetPoint("TOPLEFT", 2, -14)
    local current = p:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    current:SetPoint("LEFT", prev, "RIGHT", 6, 0)
    current:SetWidth(200)
    local nextB = button(p, ">", 24)
    nextB:SetPoint("LEFT", current, "RIGHT", 6, 0)
    local function step(d)
        local names, idx = ns.ProfileNames(), 1
        for i, n in ipairs(names) do if n == ns.profile then idx = i end end
        local name = names[(idx - 1 + d) % #names + 1]
        if name ~= ns.profile and ns.UseProfile(name) then report(string.format(L.MSG_SWITCHED, name)) end
    end
    prev:SetScript("OnClick", function() step(-1) end)
    nextB:SetScript("OnClick", function() step(1) end)
    onRefresh(function() current:SetText(ns.profile) end)

    -- New profile.
    label(p, 4, -54, L.PROFILE_NEW_NAME, "GameFontNormalSmall")
    local nameBox = editBox(p, 0, -70, 200)
    local create = button(p, L.PROFILE_CREATE, 210)
    create:SetPoint("TOPLEFT", 4, -96)
    create:SetScript("OnClick", function()
        local made, why = ns.CreateProfile(nameBox:GetText())
        if not made then return fail(why) end
        nameBox:SetText("")
        report(string.format(L.MSG_CREATED, made))
    end)

    -- Delete (two clicks).
    local del = button(p, L.PROFILE_DELETE, 210)
    del:SetPoint("TOPLEFT", 4, -126)
    local armed = false
    local function disarm() armed = false del:SetText(L.PROFILE_DELETE) end
    del:SetScript("OnClick", function()
        if not armed then
            armed = true
            del:SetText(L.PROFILE_DELETE_CONFIRM)
            if C_Timer and C_Timer.After then C_Timer.After(3, disarm) end
            return
        end
        disarm()
        local name = ns.profile
        if ns.DeleteProfile(name) then report(string.format(L.MSG_DELETED, name)) else fail("last") end
    end)
    onRefresh(disarm)

    local note = label(p, 4, -162, L.PROFILE_NOTE, "GameFontDisableSmall")
    note:SetWidth(280)

    -- Export: a read-only line, selected on click.
    label(p, COL2 + 4, 0, L.EXPORT, "GameFontNormalSmall")
    local out = editBox(p, COL2, -16, 270)
    local line = ""
    out:SetScript("OnTextChanged", function(self, user) if user then self:SetText(line) self:HighlightText() end end)
    out:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    local sel = button(p, L.EXPORT_SELECT, 100)
    sel:SetPoint("TOPLEFT", COL2 + 4, -40)
    sel:SetScript("OnClick", function() out:SetFocus() out:HighlightText() end)
    onRefresh(function()
        line = ns.ExportProfile()
        out:SetText(line)
        if out.SetCursorPosition then out:SetCursorPosition(0) end
    end)
    ns.SelectExport = function() out:SetFocus() out:HighlightText() end

    -- Import: paste a line, then into this profile or as a new one (named on the left).
    label(p, COL2 + 4, -82, L.IMPORT, "GameFontNormalSmall")
    local inBox = editBox(p, COL2, -98, 270)
    local function import(asNew)
        local ok, info = ns.ImportProfile(inBox:GetText(), asNew and nameBox:GetText() or nil)
        if not ok then return fail(info) end
        inBox:SetText("")
        if asNew then nameBox:SetText("") end
        local msg = string.format(L.MSG_IMPORTED, ns.profile)
        if info and info > 0 then msg = msg .. string.format(L.MSG_SKIPPED, info) end
        report(msg)
    end
    local here = button(p, L.IMPORT_HERE, 136)
    here:SetPoint("TOPLEFT", COL2 + 4, -124)
    here:SetScript("OnClick", function() import(false) end)
    local asNew = button(p, L.IMPORT_NEW, 136)
    asNew:SetPoint("LEFT", here, "RIGHT", 6, 0)
    asNew:SetScript("OnClick", function() import(true) end)
end

local function build()
    ns.Trace("options build")
    win = CreateFrame("Frame", "ThreatIndicatorOptions", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    win:SetSize(PAGE_W + 32, 600)
    win:SetPoint("CENTER")
    win:SetFrameStrata("DIALOG")
    win:SetToplevel(true)
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    win:SetMovable(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    if win.SetBackdrop then
        win:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
        win:SetBackdropColor(0.04, 0.045, 0.06, 0.96)
        win:SetBackdropBorderColor(0.3, 0.3, 0.36, 1)
    end
    win:Hide()
    tinsert(UISpecialFrames, "ThreatIndicatorOptions")

    local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -14)
    title:SetText("|cff4fd16bThreat|r |cffffcc1aIndi|r|cffef3833cator|r  |cff888888" .. ns.VERSION .. "|r")
    local sub = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    sub:SetPoint("LEFT", title, "RIGHT", 10, -1)
    sub:SetText(L.SUBTITLE)
    local close = CreateFrame("Button", nil, win, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)
    -- Our own click: the template's default goes through HideUIPanel, which the
    -- client may refuse to addon code.
    close:SetScript("OnClick", function() win:Hide() end)

    buildPreview(win)

    local test = CreateFrame("CheckButton", nil, win, "UICheckButtonTemplate")
    test:SetSize(22, 22)
    test:SetPoint("TOPLEFT", 16, -150)
    local testText = win:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    testText:SetPoint("LEFT", test, "RIGHT", 2, 0)
    testText:SetText(L.TEST_PLATES)
    test:SetScript("OnClick", function(self) ns.SetTesting(self:GetChecked()) end)
    onRefresh(function() test:SetChecked(ns.testing) end)

    -- Tab buttons and pages.
    local pages, tabs = {}, {}
    local function select(i)
        for j, page in ipairs(pages) do
            page:SetShown(i == j)
            tabs[j]:SetEnabled(i ~= j)
        end
    end
    local x = 16
    for i, def in ipairs(TABS) do
        local b = button(win, L[def[1]], 96)
        b:SetPoint("TOPLEFT", x, -178)
        x = x + 100
        b:SetScript("OnClick", function() select(i) end)
        tabs[i] = b
        local page = CreateFrame("Frame", nil, win)
        page:SetPoint("TOPLEFT", 16, -214)
        page:SetSize(PAGE_W, 330)
        def[2](page)
        pages[i] = page
    end
    select(1)
    win.selectTab = select

    local reset = button(win, L.RESET, 130)
    reset:SetPoint("BOTTOMLEFT", 16, 14)
    reset:SetScript("OnClick", function() ns.Reset() ns.Print(L.RESET_DONE) end)
    local done = button(win, L.CLOSE, 100)
    done:SetPoint("BOTTOMRIGHT", -16, 14)
    done:SetScript("OnClick", function() win:Hide() end)

    win:SetScript("OnShow", refreshAll)
end

-- Toggles the window; with `tab` ("profiles") it opens on that tab.
function ns.OpenOptions(tab)
    if not win then build() end
    if tab == "profiles" then
        win:Show()
        win.selectTab(#TABS)
        if ns.SelectExport then ns.SelectExport() end
        return
    end
    if win:IsShown() then win:Hide() else win:Show() end
end

-- A small page in Esc > Options > AddOns with a button to the window.
local function registerStub()
    ns.Trace("options register")
    if not (Settings and Settings.RegisterCanvasLayoutCategory) then return end
    local stub = CreateFrame("Frame")
    stub.name = ns.TITLE
    local t = stub:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    t:SetPoint("TOPLEFT", 16, -16)
    t:SetText(ns.TITLE)
    local b = button(stub, L.OPEN, 180)
    b:SetPoint("TOPLEFT", 16, -48)
    b:SetScript("OnClick", function()
        if not win then build() end
        win:Show()
    end)
    local ok, category = pcall(Settings.RegisterCanvasLayoutCategory, stub, ns.TITLE)
    if ok and category and Settings.RegisterAddOnCategory then pcall(Settings.RegisterAddOnCategory, category) end
end

ns:On("DB_READY", registerStub)
ns:On("SETTINGS_CHANGED", function() if win and win:IsShown() then refreshAll() end end)

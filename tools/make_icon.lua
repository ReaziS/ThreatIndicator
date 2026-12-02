-- Generates the addon icon: a steel shield (the tank) over a capsule bar in the
-- three threat zones, on a dark rounded tile.
--   Media/Icon.tga   128x128, for ## IconTexture in the .toc
--   docs/icon.png    512x512, for GitHub
--   docs/curseforge/avatar.png  400x400, the CurseForge project avatar
-- Usage (from the repository root): luajit tools/make_icon.lua
local bit = require("bit")

local function clamp(v, a, b) if v < a then return a elseif v > b then return b end return v end
local function mix(a, b, t) return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t } end
local function smooth(e0, e1, x) local t = clamp((x - e0) / (e1 - e0), 0, 1) return t * t * (3 - 2 * t) end

local GREEN, YELLOW, RED = { 0.20, 0.86, 0.33 }, { 1.00, 0.80, 0.10 }, { 0.95, 0.22, 0.20 }

-- Signed distance to a rounded box centred at (cx, cy) with half size (hx, hy), radius r.
local function sdRoundBox(x, y, cx, cy, hx, hy, r)
    local dx, dy = math.abs(x - cx) - hx + r, math.abs(y - cy) - hy + r
    local ox, oy = math.max(dx, 0), math.max(dy, 0)
    return math.sqrt(ox * ox + oy * oy) + math.min(math.max(dx, dy), 0) - r
end

-- Shield: flat top with rounded corners, straight sides, curving to a point.
local SH_TOP, SH_MID, SH_BOT, SH_W = 0.11, 0.36, 0.66, 0.27
local function shieldHalfWidth(y)
    if y < SH_TOP or y > SH_BOT then return -1 end
    if y < SH_MID then return SH_W end
    local t = (y - SH_MID) / (SH_BOT - SH_MID)
    return SH_W * (1 - t ^ 1.7) ^ 0.75
end
local function sdShield(x, y)
    local hw = shieldHalfWidth(y)
    if y < SH_TOP then
        local dx = math.max(math.abs(x - 0.5) - SH_W, 0)
        return math.sqrt(dx * dx + (SH_TOP - y) ^ 2)
    end
    if hw < 0 then return math.sqrt((x - 0.5) ^ 2 + (y - SH_BOT) ^ 2) end
    local d = math.abs(x - 0.5) - hw
    local dt = SH_TOP - y
    return math.max(d, dt)
end

-- Colour of the icon at (x, y) in 0..1 (y down): r, g, b, a (unpremultiplied).
local function shade(x, y)
    -- Tile.
    local dTile = sdRoundBox(x, y, 0.5, 0.5, 0.47, 0.47, 0.16)
    if dTile > 0 then return 0, 0, 0, 0 end
    local bg = mix({ 0.13, 0.15, 0.20 }, { 0.04, 0.05, 0.07 }, y)
    local glow = math.exp(-((x - 0.5) ^ 2 + (y - 0.42) ^ 2) / 0.06) * 0.10
    local col = { bg[1] + glow, bg[2] + glow, bg[3] + glow * 1.4 }
    local rim = 1 - smooth(0.0, 0.025, -dTile)
    col = mix(col, { 0.42, 0.46, 0.55 }, rim * 0.9)

    -- Shield: steel with a light left half, an inner bevel and an emblem bar.
    local dS = sdShield(x, y)
    if dS < 0.012 then
        local edge = 1 - smooth(-0.004, 0.012, dS)
        local left = x < 0.5
        local steel = left and mix({ 0.78, 0.82, 0.88 }, { 0.50, 0.55, 0.63 }, y * 1.2)
                          or mix({ 0.55, 0.60, 0.68 }, { 0.30, 0.34, 0.41 }, y * 1.2)
        local bevel = smooth(-0.045, -0.03, dS)            -- outer ring
        local inner = mix(steel, { 0.10, 0.12, 0.16 }, 0.55)
        local s = mix(inner, steel, bevel)
        -- Emblem: two gold chevrons pointing up (threat rising).
        local ax = math.abs(x - 0.5)
        local function chevron(c) return ax < 0.15 and math.abs(y - (c + 0.75 * ax)) < 0.034 end
        local inC = chevron(0.21) or chevron(0.34)
        if inC and dS < -0.05 then
            local g = mix({ 1.0, 0.86, 0.35 }, { 0.80, 0.55, 0.10 }, y * 1.4)
            s = g
        end
        col = mix(col, s, edge)
        -- Dark outline.
        local line = 1 - smooth(0.0, 0.012, math.abs(dS))
        col = mix(col, { 0.03, 0.03, 0.04 }, line * 0.9)
    end

    -- Capsule bar with three zones.
    local bx0, bx1, by, bh = 0.13, 0.87, 0.80, 0.105
    local r = bh / 2
    local dBar = sdRoundBox(x, y, 0.5, by, (bx1 - bx0) / 2, r, r)
    if dBar < 0.02 then
        local border = 1 - smooth(0.006, 0.02, dBar)
        col = mix(col, { 0.0, 0.0, 0.0 }, border * 0.85)
        if dBar < 0.006 then
            local inside = 1 - smooth(-0.004, 0.006, dBar)
            local t = (x - bx0) / (bx1 - bx0)
            local zone = (t < 0.40 and GREEN) or (t < 0.72 and YELLOW) or RED
            -- Cylinder shading by height in the bar, with a specular streak.
            local v = (y - (by - r)) / (2 * r)
            local n = math.max(0, 1 - (2 * v - 1) ^ 2)
            local light = clamp(0.45 + 0.65 * (n ^ 0.5) - 0.25 * v, 0, 1.2)
            local c = { zone[1] * light, zone[2] * light, zone[3] * light }
            local spec = math.exp(-((v - 0.28) ^ 2) / 0.006) * 0.55
            c = mix(c, { 1, 1, 1 }, spec)
            -- Divider lines between the zones.
            local div = math.min(math.abs(t - 0.40), math.abs(t - 0.72)) * (bx1 - bx0)
            local dl = 1 - smooth(0.004, 0.009, div)
            c = mix(c, { 0.02, 0.02, 0.03 }, dl * 0.95)
            col = mix(col, c, inside)
        end
    end
    return col[1], col[2], col[3], 1 - smooth(-0.006, 0.0, dTile)
end

local SS = 4
local function render(size)
    local px = {}
    for y = 0, size - 1 do
        for x = 0, size - 1 do
            local r, g, b, a = 0, 0, 0, 0
            for sy = 0, SS - 1 do
                for sx = 0, SS - 1 do
                    local cr, cg, cb, ca = shade((x + (sx + 0.5) / SS) / size, (y + (sy + 0.5) / SS) / size)
                    r, g, b, a = r + cr * ca, g + cg * ca, b + cb * ca, a + ca
                end
            end
            local n = SS * SS
            if a > 0 then px[y * size + x] = { r / a, g / a, b / a, a / n }
            else px[y * size + x] = { 0, 0, 0, 0 } end
        end
    end
    return px
end

local function byte(v) if v ~= v then v = 0 end return math.floor(clamp(v, 0, 1) * 255 + 0.5) end

local function writeTGA(path, size, px)
    local parts = { string.char(0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        size % 256, math.floor(size / 256), size % 256, math.floor(size / 256), 32, 8) }
    for y = size - 1, 0, -1 do
        for x = 0, size - 1 do
            local p = px[y * size + x]
            parts[#parts + 1] = string.char(byte(p[3]), byte(p[2]), byte(p[1]), byte(p[4]))
        end
    end
    local f = assert(io.open(path, "wb")); f:write(table.concat(parts)); f:close()
    print("wrote " .. path)
end

-- PNG (RGBA, stored deflate blocks).
local crcTable = {}
for i = 0, 255 do
    local c = i
    for _ = 1, 8 do
        if bit.band(c, 1) == 1 then c = bit.bxor(0xEDB88320, bit.rshift(c, 1)) else c = bit.rshift(c, 1) end
    end
    crcTable[i] = c
end
local function crc32(s)
    local c = 0xFFFFFFFF
    for i = 1, #s do c = bit.bxor(crcTable[bit.band(bit.bxor(c, s:byte(i)), 0xFF)], bit.rshift(c, 8)) end
    return bit.bxor(c, 0xFFFFFFFF)
end
local function u32(n)
    n = n % 4294967296
    return string.char(math.floor(n / 16777216) % 256, math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256)
end
local function chunk(kind, data) return u32(#data) .. kind .. data .. u32(crc32(kind .. data)) end

local function writePNG(path, size, px)
    local rows = {}
    for y = 0, size - 1 do
        local r = { "\0" }
        for x = 0, size - 1 do
            local p = px[y * size + x]
            r[#r + 1] = string.char(byte(p[1]), byte(p[2]), byte(p[3]), byte(p[4]))
        end
        rows[#rows + 1] = table.concat(r)
    end
    local raw = table.concat(rows)
    local blocks, a1, a2 = { "\120\1" }, 1, 0
    for i = 1, #raw do a1 = (a1 + raw:byte(i)) % 65521; a2 = (a2 + a1) % 65521 end
    local pos = 1
    while pos <= #raw do
        local part = raw:sub(pos, pos + 65534)
        pos = pos + #part
        local len = #part
        blocks[#blocks + 1] = string.char(pos > #raw and 1 or 0, len % 256, math.floor(len / 256),
            (65535 - len) % 256, math.floor((65535 - len) / 256)) .. part
    end
    blocks[#blocks + 1] = u32(a2 * 65536 + a1)
    local png = "\137PNG\r\n\26\n" .. chunk("IHDR", u32(size) .. u32(size) .. "\8\6\0\0\0")
        .. chunk("IDAT", table.concat(blocks)) .. chunk("IEND", "")
    local f = assert(io.open(path, "wb")); f:write(png); f:close()
    print("wrote " .. path)
end

writeTGA("Media/Icon.tga", 128, render(128))
writePNG("docs/icon.png", 512, render(512))
writePNG("docs/curseforge/avatar.png", 400, render(400))

-- Renders a preview of the bar from the textures in Media/ into a PNG, to check
-- the look without the game. It composites the same pieces the addon draws
-- (border, track, coloured fill, gloss) and puts them under a fake health bar.
-- Usage: luajit tools/render_preview.lua [out.png]
local OUT = arg and arg[1] or "docs/preview.png"
local bit = require("bit")

-------------------------------------------------------------------------------
-- TGA in (uncompressed 32 bpp, bottom-left origin, as make_textures writes)
-------------------------------------------------------------------------------
local function readTGA(path)
    local f = assert(io.open(path, "rb"))
    local s = f:read("*a")
    f:close()
    local w = s:byte(13) + s:byte(14) * 256
    local h = s:byte(15) + s:byte(16) * 256
    local img = { w = w, h = h }
    local o = 19
    for y = h - 1, 0, -1 do
        for x = 0, w - 1 do
            local b, g, r, a = s:byte(o, o + 3)
            img[y * w + x] = { r / 255, g / 255, b / 255, a / 255 }
            o = o + 4
        end
    end
    return img
end

local function sample(img, u, v)   -- bilinear, u/v in 0..1
    local fx = math.max(0, math.min(img.w - 1, u * img.w - 0.5))
    local fy = math.max(0, math.min(img.h - 1, v * img.h - 0.5))
    local x0, y0 = math.floor(fx), math.floor(fy)
    local x1, y1 = math.min(img.w - 1, x0 + 1), math.min(img.h - 1, y0 + 1)
    local tx, ty = fx - x0, fy - y0
    local out = {}
    for i = 1, 4 do
        local a = img[y0 * img.w + x0][i] * (1 - tx) + img[y0 * img.w + x1][i] * tx
        local b = img[y1 * img.w + x0][i] * (1 - tx) + img[y1 * img.w + x1][i] * tx
        out[i] = a * (1 - ty) + b * ty
    end
    return out
end

local WHITE = { w = 1, h = 1, [0] = { 1, 1, 1, 1 } }
local T = {}
for _, n in ipairs({ "Disc", "CylDisc", "CylMid", "GlossDisc", "GlossMid", "GlowDisc", "GlowMid" }) do T[n] = readTGA("Media/" .. n .. ".tga") end

-------------------------------------------------------------------------------
-- Canvas
-------------------------------------------------------------------------------
local W, H = 440, 200
local canvas = {}
for i = 0, W * H - 1 do
    local y = math.floor(i / W)
    local t = y / H                          -- a dusty ground, lighter at the top
    canvas[i] = { 0.52 - 0.14 * t, 0.47 - 0.13 * t, 0.38 - 0.10 * t }
end

local function blend(x, y, c, a)
    if x < 0 or y < 0 or x >= W or y >= H or a <= 0 then return end
    local p = canvas[y * W + x]
    for i = 1, 3 do p[i] = p[i] * (1 - a) + c[i] * a end
end

-- Draws a capsule (disc + mid textures) at x,y,w,h (with supersampling),
-- tinted `tint` with alpha `alpha`, clipped to x < clipX.
local function capsule(x, y, w, h, disc, mid, tint, alpha, clipX, add, clipLo)
    local SS = 3
    clipX = clipX or math.huge
    local cap = h / 2
    for py = math.floor(y), math.ceil(y + h) - 1 do
        for px = math.floor(x), math.ceil(x + w) - 1 do
            local acc, accA = { 0, 0, 0 }, 0
            for sy = 0, SS - 1 do
                for sx = 0, SS - 1 do
                    local qx, qy = px + (sx + 0.5) / SS, py + (sy + 0.5) / SS
                    if qx >= x and qx < x + w and qy >= y and qy < y + h and qx < clipX and qx >= (clipLo or -math.huge) then
                        local v = (qy - y) / h
                        local c
                        if qx < x + cap then c = sample(disc, (qx - x) / cap * 0.5, v)
                        elseif qx >= x + w - cap then c = sample(disc, 0.5 + (qx - (x + w - cap)) / cap * 0.5, v)
                        else c = sample(mid, 0.5, v) end
                        local a = c[4] * alpha
                        for i = 1, 3 do acc[i] = acc[i] + c[i] * tint[i] * a end
                        accA = accA + a
                    end
                end
            end
            local n = SS * SS
            if accA > 0 then
                local a = accA / n
                local col = { acc[1] / accA, acc[2] / accA, acc[3] / accA }
                if add then
                    local p = canvas[py * W + px]
                    if p then for i = 1, 3 do p[i] = math.min(1, p[i] + col[i] * a) end end
                else
                    blend(px, py, col, a)
                end
            end
        end
    end
end

local function rect(x, y, w, h, c, a)
    for py = y, y + h - 1 do for px = x, x + w - 1 do blend(px, py, c, a or 1) end end
end

local GREEN, YELLOW, RED = { 0.20, 0.86, 0.33 }, { 1.00, 0.80, 0.10 }, { 0.95, 0.22, 0.20 }

local MID_AT, HIGH_AT, TINT, SHADOW = 70, 100, 0.30, 4

-- One bar as the addon draws it: border, track, zone shades, fill, gloss, dividers.
-- colors = { low, mid, high } in the bar's direction.
local function bar(x, y, w, h, pct, colors, bw)
    -- the shadow is drawn first, under the border
    local function at(t) return x + h / 2 + (w - h) * t / 100 end
    local s = SHADOW * bw / 1.5   -- shadow spread (scaled with the bar)
    capsule(x - s, y - s + bw / 1.5, w + 2 * s, h + 2 * s, T.GlowDisc, T.GlowMid, { 0, 0, 0 }, 0.65)
    capsule(x - bw, y - bw, w + 2 * bw, h + 2 * bw, T.Disc, WHITE, { 0, 0, 0 }, 0.9)
    capsule(x, y, w, h, T.Disc, WHITE, { 0.05, 0.05, 0.06 }, 0.7)
    capsule(x, y, w, h, T.CylDisc, T.CylMid, colors[1], TINT, at(MID_AT))
    capsule(x, y, w, h, T.CylDisc, T.CylMid, colors[2], TINT, at(HIGH_AT), false, at(MID_AT))
    capsule(x, y, w, h, T.CylDisc, T.CylMid, colors[3], TINT, nil, false, at(HIGH_AT))
    local c = pct >= HIGH_AT and colors[3] or pct >= MID_AT and colors[2] or colors[1]
    capsule(x, y, h + (w - h) * pct / 100, h, T.CylDisc, T.CylMid, c, 1)
    capsule(x, y, w, h, T.GlossDisc, T.GlossMid, { 1, 1, 1 }, 0.55)
    for _, t in ipairs({ MID_AT, HIGH_AT }) do
        if t < 100 then rect(math.floor(at(t)), math.floor(y), math.max(1, math.floor(bw)), math.ceil(h), { 0, 0, 0 }, 0.9) end
    end
end

-- A nameplate: health bar 126 x 15, the bar under it at 15 / 1.5 high.
local function plate(cx, cy, pct, colors)
    local hbW, hbH = 126, 15
    local x, y = cx - hbW / 2, cy
    rect(x - 1, y - 1, hbW + 2, hbH + 2, { 0, 0, 0 })
    rect(x, y, math.floor(hbW * 0.8), hbH, { 0.78, 0.12, 0.10 })
    bar(x, y + hbH + 3, hbW, hbH / 1.5, pct, colors, 1.5)
end

local DPS, TANK = { GREEN, YELLOW, RED }, { RED, YELLOW, GREEN }
-- Top row: damage / healer view. Second row: tank view.
plate(80, 16, 35, DPS); plate(220, 16, 82, DPS); plate(360, 16, 100, DPS)
plate(80, 72, 40, TANK); plate(220, 72, 85, TANK); plate(360, 72, 100, TANK)
-- Zoom of one bar, to see the shape and the zones.
bar(30, 145, 380, 36, 82, DPS, 3)

-------------------------------------------------------------------------------
-- PNG out (stored deflate blocks, no compression library needed)
-------------------------------------------------------------------------------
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

local rows = {}
for y = 0, H - 1 do
    local r = { "\0" }
    for x = 0, W - 1 do
        local p = canvas[y * W + x]
        r[#r + 1] = string.char(math.floor(math.min(1, p[1]) * 255 + 0.5), math.floor(math.min(1, p[2]) * 255 + 0.5), math.floor(math.min(1, p[3]) * 255 + 0.5))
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
    local final = pos > #raw and 1 or 0
    local len = #part
    blocks[#blocks + 1] = string.char(final, len % 256, math.floor(len / 256), (65535 - len) % 256, math.floor((65535 - len) / 256)) .. part
end
blocks[#blocks + 1] = u32(a2 * 65536 + a1)
local png = "\137PNG\r\n\26\n"
    .. chunk("IHDR", u32(W) .. u32(H) .. "\8\2\0\0\0")
    .. chunk("IDAT", table.concat(blocks))
    .. chunk("IEND", "")
local f = assert(io.open(OUT, "wb"))
f:write(png)
f:close()
print("wrote " .. OUT)

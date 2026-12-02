-- Generates the textures of the capsule bar into Media/.
-- Usage (from the repository root): luajit tools/make_textures.lua
--
-- A capsule is drawn from three pieces: the left half of a disc, a middle
-- column stretched to any width, and the right half of the disc. Every
-- "...Disc" texture is a full disc (left cap = u 0..0.5, right cap = u 0.5..1)
-- and every "...Mid" texture is the matching column, so the pieces meet
-- without a seam at any width.
--
--   Disc / (WHITE8X8)  flat white shape, tinted with SetVertexColor
--   CylDisc / CylMid   white shape with cylinder shading (light from above)
--   GlossDisc / GlossMid  white specular streak (alpha), drawn over the tube
--   GlowDisc / GlowMid    soft halo for the warning pulse
--   Spark              soft vertical spark at the edge of the fill
local OUT = (arg and arg[1]) or "Media"

local function clamp(v, a, b) if v < a then return a elseif v > b then return b end return v end

local function writeTGA(path, w, h, pixel)
    local header = string.char(
        0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        w % 256, math.floor(w / 256), h % 256, math.floor(h / 256),
        32, 8)                    -- 32 bpp, 8 alpha bits, bottom-left origin
    local parts = { header }
    for y = h - 1, 0, -1 do       -- bottom row first
        for x = 0, w - 1 do
            local r, g, b, a = pixel(x, y)
            parts[#parts + 1] = string.char(
                math.floor(clamp(b, 0, 1) * 255 + 0.5),
                math.floor(clamp(g, 0, 1) * 255 + 0.5),
                math.floor(clamp(r, 0, 1) * 255 + 0.5),
                math.floor(clamp(a, 0, 1) * 255 + 0.5))
        end
    end
    local f = assert(io.open(path, "wb"))
    f:write(table.concat(parts))
    f:close()
    print("wrote " .. path)
end

local SS = 4 -- supersampling per axis, for smooth (anti-aliased) edges

-- Coverage of a disc of radius 1 centred in the pixel grid, and the average of
-- fn(dx, dy) over the covered samples (dx, dy in -1..1, y down).
local function discSample(w, h, x, y, fn)
    local cover, acc = 0, 0
    for sy = 0, SS - 1 do
        for sx = 0, SS - 1 do
            local dx = ((x + (sx + 0.5) / SS) / w) * 2 - 1
            local dy = ((y + (sy + 0.5) / SS) / h) * 2 - 1
            if dx * dx + dy * dy <= 1 then
                cover = cover + 1
                acc = acc + fn(dx, dy)
            end
        end
    end
    local n = SS * SS
    if cover == 0 then return 0, 0 end
    return cover / n, acc / cover
end

-- Column sample: the middle of the capsule, dx = 0 everywhere.
local function midSample(h, y, fn)
    local acc = 0
    for sy = 0, SS - 1 do
        local dy = ((y + (sy + 0.5) / SS) / h) * 2 - 1
        acc = acc + fn(0, dy)
    end
    return acc / SS
end

-- Surface normal: a sphere at the caps, a cylinder in the middle (same at dx = 0).
local function normal(dx, dy)
    local z = math.sqrt(math.max(0, 1 - dx * dx - dy * dy))
    return dx, dy, z
end

local LX, LY, LZ = 0, -0.55, 0.835           -- light from above, towards the viewer
local function shade(dx, dy)
    local nx, ny, nz = normal(dx, dy)
    local d = math.max(0, nx * LX + ny * LY + nz * LZ)
    return clamp(0.42 + 0.62 * d, 0, 1)        -- ambient + diffuse
end

local HX, HY, HZ = 0, -0.32, 0.947           -- half vector for the specular streak
local function gloss(dx, dy)
    local nx, ny, nz = normal(dx, dy)
    local d = math.max(0, nx * HX + ny * HY + nz * HZ)
    return d ^ 28
end

local function halo(dx, dy)                   -- 1 inside the shape, fading outward
    local r = math.sqrt(dx * dx + dy * dy)
    local t = clamp((r - 0.45) / 0.55, 0, 1)
    return (1 - t) ^ 2
end

local D, MW = 64, 8

writeTGA(OUT .. "/Disc.tga", D, D, function(x, y)
    local c = discSample(D, D, x, y, function() return 1 end)
    return 1, 1, 1, c
end)

writeTGA(OUT .. "/CylDisc.tga", D, D, function(x, y)
    local c, s = discSample(D, D, x, y, shade)
    return s, s, s, c
end)
writeTGA(OUT .. "/CylMid.tga", MW, D, function(_, y)
    local s = midSample(D, y, shade)
    return s, s, s, 1
end)

writeTGA(OUT .. "/GlossDisc.tga", D, D, function(x, y)
    local c, g = discSample(D, D, x, y, gloss)
    return 1, 1, 1, c * g
end)
writeTGA(OUT .. "/GlossMid.tga", MW, D, function(_, y)
    return 1, 1, 1, midSample(D, y, gloss)
end)

-- The halo is drawn larger than the bar; the shape inside it is solid.
writeTGA(OUT .. "/GlowDisc.tga", D, D, function(x, y)
    local acc = 0
    for sy = 0, SS - 1 do
        for sx = 0, SS - 1 do
            local dx = ((x + (sx + 0.5) / SS) / D) * 2 - 1
            local dy = ((y + (sy + 0.5) / SS) / D) * 2 - 1
            acc = acc + halo(dx, dy)
        end
    end
    return 1, 1, 1, acc / (SS * SS)
end)
writeTGA(OUT .. "/GlowMid.tga", MW, D, function(_, y)
    return 1, 1, 1, midSample(D, y, halo)
end)

writeTGA(OUT .. "/Spark.tga", 16, 64, function(x, y)
    local dx = ((x + 0.5) / 16) * 2 - 1
    local dy = ((y + 0.5) / 64) * 2 - 1
    local a = math.exp(-(dx * dx) / 0.08) * (1 - dy * dy) ^ 1.5
    return 1, 1, 1, a
end)

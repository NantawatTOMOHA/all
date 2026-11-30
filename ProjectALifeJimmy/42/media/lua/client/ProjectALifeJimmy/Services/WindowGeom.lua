-- Where each player last left a window that moves and resizes (My people, Trade): one small file under Zomboid/Lua, a
-- line per window and player ("<window> <player> x y w h"). Client-side only: the screen it fits is this machine's. The
-- Bases window's own file (alj_bases_window.txt, from before Bases joined My people) is left alone and never read.
-- Also the pieces every such window shares: its place and size now, whether a drag is going on, a saved place made to fit
-- this screen, and the smallest size a layout fits (searched with a "what's wrong" check).

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local G = {}
J.WindowGeom = G

G.file = "alj_windows.txt"
G.step = 10   -- the minimum size is searched in steps of this

-- The player's key in the file: the username (spaces made "_"), else "player".
function G.playerKey(p)
    local _, name = J.call(p, "getUsername")
    if type(name) ~= "string" or name == "" then name = "player" end
    return (string.gsub(name, "%s", "_"))
end

-- Every saved place: { ["<window> <player>"] = { x, y, w, h } }. A missing or odd file is just nothing saved.
function G.readAll()
    local out = {}
    if type(getFileReader) ~= "function" then return out end
    local ok, reader = pcall(getFileReader, G.file, false)
    if not ok or reader == nil then return out end
    pcall(function()
        local line = reader:readLine()
        while line ~= nil do
            local win, who, x, y, w, h = string.match(tostring(line), "^(%S+)%s+(%S+)%s+(%S+)%s+(%S+)%s+(%S+)%s+(%S+)")
            if win and tonumber(x) and tonumber(y) and tonumber(w) and tonumber(h) then
                out[win .. " " .. who] = { x = tonumber(x), y = tonumber(y), w = tonumber(w), h = tonumber(h) }
            end
            line = reader:readLine()
        end
    end)
    pcall(function() reader:close() end)
    return out
end

-- This player's saved place for a window, or nil.
function G.read(window, p)
    return G.readAll()[tostring(window) .. " " .. G.playerKey(p)]
end

-- Keep a window's place for a player (the other lines as they were). False when the file can't be written.
function G.save(window, p, g)
    if type(getFileWriter) ~= "function" or type(g) ~= "table" then return false end
    local all = G.readAll()
    all[tostring(window) .. " " .. G.playerKey(p)] = g
    local keys = {}
    for k in pairs(all) do keys[#keys + 1] = k end
    table.sort(keys)
    local ok, writer = pcall(getFileWriter, G.file, true, false)
    if not ok or writer == nil then return false end
    pcall(function()
        for _, k in ipairs(keys) do
            local v = all[k]
            writer:write(k .. " " .. math.floor(v.x) .. " " .. math.floor(v.y) .. " " .. math.floor(v.w) .. " " .. math.floor(v.h) .. "\n")
        end
    end)
    pcall(function() writer:close() end)
    return true
end

-- A window's place and size now ({ x, y, w, h }), or nil. (The fields ISUIElement keeps: setX / setWidth and a drag of
-- the window or a resize handle all go through them.)
function G.geometry(window)
    if type(window) ~= "table" then return nil end
    local x, y, w, h = window.x, window.y, window.width, window.height
    if type(x) ~= "number" or type(y) ~= "number" or type(w) ~= "number" or type(h) ~= "number" then return nil end
    return { x = math.floor(x), y = math.floor(y), w = math.floor(w), h = math.floor(h) }
end

function G.sig(g) return g.x .. "," .. g.y .. "," .. g.w .. "," .. g.h end

-- Is the player dragging the window or one of its resize handles right now?
function G.dragging(window)
    local function busy(widget) return type(widget) == "table" and widget.resizing == true end
    return type(window) == "table" and (window.moving == true or busy(window.resizeWidget) or busy(window.resizeWidget2))
end

-- A saved place ({ x, y, w, h }) made to fit this screen: no smaller than the minimum, no bigger than the screen, wholly
-- on it. nil when there's nothing usable.
function G.restore(saved, minW, minH, screenW, screenH)
    if type(saved) ~= "table" then return nil end
    local x, y, w, h = tonumber(saved.x), tonumber(saved.y), tonumber(saved.w), tonumber(saved.h)
    if x == nil or y == nil or w == nil or h == nil then return nil end
    w = math.floor(math.max(minW, math.min(w, screenW)))
    h = math.floor(math.max(minH, math.min(h, screenH)))
    x = math.floor(math.max(0, math.min(x, screenW - w)))
    y = math.floor(math.max(0, math.min(y, screenH - h)))
    return { x = x, y = y, w = w, h = h }
end

-- The smallest size with nothing wrong (ok(w, h) true), in steps of G.step: the width first with all the height it may
-- have, then the height at that width. A halving search, then a walk up from where it landed in case a layout's switch
-- (compact rows, a wrapped toolbar) made "fits" uneven; never past the bounds (returned when nothing fits).
function G.minSize(ok, fromW, toW, fromH, toH)
    local step = G.step
    local function search(lo, hi, fits)
        lo, hi = math.floor(lo / step), math.ceil(hi / step)
        if not fits(hi * step) then return hi * step end
        while lo < hi do
            local mid = math.floor((lo + hi) / 2)
            if fits(mid * step) then hi = mid else lo = mid + 1 end
        end
        return lo * step
    end
    local w = search(fromW, toW, function(v) return ok(v, toH) end)
    local h = search(fromH, toH, function(v) return ok(w, v) end)
    while w < toW and not ok(w, h) do
        w = w + step
        h = search(fromH, toH, function(v) return ok(w, v) end)
    end
    return math.min(w, toW), math.min(h, toH)
end

return G

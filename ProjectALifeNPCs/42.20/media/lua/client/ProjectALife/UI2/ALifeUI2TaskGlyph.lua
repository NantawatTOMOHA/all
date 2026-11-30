require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Missions/ALifeTaskBoardData"

ProjectALife = ProjectALife or {}

local Glyph = { textures = {}, missing = {}, retryMs = 5000 }
ProjectALife.TaskGlyph = Glyph

function Glyph.on()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("tasks30_glyphs") == true
end

function Glyph.nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Glyph.path(name)
    return ProjectALife.TaskBoardData.glyphBase .. name .. ".png"
end

function Glyph.texture(name)
    if ProjectALife.TaskBoardData.glyphs[name] ~= true then return nil end
    local cached = Glyph.textures[name]
    if cached ~= nil then return cached end
    local now = Glyph.nowMs()
    local failed = Glyph.missing[name]
    if failed ~= nil and now - failed < Glyph.retryMs then return nil end
    local texture
    if type(getTexture) == "function" then
        local ok, result = pcall(getTexture, Glyph.path(name))
        if ok then texture = result end
    end
    if texture == nil then
        Glyph.missing[name] = now
        return nil
    end
    Glyph.textures[name] = texture
    return texture
end

function Glyph.paint(el, name, x, y, size, color, a)
    if name == nil or not Glyph.on() or el == nil or type(el.drawTextureScaled) ~= "function" then return false end
    local texture = Glyph.texture(name)
    if texture == nil then return false end
    local c = type(color) == "table" and color or {}
    el:drawTextureScaled(texture, x, y, size, size, a or 1, c.r or 1, c.g or 1, c.b or 1)
    return true
end

function Glyph.reserve(name, px)
    if name ~= nil and Glyph.on() and ProjectALife.TaskBoardData.glyphs[name] == true then return px end
    return 0
end

return Glyph

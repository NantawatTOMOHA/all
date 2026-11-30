ProjectALife = ProjectALife or {}
local SkinMatch = ProjectALife.SkinMatch or {}
ProjectALife.SkinMatch = SkinMatch

function SkinMatch.index(value)
    return math.max(0, math.min(4, math.floor(tonumber(value) or 0)))
end

function SkinMatch.textureName(female, skin)
    return (female and "FemaleBody0" or "MaleBody0") .. tostring(SkinMatch.index(skin) + 1)
end

function SkinMatch.enabled()
    local exp = ProjectALife.Experiments
    return not (exp and type(exp.enabled) == "function" and exp.enabled("creator_skin_match") == false)
end

function SkinMatch.apply(visual, female, skin)
    if visual == nil then return nil end
    local idx = SkinMatch.index(skin)
    if type(visual.setSkinTextureIndex) == "function" then
        pcall(visual.setSkinTextureIndex, visual, idx)
    end
    if not SkinMatch.enabled() then return nil end
    local name = SkinMatch.textureName(female, idx)
    if type(visual.setSkinTextureName) == "function" then
        if pcall(visual.setSkinTextureName, visual, name) then return name end
    end
    return nil
end

return SkinMatch

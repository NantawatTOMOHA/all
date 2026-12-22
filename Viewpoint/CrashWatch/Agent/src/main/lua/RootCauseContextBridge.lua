-- Optional observational bridge. Does not replace callbacks or mutate game objects.
local Bridge = {}
local function safeCall(o, m)
    if o == nil then return nil end
    local ok, fn = pcall(function() return o[m] end)
    if not ok or type(fn) ~= "function" then return nil end
    local called, value = pcall(fn, o)
    if called then return value end
    return nil
end
local function text(v) return v == nil and "unknown" or tostring(v) end
local function hooks()
    if not luajava or type(luajava.bindClass) ~= "function" then return nil end
    local ok, h = pcall(luajava.bindClass, "diagnostic.viewpoint.RuntimeHooks")
    return ok and h or nil
end
function Bridge.recordCharacter(character, role, modelScript, skinName, assetPath, modId, workshopId)
    local h = hooks()
    if not h then return false end
    local fields = {
        "role=" .. text(role),
        "entityId=" .. text(safeCall(character, "getOnlineID")),
        "username=" .. text(safeCall(character, "getUsername")),
        "fullName=" .. text(safeCall(character, "getFullName")),
        "characterClass=" .. text(safeCall(character, "getClass")),
        "modelScript=" .. text(modelScript), "skin=" .. text(skinName),
        "assetPath=" .. text(assetPath), "modId=" .. text(modId),
        "workshopId=" .. text(workshopId)
    }
    return pcall(function() h.recordContext("character_model_provenance", table.concat(fields, "; ")) end)
end
function Bridge.recordModSource(modId, workshopId, modPath, loadOrder)
    local h = hooks()
    if not h then return false end
    local details = "modId=" .. text(modId) .. "; workshopId=" .. text(workshopId) ..
        "; modPath=" .. text(modPath) .. "; loadOrder=" .. text(loadOrder)
    return pcall(function() h.recordContext("mod_source", details) end)
end
return Bridge

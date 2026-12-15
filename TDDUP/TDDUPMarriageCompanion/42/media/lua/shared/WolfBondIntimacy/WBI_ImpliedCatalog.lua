-- WolfForge HF68: harmless metadata for the main-mod implied scene route.
-- This is NOT a playable animation registry. The adult addon owns the actual actions.
local Policy = require "WolfBondPrivatePlatform/WBP_ScenePolicy"
local Catalog = {}
Catalog.VERSION = "1.1.41-hf68-implied-catalog"
Catalog.cached = {}
function Catalog.GetById(id)
    id = tostring(id or "")
    if not (Policy and Policy.Get and Policy.Get(id)) then return nil end
    if not Catalog.cached[id] then
        Catalog.cached[id] = {
            id = id,
            name = id,
            impliedOnly = true,
            available = true,
            allowDirectPlay = true,
            allowRandom = false,
            tags = {"Bonded", "Consensual", "Paired", "Implied"},
            actors = {}, -- No action XML/FBX can ever be launched from this record.
        }
    end
    return Catalog.cached[id]
end
return Catalog

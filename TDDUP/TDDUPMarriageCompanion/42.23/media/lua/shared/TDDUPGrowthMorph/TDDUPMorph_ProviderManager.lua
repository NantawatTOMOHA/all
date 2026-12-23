local RSF = require("TDDUPGrowthMorph/Providers/TDDUPMorph_Provider_RSF")
local Java = require("TDDUPGrowthMorph/Providers/TDDUPMorph_Provider_TDDUPModelBridge")
local Fallback = require("TDDUPGrowthMorph/Providers/TDDUPMorph_Provider_Fallback")

local M = {
    providers = { RSF, Java, Fallback },
}

function M.Select()
    for _, provider in ipairs(M.providers) do
        local ok, available = pcall(provider.Available)
        if ok and available == true then
            return provider
        end
    end
    return Fallback
end

function M.GetById(id)
    id = tostring(id or "")
    for _, provider in ipairs(M.providers) do
        if provider.id == id then return provider end
    end
    return nil
end

return M

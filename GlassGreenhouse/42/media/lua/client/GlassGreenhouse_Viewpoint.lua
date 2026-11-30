-- With Viewpoint installed, its first person view draws our tiles with these models. Without it this does nothing.

local MANIFEST = "media/modelpacks/glassgreenhouse/pack.properties"

local function register()
    local api = Viewpoint and Viewpoint.ModelPacks
    if not (api and api.register) then return end
    local ok, result = pcall(api.register, "GlassGreenhouse", MANIFEST)
    if not ok or not result then
        print("[GlassGreenhouse] Viewpoint model pack registration failed: " .. tostring(result))
    end
end

register()
Events.OnGameBoot.Add(register)
Events.OnGameStart.Add(register)

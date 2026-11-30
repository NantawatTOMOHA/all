
local function spnccActive()
    if not getActivatedMods then return false end

    local ok, mods = pcall(getActivatedMods)
    if not ok or not mods then return false end

    local active = false
    pcall(function()
        active =
            mods:contains("SPNCC") or
            mods:contains("SpnCharCustom")
    end)

    return active
end

if not spnccActive() then
    return
end

local installed = false

local function installPatch()
    if installed then
        return true
    end

    local okMain, FaceManager_Server =
        pcall(require, "CharacterCustomisation/FaceManager/Main")

    local okShared, FaceManager_Shared =
        pcall(require, "CharacterCustomisation/FaceManager_Shared")

    if not okMain or not okShared then
        return false
    end

    if type(FaceManager_Server) ~= "table" or
       type(FaceManager_Shared) ~= "table" then
        return false
    end

    if type(FaceManager_Server.SetPlayerMuscle) ~= "function" or
       type(FaceManager_Server.AddPlayerMuscle) ~= "function" or
       type(FaceManager_Server.RemovePlayerMuscle) ~= "function" or
       type(FaceManager_Server.SetCustomisationNewCharacter) ~= "function" then
        return false
    end

    if FaceManager_Server.__TIYLPhysiquePatched then
        installed = true
        return true
    end

    local originalSetPlayerMuscle =
        FaceManager_Server.SetPlayerMuscle

    local originalSetCustomisationNewCharacter =
        FaceManager_Server.SetCustomisationNewCharacter

    FaceManager_Server.SetCustomisationNewCharacter =
        function(player, clientData)

            if player then
                local modData = player:getModData()

                modData.TIYLPhysique =
                    modData.TIYLPhysique or {}

                modData.TIYLPhysique.cosmeticMuscle =
                    clientData ~= nil and
                    clientData.tiylCosmeticMuscle == true
            end

            return originalSetCustomisationNewCharacter(
                player,
                clientData
            )
        end

    FaceManager_Server.SetPlayerMuscle =
        function(player)

            if not player then
                return originalSetPlayerMuscle(player)
            end

            local modData = player:getModData()
            local tiylData = modData and modData.TIYLPhysique

            if not tiylData or
               tiylData.cosmeticMuscle ~= true then

                return originalSetPlayerMuscle(player)
            end

            local spnData = modData.SPNCharCustom

            if not spnData then
                return originalSetPlayerMuscle(player)
            end

            FaceManager_Server.RemovePlayerMuscle(player)

            local effectiveLevel = 1

            if spnData.muscleVisuals then
                local strength =
                    player:getPerkLevel(Perks.Strength)

                local dynamicLevel =
                    FaceManager_Shared.GetMuscleLevel(strength)

                if dynamicLevel > effectiveLevel then
                    effectiveLevel = dynamicLevel
                end
            end

            FaceManager_Server.AddPlayerMuscle(
                player,
                effectiveLevel
            )
        end

    FaceManager_Server.__TIYLPhysiquePatched = true
    installed = true

    print(
        "[TIYL Full Clothing UI Fix] " ..
        "SPNCC cosmetic Physique compatibility installed."
    )

    return true
end

local function tryInstallOnTick()
    if installPatch() then
        Events.OnTick.Remove(tryInstallOnTick)
    end
end

if not installPatch() then
    Events.OnTick.Add(tryInstallOnTick)
end

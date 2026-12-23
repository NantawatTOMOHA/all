local Profiles = require("TDDUPGrowthMorph/TDDUPMorph_Profiles")
local Manager = require("TDDUPGrowthMorph/TDDUPMorph_ProviderManager")

TDDUPMorph = TDDUPMorph or {}
local M = TDDUPMorph

M.VERSION = "0.2.7-m2.7-hf67c1-age-weighted-proportions"
M.Profiles = Profiles
M._active = M._active or setmetatable({}, { __mode = "k" })

local function saveState(character, profile, provider, detail)
    if not character then return end
    M._lastActor = character
    M._active[character] = {
        profileId = profile and profile.id or nil,
        ageYears = profile and profile.approxAgeYears or nil,
        providerId = provider and provider.id or "fallback",
        detail = detail,
    }
    if character.getModData then
        pcall(function()
            local md = character:getModData()
            md.TDDUPMorph = md.TDDUPMorph or {}
            md.TDDUPMorph.profileId = profile and profile.id or nil
            md.TDDUPMorph.ageYears = profile and profile.approxAgeYears or nil
            md.TDDUPMorph.provider = provider and provider.id or "fallback"
            md.TDDUPMorph.version = M.VERSION
        end)
    end
end

function M.ApplyGrowthProfile(character, profileId)
    if not character then return false, "character missing" end
    local profile = Profiles.Get(profileId)
    if not profile then return false, "unknown profile " .. tostring(profileId) end
    local provider = Manager.Select()
    local ok, detail = provider.Apply(character, profile)
    if ok then saveState(character, profile, provider, detail) end
    print("[TDDUPGrowthMorph] apply"
        .. " version=" .. tostring(M.VERSION)
        .. " actor=" .. tostring(character)
        .. " profile=" .. tostring(profile.id)
        .. " height=" .. tostring(profile.heightMeters)
        .. " provider=" .. tostring(provider.id)
        .. " ok=" .. tostring(ok))
    return ok, detail
end

function M.ApplyGrowthAge(character, ageYears)
    local profile = Profiles.GetByAge(ageYears)
    return M.ApplyGrowthProfile(character, profile.id)
end

function M.ClearGrowthProfile(character)
    if not character then return false, "character missing" end
    local state = M._active[character]
    local provider = state and Manager.GetById(state.providerId) or Manager.Select()
    local ok, detail = provider.Clear(character)
    M._active[character] = nil
    if character.getModData then
        pcall(function()
            local md = character:getModData()
            md.TDDUPMorph = nil
        end)
    end
    print("[TDDUPGrowthMorph] clear actor=" .. tostring(character)
        .. " provider=" .. tostring(provider and provider.id)
        .. " ok=" .. tostring(ok))
    return ok, detail
end


function M.GetLastActor()
    return M._lastActor
end

function M.GetActiveProvider(character)
    local state = character and M._active[character] or nil
    if state then return state.providerId end
    local p = Manager.Select()
    return p and p.id or "fallback"
end

function M.IsBackendAvailable()
    local p = Manager.Select()
    return p and p.id ~= "fallback", p and p.id or "fallback"
end

function M.GetStatus(character)
    local state = character and M._active[character] or nil
    local provider = state and Manager.GetById(state.providerId) or Manager.Select()
    return {
        version=M.VERSION,
        provider=provider and provider.id or "fallback",
        profileId=state and state.profileId or nil,
        ageYears=state and state.ageYears or nil,
        providerStatus=provider and provider.Status(character) or "provider missing",
    }
end


function M.SetProportionsEnabled(character,enabled)
    if not character then
        return false,"character missing"
    end

    local state=M._active[character]

    if not state then
        return false,"character not tracked"
    end

    local provider=
        Manager.GetById(state.providerId)

    if not provider
            or type(provider.SetProportions)~="function" then
        return false,"provider lacks proportion toggle"
    end

    local profile=
        Profiles.Get(state.profileId)

    if not profile then
        return false,"profile missing"
    end

    return provider.SetProportions(
        character,
        profile,
        enabled==true)
end

function M.Reapply(character)
    local state = character and M._active[character] or nil
    if not state then return false, "character not tracked" end
    local provider = Manager.GetById(state.providerId)
    if not provider then return false, "provider missing " .. tostring(state.providerId) end
    return provider.Reapply(character)
end

function M.ReapplyTracked()
    for character, state in pairs(M._active) do
        local provider = Manager.GetById(state.providerId)
        if provider and provider.id == "TDDUPModelBridge" then
            local ok, detail = provider.Reapply(character)
            if not ok then
                print("[TDDUPGrowthMorph] reapply failed actor=" .. tostring(character)
                    .. " detail=" .. tostring(detail))
            end
        end
    end
end

return M

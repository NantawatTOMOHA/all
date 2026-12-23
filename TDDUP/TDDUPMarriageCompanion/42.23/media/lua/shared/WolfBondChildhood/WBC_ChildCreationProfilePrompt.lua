-- WolfBondChildhood Child Creation Profile Prompt
-- WolfForge p8: tiny profile-data helper for newborn->child handoff.
--
-- This is intentionally not a UI prompt yet.  It stores safe defaults that a
-- later presentation build can replace without changing lifecycle logic.

require "WolfBondChildhood/WBC_Core"
pcall(require, "WolfBondChildhood/WBC_ChildOutfit")

WolfBondChildhood = WolfBondChildhood or {}
WolfBondChildhood.ChildCreationProfilePrompt = WolfBondChildhood.ChildCreationProfilePrompt or {}

local Prompt = WolfBondChildhood.ChildCreationProfilePrompt
Prompt.VERSION = "v1_10d18p8-profile-prompt-data-only"

local function cleanText(value, fallback)
    value = tostring(value or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if value == "" then return fallback end
    return value
end

function Prompt.ApplyDefaults(record, opts)
    if not record then return nil, "missing record" end
    opts = opts or {}

    record.name = cleanText(opts.name or record.name, "Child")
    record.creationPrompt = record.creationPrompt or {}
    record.creationPrompt.version = Prompt.VERSION
    record.creationPrompt.profileOnly = true
    record.creationPrompt.promptShown = false
    record.creationPrompt.reason = tostring(opts.reason or "p8_no_ui_default")
    record.creationPrompt.targetAgeYears = tonumber(opts.ageYears or record.ageYears or record.debugAgeYears) or 3
    record.creationPrompt.childActorCreated = false

    record.noAdultContent = true
    record.descendant = true
    record.familyRole = "child"
    record.childSafetyCensor = true
    record.childActorCreated = false
    record.pendingControllableCharacter = true

    if WolfBondChildhood.ApplyChildOutfitDefaults then
        pcall(function()
            return WolfBondChildhood.ApplyChildOutfitDefaults(record, {
                ageYears = record.creationPrompt.targetAgeYears,
                reason = tostring(opts.reason or "child_creation_profile_defaults"),
            })
        end)
    end

    return record
end

function WolfBondChildhood.ApplyChildCreationProfileDefaults(record, opts)
    return Prompt.ApplyDefaults(record, opts)
end

return Prompt

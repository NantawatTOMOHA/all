-- WolfBondChildhood Inheritance Profile
-- WolfForge p8: profile-only parent/child inheritance summary.
--
-- Data-only helper.  It does not spawn actors, change animation state, or open
-- adult systems.  The existing WBC_Core record remains authoritative.

require "WolfBondChildhood/WBC_Core"

WolfBondChildhood = WolfBondChildhood or {}
WolfBondChildhood.InheritanceProfile = WolfBondChildhood.InheritanceProfile or {}

local IP = WolfBondChildhood.InheritanceProfile
IP.VERSION = "v1_10d18p8-profile-only-inheritance"

local function safe(label, fn, fallback)
    local ok, a, b, c = pcall(fn)
    if ok then
        if a == nil then return fallback end
        return a, b, c
    end
    return fallback
end

local function getNameSafe(actor, fallback)
    fallback = fallback or "Parent"
    if not actor then return fallback end
    if actor.getDescriptor then
        local desc = safe("actor:getDescriptor", function() return actor:getDescriptor() end, nil)
        if desc then
            local fn = desc.getForename and safe("desc:getForename", function() return desc:getForename() end, nil) or nil
            local ln = desc.getSurname and safe("desc:getSurname", function() return desc:getSurname() end, nil) or nil
            local combined = tostring(fn or "") .. ((ln and tostring(ln) ~= "") and (" " .. tostring(ln)) or "")
            combined = combined:gsub("^%s+", ""):gsub("%s+$", "")
            if combined ~= "" then return combined end
        end
    end
    if actor.getUsername then
        local name = safe("actor:getUsername", function() return actor:getUsername() end, nil)
        if name and tostring(name) ~= "" then return tostring(name) end
    end
    return fallback
end

local function getActorKey(actor, fallback)
    fallback = fallback or getNameSafe(actor, "parent")
    if not actor then return tostring(fallback) end
    if WolfBond and WolfBond.FamilyLifecycleRegistry and WolfBond.FamilyLifecycleRegistry.ActorKey then
        local key = safe("FamilyLifecycleRegistry.ActorKey", function()
            return WolfBond.FamilyLifecycleRegistry.ActorKey(actor)
        end, nil)
        if key and tostring(key) ~= "" then return tostring(key) end
    end
    if actor.getOnlineID then
        local id = safe("actor:getOnlineID", function() return actor:getOnlineID() end, nil)
        if id ~= nil then return "online:" .. tostring(id) end
    end
    return tostring(fallback)
end

local function getTraits(actor)
    local out = {}
    if not actor or not actor.getTraits then return out end
    local traits = safe("actor:getTraits", function() return actor:getTraits() end, nil)
    if not traits then return out end

    if traits.size and traits.get then
        local size = safe("traits:size", function() return traits:size() end, 0) or 0
        for i = 0, tonumber(size) - 1 do
            local value = safe("traits:get", function() return traits:get(i) end, nil)
            if value then out[#out + 1] = tostring(value) end
        end
    elseif type(traits) == "table" then
        for _, value in pairs(traits) do
            if value then out[#out + 1] = tostring(value) end
        end
    end

    table.sort(out)
    return out
end

local function copyList(list, limit)
    local out = {}
    limit = tonumber(limit) or 12
    if type(list) ~= "table" then return out end
    for i, value in ipairs(list) do
        if i > limit then break end
        out[#out + 1] = value
    end
    return out
end

function IP.ApplyToRecord(record, mother, father, opts)
    if not record then return nil, "missing record" end
    opts = opts or {}

    record.noAdultContent = true
    record.descendant = true
    record.familyRole = "child"
    record.childSafetyCensor = true
    record.childActorCreated = false
    record.pendingControllableCharacter = true

    local motherName = opts.motherName or getNameSafe(mother, record.parentAName or "Mother")
    local fatherName = opts.fatherName or getNameSafe(father, record.parentBName or "Father")

    record.inheritanceProfile = record.inheritanceProfile or {}
    local profile = record.inheritanceProfile
    profile.version = IP.VERSION
    profile.profileOnly = true
    profile.actorSpawningEnabled = false
    profile.pathingEnabled = false
    profile.animationEnabled = false
    profile.combatEnabled = false
    profile.createdBy = tostring(opts.source or "p8_newborn_child_handoff")
    profile.updatedWorldAgeHours = (WolfBondChildhood._GetWorldHours and WolfBondChildhood._GetWorldHours()) or record.dobWorldAgeHours or 0

    profile.parentA = profile.parentA or {}
    profile.parentA.key = opts.motherKey or getActorKey(mother, record.parentA or motherName)
    profile.parentA.name = motherName
    profile.parentA.traits = copyList(getTraits(mother), 12)

    profile.parentB = profile.parentB or {}
    profile.parentB.key = opts.fatherKey or getActorKey(father, record.parentB or fatherName)
    profile.parentB.name = fatherName
    profile.parentB.traits = copyList(getTraits(father), 12)

    record.parentA = record.parentA or profile.parentA.key
    record.parentB = record.parentB or profile.parentB.key
    record.parentAName = record.parentAName or profile.parentA.name
    record.parentBName = record.parentBName or profile.parentB.name

    record.inherited = record.inherited or {}
    record.inherited.profileVersion = IP.VERSION
    record.inherited.profileOnly = true
    record.inherited.parentAName = profile.parentA.name
    record.inherited.parentBName = profile.parentB.name

    return profile, record
end

function WolfBondChildhood.ApplyInheritanceProfile(record, mother, father, opts)
    return IP.ApplyToRecord(record, mother, father, opts)
end

return IP

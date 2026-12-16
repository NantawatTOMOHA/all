-- WolfBondChildhood Attachment
-- v1.0a profile-only salvage build from d18p5h baseline.
-- Tracks parent bond and support history as profile data only.

require "WolfBondChildhood/WBC_Needs"

WolfBondChildhood = WolfBondChildhood or {}
WolfBondChildhood.Attachment = WolfBondChildhood.Attachment or {}
WolfBondChildhood.Attachment.VERSION = "v1.0a-profile-only-attachment"

local WBC = WolfBondChildhood
local Attachment = WBC.Attachment

local function clamp(v, lo, hi)
    v = tonumber(v) or 0
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function nameOf(actor, fallback)
    fallback = fallback or "Parent"
    if not actor then return fallback end
    if actor.getFullName then
        local ok, value = pcall(function() return actor:getFullName() end)
        if ok and value and tostring(value) ~= "" then return tostring(value) end
    end
    if actor.getUsername then
        local ok, value = pcall(function() return actor:getUsername() end)
        if ok and value and tostring(value) ~= "" then return tostring(value) end
    end
    return fallback
end

function Attachment.Ensure(record)
    if not record then return nil end
    if WBC.Needs and WBC.Needs.Ensure then WBC.Needs.Ensure(record) end

    record.attachment = record.attachment or {}
    record.attachment.version = "v1.0a"
    record.attachment.bond = clamp(record.attachment.bond or (record.needs and record.needs.attachment) or 50, 0, 100)
    record.attachment.security = clamp(record.attachment.security or 50, 0, 100)
    record.attachment.separationHours = clamp(record.attachment.separationHours or 0, 0, 9999)
    record.attachment.supportCount = tonumber(record.attachment.supportCount) or 0
    record.attachment.lastSupportKind = record.attachment.lastSupportKind or "none"
    record.attachment.parentNames = record.attachment.parentNames or {}
    return record.attachment
end

function Attachment.NoteParentNearby(record, parent, reason)
    local att = Attachment.Ensure(record)
    if not att then return nil end
    local parentName = nameOf(parent, "Parent")
    att.parentNames[parentName] = true
    att.separationHours = 0
    att.security = clamp(att.security + 2, 0, 100)
    att.bond = clamp(att.bond + 1, 0, 100)
    att.lastNearbyParent = parentName
    att.lastReason = tostring(reason or "nearby")

    if record.needs then
        record.needs.attachment = att.bond
        record.needs.comfort = clamp((record.needs.comfort or 50) + 2, 0, 100)
        record.needs.fear = clamp((record.needs.fear or 0) - 3, 0, 100)
    end
    return att
end

function Attachment.NoteSupport(record, kind, amount, parent)
    local att = Attachment.Ensure(record)
    if not att then return nil end
    kind = tostring(kind or "comfort")
    amount = tonumber(amount) or 8

    att.supportCount = att.supportCount + 1
    att.lastSupportKind = kind
    att.lastSupportParent = nameOf(parent, "Parent")
    att.bond = clamp(att.bond + amount * 0.35, 0, 100)
    att.security = clamp(att.security + amount * 0.5, 0, 100)
    att.separationHours = 0

    if record.needs and WBC.Needs and WBC.Needs.ApplyDelta then
        local deltas = { comfort = amount, attachment = amount * 0.5, fear = -amount, stress = -amount * 0.5, happiness = amount * 0.5 }
        WBC.Needs.ApplyDelta(record, deltas, "parent_support_" .. kind)
    end
    return att
end

function Attachment.Advance(record, hours, context)
    local att = Attachment.Ensure(record)
    if not att then return nil end
    hours = clamp(hours, 0, 72)

    local parentNearby = context and context.parentNearby == true
    if parentNearby then
        Attachment.NoteParentNearby(record, context.parent, "tick_nearby")
        return att
    end

    att.separationHours = clamp(att.separationHours + hours, 0, 9999)
    if att.separationHours > 12 then
        local stressHours = att.separationHours - 12
        att.security = clamp(att.security - stressHours * 0.03, 0, 100)
        if record.needs then
            record.needs.attachment = clamp(att.bond - stressHours * 0.02, 0, 100)
            record.needs.fear = clamp((record.needs.fear or 0) + hours * 0.15, 0, 100)
            record.needs.stress = clamp((record.needs.stress or 0) + hours * 0.1, 0, 100)
        end
    end

    return att
end

function Attachment.Summarize(record)
    local att = Attachment.Ensure(record)
    if not att then return "attachment=missing" end
    return "attachment[bond=" .. tostring(math.floor(att.bond + 0.5))
        .. " security=" .. tostring(math.floor(att.security + 0.5))
        .. " separationH=" .. tostring(math.floor(att.separationHours + 0.5))
        .. " last=" .. tostring(att.lastSupportKind or "none") .. "]"
end

return Attachment

-- polished: load banner removed

WolfBond = WolfBond or {}
WolfBond.AddressBook = WolfBond.AddressBook or {
    loaded = true,
    version = "v28bd-pet-name-token-hardcode-audit"
}
WolfBond.AddressBook.version = "v28bd-pet-name-token-hardcode-audit"

require "WolfBond/WolfBond_State"

local function firstName(fullName)
    fullName = tostring(fullName or "spouse")
    local first = fullName:match("^%s*([^%s]+)")
    if first and first ~= "" then return first end
    return fullName
end

local function copyList(list)
    local out = {}
    if type(list) == "table" then
        for i = 1, #list do
            out[#out + 1] = tostring(list[i])
        end
    end
    return out
end


local function normalizeUserPetNames(list)
    local out = {}
    if type(list) == "table" then
        for i = 1, #list do
            local value = tostring(list[i] or ""):gsub("^%s+", ""):gsub("%s+$", "")
            if value ~= "" then out[#out + 1] = value end
        end
    elseif type(list) == "string" then
        for part in tostring(list):gmatch("[^,]+") do
            local value = tostring(part or ""):gsub("^%s+", ""):gsub("%s+$", "")
            if value ~= "" then out[#out + 1] = value end
        end
    end
    return out
end

local function choose(list, fallback)
    if type(list) ~= "table" or #list == 0 then return fallback end
    local idx = 1
    if ZombRand then
        local ok, value = pcall(function() return ZombRand(#list) end)
        if ok and tonumber(value) then idx = tonumber(value) + 1 end
    else
        idx = math.random(1, #list)
    end
    return tostring(list[idx] or fallback)
end

local function replaceFirstName(list, first)
    local out = {}
    if type(list) ~= "table" then return out end
    for i = 1, #list do
        local value = tostring(list[i] or "")
        value = value:gsub("{firstName}", tostring(first or ""))
        out[#out + 1] = value
    end
    return out
end

local function firstOnlyPools(first)
    -- v28bd: AddressBook no longer owns hidden pet-name vocabulary.  All
    -- affection/address tokens must resolve through WolfBond.PetNames' five-slot
    -- tables or fall back to the partner's first name.  This prevents old pools
    -- from unexpectedly injecting Babe/Baby/Hun/Sugar/Sweet Pea/etc.
    local pools = {}
    for i = 1, #{
        "casual", "affectionate", "playful",
        "combat_warning", "combat_urgent", "combat_relief",
        "injury_minor", "injury_serious", "injury_critical",
        "survival_need", "hygiene", "bathroom_privacy",
        "comfort_private", "bond_separation", "ring", "vow"
    } do
        local key = ({
            "casual", "affectionate", "playful",
            "combat_warning", "combat_urgent", "combat_relief",
            "injury_minor", "injury_serious", "injury_critical",
            "survival_need", "hygiene", "bathroom_privacy",
            "comfort_private", "bond_separation", "ring", "vow"
        })[i]
        pools[key] = replaceFirstName({ "{firstName}" }, first)
    end
    return pools
end

local function spouseAPools(bFirst)
    return firstOnlyPools(bFirst)
end

local function spouseBPools(aFirst)
    return firstOnlyPools(aFirst)
end

local function normalizeEntry(entry, first, pools)
    entry = entry or {}
    entry.targetFirstName = entry.targetFirstName or first
    entry.pools = pools

    entry.userPetNames = normalizeUserPetNames(entry.userPetNames or entry.customPetNames or entry.partnerNamesCustom)
    if #entry.userPetNames > 0 then
        entry.pools.user_custom = copyList(entry.userPetNames)
        entry.partnerNames = copyList(entry.userPetNames)
        entry.defaultCategory = "user_custom"
    else
        -- Backward-compatible flat list. Used by {partner}.
        entry.partnerNames = copyList(entry.pools.casual)
        entry.defaultCategory = entry.defaultCategory or "casual"
    end
    return entry
end

function WolfBond.AddressBook.defaultAddressBookForPair(pairRecord)
    if not pairRecord then return nil end

    local aFirst = firstName(pairRecord.spouseAName)
    local bFirst = firstName(pairRecord.spouseBName)

    local aPools = spouseAPools(bFirst)
    local bPools = spouseBPools(aFirst)

    return {
        version = WolfBond.AddressBook.version,

        -- spouseA speaking to spouseB.
        spouseA = normalizeEntry({
            speakerKey = pairRecord.spouseAKey,
            targetKey = pairRecord.spouseBKey,
            targetFirstName = bFirst
        }, bFirst, aPools),

        -- spouseB speaking to spouseA.
        spouseB = normalizeEntry({
            speakerKey = pairRecord.spouseBKey,
            targetKey = pairRecord.spouseAKey,
            targetFirstName = aFirst
        }, aFirst, bPools)
    }
end

function WolfBond.AddressBook.ensureForPair(pairRecord)
    if not pairRecord then return nil end

    local aFirst = firstName(pairRecord.spouseAName)
    local bFirst = firstName(pairRecord.spouseBName)

    if type(pairRecord.addressBook) ~= "table" then
        pairRecord.addressBook = WolfBond.AddressBook.defaultAddressBookForPair(pairRecord)
    else
        pairRecord.addressBook.version = WolfBond.AddressBook.version
        pairRecord.addressBook.spouseA = normalizeEntry(pairRecord.addressBook.spouseA or {}, bFirst, spouseAPools(bFirst))
        pairRecord.addressBook.spouseA.speakerKey = pairRecord.spouseAKey
        pairRecord.addressBook.spouseA.targetKey = pairRecord.spouseBKey

        pairRecord.addressBook.spouseB = normalizeEntry(pairRecord.addressBook.spouseB or {}, aFirst, spouseBPools(aFirst))
        pairRecord.addressBook.spouseB.speakerKey = pairRecord.spouseBKey
        pairRecord.addressBook.spouseB.targetKey = pairRecord.spouseAKey
    end

    return pairRecord.addressBook
end

function WolfBond.AddressBook.getSpeakerEntry(pairRecord, speakerRole)
    local book = WolfBond.AddressBook.ensureForPair(pairRecord)
    if not book then return nil end
    if speakerRole == "spouseB" or speakerRole == "B" then return book.spouseB end
    return book.spouseA
end

function WolfBond.AddressBook.choosePartnerAddress(pairRecord, speakerRole, category)
    if WolfBond and WolfBond.PetNames and type(WolfBond.PetNames.choosePartnerAddress) == "function" then
        local ok, value = pcall(function()
            return WolfBond.PetNames.choosePartnerAddress(pairRecord, speakerRole, category)
        end)
        if ok and value and tostring(value) ~= "" then return tostring(value) end
    end
    local entry = WolfBond.AddressBook.getSpeakerEntry(pairRecord, speakerRole)
    if not entry then return "spouse" end

    local cat = tostring(category or entry.defaultCategory or "casual")
    local list = nil

    -- User-chosen pet names are intentionally global so every dialogue token can
    -- honor the player's preferred way the couple addresses each other.
    if type(entry.userPetNames) == "table" and #entry.userPetNames > 0 then
        list = entry.userPetNames
    elseif type(entry.pools) == "table" then
        list = entry.pools[cat]
    end
    if type(list) ~= "table" or #list == 0 then
        list = entry.partnerNames
    end

    return choose(copyList(list), entry.targetFirstName or "spouse")
end

local function speakerAndPartnerFirst(pairRecord, speakerRole)
    local speakerName = nil
    local partnerName = nil
    if pairRecord then
        if speakerRole == "spouseB" or speakerRole == "B" then
            speakerName = firstName(pairRecord.spouseBName)
            partnerName = firstName(pairRecord.spouseAName)
        else
            speakerName = firstName(pairRecord.spouseAName)
            partnerName = firstName(pairRecord.spouseBName)
        end
    end
    return speakerName, partnerName
end

function WolfBond.AddressBook.render(pairRecord, speakerRole, template)
    if WolfBond and WolfBond.PetNames and type(WolfBond.PetNames.render) == "function" then
        local ok, value = pcall(function() return WolfBond.PetNames.render(pairRecord, speakerRole, template) end)
        if ok and value then return tostring(value) end
    end
    local line = tostring(template or "")
    local speakerName, partnerName = speakerAndPartnerFirst(pairRecord, speakerRole)

    -- Tone-specific placeholders:
    --   {partner_combat_warning}, {partner_injury_serious}, {spouse_vow}, etc.
    line = line:gsub("%{partner_([%w_]+)%}", function(category)
        return WolfBond.AddressBook.choosePartnerAddress(pairRecord, speakerRole, category)
    end)
    line = line:gsub("%{spouse_([%w_]+)%}", function(category)
        return WolfBond.AddressBook.choosePartnerAddress(pairRecord, speakerRole, category)
    end)

    local partner = WolfBond.AddressBook.choosePartnerAddress(pairRecord, speakerRole)
    line = line:gsub("%{partner%}", partner)
    line = line:gsub("%{spouse%}", partner)
    line = line:gsub("%{partnerFirst%}", partnerName or partner)
    line = line:gsub("%{spouseFirst%}", partnerName or partner)
    line = line:gsub("%{me%}", speakerName or "")
    return line
end

function WolfBond.AddressBook.describe(pairRecord)
    local book = WolfBond.AddressBook.ensureForPair(pairRecord)
    if not book then
        print("WolfBond_AddressBook: no address book")
        return
    end

    local function join(list)
        if type(list) ~= "table" then return "nil" end
        return table.concat(list, ", ")
    end

    local function describeEntry(label, entry)
        print(label .. " default: " .. join(entry and entry.partnerNames))
        if type(entry) == "table" and type(entry.pools) == "table" then
            local order = {
                "casual", "affectionate", "playful",
                "combat_warning", "combat_urgent", "combat_relief",
                "injury_minor", "injury_serious", "injury_critical",
                "survival_need", "hygiene", "bathroom_privacy",
                "comfort_private", "bond_separation", "ring", "vow"
            }
            for i = 1, #order do
                local cat = order[i]
                if entry.pools[cat] then
                    print("  " .. cat .. ": " .. join(entry.pools[cat]))
                end
            end
        end
    end

    print("===== WolfBond Address Book =====")
    print("pairId=" .. tostring(pairRecord.pairId))
    print("version=" .. tostring(book.version))
    describeEntry("spouseA addresses spouseB", book.spouseA)
    describeEntry("spouseB addresses spouseA", book.spouseB)
    print("===== End Address Book =====")
end

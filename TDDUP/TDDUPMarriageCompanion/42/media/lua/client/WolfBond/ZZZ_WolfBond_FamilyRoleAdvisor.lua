-- WolfBond Family Role Advisor
-- WolfForge v0.9
--
-- Purpose:
--   Classify each spouse's current household/combat/care role so dialogue and
--   switch prompts can explain who should handle a need.
--
-- Safety:
--   Advisory only. No movement, no timed actions, no animations, no model mutation.

WolfBond = WolfBond or {}
WolfBond.FamilyRoleAdvisor = WolfBond.FamilyRoleAdvisor or {}

local Role = WolfBond.FamilyRoleAdvisor
Role.version = "v0.9-family-role-advisor-readonly"

WolfBond.Config = WolfBond.Config or {}
if WolfBond.Config.familyRoleAdvisorEnabled == nil then WolfBond.Config.familyRoleAdvisorEnabled = true end
if WolfBond.Config.familyRoleAdvisorDebug == nil then WolfBond.Config.familyRoleAdvisorDebug = false end
if WolfBond.Config.familyRoleAdvisorContext == nil then WolfBond.Config.familyRoleAdvisorContext = false end -- v1.7b: hidden; use WolfBond Core v1.7b menu

local function safe(label, fn, fallback)
    local ok, result = pcall(fn)
    if ok then
        if result == nil then return fallback end
        return result
    end
    if WolfBond.Config and WolfBond.Config.familyRoleAdvisorDebug == true then
        print("[WolfBondFamilyRoleAdvisor] safe failed " .. tostring(label) .. " err=" .. tostring(result))
    end
    return fallback
end

local function num(v, fallback)
    if type(v) == "number" then return v end
    if v == nil then return fallback or 0 end
    local ok, n = pcall(function()
        if type(v) == "string" then return tonumber(v) end
        return tonumber(tostring(v))
    end)
    if ok and n ~= nil then return n end
    return fallback or 0
end

local function actorName(actor, fallback)
    if actor and actor.getDescriptor then
        local d = safe("descriptor", function() return actor:getDescriptor() end, nil)
        if d then
            local f = safe("forename", function() return d:getForename() end, nil)
            local s = safe("surname", function() return d:getSurname() end, nil)
            local name = tostring(f or "") .. ((s and tostring(s) ~= "") and (" " .. tostring(s)) or "")
            if name ~= "" then return name end
        end
    end
    return fallback or "spouse"
end

local function block(snapshot, role)
    if not snapshot then return nil end
    if role == "spouseA" then return snapshot.spouseA end
    if role == "spouseB" then return snapshot.spouseB end
    return nil
end

local function actorByRole(snapshot, role)
    local b = block(snapshot, role)
    if not b or not b.key then return nil end
    if WolfBond and WolfBond.BondIdentity and WolfBond.BondIdentity.findCharacterByKey then
        return safe("findCharacterByKey", function() return WolfBond.BondIdentity.findCharacterByKey(b.key) end, nil)
    end
    return nil
end

local function inventoryItems(actor)
    local out = {}
    if not actor or not actor.getInventory then return out end
    local inv = safe("inventory", function() return actor:getInventory() end, nil)
    local items = inv and inv.getItems and safe("items", function() return inv:getItems() end, nil) or nil
    if not items or not items.size or not items.get then return out end
    local size = num(safe("size", function() return items:size() end, 0), 0)
    for i = 0, size - 1 do
        local item = safe("item", function() return items:get(i) end, nil)
        if item then out[#out + 1] = item end
    end
    return out
end

local function itemText(item)
    if not item then return "" end
    local parts = {}
    parts[#parts + 1] = safe("fullType", function() return item.getFullType and item:getFullType() or "" end, "")
    parts[#parts + 1] = safe("displayName", function() return item.getDisplayName and item:getDisplayName() or "" end, "")
    parts[#parts + 1] = safe("name", function() return item.getName and item:getName() or "" end, "")
    parts[#parts + 1] = safe("category", function() return item.getCategory and item:getCategory() or "" end, "")
    return string.lower(table.concat(parts, " "))
end

local function hasToken(actor, tokens)
    local items = inventoryItems(actor)
    for _, item in ipairs(items) do
        local text = itemText(item)
        for _, token in ipairs(tokens) do
            if text:find(token, 1, true) then return true end
        end
    end
    return false
end

local function countTokens(actor, tokens)
    local c = 0
    local items = inventoryItems(actor)
    for _, item in ipairs(items) do
        local text = itemText(item)
        for _, token in ipairs(tokens) do
            if text:find(token, 1, true) then c = c + 1; break end
        end
    end
    return c
end

local function perk(actor, name)
    if not actor or not actor.getPerkLevel or not Perks then return 0 end
    local p = Perks[name]
    if not p then return 0 end
    return num(safe("perk." .. tostring(name), function() return actor:getPerkLevel(p) end, 0), 0)
end

local function classifyOne(snapshot, role)
    local b = block(snapshot, role) or {}
    local actor = actorByRole(snapshot, role)
    local health = b.health or {}
    local needs = b.needs or {}
    local pregnancy = b.pregnancy or {}
    local baby = b.baby or {}
    local child = b.child or {}
    local danger = snapshot and snapshot.situation and snapshot.situation.danger or {}

    local roles = {}
    local reasons = {}

    local medicalNeed = num(needs.medical, 0)
    local hungerNeed = num(needs.hunger, 0)
    local thirstNeed = num(needs.thirst, 0)
    local restNeed = num(needs.rest, 0)
    local hygieneNeed = num(needs.hygiene, 0)
    local fatigue = num(health.fatigue, 0)
    local overall = num(health.overallHealth, 100)

    if medicalNeed > 0 or overall < 55 then
        roles[#roles + 1] = "patient"
        reasons[#reasons + 1] = "medical_need"
    end

    if pregnancy.pregnant == true then
        if pregnancy.laborPending == true then
            roles[#roles + 1] = "pregnant_labor"
            reasons[#reasons + 1] = "labor_pending"
        elseif pregnancy.postpartum == true then
            roles[#roles + 1] = "postpartum_resting"
            reasons[#reasons + 1] = "postpartum"
        else
            roles[#roles + 1] = "pregnant_resting"
            reasons[#reasons + 1] = "pregnant"
        end
    end

    if restNeed > 0 or fatigue >= 0.75 then
        roles[#roles + 1] = "exhausted"
        reasons[#reasons + 1] = "rest_need"
    end

    if hungerNeed > 0 or thirstNeed > 0 then
        roles[#roles + 1] = "needs_supplies"
        reasons[#reasons + 1] = "food_water_need"
    end

    if hygieneNeed > 0 then
        roles[#roles + 1] = "needs_hygiene"
        reasons[#reasons + 1] = "hygiene_need"
    end

    if num(baby.count, 0) > 0 then
        roles[#roles + 1] = "parent_on_baby_care"
        reasons[#reasons + 1] = "has_baby_item"
    end
    if num(child.count, 0) > 0 then
        roles[#roles + 1] = "parent_child_record_keeper"
        reasons[#reasons + 1] = "has_child_profile"
    end

    local medicalSupplies = hasToken(actor, {"bandage", "alcohol", "disinfect", "suture", "splint", "tweezers", "pills"})
    local foodSupplies = hasToken(actor, {"food", "canned", "bread", "meat", "fruit", "vegetable", "soup", "stew"})
    local waterSupplies = hasToken(actor, {"water", "canteen", "bottle", "mug", "cup"})
    local babySupplies = hasToken(actor, {"biberon", "baby_formula", "baby_openfoodjar", "baby_closedfoodjar", "diaper", "babywipes"})
    local weaponCount = countTokens(actor, {"pistol", "revolver", "shotgun", "rifle", "axe", "bat", "crowbar", "machete", "knife", "spear", "hammer", "wrench"})

    if medicalSupplies or perk(actor, "Doctor") > 0 then
        roles[#roles + 1] = "medic"
        reasons[#reasons + 1] = medicalSupplies and "medical_supplies" or ("doctor_" .. tostring(perk(actor, "Doctor")))
    end

    if foodSupplies or perk(actor, "Cooking") > 0 then
        roles[#roles + 1] = "cook"
        reasons[#reasons + 1] = foodSupplies and "food_supply" or ("cooking_" .. tostring(perk(actor, "Cooking")))
    end

    if waterSupplies then
        roles[#roles + 1] = "water_carrier"
        reasons[#reasons + 1] = "water_supply"
    end

    if babySupplies then
        roles[#roles + 1] = "baby_supply_carrier"
        reasons[#reasons + 1] = "baby_supplies"
    end

    if weaponCount > 0 then
        roles[#roles + 1] = "armed_protector"
        reasons[#reasons + 1] = "weapon_count_" .. tostring(weaponCount)
    elseif danger and danger.zombiesNearby == true then
        roles[#roles + 1] = "unsafe_unarmed"
        reasons[#reasons + 1] = "danger_without_weapon"
    end

    local unsafe = false
    if overall < 35 or medicalNeed >= 2 or pregnancy.laborPending == true or fatigue >= 0.9 then
        unsafe = true
        roles[#roles + 1] = "unsafe_to_act"
        reasons[#reasons + 1] = "critical_limitation"
    end

    if #roles == 0 then
        roles[#roles + 1] = "available_partner"
        reasons[#reasons + 1] = "stable"
    end

    local primary = roles[1]
    if unsafe == true then primary = "unsafe_to_act" end

    return {
        role = role,
        actor = actor,
        name = actorName(actor, b.name or role),
        primaryRole = primary,
        roles = roles,
        reasons = reasons,
        scores = {
            doctor = perk(actor, "Doctor"),
            cooking = perk(actor, "Cooking"),
            medicalSupplies = medicalSupplies,
            foodSupplies = foodSupplies,
            waterSupplies = waterSupplies,
            babySupplies = babySupplies,
            weaponCount = weaponCount
        },
        promptOnly = true,
        movementAllowed = false,
        timedActionsAllowed = false,
        animationAllowed = false,
        modelMutationAllowed = false
    }
end

function Role.Decide(snapshot)
    if WolfBond.Config and WolfBond.Config.familyRoleAdvisorEnabled ~= true then return nil, "disabled" end
    snapshot = snapshot or (WolfBond.FamilyStateHub and WolfBond.FamilyStateHub.GetSnapshot and WolfBond.FamilyStateHub.GetSnapshot()) or nil
    if not snapshot then return nil, "missing_snapshot" end

    local a = classifyOne(snapshot, "spouseA")
    local b = classifyOne(snapshot, "spouseB")

    local result = {
        version = Role.version,
        spouseA = a,
        spouseB = b,
        promptOnly = true,
        movementAllowed = false,
        timedActionsAllowed = false,
        animationAllowed = false,
        modelMutationAllowed = false
    }

    Role.lastDecision = result
    return result, "ok"
end

function Role.Print()
    local d, reason = Role.Decide()
    print("===== WolfBond Family Role Advisor " .. tostring(Role.version) .. " =====")
    if not d then
        print("No role decision: " .. tostring(reason))
    else
        for _, rec in ipairs({ d.spouseA, d.spouseB }) do
            print(tostring(rec.name)
                .. " role=" .. tostring(rec.primaryRole)
                .. " allRoles=" .. table.concat(rec.roles or {}, ",")
                .. " reasons=" .. table.concat(rec.reasons or {}, ","))
            print("  supplies medical=" .. tostring(rec.scores.medicalSupplies)
                .. " food=" .. tostring(rec.scores.foodSupplies)
                .. " water=" .. tostring(rec.scores.waterSupplies)
                .. " baby=" .. tostring(rec.scores.babySupplies)
                .. " weapons=" .. tostring(rec.scores.weaponCount)
                .. " doctor=" .. tostring(rec.scores.doctor)
                .. " cooking=" .. tostring(rec.scores.cooking))
        end
        print("safety movement=false timedActions=false animations=false modelMutation=false")
    end
    print("===== End WolfBond Family Role Advisor =====")
    return true
end

function Role.OnFillWorldObjectContextMenu(playerIndex, context, worldObjects, test)
    if test then return end
    if not (WolfBond.Config and WolfBond.Config.familyRoleAdvisorContext == true) then return end
    if not context or not context.addOption then return end
    if not (WolfBond and WolfBond.BondIdentity and WolfBond.BondIdentity.getActivePairRecord and WolfBond.BondIdentity.getActivePairRecord()) then return end
    context:addOption("Print Family Roles", nil, function() Role.Print() end)
end

if Events and Events.OnFillWorldObjectContextMenu and not Role.onContextRegistered then
    Events.OnFillWorldObjectContextMenu.Add(Role.OnFillWorldObjectContextMenu)
    Role.onContextRegistered = true
end

print("[WolfBondFamilyRoleAdvisor] loaded " .. tostring(Role.version) .. " advisory-only no pathing/no timed actions/no animations/no model mutation")
return Role

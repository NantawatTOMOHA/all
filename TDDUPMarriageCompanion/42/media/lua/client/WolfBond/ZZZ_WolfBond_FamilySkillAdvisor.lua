-- WolfBond Family Skill Advisor
-- WolfForge v0.9
--
-- Purpose:
--   Choose the safest/best spouse to control for a prompted care action.
--   This is advisory only. It does not switch, move, path, animate, or run timed actions.

WolfBond = WolfBond or {}
WolfBond.FamilySkillAdvisor = WolfBond.FamilySkillAdvisor or {}

local Advisor = WolfBond.FamilySkillAdvisor
Advisor.version = "v0.9-family-skill-advisor-role-aware-prompt-only"

WolfBond.Config = WolfBond.Config or {}
if WolfBond.Config.familySkillAdvisorEnabled == nil then WolfBond.Config.familySkillAdvisorEnabled = true end
if WolfBond.Config.familySkillAdvisorDebug == nil then WolfBond.Config.familySkillAdvisorDebug = false end
if WolfBond.Config.familySkillAdvisorContext == nil then WolfBond.Config.familySkillAdvisorContext = false end -- v1.7b: hidden; use WolfBond Core v1.7b menu

local function log(msg)
    if WolfBond.Config and WolfBond.Config.familySkillAdvisorDebug == true then
        print("[WolfBondFamilySkillAdvisor] " .. tostring(msg))
    end
end

local function safe(label, fn, fallback)
    local ok, a = pcall(fn)
    if ok then
        if a == nil then return fallback end
        return a
    end
    if WolfBond.Config and WolfBond.Config.familySkillAdvisorDebug == true then
        print("[WolfBondFamilySkillAdvisor] safe failed " .. tostring(label) .. " err=" .. tostring(a))
    end
    return fallback
end

local function n(value, fallback)
    if type(value) == "number" then return value end
    if type(value) == "string" then
        local ok, result = pcall(function() return tonumber(value) end)
        if ok and result ~= nil then return result end
    end
    return fallback or 0
end

local function actorName(actor)
    if actor and actor.getDescriptor then
        local d = safe("descriptor", function() return actor:getDescriptor() end, nil)
        if d and d.getForename and d.getSurname then
            local f = safe("forename", function() return d:getForename() end, nil)
            local s = safe("surname", function() return d:getSurname() end, nil)
            local name = tostring(f or "") .. ((s and s ~= "") and (" " .. tostring(s)) or "")
            if name ~= "" then return name end
        end
    end
    if actor and actor.getUsername then
        local u = safe("username", function() return actor:getUsername() end, nil)
        if u and tostring(u) ~= "" then return tostring(u) end
    end
    return "spouse"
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
    if not inv or not inv.getItems then return out end
    local items = safe("items", function() return inv:getItems() end, nil)
    if not items or not items.size or not items.get then return out end
    local size = n(safe("size", function() return items:size() end, 0), 0)
    for i = 0, size - 1 do
        local item = safe("item", function() return items:get(i) end, nil)
        if item then out[#out + 1] = item end
    end
    return out
end

local function itemType(item)
    if not item or not item.getFullType then return "" end
    return tostring(safe("fullType", function() return item:getFullType() end, "") or "")
end

local function hasItemLike(actor, tokens)
    if not actor then return false end
    local items = inventoryItems(actor)
    for i = 1, #items do
        local ft = string.lower(itemType(items[i]))
        for j = 1, #tokens do
            if string.find(ft, tokens[j], 1, true) then return true end
        end
    end
    return false
end

local function perkLevel(actor, perkName)
    if not actor or not actor.getPerkLevel or not Perks then return 0 end
    local p = Perks[perkName]
    if not p then return 0 end
    return n(safe("perk:" .. tostring(perkName), function() return actor:getPerkLevel(p) end, 0), 0)
end

local function roleScore(snapshot, concern, role)
    local actor = actorByRole(snapshot, role)
    local b = block(snapshot, role) or {}
    local action = tostring(concern and concern.suggestedAction or "")
    local primary = tostring(concern and concern.primary or "")
    local score = 0
    local reasons = {}

    if actor then
        score = score + 1
        reasons[#reasons + 1] = "available"
    end

    if role == (concern and concern.targetRole) then
        score = score + 0.75
        reasons[#reasons + 1] = "target"
    end

    local health = b.health or {}
    local needs = b.needs or {}
    if n(health.overallHealth, 100) < 45 or n(needs.medical, 0) > 0 then
        score = score - 1.5
        reasons[#reasons + 1] = "medically_limited"
    end
    if n(health.fatigue, 0) >= 0.75 or n(needs.rest, 0) > 0 then
        score = score - 0.75
        reasons[#reasons + 1] = "fatigued"
    end
    if b.pregnancy and (b.pregnancy.laborPending == true or b.pregnancy.postpartum == true) then
        score = score - 0.75
        reasons[#reasons + 1] = "pregnancy_limited"
    end

    if action == "first_aid" or action == "medical_check" or primary == "medical" then
        local med = perkLevel(actor, "Doctor")
        score = score + (med * 0.22)
        if med > 0 then reasons[#reasons + 1] = "doctor_" .. tostring(med) end
        if hasItemLike(actor, {"bandage", "suture", "needle", "alcohol", "disinfect", "tweezers", "splint", "pills"}) then
            score = score + 1.25
            reasons[#reasons + 1] = "medical_supplies"
        end
    elseif action == "eat_or_cook" or primary == "hunger" then
        local cook = perkLevel(actor, "Cooking")
        score = score + (cook * 0.15)
        if cook > 0 then reasons[#reasons + 1] = "cooking_" .. tostring(cook) end
        if hasItemLike(actor, {"food", "meat", "soup", "stew", "bread", "canned", "can", "vegetable", "fruit"}) then
            score = score + 1.0
            reasons[#reasons + 1] = "food_supply"
        end
    elseif action == "drink" or primary == "thirst" then
        if hasItemLike(actor, {"water", "bottle", "canteen", "mug", "cup"}) then
            score = score + 1.0
            reasons[#reasons + 1] = "water_supply"
        end
    elseif primary == "baby" or primary == "child" then
        if b.baby and n(b.baby.count, 0) > 0 then
            score = score + 0.8
            reasons[#reasons + 1] = "has_baby_item"
        end
        if b.child and n(b.child.count, 0) > 0 then
            score = score + 0.5
            reasons[#reasons + 1] = "has_child_record"
        end
    end

    return {
        role = role,
        actor = actor,
        name = actor and actorName(actor) or (b.name or role),
        score = score,
        reasons = reasons
    }
end

function Advisor.Decide(snapshot, concern)
    if WolfBond.Config and WolfBond.Config.familySkillAdvisorEnabled ~= true then return nil, "disabled" end
    if not snapshot or not concern then return nil, "missing_data" end

    local a = roleScore(snapshot, concern, "spouseA")
    local b = roleScore(snapshot, concern, "spouseB")
    local best = a
    local other = b
    if b.score > a.score then best = b; other = a end

    local margin = best.score - other.score
    local reason = "target_or_available"
    if margin >= 1.0 then reason = "best_suited"
    elseif best.role == concern.targetRole then reason = "target_needs_action" end

    local roleHint = nil
    if WolfBond and WolfBond.FamilyRoleAdvisor and WolfBond.FamilyRoleAdvisor.Decide then
        local roles = WolfBond.FamilyRoleAdvisor.Decide(snapshot)
        if roles and roles[best.role] then roleHint = roles[best.role].primaryRole end
    end

    local decision = {
        version = Advisor.version,
        role = best.role,
        actor = best.actor,
        name = best.name,
        score = best.score,
        otherRole = other.role,
        otherScore = other.score,
        margin = margin,
        reason = reason,
        reasons = best.reasons,
        roleHint = roleHint,
        action = concern.suggestedAction,
        primary = concern.primary,
        promptOnly = true,
        movementAllowed = false,
        timedActionsAllowed = false,
        animationAllowed = false,
        modelMutationAllowed = false
    }

    log("primary=" .. tostring(concern.primary) .. " action=" .. tostring(concern.suggestedAction)
        .. " role=" .. tostring(decision.role) .. " score=" .. tostring(decision.score)
        .. " reason=" .. tostring(decision.reason))

    return decision, "decided"
end

function Advisor.PrintDecision()
    local snapshot = WolfBond and WolfBond.FamilyStateHub and WolfBond.FamilyStateHub.GetSnapshot and WolfBond.FamilyStateHub.GetSnapshot() or nil
    local concern = WolfBond and WolfBond.FamilyCarePriorityBridge and WolfBond.FamilyCarePriorityBridge.Decide and WolfBond.FamilyCarePriorityBridge.Decide(snapshot) or nil
    local d, reason = Advisor.Decide(snapshot, concern)
    print("===== WolfBond Family Skill Advisor " .. tostring(Advisor.version) .. " =====")
    if not d then
        print("No decision: " .. tostring(reason))
    else
        print("primary=" .. tostring(d.primary) .. " action=" .. tostring(d.action)
            .. " best=" .. tostring(d.name) .. " role=" .. tostring(d.role)
            .. " score=" .. tostring(d.score) .. " otherRole=" .. tostring(d.otherRole)
            .. " otherScore=" .. tostring(d.otherScore) .. " reason=" .. tostring(d.reason)
            .. " roleHint=" .. tostring(d.roleHint or "none"))
        print("reasons=" .. table.concat(d.reasons or {}, ","))
        print("safety movement=false timedActions=false animations=false modelMutation=false")
    end
    print("===== End WolfBond Family Skill Advisor =====")
    return true
end

function Advisor.OnFillWorldObjectContextMenu(playerIndex, context, worldObjects, test)
    if test then return end
    if not (WolfBond.Config and WolfBond.Config.familySkillAdvisorContext == true) then return end
    if not context or not context.addOption then return end
    if not (WolfBond and WolfBond.BondIdentity and WolfBond.BondIdentity.getActivePairRecord and WolfBond.BondIdentity.getActivePairRecord()) then return end
    context:addOption("Print Skill Advisor", nil, function() Advisor.PrintDecision() end)
end

if Events and Events.OnFillWorldObjectContextMenu and not Advisor.onContextRegistered then
    Events.OnFillWorldObjectContextMenu.Add(Advisor.OnFillWorldObjectContextMenu)
    Advisor.onContextRegistered = true
end

print("[WolfBondFamilySkillAdvisor] loaded " .. tostring(Advisor.version) .. " prompt-only no pathing/no timed actions/no animations/no model mutation")
return Advisor

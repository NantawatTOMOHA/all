-- Treating NPCs: the timed action and helpers behind Medical Check (MedicalWindow.lua). You walk
-- over and do it (faster with First Aid); the server checks and uses up the items
-- (Injuries/Server.lua, "npcTreat"). Not for NPCs hostile to you, unless they've surrendered
-- to you. Sandbox Injuries_Treatment.

require "TimedActions/ISBaseTimedAction"
require "TimedActions/ISTimedActionQueue"
require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Menu"
require "ProjectALifeJimmy/Features/Injuries/Injuries"
local J = ProjectALifeJimmy
local Inj = J.Injuries

local T = { radius = 2, reach = 2.2 }
Inj.treat = T

-- ---------------------------------------------------------------- timed action
ISTreatNpcAction = ISBaseTimedAction:derive("ISTreatNpcAction")

function ISTreatNpcAction:isValid()
    local _, dead = J.call(self.shell, "isDead")
    if dead == true then return false end
    local _, x = J.call(self.shell, "getX")
    local _, y = J.call(self.shell, "getY")
    local px, py = self.character:getX(), self.character:getY()
    return tonumber(x) ~= nil and (x - px) ^ 2 + (y - py) ^ 2 <= T.reach * T.reach
end

function ISTreatNpcAction:update()
    pcall(function() self.character:faceThisObject(self.shell) end)
end

function ISTreatNpcAction:start()
    self:setActionAnim("Loot")
    self.character:SetVariable("LootPosition", "Mid")
    pcall(function() self.character:reportEvent("EventLootItem") end)
    pcall(function() self.sound = self.character:playSound("FirstAidApplyBandage") end)
end

function ISTreatNpcAction:stopSound()
    if self.sound then pcall(function() self.character:stopOrTriggerSound(self.sound) end) end
end

function ISTreatNpcAction:stop()
    self:stopSound()
    ISBaseTimedAction.stop(self)
end

function ISTreatNpcAction:perform()
    self:stopSound()
    if self.route ~= nil then T.perform14(self)
    else J.Menu.run(self.character, "npcTreat", { uid = self.uid, injuryId = self.injuryId, treatment = self.treatment }) end
    ISBaseTimedAction.perform(self)
end

-- A-Life 1.4 (Wounds14.lua): Bandage and Splint are A-Life's own treatment (its npcWounds command and kits; its reply comes
-- back to the Medical Check, W.claim), Disinfect, Stitch and Remove Bullet ours ("npcTreat14", keyed by A-Life's wound).
function T.perform14(action)
    local W = J.Wounds14
    if W == nil then return end
    if action.route == "alife" then
        local args = { uid = action.uid }
        if action.treatment == "splint" then args.splint = true
        else
            local kit = W.kitIn(action.character:getInventory(), action.treatment)
            args.treat, args.kit = true, kit and kit[1] or nil
        end
        local medical = Inj.medical
        if medical ~= nil then medical.treater, medical.treating = action.character, action.treatment end
        W.ask(action.character, args)
    else
        J.Menu.run(action.character, "npcTreat14", { uid = action.uid, key = action.injuryId, treatment = action.treatment })
    end
end

function ISTreatNpcAction:new(character, shell, uid, injuryId, treatment, route)
    local o = ISBaseTimedAction.new(self, character)
    o.shell, o.uid, o.injuryId, o.treatment, o.route = shell, uid, injuryId, treatment, route
    local t = Inj.treatments[treatment]
    local okPerk, level = pcall(function() return character:getPerkLevel(Perks.Doctor) end)
    o.maxTime = math.max(30, (t and t.ticks or 120) - (okPerk and tonumber(level) or 0) * 6)
    o.stopOnWalk, o.stopOnRun = true, true
    return o
end

-- ---------------------------------------------------------------- menu
-- Hurt NPCs near a square: { uid, name, shell, record }.
function T.patientsNear(player, square)
    local found, seen = {}, {}
    local okX, x = J.call(square, "getX")
    local okY, y = J.call(square, "getY")
    local _, z = J.call(square, "getZ")
    local okCell, cell = pcall(getCell)
    local actors = ProjectALife and ProjectALife.ActorRegistry
    if not (okX and okY and okCell) or actors == nil then return found end
    for dx = -T.radius, T.radius do
        for dy = -T.radius, T.radius do
            local _, sq = J.call(cell, "getGridSquare", x + dx, y + dy, z or 0)
            local _, moving = J.call(sq, "getMovingObjects")
            local _, size = J.call(moving, "size")
            for i = 0, (tonumber(size) or 0) - 1 do
                local shell = moving:get(i)
                local _, data = J.call(shell, "getModData")
                local uid = type(data) == "table" and data.ProjectALifeUID or nil
                if type(uid) == "string" and not seen[uid] then
                    seen[uid] = true
                    local record = actors.read(uid)
                    if record and Inj.body(record.memory) and #Inj.body(record.memory).injuries > 0 then
                        found[#found + 1] = { uid = uid, name = J.shownName(record, player, J.t("IGUI_ALJ_Common_Someone")), shell = shell, record = record }
                    end
                end
            end
        end
    end
    return found
end

-- Would they let this player treat them?
function T.allowed(record, player)
    local memory = type(record.memory) == "table" and record.memory or {}
    local surrender = Inj.field(memory, "jimmySurrender")
    if type(surrender) == "table" and surrender.by == J.playerKey(player) then return true end
    local relations = ProjectALife and ProjectALife.Relations
    if relations == nil or type(relations.playerStance) ~= "function" then return true end
    local ok, stance = pcall(relations.playerStance, record, player)
    return not (ok and stance == "hostile")
end

-- Menu rows for one patient: { text, treatment, injuryId, missing }.
function T.rows(record, inventory, hours)
    local rows = {}
    local body = Inj.body(record.memory)
    for _, injury in ipairs(body and body.injuries or {}) do
        for _, id in ipairs(Inj.treatmentOrder) do
            local t = Inj.treatments[id]
            if t.needs(injury) then
                local kit = Inj.kitIn(inventory, id)
                rows[#rows + 1] = { text = string.format("%s: %s", t.label, Inj.describe(injury, hours)), treatment = id,
                    injuryId = injury.id, missing = kit == nil and t.missing or nil }
            end
        end
    end
    return rows
end

function T.start(player, patient, row)
    local _, square = J.call(patient.shell, "getSquare")
    if square ~= nil and luautils and type(luautils.walkAdj) == "function" then luautils.walkAdj(player, square, true) end
    ISTimedActionQueue.add(ISTreatNpcAction:new(player, patient.shell, patient.uid, row.injuryId, row.treatment, row.route))
end

return T

require "WolfBondRelationship/WBR_Config"
require "WolfBondRelationship/WBR_State"

local WBR = WolfBondRelationship
local State = WBR.State
local Scorer = require "WolfBondRelationship/WBR_Scorer"
local Taxonomy = require "WolfBondRelationship/WBR_AnimationTaxonomy"
local OutcomeResolver = require "WolfBondRelationship/WBR_OutcomeResolver"

WBR.ActionBridge = WBR.ActionBridge or {}
local Bridge = WBR.ActionBridge

local function safe(fn)
    local ok, result = pcall(fn)
    if ok then return result end
    return nil
end

local function collectActors(action)
    local actors, seen = {}, {}
    if not action then return actors end
    if action.character then
        table.insert(actors, action.character)
        seen[tostring(action.character)] = true
    end
    if action.otherActions then
        for _, other in ipairs(action.otherActions) do
            if other and other.character and not seen[tostring(other.character)] then
                table.insert(actors, other.character)
                seen[tostring(other.character)] = true
            end
        end
    end
    return actors
end

local function assignSceneId(action)
    if not action then return nil end
    action.options = action.options or {}
    if not action.options.WBR_sceneId then
        local id = action.animationData and action.animationData.id or action.animation
        action.options.WBR_sceneId = tostring(WBR.WorldAgeHours()) .. ":" .. tostring(id)
    end
    action.WBR_sceneId = action.options.WBR_sceneId
    return action.WBR_sceneId
end

local function processPairActors(actors, fn)
    if #actors < 2 then return end
    for i = 1, #actors do
        for j = 1, #actors do
            if i ~= j then fn(actors[i], actors[j]) end
        end
    end
end

function Bridge.OnSceneStart(action)
    assignSceneId(action)
    local actors = collectActors(action)
    processPairActors(actors, function(a, b)
        State.MarkSeen(a, b)
        State.UpdateLonging(a, b, true)
        Scorer.ScoreCharacter(a, b)
    end)
end

function Bridge.OnScenePerform(action)
    assignSceneId(action)
    action.options = action.options or {}
    if action.options.WBR_relationshipPerformed then return end
    action.options.WBR_relationshipPerformed = true

    local actors = collectActors(action)
    local taxonomy = Taxonomy.Get(action.animationData)
    local rough = taxonomy.rough == true or taxonomy.category == "RoughInternal" or taxonomy.category == "RearRoute"

    OutcomeResolver.ResolveCompletedScene(action)

    processPairActors(actors, function(a, b)
        State.MarkIntimacyCompleted(a, b, rough)
        Scorer.ScoreCharacter(a, b)
    end)
end

function Bridge.OnSceneStop(action)
    assignSceneId(action)
    action.options = action.options or {}
    if action.options.WBR_relationshipPerformed or action.options.WBR_relationshipStopped then return end
    action.options.WBR_relationshipStopped = true

    local actors = collectActors(action)
    processPairActors(actors, function(a, b)
        State.MarkIntimacyInterrupted(a, b)
        Scorer.ScoreCharacter(a, b)
    end)
end

function Bridge.Install()
    if Bridge.installed then return true end
    local ok, Handler = pcall(require, "WolfBondIntimacy/WBI_AnimationHandler")
    if not ok or not Handler or not Handler.ActionEvents then
        print("[WolfBondRelationship] WBI animation handler not available; relationship action hooks skipped.")
        return false
    end

    table.insert(Handler.ActionEvents.Start, Bridge.OnSceneStart)
    table.insert(Handler.ActionEvents.Perform, Bridge.OnScenePerform)
    table.insert(Handler.ActionEvents.Stop, Bridge.OnSceneStop)

    Bridge.installed = true
    return true
end

return Bridge

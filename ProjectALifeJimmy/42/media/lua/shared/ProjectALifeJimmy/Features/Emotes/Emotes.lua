-- Emotes: vanilla emotes mean something to A-Life's people.
-- A-Life only forwards four emotes and only acts on surrender. Here every emote
-- from the radial menu is treated as the matching phrase said to the nearest
-- person you're facing (A-Life's Talk.listeners / Talk.addressee, 12 tiles), so
-- A-Life answers in its own voice and our talk hooks apply (follow/wait/go away
-- via Friendlies, standing, ...). Surrender is left to A-Life (robbery / stand down).
-- Client: wraps ISEmoteRadialMenu.emote and sends it on. Server: Talk.respond.

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local E = { radius = 12, cooldownMs = 1500, last = {}, metrics = { emotes = 0, answered = 0 } }
J.Emotes = E

E.intents = {
    wavehi = "GREETING", wavehi02 = "GREETING", salute = "GREETING",
    wavebye = "FAREWELL",
    followme = "FOLLOW_ME", comehere = "FOLLOW_ME", comehere02 = "FOLLOW_ME", followbehind = "FOLLOW_ME", comefront = "FOLLOW_ME",
    stop = "WAIT_HERE", stop02 = "WAIT_HERE", freeze = "WAIT_HERE",
    moveout = "GO_AWAY",
    thankyou = "THANKS", thumbsup = "OK_ACK", signalok = "OK_ACK", clap = "COMPLIMENT",
    insult = "INSULT", thumbsdown = "INSULT",
    yes = "YES", no = "NO", shrug = "MAYBE", undecided = "MAYBE",
    ceasefire = "CALM_DOWN",
}

local function enabled() return J.enabled("emotes") end

-- Server (or single player): answer an emote. Returns the intent used, or nil.
function E.handle(player, emote)
    local intent = E.intents[tostring(emote)]
    local talk = ProjectALife and ProjectALife.Talk
    if intent == nil or talk == nil or type(talk.listeners) ~= "function" or type(talk.respond) ~= "function" then return nil end
    local key, now = J.playerKey(player), J.nowMs()
    if key == nil or now < (E.last[key] or 0) then return nil end
    E.last[key] = now + E.cooldownMs
    E.metrics.emotes = E.metrics.emotes + 1
    local listeners = talk.listeners(player, E.radius)
    local listener = type(talk.addressee) == "function" and talk.addressee(listeners) or listeners[1]
    if listener == nil then return nil end
    local ok, err = pcall(talk.respond, player, listener, "", now, intent)
    if not ok then J.log("emote answer failed: " .. tostring(err)) return nil end
    E.metrics.answered = E.metrics.answered + 1
    return intent
end

J.command("emote", function(player, args)
    if enabled() and type(args) == "table" then E.handle(player, args.emote) end
end)

-- Client: pass emotes on (in single player, handle them here).
function E.onEmote(emote)
    if not enabled() or E.intents[tostring(emote)] == nil then return end
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    if player == nil then return end
    if J.isMultiplayerClient() then
        if type(sendClientCommand) == "function" then sendClientCommand(player, J.MODULE, "emote", { emote = emote }) end
    else
        E.handle(player, emote)
    end
end

function E.wrapRadial()
    if ISEmoteRadialMenu == nil or ISEmoteRadialMenu.jimmyEmotesWrapped == true or type(ISEmoteRadialMenu.emote) ~= "function" then
        return false
    end
    local original = ISEmoteRadialMenu.emote
    ISEmoteRadialMenu.emote = function(self, emote, ...)
        local ok, err = pcall(E.onEmote, emote)
        if not ok then J.log("emote hook failed: " .. tostring(err)) end
        return original(self, emote, ...)
    end
    ISEmoteRadialMenu.jimmyEmotesWrapped = true
    return true
end

J.feature{
    id = "emotes", option = "Emotes_Enabled", default = true,
    diag = function(delta, side)
        if side ~= "world" then return nil end
        return { emotes_answered = delta("emotes_answered", E.metrics.answered) }
    end,
}

if Events ~= nil and Events.OnGameStart then
    Events.OnGameStart.Add(function() pcall(E.wrapRadial) end)
end

return E

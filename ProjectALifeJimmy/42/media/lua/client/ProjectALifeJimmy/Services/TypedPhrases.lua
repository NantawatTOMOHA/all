-- Typed phrases in the player's language. A-Life reads what you type to people in English only (TalkIntents.normalize
-- keeps a-z and 0-9, so a Russian line comes out empty). The phrases our features and A-Life answer (a gift, a trade,
-- follow / wait / go away, yes) each have a key, IGUI_ALJ_Talk_Say_<phrase>, whose translation lists what to accept in
-- that language, split by "|". A typed line that is exactly one of them (case, punctuation and a "please" word at
-- either end aside) goes to A-Life as the English phrase; anything else goes as typed. Only what TalkInput hands A-Life
-- changes (deliver "talkSay": the talk box and the chat both go through it); the line the player says is as typed.

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local P = { phrases = { "take this", "here you go", "this is for you", "lets trade", "want to trade", "follow me", "wait here",
    "go away", "yes" }, maxLength = 200, map = nil, please = nil, metrics = { swapped = 0 } }
J.TypedPhrases = P

function P.keyOf(phrase) return "IGUI_ALJ_Talk_Say_" .. string.gsub(phrase, " ", "_") end

-- Lower case, punctuation as spaces, one space between words.
function P.normalize(text)
    local s = string.lower(tostring(text or ""))
    s = string.gsub(s, "%p", " ")
    s = string.gsub(s, "%s+", " ")
    s = string.gsub(s, "^ ", "")
    return (string.gsub(s, " $", ""))
end

-- This language's lines -> the English phrase (built once a session, when first typed; the English itself is left out:
-- it already reaches A-Life as it is).
function P.table()
    if P.map ~= nil then return P.map end
    local map = {}
    for _, phrase in ipairs(P.phrases) do
        for alt in string.gmatch(J.t(P.keyOf(phrase)), "[^|]+") do
            local n = P.normalize(alt)
            if n ~= "" and n ~= phrase and map[n] == nil then map[n] = phrase end
        end
    end
    P.map, P.please = map, P.normalize(J.t("IGUI_ALJ_Talk_Please"))
    return map
end

-- The English phrase a typed line stands for, or nil.
function P.canonical(text)
    if type(text) ~= "string" or text == "" or #text > P.maxLength then return nil end
    local map = P.table()
    local n = P.normalize(text)
    if map[n] ~= nil then return map[n] end
    local please = P.please or ""
    if please == "" or #n <= #please + 1 then return nil end
    if string.sub(n, 1, #please + 1) == please .. " " then n = string.sub(n, #please + 2)
    elseif string.sub(n, -(#please + 1)) == " " .. please then n = string.sub(n, 1, #n - #please - 1)
    else return nil end
    return map[n]
end

function P.deliverWrap(original)
    return function(kind, args, ...)
        if kind == "talkSay" and type(args) == "table" then
            local phrase = P.canonical(args.text)
            if phrase ~= nil then
                local copy = {}
                for k, v in pairs(args) do copy[k] = v end
                copy.text = phrase
                P.metrics.swapped = P.metrics.swapped + 1
                return original(kind, copy, ...)
            end
        end
        return original(kind, args, ...)
    end
end

J.addInstaller("typed_phrases", function()
    J.wrap("typed_phrases", "ProjectALife.TalkInput", "deliver", P.deliverWrap)
end)

return P

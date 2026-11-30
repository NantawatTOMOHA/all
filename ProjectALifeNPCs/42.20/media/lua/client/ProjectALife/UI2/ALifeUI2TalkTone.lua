ProjectALife = ProjectALife or {}

local Tone = {
    kinds = { normal = true, important = true, risky = true, nosy = true },
    risky = {
        THREATEN = true, INSULT = true, DEMAND_ITEMS = true, ORDER_SURRENDER = true, FRISK_WEAPONS = true, FRISK_ITEMS = true,
        DOOR_BLUFF = true, DOOR_LEAVE_RUDE = true, ENC_DEMAND_DROP = true, ENC_DEMAND_TOLL = true, ENC_DEMAND_LEAVE = true,
        ENC_ANS_REFUSE = true, ENC_ANS_FLANKER = true, ROBBERY_TAKE = true, ROBBERY_EXECUTE = true,
        insult = true, ATTACK = true, STEAL = true,
    },
    important = {
        JOIN_REQUEST = true, PARTY_JOIN = true, PARTY_LEAVE = true, PARTY_TASK_ASK = true, PARTY_TASK_REMIND = true, PARTY_TASK_DONE = true,
        WALK_WITH_ME = true, DOOR_JOB = true, ENC_ANS_JOIN = true,
    },
}
ProjectALife.UI2TalkTone = Tone

function Tone.of(choice, mark, stance)
    if type(choice) ~= "table" then return "normal" end
    if Tone.kinds[choice.tone] == true then return choice.tone end
    if Tone.risky[choice.id] == true then return "risky" end
    if Tone.important[choice.id] == true then return "important" end
    local ui2 = choice.ui2
    if type(ui2) == "table" then
        if ui2.hold == true or ui2.bluff == true then return "risky" end
        for _ in pairs(ui2) do return "important" end
    end
    if choice.locked == true then return "normal" end
    if type(mark) == "table" and mark.risky == true and (stance == "careful" or stance == "hostile") then return "nosy" end
    return "normal"
end

function Tone.confirms(tone)
    return tone == "risky"
end

return Tone

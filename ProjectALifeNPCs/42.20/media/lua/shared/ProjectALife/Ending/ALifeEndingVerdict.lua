require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

if ProjectALife.EndingVerdict ~= nil then return ProjectALife.EndingVerdict end

local Verdict = {}
ProjectALife.EndingVerdict = Verdict

Verdict.numbers = {
    murderMin = 6,
    monsterRep = -350,
    monsterHumans = 40,
    monsterHumansRepBelow = 60,
    leaderRep = 350,
    leaderHeroRep = 550,
    leaderDeeds = 6,
    leaderMurdersMax = 2,
    soldierZombies = 250,
    ghostHumansMax = 3,
    ghostDeedsMax = 3,
    untrackedMurderShare = 0.5,
    nudgeRepMax = 50,
    nudgeMurdersMax = 1,
    cardInMs = 1600,
    lineMs = 2700,
    cardHoldMs = 2400,
    titleDelayMs = 700,
    posterShare = 0.46,
    posterHeightShare = 0.84,
}

Verdict.order = { "monster", "leader", "soldier", "ghost" }
Verdict.fallback = "ghost"

Verdict.nudge = {
    regret = { unsaved = { rep = 30 }, nothing = { murders = 1 } },
    miss = { buried = { rep = 20 }, nothing = { murders = 1 } },
    worth = { every = { rep = 20 }, stayed = { rep = 10 }, no = { rep = -20 } },
}

Verdict.echo = {
    every = "Was it worth it, you said every second",
    ask = "Was it worth it, you said ask me when we land",
    stayed = "Was it worth it, you said ask the ones who stayed",
    no = "Was it worth it, you said no",
}

Verdict.imageDir = "media/ui/ProjectALife/Ending/ending_"

Verdict.endings = {
    monster = {
        index = 1,
        title = "THEY KNEW WHAT YOU WERE",
        tone = { "optRisky" },
        lines = {
            "The army took you to their base",
            "No trial, they had already read your file",
            "{zombies} zombies, {humans} people, {rep}",
            "You were executed right after",
            "They knew you were a monster",
        },
    },
    leader = {
        index = 2,
        title = "YOU LED THEM HOME",
        tone = { "optImportant" },
        lines = {
            "The heli set you down in a quiet valley",
            "Survivors came, then more, then a wall",
            "{zombies} zombies, {humans} people, {rep}",
            "People trusted you, so they stayed",
            "A new place, a safe place, and it was yours",
        },
    },
    ghost = {
        index = 3,
        title = "NOBODY KNOWS YOUR NAME",
        tone = { "optSelect" },
        lines = {
            "You walked off the landing strip alone",
            "No file, no flag, nobody waiting for you",
            "{zombies} zombies, {humans} people, {rep}",
            "A radio keeps asking who is out there",
            "You never answer",
        },
    },
    soldier = {
        index = 4,
        title = "THE ARMY WANTED YOU",
        tone = { "optImportant", "optRisky" },
        lines = {
            "The army saw your kill count and signed you on",
            "A uniform, a rifle, a number instead of a name",
            "{zombies} zombies, {humans} people, {rep}",
            "The dead keep coming",
            "So do you",
        },
    },
}

Verdict.samples = {
    monster = { zombies = 120, humans = 9, civilian = 9, deeds = 1, repScore = -420 },
    leader = { zombies = 310, humans = 0, helpPoints = 60, helpRecipients = 8, helpDays = 4, deeds = 14, repScore = 480, allies = 3, coverageComplete = true },
    ghost = { zombies = 60, humans = 0, deeds = 0, repScore = 0, coverageComplete = true },
    soldier = { zombies = 900, humans = 20, hostile = 20, deeds = 3, repScore = 120 },
}

function Verdict.on(name)
    local experiments = ProjectALife.Experiments
    if experiments == nil or experiments.enabled("ending_master") ~= true or experiments.enabled("ending4_master") ~= true then return false end
    if name == nil or name == "ending4_master" then return true end
    return experiments.enabled(name) == true
end

function Verdict.ending(id)
    return Verdict.endings[id]
end

function Verdict.byIndex(index)
    for _, id in ipairs(Verdict.order) do
        if Verdict.endings[id].index == index then return id end
    end
    return nil
end

function Verdict.count(value)
    local number = tonumber(value)
    if number == nil or number ~= number or number == math.huge or number == -math.huge then return 0 end
    if number < 0 then return 0 end
    return math.floor(number)
end

function Verdict.facts(raw, numbers)
    raw = type(raw) == "table" and raw or {}
    numbers = numbers or Verdict.numbers
    local facts = {
        days = Verdict.count(raw.days),
        zombies = Verdict.count(raw.zombies),
        humans = Verdict.count(raw.humans),
        repScore = 0,
        talk = type(raw.talk) == "table" and raw.talk or {},
        tracked = raw.coverageComplete == true,
        coverageComplete = raw.coverageComplete == true,
    }
    local score = tonumber(raw.repScore)
    if score ~= nil and score == score and score ~= math.huge and score ~= -math.huge then facts.repScore = math.floor(score) end
    for _, key in ipairs({ "civilian", "surrendered", "allied", "unknown", "hostile", "helpPoints", "helpRecipients", "helpDays", "deeds", "allies" }) do
        facts[key] = Verdict.count(raw[key])
    end
    facts.murders = facts.civilian + facts.surrendered + facts.allied
    facts.militaryKnowledge = raw.militaryKnowledge == true
    if raw.animals ~= nil then facts.animals = Verdict.count(raw.animals) end
    return facts
end

function Verdict.nudged(facts, numbers, enabled)
    return 0, 0
end

function Verdict.unit(value)
    return math.max(0, math.min(1, value))
end

function Verdict.scores(f)
    return { community = 50 * Verdict.unit(f.helpPoints / 60) + 30 * Verdict.unit(f.repScore / 500) + 20 * Verdict.unit(f.allies / 3),
        combat = 60 * math.sqrt(Verdict.unit(f.zombies / 1000)) + 40 * Verdict.unit(f.hostile / 25),
        crime = 3 * f.civilian + 6 * f.surrendered + 5 * f.allied }
end

function Verdict.monster(f, n)
    return f.murders >= 3 and Verdict.scores(f).crime >= 18, "repeated confirmed killings"
end

function Verdict.leader(f, n)
    return f.coverageComplete and f.murders == 0 and f.unknown == 0 and f.repScore >= 150 and f.helpPoints >= 20
        and f.helpRecipients >= 4 and f.helpDays >= 2 and Verdict.scores(f).community >= 50, "sustained practical help and trust"
end

function Verdict.soldier(f, n)
    return Verdict.scores(f).combat >= 40 and (f.zombies >= 250 or f.hostile >= 10), "attributed combat service"
end

function Verdict.ghost(f, n)
    return f.coverageComplete and f.murders == 0 and f.unknown == 0 and f.humans <= 3 and f.deeds <= 3 and f.allies == 0, "low profile record"
end

function Verdict.choose(raw, numbers, nudgeOn)
    numbers = numbers or Verdict.numbers
    local facts = Verdict.facts(raw, numbers)
    local scores = Verdict.scores(facts)
    local result = { rulesVersion = 2, facts = facts, scores = scores, nudgeRep = 0, nudgeMurders = 0, rep = facts.repScore, murders = facts.murders, variant = "default" }
    if Verdict.monster(facts, numbers) then
        result.id, result.why = "monster", "repeated confirmed killings"
        result.variant = facts.militaryKnowledge and "execution" or "detention"
    else
        local leader, soldier = Verdict.leader(facts, numbers), Verdict.soldier(facts, numbers)
        if leader and (not soldier or scores.community + 10 >= scores.combat) then
            result.id, result.why = "leader", "sustained practical help and trust"
        elseif soldier then
            result.id, result.why = "soldier", "attributed combat service"
        else
            result.id, result.why = Verdict.fallback, "mixed or incomplete record"
            result.variant, result.fallback = "mixed", true
            if Verdict.ghost(facts, numbers) then result.variant, result.why, result.fallback = "low_profile", "low profile record", false end
        end
    end
    result.index = Verdict.endings[result.id].index
    return result
end

function Verdict.reason(result)
    if type(result) ~= "table" then return "none" end
    local text = tostring(result.id) .. ": " .. tostring(result.why)
    if (result.nudgeRep or 0) ~= 0 or (result.nudgeMurders or 0) ~= 0 then
        text = text .. " (talk nudge rep " .. tostring(result.nudgeRep or 0) .. " murders " .. tostring(result.nudgeMurders or 0) .. ")"
    end
    return text
end

function Verdict.echoOf(talk)
    local picked = type(talk) == "table" and talk.worth or nil
    if picked ~= nil and Verdict.echo[picked] ~= nil then return picked end
    return nil
end

return Verdict

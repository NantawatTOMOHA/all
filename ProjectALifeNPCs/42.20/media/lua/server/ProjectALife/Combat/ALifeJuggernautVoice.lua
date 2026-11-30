require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Combat/ALifeJuggernaut"
require "ProjectALife/Combat/ALifeCombatVoice"
require "ProjectALife/Combat/ALifeHealth"

ProjectALife = ProjectALife or {}

local Voice = {
    settings = { gapMinMs = 6000, gapMaxMs = 10000, lowHealth = 0.3 },
    lines = {
        heavy = {
            spot = {
                "THERE'S NO PLACE FOR MOFOS LIKE YOU",
                "FAIR IS FOUL, AND FOUL IS FAIR",
                "THE GAME'S AFOOT, YOU SORRY SON OF A BITCH",
                "CRY HAVOC AND LET SLIP THE DOGS OF WAR",
                "ENTER STAGE LEFT: ONE DEAD MAN",
            },
            advance = {
                "THIS AIN'T NO PLACE FOR MOTHERFUCKERS LIKE YOU",
                "SOMETHING WICKED THIS WAY COMES",
                "ONCE MORE UNTO THE BREACH, DEAR FRIENDS, ONCE MORE",
                "IMITATE THE ACTION OF THE TIGER",
                "KEEP RUNNING, I WALK FASTER THAN YOUR FUCKING LUCK",
                "GIVE THY THOUGHTS NO TONGUE, NOR ANY UNPROPORTIONED THOUGHT HIS ACT",
            },
            fire = {
                "LAY ON, MACDUFF, AND DAMNED BE HIM THAT FIRST CRIES HOLD, ENOUGH",
                "EAT LEAD, YOU FOUL-MOUTHED KNAVE",
                "HOLD STILL, YOU SACK OF SHIT, THE BARD IS SPEAKING",
                "MORE BULLETS THAN YOU HAVE SINS, AND YOU HAVE PLENTY",
                "STAND AND DELIVER, YOU GODDAMN WRETCH",
            },
            suppress = {
                "THOUGH THIS BE MADNESS, YET THERE IS METHOD IN IT",
                "KEEP YOUR HEAD DOWN, YOU MISERABLE BASTARD",
                "NOW IS THE WINTER OF YOUR FUCKING DISCONTENT",
            },
            reload = {
                "STIFFEN THE SINEWS, SUMMON UP THE BLOOD",
                "ONE MORE BELT, ONE MORE ACT",
                "INTERMISSION, ASSHOLE, DON'T GO ANYWHERE",
                "RELOADING, AND GOD HELP THE NEXT SON OF A BITCH",
            },
            hit = {
                "I BEAR A CHARMED LIFE",
                "THAT ALL YOU GOT? MY GRANDMA HITS HARDER AND SHE'S DEAD",
                "BULLETS? I EAT BULLETS FOR BREAKFAST, YOU DAMN FOOL",
                "OUT, DAMNED SPOT! OUT, I SAY",
                "TICKLES, YOU PISS-POOR MARKSMAN",
            },
            kill = {
                "I HEREBY DECLARE YOU DEAD",
                "THE REST IS SILENCE",
                "GOOD NIGHT, SWEET PRINCE",
                "ALAS, POOR BASTARD, I KNEW HIM NOT AT ALL",
                "THE CURTAIN FALLS, ASSHOLE",
                "WHO WANTS AN ENCORE?",
            },
            hiding = {
                "COWARDS DIE MANY TIMES BEFORE THEIR DEATHS",
                "CONSCIENCE DOES MAKE COWARDS OF US ALL",
                "COME OUT, COME OUT, YOU SNIVELLING LITTLE SHIT",
                "HIDING WON'T SAVE YOU, YOU CRAVEN SHITHEEL",
            },
            lowhp = {
                "THE VALIANT NEVER TASTE OF DEATH BUT ONCE",
                "AT LEAST WE'LL DIE WITH HARNESS ON OUR BACK",
                "TO BE, OR NOT TO BE? FUCK IT, TO BE",
                "I'M NOT BLEEDING, I'M MONOLOGUING",
            },
        },
        police = {
            spot = { "SUSPECT ENGAGED", "CONTACT, ONE ARMED SUBJECT", "EYES ON THE SUSPECT, ENGAGING" },
            advance = { "MOVING IN", "ADVANCING ON THE TARGET", "HEAVY UNIT MOVING, CLEAR THE LANE" },
            fire = { "SHOTS FIRED, SHOTS FIRED", "WEAPONS FREE", "ENGAGING THE SUSPECT" },
            suppress = { "LAYING DOWN COVER FIRE", "PINNING THE SUSPECT" },
            reload = { "RELOADING, HOLD THE LINE", "CHANGING BELTS" },
            hit = { "TAKING FIRE, ARMOR HOLDING", "HIT, STILL IN THE FIGHT" },
            kill = { "SUSPECT DOWN", "TANGO NEUTRALIZED", "ONE DOWN, CONTINUING" },
            hiding = { "SUSPECT HAS GONE TO GROUND, FLUSHING HIM OUT", "COME OUT WITH YOUR HANDS UP" },
            lowhp = { "UNIT CRITICAL, STILL ADVANCING", "REQUESTING MEDEVAC, NOT STOPPING" },
            visor1 = { "FACEPLATE GONE, CONTINUING" },
            visor2 = { "VISOR'S BROKE, I CAN'T SEE SHIT" },
        },
    },
    installed = {},
    metrics = { said = 0, cooled = 0, missing = 0, events = {} },
    adapters = {},
}
ProjectALife.JuggernautVoice = Voice

function Voice.on()
    local jugg = ProjectALife.Juggernaut
    return jugg ~= nil and type(jugg.fixOn) == "function" and jugg.fixOn("juggfix_voice") == true
end

function Voice.nowMs()
    if type(Voice.adapters.nowMs) == "function" then return Voice.adapters.nowMs() end
    if type(getTimestampMs) == "function" then return tonumber(getTimestampMs()) or 0 end
    return 0
end

function Voice.roll(span)
    span = math.max(1, math.floor(tonumber(span) or 1))
    if type(Voice.adapters.roll) == "function" then return Voice.adapters.roll(span) end
    if type(ZombRand) == "function" then return ZombRand(span) end
    return 0
end

function Voice.dataOf(shell)
    if shell == nil or type(shell.getModData) ~= "function" then return nil end
    local ok, data = pcall(shell.getModData, shell)
    if ok and type(data) == "table" then return data end
    return nil
end

function Voice.heavy(shell)
    local jugg = ProjectALife.Juggernaut
    return jugg ~= nil and type(jugg.heavyBody) == "function" and jugg.heavyBody(shell) == true
end

function Voice.poolOf(data)
    if data ~= nil and data.ProjectALifeJuggernautVariant == "breacher" then return Voice.lines.police end
    return Voice.lines.heavy
end

function Voice.gapMs()
    local s = Voice.settings
    local low = math.max(0, tonumber(s.gapMinMs) or 6000)
    local high = math.max(low, tonumber(s.gapMaxMs) or low)
    return low + Voice.roll(high - low + 1)
end

function Voice.pick(list, last)
    if type(list) ~= "table" or #list == 0 then return nil end
    local index = Voice.roll(#list) + 1
    if list[index] == last and #list > 1 then index = index % #list + 1 end
    return list[index]
end

function Voice.say(shell, text)
    if type(Voice.adapters.say) == "function" then return Voice.adapters.say(shell, text) == true end
    local speech = ProjectALife.Speech
    if speech == nil or type(speech.say) ~= "function" then return false end
    local ok, said = pcall(speech.say, shell, text, { downedOk = true, gesture = false })
    return ok and said == true
end

function Voice.event(shell, event, now, urgent)
    if not Voice.on() or not Voice.heavy(shell) then return false end
    local data = Voice.dataOf(shell)
    if data == nil then return false end
    now = tonumber(now) or Voice.nowMs()
    if urgent ~= true and now < (tonumber(data.ProjectALifeJuggBarkAtMs) or -1e12) then
        Voice.metrics.cooled = Voice.metrics.cooled + 1
        return false
    end
    local pool = Voice.poolOf(data)
    local text = Voice.pick(pool[event] or Voice.lines.heavy[event], data.ProjectALifeJuggBarkLast)
    if text == nil then
        Voice.metrics.missing = Voice.metrics.missing + 1
        return false
    end
    data.ProjectALifeJuggBarkAtMs = now + Voice.gapMs()
    data.ProjectALifeJuggBarkLast = text
    if not Voice.say(shell, text) then return false end
    Voice.metrics.said = Voice.metrics.said + 1
    Voice.metrics.events[event] = (Voice.metrics.events[event] or 0) + 1
    return true
end

function Voice.targetIsPlayer(shell)
    local data = Voice.dataOf(shell)
    local perception = ProjectALife.Perception
    local uid = data ~= nil and data.ProjectALifeUID or nil
    local held = uid ~= nil and perception ~= nil and type(perception.engagements) == "table"
        and perception.engagements[uid] or nil
    local target = type(held) == "table" and held.target or nil
    return target ~= nil and type(instanceof) == "function" and instanceof(target, "IsoPlayer") == true
end

Voice.idlePhases = { idle = true, [""] = true, aborted = true }

function Voice.phaseEvent(shell, phase, previous, now)
    if phase == previous then return nil end
    local data = Voice.dataOf(shell) or {}
    if phase == "reload" then return "reload" end
    if phase == "approach" or phase == "reposition" then
        if previous == nil or Voice.idlePhases[tostring(previous)] == true then
            return Voice.targetIsPlayer(shell) and "spot" or "advance"
        end
        return "advance"
    end
    if phase == "aim" then
        if data.ProjectALifeSuppressTracking == true then return "hiding" end
        if (tonumber(data.ProjectALifeSuppressUntilMs) or 0) > now then return "suppress" end
        return "fire"
    end
    return nil
end

function Voice.onPhase(shell, phase)
    if not Voice.on() or not Voice.heavy(shell) then return false end
    local data = Voice.dataOf(shell)
    local now = Voice.nowMs()
    local event = Voice.phaseEvent(shell, phase, data ~= nil and data.ProjectALifeCombatPhase or nil, now)
    if event == nil then return false end
    return Voice.event(shell, event, now)
end

function Voice.onHurt(target, remaining, maximum)
    if not Voice.on() or not Voice.heavy(target) then return false end
    local data = Voice.dataOf(target)
    local ratio = (tonumber(remaining) or 0) / math.max(1, tonumber(maximum) or 1)
    if ratio <= Voice.settings.lowHealth and data ~= nil and data.ProjectALifeJuggLowSaid ~= true then
        data.ProjectALifeJuggLowSaid = true
        return Voice.event(target, "lowhp", nil, true)
    end
    return Voice.event(target, "hit")
end

function Voice.install()
    local combat, cv, health = ProjectALife.Combat, ProjectALife.CombatVoice, ProjectALife.Health
    if Voice.installed.phase ~= true and combat ~= nil and type(combat.setPhase) == "function" then
        local base = combat.setPhase
        combat.setPhase = function(shell, phase, tactic, distance)
            pcall(Voice.onPhase, shell, phase)
            return base(shell, phase, tactic, distance)
        end
        Voice.installed.phase = true
    end
    if Voice.installed.kill ~= true and cv ~= nil and type(cv.kill) == "function" then
        local base = cv.kill
        cv.kill = function(shell, target)
            pcall(Voice.event, shell, "kill")
            return base(shell, target)
        end
        Voice.installed.kill = true
    end
    if Voice.installed.hurt ~= true and health ~= nil and type(health.onDamage) == "function" then
        local base = health.onDamage
        health.onDamage = function(attacker, target, zone, remaining, maximum, ...)
            local result = base(attacker, target, zone, remaining, maximum, ...)
            if tonumber(remaining) ~= nil and remaining > 0 then pcall(Voice.onHurt, target, remaining, maximum) end
            return result
        end
        Voice.installed.hurt = true
    end
    return Voice.installed.phase == true and Voice.installed.kill == true and Voice.installed.hurt == true
end

Voice.install()
if type(Events) == "table" and Events.OnGameStart ~= nil and type(Events.OnGameStart.Add) == "function" then
    Events.OnGameStart.Add(Voice.install)
end

return Voice

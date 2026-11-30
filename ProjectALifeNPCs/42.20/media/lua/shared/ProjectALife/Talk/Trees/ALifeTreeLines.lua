require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Talk/Trees/ALifeTreeRegistry"
require "ProjectALife/Talk/Trees/ALifeTreeEngine"

ProjectALife = ProjectALife or {}

local L = { rings = {}, ringCount = 0, metrics = { asked = 0, picked = 0, skipped = 0, empty = 0 }, adapters = {} }
ProjectALife.TreeLines = L

L.settings = { share = 50, ring = 8, ringCap = 400, friendOpinion = 40 }

L.events = {
    GREET_PLAYER = "greet", PASSING_PLAYER = "greet", TALK_GREET_OPEN = "greet", SPOT_STRANGER = "greet_stranger", CONTACT_PLAYER = "greet_stranger",
    WARNING_LOWER_WEAPON = "warn_lower_weapon", AIMED_AT = "warn_lower_weapon", GUN_FEAR = "warn_lower_weapon",
    WARNING_STOP = "warn_back_off", CAREFUL_KEEP_BACK = "warn_back_off", CAREFUL_LAST_WARNING = "warn_back_off",
    WARN_BEFORE_ATTACK = "warn_back_off", SHOUT_CAREFUL = "warn_back_off",
    TALK_IGNORE_HOSTILE = "refuse_talk", TALK_BUSY_COMBAT = "refuse_talk", ORD_REFUSE = "refuse_talk", ORD_REFUSE_SOFT = "refuse_talk",
    COME_WITH_ME_REFUSE = "refuse_talk",
    ENC_PART = "bye", ENC_LEAVE = "bye", ORD_LEAVE_OK = "bye", TALK_FALLBACK_END = "bye",
    SUPPLY_GIVE_FOOD = "ask_supplies_yes", SUPPLY_GIVE_MEDS = "ask_supplies_yes", SUPPLY_GIVE_WATER = "ask_supplies_yes",
    SUPPLY_NO_FOOD = "ask_supplies_no", SUPPLY_NO_MEDS = "ask_supplies_no", SUPPLY_NO_WATER = "ask_supplies_no",
    HELPED_BY_PLAYER = "give_thanks", INJURED_RESCUED = "give_thanks",
    PLEAD = "surrender_beg", ENC_GIVE_UP = "surrender_beg",
    SURRENDER = "surrender_comply", ORD_HANDS_UP_OK = "surrender_comply", ORD_GROUP_HANDS_UP = "surrender_comply", ORD_DROP_OK = "surrender_comply",
    PANIC = "flee_panic", ORD_RESIST_FLEE = "flee_panic", ORD_ROBBED_RUN = "flee_panic", RETREAT = "flee_panic",
    HURT = "hurt_pain", INJURED = "hurt_pain", INJURED_DOWN = "hurt_pain", KNOCKED_DOWN = "hurt_pain",
    WOUNDED_HELP = "help_me", MEDIC_HELP = "help_me", NEED_MEDICINE = "help_me", INJURED_BEG = "help_me",
    ALLY_DOWN = "ally_down", LEADER_DOWN = "ally_down",
    UNDER_FIRE = "taking_fire", SUPPRESSED = "taking_fire", NEAR_MISS = "taking_fire", TAKING_COVER = "taking_fire",
    RELOAD = "reloading", LOW_AMMO = "reloading", OUT_OF_AMMO = "reloading",
    KILL_CONFIRMED = "kill_confirm", HIT_CONFIRMED = "kill_confirm", INFECTED_DOWN = "kill_confirm",
    CONTACT_HOSTILE = "threat_spotted", CONTACT_INFECTED = "threat_spotted", DISTANT_CONTACT = "threat_spotted",
    MULTIPLE_CONTACTS = "threat_spotted", HORDE_SPOTTED = "threat_spotted", ZOMBIE_CLOSE = "threat_spotted",
    ADVANCE = "all_in_charge", MOVE_OUT = "all_in_charge", BREACH = "all_in_charge", FLANK_START = "all_in_charge",
    MORALE_LOW = "fear_break", HORDE_INCOMING = "fear_break", AREA_OVERRUN = "fear_break",
    MELEE_ENGAGE = "melee_taunt", COMBAT_ATTACK = "melee_taunt",
    IDLE = "idle_chatter", CAMP_CHATTER = "idle_chatter", BANTER_INTRO = "idle_chatter", SAFE_MOMENT = "idle_chatter",
    DOOR_KNOCK = "visitor_arrive",
}
L.companionEvents = { ORD_FOLLOW_OK = "companion_follow_ack", MEMBER_ACK = "companion_follow_ack", ORDER_ACK = "companion_follow_ack",
    HOLD_POSITION = "companion_hold_ack", ORD_AT_EASE = "companion_hold_ack", IDLE = "companion_idle", CAMP_CHATTER = "companion_idle" }

function L.on()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled("dlgtrees_lines") == true
end

function L.roll(n)
    if type(L.adapters.roll) == "function" then return L.adapters.roll(n) end
    return ProjectALife.TreeEngine.roll(n)
end

function L.day()
    if type(L.adapters.day) == "function" then return L.adapters.day() end
    local time = type(getGameTime) == "function" and getGameTime() or nil
    if time == nil or type(time.getWorldAgeHours) ~= "function" then return 0 end
    return math.floor((tonumber(time:getWorldAgeHours()) or 0) / 24)
end

function L.memoryOf(record)
    return type(record) == "table" and type(record.memory) == "table" and record.memory or {}
end

function L.social(record)
    local memory = L.memoryOf(record)
    return type(memory.companion) == "table" or type(memory.companionKept) == "table" or type(memory.person) == "table"
        or type(memory.guest) == "table" or type(memory.visit) == "table"
end

function L.blocOf(record)
    local FT = ProjectALife.FactionTalk
    if FT == nil or type(FT.info) ~= "function" or type(record) ~= "table" then return "survivor" end
    return ProjectALife.TreeEngine.blocOfGroup[tostring(FT.info(record).group)] or "survivor"
end

function L.greetKey(record, player)
    local memory = L.memoryOf(record)
    local speech, names, opinion = ProjectALife.Speech, ProjectALife.Names, ProjectALife.NpcOpinion
    local key = player ~= nil and speech ~= nil and speech.playerKey(player) or nil
    if type(memory.companion) == "table" and memory.companion.owner == key and key ~= nil then return "greet_friend" end
    if player ~= nil and opinion ~= nil and type(opinion.valueOf) == "function" then
        local value = tonumber((opinion.valueOf(record, player))) or 0
        if value >= L.settings.friendOpinion then return "greet_friend" end
    end
    if key ~= nil and names ~= nil and type(names.knows) == "function" and names.knows(record, key) == true then return "greet_known" end
    return "greet_stranger"
end

function L.keyFor(event, record, player)
    local memory = L.memoryOf(record)
    if type(memory.companion) == "table" and L.companionEvents[event] ~= nil then return L.companionEvents[event] end
    local key = L.events[event]
    if key == "greet" then return L.greetKey(record, player) end
    return key
end

function L.ringOf(uid)
    local ring = L.rings[uid]
    if ring == nil then
        if L.ringCount >= L.settings.ringCap then L.rings, L.ringCount = {}, 0 end
        ring = {}
        L.rings[uid] = ring
        L.ringCount = L.ringCount + 1
    end
    return ring
end

function L.seen(ring, text)
    for _, said in ipairs(ring) do if said == text then return true end end
    return false
end

function L.usable(text)
    if type(text) ~= "string" or text == "" then return false end
    for token in string.gmatch(text, "{([^}]*)}") do
        if string.match(token, "^[a-z]+$") == nil then return false end
    end
    return true
end

function L.listFor(blocs, key, phase)
    local Registry = ProjectALife.TreeRegistry
    for _, bloc in ipairs(blocs) do
        local store = Registry.lines[bloc]
        local list = store ~= nil and (store[key .. "@" .. phase] or store[key]) or nil
        if type(list) == "table" and #list > 0 then return list, bloc end
    end
    return nil
end

function L.records(event, record, player)
    if not L.on() or type(event) ~= "string" then return nil end
    local key = L.keyFor(event, record, player)
    if key == nil then return nil end
    L.metrics.asked = L.metrics.asked + 1
    if L.roll(100) >= L.settings.share then L.metrics.skipped = L.metrics.skipped + 1; return nil end
    local Registry = ProjectALife.TreeRegistry
    Registry.ensure()
    local bloc = L.blocOf(record)
    local blocs = { bloc, "social" }
    if L.social(record) or string.sub(key, 1, 8) == "visitor_" or string.sub(key, 1, 10) == "companion_" then blocs = { "social", bloc } end
    local list = L.listFor(blocs, key, ProjectALife.TreeEngine.phaseOf(L.day()))
    if list == nil then L.metrics.empty = L.metrics.empty + 1; return nil end
    local uid = type(record) == "table" and tostring(record.uid) or "none"
    local ring = L.ringOf(uid)
    local start = L.roll(#list)
    local text = nil
    for offset = 0, #list - 1 do
        local candidate = list[((start + offset) % #list) + 1]
        if L.usable(candidate) and not L.seen(ring, candidate) then text = candidate; break end
    end
    if text == nil then L.metrics.empty = L.metrics.empty + 1; return nil end
    ring[#ring + 1] = text
    while #ring > L.settings.ring do table.remove(ring, 1) end
    L.metrics.picked = L.metrics.picked + 1
    return { { t = ProjectALife.TreeEngine.clean(text) } }
end

return L

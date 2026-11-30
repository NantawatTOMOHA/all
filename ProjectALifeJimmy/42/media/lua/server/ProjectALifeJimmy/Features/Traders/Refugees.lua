-- Refugees (server): people who come to a base with room and ask to join. Each game hour from 7:00 to 19:00, from day
-- Refugees_MinDay, a base rolls Refugees_Chance percent (twice that with nobody living there). A roll that passes
-- sends a party of 1 to Refugees_PartyMax, cut to the free beds, through the traders' visit engine as a visit of kind
-- "refugees" (Visits.lua): no stock, no trade, and none of the traders' day cap, concurrency or cooldown.
-- The rules for a base are kept apart from the traders': their own cooldown per base (refugeesCooldownUntil, set when
-- the visit closes) and roll hour (refugeesRolledHour), one refugee visit on the map at a time.
-- Everything here runs on the server (or in single player).

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Features/Traders/Visits"
local J = ProjectALifeJimmy
local V, S = J.Traders.visits, J.TraderStock

local RF = J.Refugees or {}
J.Refugees = RF
RF.lastWhy = {}
RF.C = { hours = { 7, 19 }, maxParty = 3 }
-- Every why RF.refusal, RF.partyFor's callers and the visit engine can give (each has an EN status text).
RF.whys = { "off", "residents_off", "beds_not_counted", "no_bed", "cooldown", "too_early", "one_at_a_time", "roll",
    "visiting", "no_areas", "raided", "nobody_home", "crowded", "refugees_banned", "alife_busy", "no_faction", "no_people", "no_spot",
    "create_failed", "unavailable" }

local function num(name, default) return tonumber(J.opt("Refugees_" .. name, default)) or default end
local function B() return J.BaseAreas end

-- The chance this game hour for a base: doubled while nobody lives there (the new base waiting for its first people).
function RF.chance(baseId)
    local pct = math.max(0, math.min(100, num("Chance", 2)))
    local R = J.Residents
    if R and type(R.headcount) == "function" and R.headcount(baseId) == 0 then pct = pct * 2 end
    return pct / 100
end

-- The stable roll for a base in a game hour: the same answer however often it's asked.
function RF.rolls(baseId, hour)
    return J.hash01("refugees:" .. tostring(baseId) .. ":" .. tostring(hour)) < RF.chance(baseId)
end

-- Free beds for a base, or nil when the beds aren't counted yet (R.capacity is nil).
function RF.freeBeds(base)
    local R = J.Residents
    if R == nil or type(R.capacity) ~= "function" or type(R.headcount) ~= "function" then return nil end
    local cap = R.capacity(base)
    if cap == nil then return nil end
    return cap - R.headcount(base.id)
end

-- The party for a roll: 1 to Refugees_PartyMax (at most 3), cut to the free beds.
function RF.partyFor(baseId, hour, free)
    local most = math.max(1, math.min(RF.C.maxParty, math.floor(num("PartyMax", 3))))
    local rolled = 1 + math.floor(J.hash01("refugees:party:" .. tostring(baseId) .. ":" .. tostring(hour)) * most)
    return math.max(1, math.min(rolled, most, free))
end

-- The EN text key for a why (RF.whys).
function RF.whyKey(why) return "IGUI_ALJ_Refugees_Why_" .. tostring(why) end

-- Is a refugee visit on the map (at any base)? Only one at a time.
function RF.onMap()
    for _, visit in pairs(S.data().visits) do
        if S.isOpen(visit) and visit.kind == "refugees" then return true end
    end
    return false
end

-- Why nothing comes to this base now (nil: it may). party: the party it would bring, for the population cap.
function RF.refusal(base, hours, players, party)
    if not J.enabled("refugees") then return "off" end
    if not J.enabled("residents") then return "residents_off" end
    local free = RF.freeBeds(base)
    if free == nil then return "beds_not_counted" end
    if free < 1 then return "no_bed" end
    local memory = S.base(base.id)
    if hours < (tonumber(memory.refugeesCooldownUntil) or 0) then return "cooldown" end
    -- (the traders' ban is theirs: a base shunned by traders still gets refugees, and this one is kept apart from theirs)
    if hours < (tonumber(memory.refugeesBannedUntil) or 0) then return "refugees_banned" end
    if V.worldDay(hours) < num("MinDay", 2) then return "too_early" end
    if RF.onMap() then return "one_at_a_time" end
    -- A-Life 1.4's own visit beside the base (its door visit, any event, or a hold): refugees wait for it to be done
    if V.alifeBusy(V.box(base.id)) then return "alife_busy" end
    return V.refusal(base, V.box(base.id), players, hours, false, party, "refugees")
end

-- Start a refugee visit of this party to the base (the faction and the people come from V.start).
function RF.send(base, hours, players, party)
    local visit, why = V.start(base, hours, players, { kind = "refugees", party = party })
    return visit, why
end

-- The whole check for one base: why nothing comes, or the visit that did.
function RF.attempt(base, hours, players, party)
    local why = RF.refusal(base, hours, players, party)
    if why then return nil, why end
    return RF.send(base, hours, players, party)
end

-- The admin's "Send refugees now" (the Traders debug menu, traders_refugees, the release check's setup): a party to the
-- base at once. It skips the roll, the hours, MinDay and the refugee cooldown. The beds stay: no free bed refuses. So do
-- the switches, the refugees' ban (a base shunned by refugees stays shunned), one refugee visit on the map and A-Life's
-- visitor beside the base. The last answer is the base's why on the Status panel (nil when a party went out).
function RF.now(base, hours, players)
    local free = RF.freeBeds(base)
    local why
    if not J.enabled("refugees") then why = "off"
    elseif not J.enabled("residents") then why = "residents_off"
    elseif free == nil then why = "beds_not_counted"
    elseif free < 1 then why = "no_bed"
    elseif hours < (tonumber(S.base(base.id).refugeesBannedUntil) or 0) then why = "refugees_banned"
    elseif RF.onMap() then why = "one_at_a_time"
    elseif V.alifeBusy(V.box(base.id)) then why = "alife_busy"
    end
    local visit
    if why == nil then
        visit, why = V.start(base, hours, players, { kind = "refugees", party = RF.partyFor(base.id, math.floor(hours), free), force = true })
    end
    RF.lastWhy[base.id] = why
    return visit, why
end

-- Admin: a party to your nearest base now (the Traders debug menu's "Send refugees now"). Admin only, as the traders' commands.
J.command("traders_refugees", function(player, args)
    if not J.isAdminPlayer(player) then return J.notice(player, "IGUI_ALJ_AdminOnly") end
    local base = V.nearestBase(player)
    if base == nil then return J.notice(player, "IGUI_ALJ_Traders_NoBase") end
    local name = tostring(base.name or base.id)
    local visit, why = RF.now(base, J.worldHours(), V.players())
    if visit == nil then return J.notice(player, "IGUI_ALJ_Refugees_AdminRefused", name, J.keyed(RF.whyKey(why))) end
    J.notice(player, "IGUI_ALJ_Refugees_AdminSent", #visit.members, name)
end)

-- Once an hour per base (a stable roll, so a second look in the hour does nothing): the roll for every base with room.
function RF.director(hours)
    if not J.enabled("refugees") then return 0 end
    local hour = math.floor(hours)
    local hod = V.hourOfDay()
    if hod < RF.C.hours[1] or hod >= RF.C.hours[2] then return 0 end
    local players = V.players()
    if #players == 0 then return 0 end
    local started = 0
    for id, base in pairs(B().data().bases) do
        local memory = S.base(id)
        if memory.refugeesRolledHour ~= hour then
            memory.refugeesRolledHour = hour
            local free = RF.freeBeds(base) or 0
            local party = RF.partyFor(id, hour, free)
            local why = RF.refusal(base, hours, players, party)
            if why == nil and not RF.rolls(id, hour) then why = "roll" end
            if why == nil then
                local visit
                visit, why = RF.send(base, hours, players, party)
                if visit then started = started + 1 end
            end
            RF.lastWhy[id] = why
        end
    end
    return started
end

function RF.status(ctx)
    local lines = { J.t("IGUI_ALJ_Refugees_Status", J.enabled("refugees") and J.t("IGUI_ALJ_Status_On") or J.t("IGUI_ALJ_Status_Off", "Refugees_Enabled")) }
    for id, why in pairs(RF.lastWhy) do
        local base = B().base(id)
        if base and why then lines[#lines + 1] = J.t("IGUI_ALJ_Refugees_StatusWhy", tostring(base.name or id), J.t("IGUI_ALJ_Refugees_Why_" .. tostring(why))) end
    end
    return { title = J.t("IGUI_ALJ_Refugees_Title"), adminOnly = true, order = 79, lines = lines }
end

J.feature{
    id = "refugees", option = "Refugees_Enabled",
    status = function(ctx) return RF.status(ctx) end,
}

if Events ~= nil and Events.EveryTenMinutes then
    Events.EveryTenMinutes.Add(function()
        if not J.isAuthority() or ModData == nil then return end
        local ok, err = pcall(RF.director, J.worldHours())
        if not ok then J.log("refugees director failed: " .. tostring(err)) end
    end)
end

return RF

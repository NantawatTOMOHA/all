require "ProjectALife/Core/ALifeText"
ProjectALife = ProjectALife or {}
if ProjectALife.SquadMapTooltip then return ProjectALife.SquadMapTooltip end

local Tip = {
    maxRows = 6,
    small = { ["of"] = true, ["the"] = true, ["and"] = true, ["in"] = true, ["at"] = true, ["on"] = true },
    maxWaits = 3,
    strong = { heli_orbit = true, heli2_orbit = true, heli_pass = true, heli2_pass = true, heli_drop = true, heli2_drop = true,
        blockade = true, camp = true, assassination = true, fullscale_raid = true, raid = true, full_raid = true },
}
ProjectALife.SquadMapTooltip = Tip

function Tip.say(en)
    local text = ProjectALife.Text
    if text ~= nil and type(text.ui) == "function" then return text.ui(en) end
    return en
end

function Tip.lex()
    local lex = Tip.words
    if lex ~= nil then return lex end
    local Text = { ui = Tip.say }
    lex = {
        roles = {
            civilian = Text.ui("Civilians"), family = Text.ui("Family group"), worker = Text.ui("Workers"), federation = Text.ui("Federation crew"),
            military = Text.ui("Military"), law = Text.ui("Police"), rescue = Text.ui("Rescue crew"), medical = Text.ui("Medical staff"),
            crime = Text.ui("Criminals"), club = Text.ui("Biker club"), gang = Text.ui("Gang"), raider = Text.ui("Raiders"),
            prison = Text.ui("Prison group"), elite = Text.ui("Elite unit"),
        },
        names = {},
        relations = { friendly = Text.ui("friendly"), neutral = Text.ui("neutral"), careful = Text.ui("wary"), hostile = Text.ui("hostile") },
        tasks = {
            heli_orbit = Text.ui("Helicopter circling"), heli2_orbit = Text.ui("Helicopter circling"),
            heli_pass = Text.ui("Helicopter flying over"), heli2_pass = Text.ui("Helicopter flying over"),
            heli_drop = Text.ui("Helicopter dropping a crew"), heli2_drop = Text.ui("Helicopter dropping a crew"),
            roamer = Text.ui("Roaming"), roam = Text.ui("Roaming"), guard = Text.ui("Standing guard"), camp = Text.ui("Camping"),
            blockade = Text.ui("Holding a roadblock"), raid = Text.ui("Raiding"), full_raid = Text.ui("Raiding"), fullscale_raid = Text.ui("Raiding"),
            poi_defenders = Text.ui("Defending a site"), outpost = Text.ui("Holding an outpost"), assassination = Text.ui("Hunting a survivor"),
            retreat = Text.ui("Falling back"), assault = Text.ui("Attacking"), scavenge = Text.ui("Scavenging"), rob = Text.ui("Robbing someone"),
            escort = Text.ui("Escorting"), manhunt = Text.ui("Manhunt"), patrol = Text.ui("Patrolling"), orbit = Text.ui("Circling"),
            forward = Text.ui("Moving forward"), rejoin = Text.ui("Rejoining the group"), garrisoned = Text.ui("Garrisoned"),
            idle = Text.ui("Resting"),
        },
        activity = {
            idle = Text.ui("resting"), combat = Text.ui("fighting"), moving = Text.ui("on the move"), warning = Text.ui("warning someone off"),
            dead = Text.ui("down"), fleeing = Text.ui("fleeing"), scavenging = Text.ui("scavenging"), resting = Text.ui("resting"),
            camping = Text.ui("camping"), hunting = Text.ui("hunting"), foraging = Text.ui("foraging"), travelling = Text.ui("travelling"),
        },
        intents = {
            hold = Text.ui("standing guard"), hold_pressure = Text.ui("holding position"), stand_ground = Text.ui("standing guard"),
            patrol = Text.ui("patrolling"), patrol_rest = Text.ui("resting on patrol"), scan = Text.ui("watching the area"),
            search_container = Text.ui("searching a container"), search_body = Text.ui("searching a body"), collect_supplies = Text.ui("collecting supplies"),
            deposit_supplies = Text.ui("dropping off supplies"), recover_endurance = Text.ui("catching their breath"), warming = Text.ui("warming up"),
            radio_call = Text.ui("on the radio"), avoid_zombies = Text.ui("avoiding zombies"), alerted = Text.ui("alert"),
            talk_hold = Text.ui("talking"), visit_hold = Text.ui("visiting"), enter_world = Text.ui("arriving"), fortify_opening = Text.ui("barricading"),
            treat_groupmate = Text.ui("treating a wounded friend"), standoff_hold = Text.ui("in a standoff"), standoff_post = Text.ui("in a standoff"),
            rescue_drag = Text.ui("dragging a wounded friend"), panic_hide = Text.ui("hiding"), panic_freeze = Text.ui("frozen with fear"),
            idle_sit_ground = Text.ui("sitting"), idle_stand_up = Text.ui("standing up"), none = Text.ui("resting"),
        },
        vehicles = {
            car = Text.ui("In a car"), parked = Text.ui("Car parked nearby"), abandoned = Text.ui("Car left behind"),
            heli = Text.ui("In a helicopter"), foot = Text.ui("On foot"),
        },
        keys = {
            group = Text.ui("Group"), doing = Text.ui("Doing"), going = Text.ui("Going to"), home = Text.ui("From"), vehicle = Text.ui("Vehicle"),
            danger = Text.ui("Danger"), next = Text.ui("Next squad"), out = Text.ui("Squads out"), status = Text.ui("Status"), debug = Text.ui("Debug"),
        },
        words = {
            fight = Text.ui("In a fight"), arrives = Text.ui("arrives in"), game = Text.ui("game time"), person = Text.ui("person"), people = Text.ui("people"),
            outpost = Text.ui("outpost"), place = Text.ui("planned place"), encounter = Text.ui("marked encounter"), squad = Text.ui("squad"),
            near = Text.ui("nearby"), far = Text.ui("far away"), fighting = Text.ui("fighting"), hint = Text.ui("Right-click for actions"),
            under = Text.ui("under a minute"), min = Text.ui("min"), hour = Text.ui("h"), more = Text.ui("more lines"),
            saved = Text.ui("Saved with the world"), session = Text.ui("This session only"), garrison = Text.ui("Guarding an outpost"),
            outpostSquad = Text.ui("Outpost squad out"), marked = Text.ui("Marked encounter"), sentOut = Text.ui("squad(s) sent out"),
            siteIs = Text.ui("Site is"), squads = Text.ui("squads"), moreSquads = Text.ui("more"), of = Text.ui("of"), within = Text.ui("in"),
        },
        capWhy = {
            sandbox = Text.ui("team limit is 0 in sandbox"), preset = Text.ui("this site type sends no squads"),
            admin = Text.ui("lowered by an admin"),
        },
    }
    Tip.words = lex
    return lex
end

function Tip.titleCase(raw)
    local out, at = {}, 1
    while true do
        local first, last = string.find(raw, "[^_%s]+", at)
        if first == nil then break end
        local word = string.sub(raw, first, last)
        if #out > 0 and Tip.small[word] then
            out[#out + 1] = word
        else
            out[#out + 1] = string.upper(string.sub(word, 1, 1)) .. string.sub(word, 2)
        end
        at = last + 1
    end
    return table.concat(out, " ")
end

function Tip.nameOf(raw)
    if type(raw) ~= "string" or raw == "" then return raw end
    if string.find(raw, "[%u ]") ~= nil and string.find(raw, "_", 1, true) == nil then return raw end
    local known = Tip.lex().names[string.lower(raw)]
    if known ~= nil then return known end
    return Tip.titleCase(string.lower(raw))
end

function Tip.humanize(id)
    if type(id) ~= "string" or id == "" then return nil end
    local text = string.gsub(id, "_", " ")
    text = string.gsub(text, "%s%d+$", "")
    return text
end

function Tip.formatHours(hours)
    local words = Tip.lex().words
    hours = math.max(0, tonumber(hours) or 0)
    local minutes = math.floor(hours * 60 + 0.5)
    if minutes < 1 then return words.under end
    local h, m = math.floor(minutes / 60), minutes % 60
    if h == 0 then return "~" .. tostring(m) .. " " .. words.min end
    if m == 0 then return "~" .. tostring(h) .. " " .. words.hour end
    return "~" .. tostring(h) .. " " .. words.hour .. " " .. tostring(m) .. " " .. words.min
end

function Tip.role(squad, blocName)
    local lex = Tip.lex()
    local bloc = type(blocName) == "string" and blocName or nil
    if bloc == nil or bloc == "" then return nil end
    local text = lex.roles[string.lower(bloc)]
    if text == nil then
        text = Tip.humanize(bloc)
        if text ~= nil then text = string.upper(string.sub(text, 1, 1)) .. string.sub(text, 2) end
    end
    return text
end

function Tip.activity(raw)
    if type(raw) ~= "string" or raw == "" then return nil end
    local lex = Tip.lex()
    local base, paren = string.match(raw, "^(.-) %((.+)%)$")
    if base == nil then
        if string.find(raw, "^[a-z0-9_]+$") ~= nil then return lex.activity[raw] or Tip.humanize(raw), raw, nil end
        return raw, raw, nil
    end
    if string.find(paren, " -> ", 1, true) ~= nil then return Tip.route(raw), base, nil end
    local key = string.gsub(paren, " ", "_")
    local intent = lex.intents[key]
    if intent ~= nil then return intent, base, intent end
    return lex.activity[base] or Tip.humanize(base) or base, base, nil
end

function Tip.route(raw)
    if type(raw) ~= "string" then return raw end
    local open = string.find(raw, "(", 1, true)
    if open == nil then return raw end
    local close = string.find(raw, ")", open, true)
    if close == nil then return raw end
    local inner = string.sub(raw, open + 1, close - 1)
    local split = string.find(inner, " -> ", 1, true)
    if split == nil then return raw end
    local from, to = string.sub(inner, 1, split - 1), string.sub(inner, split + 4)
    return string.sub(raw, 1, open - 1) .. "from " .. from .. " to " .. to .. string.sub(raw, close + 1)
end

function Tip.taskText(task)
    if type(task) ~= "string" or task == "" then return nil, nil end
    local lex = Tip.lex()
    local id = string.lower(task)
    if lex.tasks[id] ~= nil then return lex.tasks[id], id end
    local encounter = string.match(id, "^encounter: (.+)$")
    if encounter ~= nil then return lex.tasks[encounter] or lex.words.marked, encounter end
    if string.sub(id, 1, 9) == "garrison " then return lex.words.garrison, "garrison" end
    if string.sub(id, 1, 13) == "outpost squad" then return lex.words.outpostSquad, "outpost_squad" end
    if string.sub(id, 1, 13) == "planned place" then return task, nil end
    if string.find(id, "^[a-z0-9_]+$") ~= nil then return Tip.humanize(task), id end
    return task, nil
end

function Tip.doing(squad)
    local activityText, base, intent = Tip.activity(squad.activity)
    local taskText, taskId = Tip.taskText(squad.task)
    if squad.fight == true or base == "combat" then return activityText or Tip.lex().words.fight end
    if taskText ~= nil and taskId ~= nil and Tip.strong[taskId] then return taskText end
    if intent ~= nil then return intent end
    local generic = base == "idle" or base == "moving"
    if activityText ~= nil and not (generic and taskText ~= nil) then return activityText end
    return taskText or activityText
end

function Tip.sentence(text)
    if type(text) ~= "string" or text == "" then return text end
    return string.upper(string.sub(text, 1, 1)) .. string.sub(text, 2)
end

function Tip.title(squad)
    local words = Tip.lex().words
    local name = Tip.nameOf(tostring(squad.label or words.squad))
    if squad.place == true then return name .. "  -  " .. words.place end
    if squad.outpost == true then return name .. "  -  " .. words.outpost end
    if squad.encounter == true then return name .. "  -  " .. words.encounter end
    local members = tonumber(squad.members) or 0
    local size = tostring(members) .. " " .. (members == 1 and words.person or words.people)
    local state = squad.offline == true and words.far or words.near
    if squad.fight == true then state = words.fighting end
    return name .. "  -  " .. size .. ", " .. state
end

function Tip.vehicleText(squad)
    local lex = Tip.lex()
    local state = squad.veh
    if state ~= nil then return lex.vehicles[state] end
    if squad.outpost == true or squad.place == true or squad.encounter == true then return nil end
    if (tonumber(squad.members) or 0) < 1 then return nil end
    return lex.vehicles.foot
end

function Tip.rowsOf(squad)
    local lex = Tip.lex()
    local keys, words = lex.keys, lex.words
    local rows = {}
    local function add(icon, key, text)
        if text ~= nil and text ~= "" and #rows < Tip.maxRows then rows[#rows + 1] = { icon = icon, key = key, text = text } end
    end
    local role = Tip.role(squad, squad.bloc or squad.blocName)
    if role ~= nil and squad.place ~= true then
        local relation = squad.relation
        local suffix = relation ~= nil and lex.relations[relation] or nil
        add("bloc", keys.group, suffix ~= nil and (role .. " (" .. suffix .. ")") or role)
    end
    if squad.outpost == true then
        local task, id = Tip.taskText(squad.task)
        add("now", keys.doing, task)
        local nextIn = tonumber(squad.nextSquadHours)
        if nextIn ~= nil then add("eta", keys.next, words.within .. " " .. Tip.formatHours(nextIn) .. " (" .. words.game .. ")") end
        if squad.squadCap ~= nil then
            local why = squad.squadCapWhy ~= nil and lex.capWhy[squad.squadCapWhy] or nil
            add("task", keys.out, tostring(squad.squadsOut or 0) .. " " .. words.of .. " " .. tostring(squad.squadCap)
                .. (why ~= nil and (" (" .. why .. ")") or ""))
        end
        return rows
    end
    if squad.place == true or squad.encounter == true then
        add("now", keys.status, squad.activity ~= nil and Tip.sentence(tostring(squad.activity)) or nil)
        return rows
    end
    add("now", keys.doing, Tip.sentence(Tip.doing(squad)))
    local goingText = squad.dest ~= nil and tostring(squad.dest) or nil
    local eta = tonumber(squad.eta)
    if goingText ~= nil and eta ~= nil then
        goingText = goingText .. " (" .. words.arrives .. " " .. Tip.formatHours(eta) .. ", " .. words.game .. ")"
    elseif goingText == nil and eta ~= nil then
        goingText = words.arrives .. " " .. Tip.formatHours(eta) .. " (" .. words.game .. ")"
    end
    add("dest", keys.going, goingText)
    if squad.home ~= nil then add("home", keys.home, tostring(squad.home)) end
    add("vehicle", keys.vehicle, Tip.vehicleText(squad))
    if squad.fight == true then add("alert", keys.danger, words.fight) end
    return rows
end

function Tip.waitReason(reason)
    if reason == "owner_window" then return "waiting for a nearby owning client" end
    if reason == "unloaded" then return "waiting for the area to load" end
    if reason == "no_square" then return "waiting for a free spawn square" end
    if reason == "out_of_range" then return "outside all players' activation range" end
    if reason == "no_players" then return "waiting for an online player position" end
    if reason == "fair_ring" or reason == "too_close_to_player" then return "inside a player's spawn exclusion radius" end
    if reason == "fair_sight" or reason == "in_player_view" or reason == "view" then return "waiting for a hidden spawn location" end
    if reason == "fair_budget" then return "waiting for visibility checks" end
    if reason == "reach_unknown" then return "waiting to verify an escape route" end
    if reason == "inside_player_base" or reason == "inside_sealed_base" then return "inside a protected player base" end
    if reason == "square_blocked" then return "spawn tile is occupied or blocked" end
    if reason == "square_unloaded" then return "spawn tile is not loaded" end
    if reason == "square_water" then return "spawn tile is water" end
    if reason == "window_rim" or reason == "edge" then return "waiting inside the loaded-area edge" end
    return tostring(reason or "pending")
end

function Tip.debugLines(squad)
    local lines = {}
    if squad.task ~= nil then lines[#lines + 1] = "task=" .. tostring(squad.task) end
    if squad.activity ~= nil then lines[#lines + 1] = "activity=" .. tostring(squad.activity) end
    if squad.groupId ~= nil then lines[#lines + 1] = "group=" .. tostring(squad.groupId) end
    if (tonumber(squad.dormant) or 0) > 0 then
        lines[#lines + 1] = "Awaiting bodies: " .. tostring(squad.dormant) .. " (" .. Tip.waitReason(squad.holdReason) .. ")"
        local waits = type(squad.bodyWaits) == "table" and squad.bodyWaits or {}
        for index = 1, math.min(#waits, Tip.maxWaits) do
            local wait = waits[index]
            if type(wait) == "table" then
                local text = tostring(wait.uid or ("Member " .. tostring(index))) .. ": " .. Tip.waitReason(wait.reason)
                if tonumber(wait.distance) ~= nil then text = text .. " (" .. tostring(wait.distance) .. " tiles from you)" end
                if tonumber(wait.nearestDistance) ~= nil then
                    text = text .. ", nearest player " .. tostring(wait.nearestDistance) .. " tiles"
                end
                if (tonumber(wait.retryS) or 0) > 0 then text = text .. ", retry in " .. tostring(wait.retryS) .. "s" end
                lines[#lines + 1] = text
                if wait.lastReason ~= nil and wait.lastReason ~= wait.reason then
                    lines[#lines + 1] = "Last attempt: " .. Tip.waitReason(wait.lastReason)
                end
            end
        end
        local omitted = (tonumber(squad.dormant) or 0) - math.min(#waits, Tip.maxWaits)
        if omitted > 0 and #waits > 0 then lines[#lines + 1] = "+" .. tostring(omitted) .. " more waiting members" end
    end
    if squad.census ~= nil then lines[#lines + 1] = "Faction census: " .. tostring(squad.census) end
    if type(squad.route) == "table" and #squad.route >= 4 then
        lines[#lines + 1] = "Route: " .. (squad.moving == true and "moving now" or "planned")
    end
    if squad.persistent ~= nil then
        lines[#lines + 1] = squad.persistent == true and "Saved with the world" or "This session only"
    end
    return lines
end

function Tip.build(squad, diagnostics, relation, bloc)
    if type(squad) ~= "table" then return nil end
    local lex = Tip.lex()
    local view = squad
    if relation ~= nil or bloc ~= nil then
        view = setmetatable({ relation = relation, bloc = squad.bloc or bloc }, { __index = squad })
    end
    local built = { title = Tip.title(squad), rows = Tip.rowsOf(view), relation = relation, debug = {} }
    if squad.outpost == true or squad.persistent ~= nil then built.saved = squad.outpost == true or squad.persistent == true end
    if diagnostics == true then built.debug = Tip.debugLines(squad) end
    built.hint = lex.words.hint
    return built
end

function Tip.lines(squad, diagnostics, relation, bloc)
    local built = Tip.build(squad, diagnostics, relation, bloc)
    if built == nil then return {} end
    local lines = { built.title }
    for index = 1, #built.rows do
        local row = built.rows[index]
        lines[#lines + 1] = row.key .. ": " .. row.text
    end
    for index = 1, #built.debug do lines[#lines + 1] = built.debug[index] end
    return lines
end

return Tip

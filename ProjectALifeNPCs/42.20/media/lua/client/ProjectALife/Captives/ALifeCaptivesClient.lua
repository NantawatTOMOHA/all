require "ProjectALife/Core/ALifeText"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Captives/ALifeCaptivesData"
require "ProjectALife/Captives/ALifeCaptiveTalk"
require "ProjectALife/Interface/ALifeWoundsMenu"
require "ProjectALife/UI2/ALifeUI2TalkHook"

ProjectALife = ProjectALife or {}

if ProjectALife.CaptivesClient ~= nil then return ProjectALife.CaptivesClient end

local D = ProjectALife.CaptivesData

local Client = { byUid = {}, count = 0, max = D.limits.maxPerPlayer, optionsMax = 4,
    metrics = { synced = 0, results = 0, taken = 0, fed = 0, faults = 0, rows = 0 },
    reasons = {
        off = "Not now",
        too_far = "Get closer",
        full = "You already hold two prisoners",
        not_weak = "They are still too strong to take",
        friendly = "They are not your enemy",
        companion = "They already follow someone",
        guest = "They are a guest here",
        already = "Already your prisoner",
        unavailable = "You can't do that now",
        not_captive = "Not a prisoner",
        not_mine = "Not your prisoner",
        already_fed = "They ate today",
        no_food = "You need food in your pack",
        no_water = "You need water in your pack",
        no_both = "You need food and water in your pack",
    } }
ProjectALife.CaptivesClient = Client

function Client.on(name)
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and experiments.enabled(name) == true
end

function Client.player()
    if type(getSpecificPlayer) ~= "function" then return nil end
    return getSpecificPlayer(0)
end

function Client.say(text, good)
    local menu = ProjectALife.WoundsMenu
    local player = Client.player()
    if menu == nil or player == nil or type(menu.say) ~= "function" then return end
    menu.say(player, text, good)
end

function Client.sync(payload)
    local byUid, count = {}, 0
    for _, row in ipairs(type(payload) == "table" and type(payload.list) == "table" and payload.list or {}) do
        if type(row) == "table" and type(row.uid) == "string" then
            byUid[row.uid] = row
            count = count + 1
        end
    end
    Client.byUid, Client.count = byUid, count
    Client.metrics.synced = Client.metrics.synced + 1
end

function Client.result(payload)
    if type(payload) ~= "table" then return end
    Client.metrics.results = Client.metrics.results + 1
    local Text = ProjectALife.Text
    local act, reason = payload.act, payload.reason
    if act == "take" then
        if payload.ok then
            Client.metrics.taken = Client.metrics.taken + 1
            Client.say(Text.ui("Prisoner taken"), true)
        else
            Client.say(Text.ui(Client.reasons[reason] or Client.reasons.unavailable), false)
        end
    elseif act == "feed" then
        if payload.ok then
            Client.metrics.fed = Client.metrics.fed + 1
            Client.say(Text.ui("Prisoner fed"), true)
        else
            Client.say(Text.ui(Client.reasons[reason] or Client.reasons.unavailable), false)
        end
    elseif act == "hungry" then
        Client.say(Text.ui("A prisoner is starving"), false)
    elseif act == "escaped" then
        Client.say(Text.ui("A prisoner broke loose"), false)
    elseif act == "drop" then
        if reason == "died" then Client.say(Text.ui("You lost a prisoner"), false) end
    elseif act == "intel" and reason == "nosite" then
        Client.say(Text.ui("Their tip led nowhere"), false)
    elseif act == "intel" and reason == "pending" then
        Client.say(Text.ui("They are marking it, give it a moment"), true)
    end
end

function Client.receive(command, payload)
    if command == "captiveSync" then return Client.sync(payload) end
    if command == "captiveResult" then return Client.result(payload) end
end

function Client.onServerCommand(module, command, payload)
    if module ~= "ProjectALife" then return end
    Client.receive(command, payload)
end

function Client.send(player, args)
    if type(isClient) == "function" and isClient() then
        if type(sendClientCommand) == "function" then sendClientCommand(player, "ProjectALife", "captiveAct", args) end
        return true
    end
    local captives = ProjectALife.Captives
    if captives ~= nil and type(captives.act) == "function" then
        captives.act(player, args)
        return true
    end
    return false
end

function Client.take(playerNum, uid)
    local player = getSpecificPlayer(playerNum)
    if player ~= nil then Client.send(player, { act = "take", uid = uid }) end
end

function Client.feed(playerNum, uid)
    local player = getSpecificPlayer(playerNum)
    if player ~= nil then Client.send(player, { act = "feed", uid = uid }) end
end

function Client.addOptions(playerNum, context, worldobjects)
    if not Client.on("hostage_core") then return end
    local player = getSpecificPlayer(playerNum)
    local wounds = ProjectALife.WoundsMenu
    if player == nil or wounds == nil then return end
    local body, uid = wounds.patientNear(wounds.clickedSquare(worldobjects))
    if body == nil or uid == nil then return end
    if math.abs(body:getZ() - player:getZ()) > 0.5
            or (body:getX() - player:getX()) ^ 2 + (body:getY() - player:getY()) ^ 2 > D.limits.takeReach ^ 2 then
        return
    end
    local Text = ProjectALife.Text
    if Client.byUid[uid] ~= nil then
        if Client.on("hostage_care") then context:addOption(Text.ui("Feed prisoner"), playerNum, Client.feed, uid) end
        return
    end
    local option = context:addOption(Text.ui("Take prisoner"), playerNum, Client.take, uid)
    if Client.count >= Client.max then option.notAvailable = true end
end

function Client.fill(playerNum, context, worldobjects, test)
    if test or type(context) ~= "table" or type(context.addOption) ~= "function" then return end
    -- menu group: functional, on by default
    local prefs = ProjectALife.MenuPrefs
    if prefs ~= nil and type(prefs.menuRows) == "function" and not prefs.menuRows() then return end
    local ok = pcall(Client.addOptions, playerNum, context, worldobjects)
    if not ok then Client.metrics.faults = Client.metrics.faults + 1 end
end

function Client.stub(uid)
    return { uid = uid, lifecycle = "active", memory = {}, stance = "careful" }
end

function Client.candidate(player, now)
    if Client.count <= 0 or not Client.on("hostage_fclick") then return nil end
    local menu, prompt = ProjectALife.TalkMenu, ProjectALife.TalkPrompt
    if menu == nil or prompt == nil then return nil end
    for uid in pairs(Client.byUid) do
        local shell = prompt.shellOf(uid, now)
        if shell ~= nil then
            local record = menu.recordFor(uid) or Client.stub(uid)
            if menu.canTalk(shell, record) and prompt.near(player, shell) then
                return { kind = "captive", uid = uid, shell = shell, record = record }
            end
        end
    end
    return nil
end

function Client.rows(win, topic)
    local hook, intents = ProjectALife.TalkRowHook, ProjectALife.TalkIntents
    local state = win.ftState
    local open = type(state) == "table" and type(state.hook) == "table" and state.hook.open or {}
    local out = {}
    if topic ~= "Personal" and topic ~= "Orders" then return out end
    for _, id in ipairs(open) do
        local def = hook.rows[id]
        if def ~= nil and def.captive == true and def.tab == topic and hook.enabled(def) then
            local choice = intents.choiceById(id)
            if choice ~= nil and #out < Client.optionsMax then out[#out + 1] = choice end
        end
    end
    Client.metrics.rows = Client.metrics.rows + #out
    return out
end

function Client.held(win)
    local state = type(win) == "table" and win.ftState or nil
    return type(state) == "table" and type(state.captive) == "table" and Client.on("hostage_fclick")
end

local Talk2 = ProjectALife.UI2Talk
local W = Talk2 ~= nil and Talk2.Window or nil
if W ~= nil and type(W.available) == "function" then
    local previousAvailable = W.available
    function W:available(topic)
        if Client.held(self) then return Client.rows(self, topic) end
        return previousAvailable(self, topic)
    end
end

if type(Events) == "table" and Events.OnFillWorldObjectContextMenu ~= nil
        and type(Events.OnFillWorldObjectContextMenu.Add) == "function" then
    Events.OnFillWorldObjectContextMenu.Add(Client.fill)
end
if type(Events) == "table" and Events.OnServerCommand ~= nil and type(Events.OnServerCommand.Add) == "function" then
    Events.OnServerCommand.Add(Client.onServerCommand)
end

return Client

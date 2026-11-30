require "ProjectALife/Core/ALifeText"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/UI2/ALifeUI2Hud"
require "ProjectALife/UI2/ALifeUI2Kit"
require "ProjectALife/UI2/ALifeUI2Tracker"
require "ProjectALife/UI2/ALifeUI2States"

ProjectALife = ProjectALife or {}

local Card = { list = {}, count = 0, sync = -1, builtMs = -1000000, refreshMs = 2000, maxRows = 2, gap = 8, feedGapHours = 20, probe = { x = 0, w = 0, h = 0 }, stats = { builds = 0, paints = 0 } }
ProjectALife.UI2CaptiveCard = Card

function Card.active()
    local States, Client = ProjectALife.UIStates, ProjectALife.CaptivesClient
    if States == nil or not States.active() or Client == nil then return false end
    return (tonumber(Client.count) or 0) > 0 and Client.on("hostage_core") == true
end

function Card.statusOf(row, hours)
    local missed = tonumber(row.missed) or 0
    if missed >= 2 then return "starving" end
    if missed == 1 then return "hungry" end
    local last = tonumber(row.lastFed)
    if last ~= nil and tonumber(hours) ~= nil and hours - last < Card.feedGapHours then return "fed" end
    return "needs"
end

function Card.statusText(key)
    local Text = ProjectALife.Text
    if key == "starving" then return Text.ui("Starving") end
    if key == "hungry" then return Text.ui("Hungry") end
    if key == "fed" then return Text.ui("Fed") end
    return Text.ui("Needs food")
end

function Card.statusRole(key)
    if key == "starving" then return "danger" end
    if key == "hungry" or key == "needs" then return "important" end
    return "textDim"
end

function Card.worldHours()
    if type(getGameTime) ~= "function" then return nil end
    local time = getGameTime()
    if time == nil or type(time.getWorldAgeHours) ~= "function" then return nil end
    return time:getWorldAgeHours()
end

function Card.nameOf(uid, index)
    local Menu, Speech = ProjectALife.TalkMenu, ProjectALife.Speech
    if Menu == nil or type(Menu.recordFor) ~= "function" or type(Menu.describe) ~= "function" then return nil end
    local record = Menu.recordFor(uid)
    if record == nil then return nil end
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    local key = Speech ~= nil and player ~= nil and type(Speech.playerKey) == "function" and Speech.playerKey(player) or nil
    local ok, _, _, _, _, _, plain = pcall(Menu.describe, record, key, index)
    if ok and type(plain) == "string" and plain ~= "" then return plain end
    return nil
end

function Card.build(sw, now)
    local Kit, Text = ProjectALife.UI2Kit, ProjectALife.Text
    local Client = ProjectALife.CaptivesClient
    local font = UIFont.Small
    local u = Kit.fontH(font)
    local pad = ProjectALife.UI2Chrome ~= nil and ProjectALife.UI2Chrome.px(8) or 8
    local uids = {}
    for uid in pairs(Client.byUid) do uids[#uids + 1] = uid end
    table.sort(uids)
    local hours = Card.worldHours()
    local list, chipMax, nameMax = {}, 0, 0
    for index, uid in ipairs(uids) do
        if index > Card.maxRows then break end
        local row = Client.byUid[uid]
        local key = Card.statusOf(row, hours)
        local entry = { name = Card.nameOf(uid, index) or Text.ui("Prisoner"), key = key, text = Card.statusText(key), role = Card.statusRole(key),
            mood = ProjectALife.UIStates.fraction(row.mood, 100) }
        entry.chipW = Kit.chipWidth(entry.text, font)
        chipMax = math.max(chipMax, entry.chipW)
        nameMax = math.max(nameMax, Kit.measure(font, entry.name))
        list[#list + 1] = entry
    end
    Card.title = string.upper(Text.ui("Prisoners"))
    Card.countText = tostring(#uids) .. "/" .. tostring(Client.max or Card.maxRows)
    local head = Card.title .. "  " .. Card.countText
    local wanted = pad * 3 + 3 + math.max(Kit.measure(font, head), nameMax + 8 + chipMax)
    local cap = math.max(120, math.floor(sw * 0.3))
    local least = pad * 3 + 3 + math.max(Kit.measure(font, head), 8 + chipMax + Kit.measure(font, "M..."))
    local w = math.max(least, math.min(cap, math.max(ProjectALife.UI2Chrome ~= nil and ProjectALife.UI2Chrome.px(200) or 200, wanted)))
    for _, entry in ipairs(list) do
        entry.nameFit = Kit.fit(font, entry.name, w - pad * 3 - 3 - 8 - entry.chipW)
    end
    Card.list, Card.count, Card.w, Card.u, Card.pad = list, #list, w, u, pad
    Card.rowH = u + 8
    Card.h = pad * 2 + u + 4 + #list * Card.rowH
    Card.sw, Card.sync, Card.builtMs = sw, Client.metrics.synced, now
    Card.stats.builds = Card.stats.builds + 1
end

function Card.place(sw, sh, now)
    local Tracker = ProjectALife.UI2Tracker
    local box = Tracker ~= nil and Tracker.hitBox or nil
    local w, h = Card.w, Card.h
    local x, y
    if box ~= nil and box.right ~= nil then
        x, y = box.right - w, box.bottom + Card.gap
        if y + h > sh - 20 then x, y = box.left - w - Card.gap, box.top end
    else
        x = sw - math.max(Tracker.px(80), math.floor(sw * 0.055)) - w
        Card.probe.x, Card.probe.w, Card.probe.h = x, w, h
        y = Tracker.place(Card.probe, sw, sh, now)
    end
    x = math.max(10, x)
    if y + h > sh - 20 then y = math.max(20, sh - 20 - h) end
    return x, y
end

function Card.paint(layer, sw, sh, dt, now)
    if not Card.active() then return end
    local Client = ProjectALife.CaptivesClient
    local every = Card.refreshMs
    local perf = ProjectALife.Perf
    if perf ~= nil and (perf.level or 0) > 0 then every = every * perf.shed("beat") end
    if Card.sync ~= Client.metrics.synced or Card.sw ~= sw or now - Card.builtMs >= every then Card.build(sw, now) end
    if Card.count == 0 then return end
    local Kit, States = ProjectALife.UI2Kit, ProjectALife.UIStates
    local K = ProjectALife.UI2Theme.skin("ui")
    local x, y = Card.place(sw, sh, now)
    local w, h, pad, u = Card.w, Card.h, Card.pad, Card.u
    local font = UIFont.Small
    local worst = K.accent
    for _, entry in ipairs(Card.list) do
        if entry.key == "starving" then worst = K.danger elseif entry.key ~= "fed" and worst ~= K.danger then worst = K.important end
    end
    Kit.rect(layer, x, y, w, h, K.panel, 0.96)
    Kit.frame(layer, x, y, w, h, K.border, 1)
    Kit.rect(layer, x, y, 3, h, worst, 1)
    local left, right = x + pad + 3, x + w - pad
    Kit.text(layer, Card.title, left, y + pad, K.textDim, 1, font)
    Kit.textRight(layer, Card.countText, right, y + pad, K.textDim, 1, font)
    local ry = y + pad + u + 4
    for _, entry in ipairs(Card.list) do
        Kit.text(layer, entry.nameFit, left, ry, K.text, 1, font)
        Kit.chip(layer, right - entry.chipW, ry - 1, u + 2, entry.text, K[entry.role], font, 1)
        States.bar(layer, left, ry + u + 3, right - left, 3, entry.mood, "normal")
        ry = ry + Card.rowH
    end
    Card.stats.paints = Card.stats.paints + 1
end

ProjectALife.UI2Hud.register("captiveCard", 42, Card.paint)

return Card

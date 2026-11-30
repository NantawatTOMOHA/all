-- The radio menu: right-click a two-way radio in your inventory (a walkie-talkie), or a placed one ([A-Life Jimmy] on
-- its square), > Call your people: a status check of every base, or per base a status check, Come to me (1, 2 or 4
-- people, or someone by name once a status check has listed them), Hold the base, Sound the alarm, Stand down and Head
-- home. The server checks the radio, the base and the range (RadioCalls.lua); a radio that's off, has no power or
-- isn't two-way shows the entry greyed with the reason. Replies come back as radio chatter over your head, one line
-- every RA.chatterGapMs.

require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/Menu"
require "ProjectALifeJimmy/Features/BaseAreas/Store"
require "ProjectALifeJimmy/Features/Residents/Residents"
require "ProjectALifeJimmy/Features/Residents/Radio"
local J = ProjectALifeJimmy
local R = J.Residents
local RA = R.radio

local RM = J.RadioMenu or { queue = {}, people = {}, nextMs = 0, colour = { 0.55, 0.85, 0.55 } }
J.RadioMenu = RM

local function tooltip(option, text)
    if ISToolTip == nil or option == nil or text == nil then return end
    local ok, tip = pcall(function() return ISToolTip:new() end)
    if not ok or tip == nil then return end
    pcall(function() tip:initialise() end)
    tip.description = text
    option.toolTip = tip
end

-- The bases this player can call: theirs, with people living there.
function RM.bases(player)
    local B = J.BaseAreas
    local who = B.who(player)
    local out = {}
    for _, base in ipairs(B.basesFor(who.key, who.faction, false)) do if base.siteId ~= nil then out[#out + 1] = base end end
    return out
end

function RM.send(player, src, args)
    local out = {}
    for k, v in pairs(src or {}) do out[k] = v end
    for k, v in pairs(args or {}) do out[k] = v end
    J.Menu.run(player, "radioCall", out)
end

-- "Call your people" and its submenu in context. src: { src = "item", itemId } or { src = "world", x, y, z }; dd: the
-- radio's DeviceData.
function RM.fill(context, player, src, dd)
    if not RA.on() then return nil end
    local option = context:addOption(J.t("ContextMenu_ALJ_Radio_Call"))
    local range, why = RA.device(dd, true)
    if range == nil then
        option.notAvailable = true
        tooltip(option, J.t(RA.deviceKeys[why] or "IGUI_ALJ_Radio_NoRadio"))
        return option
    end
    local bases = RM.bases(player)
    if #bases == 0 then
        option.notAvailable = true
        tooltip(option, J.t("IGUI_ALJ_Radio_NoBases"))
        return option
    end
    local sub = ISContextMenu:getNew(context)
    context:addSubMenu(option, sub)
    sub:addOption(J.t("ContextMenu_ALJ_Radio_StatusAll"), player, RM.send, src, { op = "status" })
    local _, px = J.call(player, "getX")
    local _, py = J.call(player, "getY")
    for _, base in ipairs(bases) do
        local d = RA.distance(base.id, px, py)
        local bo = sub:addOption(J.t("ContextMenu_ALJ_Radio_Base", base.name, math.floor(d or 0)))
        if d ~= nil and d > range then
            -- (past the radio's own range nothing helps; past the base's alone a radioman there might: the server says)
            bo.notAvailable = true
            tooltip(bo, J.t("IGUI_ALJ_Radio_OutOfRadioRange", math.floor(d), range))
        else
            local bs = ISContextMenu:getNew(sub)
            sub:addSubMenu(bo, bs)
            bs:addOption(J.t("ContextMenu_ALJ_Radio_Status"), player, RM.send, src, { op = "status", baseId = base.id })
            local co = bs:addOption(J.t("ContextMenu_ALJ_Radio_Come"))
            local cs = ISContextMenu:getNew(bs)
            bs:addSubMenu(co, cs)
            for _, n in ipairs({ 1, 2, RA.comeMax }) do
                cs:addOption(J.t(n == 1 and "ContextMenu_ALJ_Radio_ComeOne" or "ContextMenu_ALJ_Radio_ComeN", n), player, RM.send, src,
                    { op = "come", baseId = base.id, count = n })
            end
            for _, p in ipairs(RM.people[base.id] or {}) do
                cs:addOption(J.t("ContextMenu_ALJ_Radio_ComeName", p.name), player, RM.send, src, { op = "come", baseId = base.id, uid = p.uid })
            end
            if RM.people[base.id] == nil then
                local hint = cs:addOption(J.t("ContextMenu_ALJ_Radio_NamesHint"))
                hint.notAvailable = true
            end
            local tips = { hold = "IGUI_ALJ_Radio_TipHold", alarm = "IGUI_ALJ_Radio_TipAlarm", standDown = "IGUI_ALJ_Radio_TipStandDown",
                home = "IGUI_ALJ_Radio_TipHome" }
            for _, op in ipairs({ "hold", "alarm", "standDown", "home" }) do
                local o = bs:addOption(J.t("ContextMenu_ALJ_Radio_" .. op), player, RM.send, src, { op = op, baseId = base.id })
                tooltip(o, J.t(tips[op]))
            end
        end
    end
    return option
end

-- The first two-way radio among an inventory context menu's items (the game hands either items or { items = { ... } }).
function RM.radioIn(items)
    for _, v in ipairs(type(items) == "table" and items or {}) do
        local item = v
        if type(v) == "table" and type(v.items) == "table" then item = v.items[1] end
        local dd = RA.itemDevice(item)
        local _, twoWay = J.call(dd, "getIsTwoWay")
        if twoWay == true then return item, dd end
    end
    return nil
end

function RM.fillInventory(playerNum, context, items)
    if not RA.on() then return end
    local player = getSpecificPlayer(playerNum)
    local item, dd = RM.radioIn(items)
    if player == nil or item == nil then return end
    local _, id = J.call(item, "getID")
    RM.fill(context, player, { src = "item", itemId = tonumber(id) }, dd)
end

-- A placed two-way radio on the clicked square (the world menu's objects, then the square's), within reach.
function RM.worldRadio(ctx)
    local function scan(list, get)
        for i = 1, #list do
            local obj = get(list, i)
            local dd = RA.itemDevice(obj)
            local _, twoWay = J.call(dd, "getIsTwoWay")
            if twoWay == true then return obj, dd end
        end
        return nil
    end
    local obj, dd = scan(type(ctx.worldObjects) == "table" and ctx.worldObjects or {}, function(l, i) return l[i] end)
    if obj == nil then
        local _, objects = J.call(ctx.square, "getObjects")
        local _, size = J.call(objects, "size")
        local wrap = {}
        for i = 0, (tonumber(size) or 0) - 1 do wrap[#wrap + 1] = objects:get(i) end
        obj, dd = scan(wrap, function(l, i) return l[i] end)
    end
    return obj, dd
end

J.Menu.provide(42, function(ctx)
    if not RA.on() or ctx.menu == nil then return end
    local obj, dd = RM.worldRadio(ctx)
    local _, sq = J.call(obj, "getSquare")
    local _, x = J.call(sq, "getX")
    local _, y = J.call(sq, "getY")
    local _, z = J.call(sq, "getZ")
    if obj == nil or tonumber(x) == nil then return end
    local _, px = J.call(ctx.player, "getX")
    local _, py = J.call(ctx.player, "getY")
    local option = RM.fill(ctx.menu, ctx.player, { src = "world", x = x, y = y, z = z }, dd)
    if option ~= nil and not option.notAvailable and ((tonumber(px) or 0) - x - 0.5) ^ 2 + ((tonumber(py) or 0) - y - 0.5) ^ 2 > (RA.worldReach + 1) ^ 2 then
        option.notAvailable = true
        option.subOption = nil
        tooltip(option, J.t("IGUI_ALJ_Radio_TooFarFromRadio"))
    end
end)

-- ---------------------------------------------------------------- chatter
-- A reply: its lines queued (shown by RM.tick), and the people a status check listed, for Come to me by name.
function RM.chatter(player, payload)
    if type(payload) ~= "table" then return end
    if type(payload.people) == "table" then
        local byBase = {}
        for _, p in ipairs(payload.people) do
            if type(p) == "table" and p.baseId ~= nil then
                byBase[p.baseId] = byBase[p.baseId] or {}
                table.insert(byBase[p.baseId], { uid = p.uid, name = tostring(p.name) })
            end
        end
        for baseId, list in pairs(byBase) do RM.people[baseId] = list end
    end
    local lines = type(payload.lines) == "table" and payload.lines or {}
    for _, line in ipairs(lines) do
        RM.queue[#RM.queue + 1] = { player = player, text = J.shown(line) or "" }
    end
    -- the last reply heard (the release check's radio test reads it)
    RM.heard = { atMs = J.nowMs(), lines = #lines, people = type(payload.people) == "table" and #payload.people or 0 }
end

function RM.show(player, text)
    local line = J.t("IGUI_ALJ_Radio_Prefix", text)
    local c = RM.colour
    local ok = J.call(player, "addLineChatElement", line, c[1], c[2], c[3])
    if not ok then J.call(player, "setHaloNote", line, 140, 220, 140, 300) end
    J.log("radio: " .. tostring(text))
end

function RM.tick(nowMs)
    if #RM.queue == 0 then return end
    nowMs = nowMs or J.nowMs()
    if nowMs < RM.nextMs then return end
    local entry = table.remove(RM.queue, 1)
    RM.nextMs = nowMs + RA.chatterGapMs
    RM.show(entry.player or getSpecificPlayer(0), entry.text)
end

if Events ~= nil and not RM.hooked then
    RM.hooked = true
    if Events.OnFillInventoryObjectContextMenu then
        Events.OnFillInventoryObjectContextMenu.Add(function(playerNum, context, items)
            local ok, err = pcall(RM.fillInventory, playerNum, context, items)
            if not ok then J.log("radio menu failed: " .. tostring(err)) end
        end)
    end
    if Events.OnTick then Events.OnTick.Add(function() pcall(RM.tick) end) end
    if Events.OnServerCommand then
        Events.OnServerCommand.Add(function(module, command, args)
            if module ~= J.MODULE or command ~= "radioChatter" then return end
            RM.chatter(getSpecificPlayer(0), args)
        end)
    end
end

return RM

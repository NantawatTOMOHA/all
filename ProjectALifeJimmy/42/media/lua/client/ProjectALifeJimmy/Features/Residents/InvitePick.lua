-- "Come live at our base." with more than one base (client). The server asks which (Server.lua R.talkInvite) and sends
-- the bases here, nearest first, with the room each has for the crew; a menu at the mouse lists them, the ones the crew
-- doesn't fit in greyed with the reason as their tooltip. Picking one says the choice again in the conversation
-- ("Come live at Q2."), with the base riding on it (args.jimmyBase, added by the Window.send wrap below), so the answer
-- names the base in the talk window as any other reply.
require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy
local P = J.InvitePick or {}
J.InvitePick = P
P.CHOICE = "JIMMY_INVITE"
P.delayTicks = 2          -- the menu opens a couple of frames late: opened in the click's own frame, the talk window
                          -- raised by that click would cover it
P.pending = nil           -- { data, ticks } waiting for its frame
P.minGapMs = 900          -- a pick goes at least this long after the list came: A-Life refuses a second talk choice
                          -- within 800 ms (ALifeTalk's commandIntervalMs), and the menu is gone by then
P.listAt = nil            -- when the list came (J.nowMs)
P.later = nil             -- { uid, entry, atMs }: a pick held back for that gap

-- The menu line for one base of the list, and whether the crew fits there.
-- entry = { id, name, free (nil: beds unknown), why (nil: they fit), whyKey, rough (beds a comfort: how many would have no
-- free bed, and sleep rough), freeBeds (beds a comfort: the free beds, as free counts the room under the resident limit) };
-- crew: how many would come.
function P.label(entry, crew)
    local name = tostring(entry.name or "?")
    local free = tonumber(entry.free) or 0
    local why = entry.why
    if why == nil then
        local rough = tonumber(entry.rough) or 0
        if rough > 0 then return J.t("IGUI_ALJ_Residents_InvitePickRough", name, rough), true end
        if tonumber(entry.freeBeds) ~= nil then free = tonumber(entry.freeBeds) end
        return J.t(free == 1 and "IGUI_ALJ_Residents_InvitePickFree1" or "IGUI_ALJ_Residents_InvitePickFree", name, free), true
    end
    if why == "no_quarters" then return J.t("IGUI_ALJ_Residents_InvitePickNoQuarters", name), false end
    if why == "beds_unknown" then
        if type(entry.uncounted) == "string" and entry.uncounted ~= "" then return J.t("IGUI_ALJ_Residents_InvitePickUncountedIn", name, entry.uncounted), false end
        return J.t("IGUI_ALJ_Residents_InvitePickUncounted", name), false
    end
    if why == "no_beds" then return J.t("IGUI_ALJ_Residents_InvitePickNoBeds", name), false end
    if why == "full_cap" then return J.t("IGUI_ALJ_Residents_InvitePickAtCap", name), false end
    if free > 0 then return J.t("IGUI_ALJ_Residents_InvitePickShort", name, free, tonumber(crew) or 0), false end
    return J.t("IGUI_ALJ_Residents_InvitePickFull", name), false
end

-- A-Life's talk window open on uid (either look), or nil.
function P.panel(uid)
    local m = ProjectALife and ProjectALife.TalkMenu
    local panel = type(m) == "table" and m.instance or nil
    if type(panel) ~= "table" or uid == nil or tostring(panel.uid) ~= tostring(uid) then return nil end
    return panel
end

function P.choice()
    local intents = ProjectALife and ProjectALife.TalkIntents
    for _, c in ipairs(intents and type(intents.choices) == "table" and intents.choices or {}) do
        if c.id == P.CHOICE then return c end
    end
    return nil
end

-- Picked: the invite said again in the conversation on uid, for this base. False when the conversation has closed or
-- is still waiting on a reply.
function P.pick(uid, entry)
    local panel = P.panel(uid)
    local choice = P.choice()
    if panel == nil or choice == nil or type(panel.choose) ~= "function" or type(entry) ~= "table" or entry.id == nil then
        return false
    end
    if panel.waitingAt ~= nil or panel.interrupted then return false end
    local now = J.nowMs()
    if P.listAt ~= nil and now - P.listAt < P.minGapMs then
        P.later = { uid = uid, entry = entry, atMs = P.listAt + P.minGapMs }
        return true
    end
    P.later = nil
    panel.jimmyInviteBase = tostring(entry.id)
    local ok, err = pcall(panel.choose, panel, { choice = choice, spokenText = J.t("IGUI_ALJ_Residents_InviteAt", tostring(entry.name or "?")) })
    panel.jimmyInviteBase = nil
    if not ok then J.log("invite: saying the picked base failed: " .. tostring(err)) return false end
    return true
end

-- The talk window's send: the picked base goes with the invite (the server's Talk.choose wrap reads it).
function P.wrapSend(original)
    return function(self, command, args, ...)
        if command == "talkChoose" and type(args) == "table" and args.choice == P.CHOICE and type(self) == "table"
                and rawget(self, "jimmyInviteBase") ~= nil then
            args.jimmyBase = self.jimmyInviteBase
        end
        return original(self, command, args, ...)
    end
end

-- The menu for a list from the server: { uid, crew, bases = { entry... } }. Returns the menu, or nil.
function P.open(data)
    if type(data) ~= "table" or type(data.bases) ~= "table" or #data.bases == 0 or ISContextMenu == nil then return nil end
    local panel = P.panel(data.uid)
    if panel == nil then return nil end
    local num = tonumber(panel.playerNum) or 0
    local joypad = type(JoypadState) == "table" and type(JoypadState.players) == "table" and JoypadState.players[num + 1] ~= nil
    local x, y = getMouseX(), getMouseY()
    if joypad then x, y = (panel.x or 0) + (panel.width or 0) / 2, (panel.y or 0) + (panel.height or 0) / 2 end
    local menu = ISContextMenu.get(num, x, y)
    local title = menu:addOption(J.t("IGUI_ALJ_Residents_InvitePickTitle"), nil, nil)
    title.notAvailable = true
    for _, entry in ipairs(data.bases) do
        local label, fits = P.label(entry, data.crew)
        local option = menu:addOption(label, data.uid, function(uid) P.pick(uid, entry) end)
        if not fits then
            option.notAvailable = true
            if type(entry.whyKey) == "string" and ISToolTip ~= nil then
                local tip = ISToolTip:new()
                tip:initialise()
                tip:setVisible(false)
                tip.description = J.t(entry.whyKey)
                option.toolTip = tip
            end
        end
    end
    if joypad and type(setJoypadFocus) == "function" then
        menu.mouseOver = 1
        pcall(setJoypadFocus, num, menu)
    end
    return menu
end

-- From the server (or straight from Server.lua in single player): opened a couple of frames later.
function P.receive(data)
    if type(data) ~= "table" then return end
    P.pending = { data = data, ticks = P.delayTicks }
    P.listAt, P.later = J.nowMs(), nil
end

function P.tick()
    local l = P.later
    if l ~= nil and J.nowMs() >= l.atMs then
        P.later = nil
        P.pick(l.uid, l.entry)
    end
    local p = P.pending
    if p == nil then return end
    p.ticks = p.ticks - 1
    if p.ticks > 0 then return end
    P.pending = nil
    local ok, err = pcall(P.open, p.data)
    if not ok then J.log("invite: the base list failed: " .. tostring(err)) end
end

if Events ~= nil then
    if Events.OnTick ~= nil then Events.OnTick.Add(P.tick) end
    if Events.OnServerCommand ~= nil then
        Events.OnServerCommand.Add(function(module, command, args)
            if module == J.MODULE and command == "invitePick" then P.receive(args) end
        end)
    end
end

J.addInstaller("residents", function()
    if not J.enabled("residents") or J.resolve("ProjectALife.TalkMenu.Window") == nil then return J.NOTHING_TO_INSTALL end
    J.wrap("residents", "ProjectALife.TalkMenu.Window", "send", P.wrapSend)
end)

return P

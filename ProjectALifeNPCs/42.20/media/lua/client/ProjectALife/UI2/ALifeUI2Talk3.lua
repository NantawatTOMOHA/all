require "ProjectALife/Core/ALifeText"
require "ProjectALife/Talk/ALifeTalk3"
require "ProjectALife/UI2/ALifeUI2Talk3Lines"
require "ProjectALife/UI2/ALifeUI2Theme"
require "ProjectALife/UI2/ALifeUI2Kit"
require "ProjectALife/UI2/ALifeUI2Hud"
require "ProjectALife/UI2/ALifeUI2Talk"
require "ProjectALife/UI2/ALifeUI2TalkPool"
require "ProjectALife/UI2/ALifeUI2TalkHook"

ProjectALife = ProjectALife or {}

local C = { shotAt = nil, metrics = { closed = 0, locked = 0 } }
ProjectALife.UI2Talk3 = C

local T3 = ProjectALife.Talk3
local Talk2 = ProjectALife.UI2Talk
local Pool = ProjectALife.UI2TalkPool
local Kit = ProjectALife.UI2Kit

C.stays = { graceMs = 2500, contactTiles = 2.5, shotTiles = 14 }

function C.stayOn()
    local ex = ProjectALife.Experiments
    return ex ~= nil and type(ex.enabled) == "function" and ex.enabled("talk_window_stays") == true
end

function C.guardOn()
    local ex = ProjectALife.Experiments
    return ex ~= nil and type(ex.enabled) == "function" and ex.enabled("talk_close_guard") == true
end

function C.foreignBody(z)
    if type(z.hasModData) ~= "function" or z:hasModData() ~= true or type(z.getModData) ~= "function" then return false end
    local data = z:getModData()
    if type(data) ~= "table" then return false end
    for _ in pairs(data) do return true end
    return false
end

function C.marked(z)
    if type(z.hasModData) == "function" and z:hasModData() == true and type(z.getModData) == "function" then
        local data = z:getModData()
        if type(data) == "table" and (data.ProjectALifeOwned == true or data.ProjectALifeActor == true
                or (type(data.ProjectALifeUID) == "string" and data.ProjectALifeUID ~= "")) then return true end
    end
    if type(z.getVariableString) == "function" then
        local uid = z:getVariableString("ALifeUID")
        if uid ~= nil and uid ~= "" then return true end
    end
    return false
end

function C.threatens(z, player, partner, distSq)
    if not C.stayOn() then return true end
    if partner ~= nil and z == partner then return false end
    if C.marked(z) then return false end
    if ProjectALife.ForeignAllies ~= nil and ProjectALife.ForeignAllies.is(z) then return false end
    if type(z.isFakeDead) == "function" and z:isFakeDead() == true then return false end
    if C.guardOn() and C.foreignBody(z) and not (type(z.getTarget) == "function" and z:getTarget() == player) then return false end
    local contact = C.stays.contactTiles
    if distSq <= contact * contact then return true end
    if type(z.getTarget) == "function" then return z:getTarget() == player end
    return true
end

function C.zombiesNear(player, partner)
    if player == nil or type(getCell) ~= "function" then return 0 end
    local cell = getCell()
    if cell == nil or type(cell.getZombieList) ~= "function" then return 0 end
    local list = cell:getZombieList()
    if list == nil or type(list.size) ~= "function" or type(list.get) ~= "function" then return 0 end
    local px, py, pz = player:getX(), player:getY(), math.floor(player:getZ() + 0.01)
    local r = T3.numbers.interruptZombieTiles
    local speech = ProjectALife.Speech
    local count = 0
    C.lastThreat = nil
    for index = 0, list:size() - 1 do
        local z = list:get(index)
        if z ~= nil then
            local dx, dy = z:getX() - px, z:getY() - py
            if dx * dx + dy * dy <= r * r and math.floor(z:getZ() + 0.01) == pz and z:isDead() ~= true
                    and C.threatens(z, player, partner, dx * dx + dy * dy) then
                local uid = speech ~= nil and speech.variable(z, "ALifeUID") or nil
                if uid == nil or tostring(uid) == "" then count = count + 1; C.lastThreat = z end
            end
        end
    end
    return count
end

function C.onSound(x, y, z, radius, volume, source)
    if Talk2.active == nil or not T3.on("talk3_interrupt") then return end
    local player = getSpecificPlayer(0)
    if player == nil or type(x) ~= "number" or type(y) ~= "number" then return end
    local dx, dy = x - player:getX(), y - player:getY()
    local dist = math.sqrt(dx * dx + dy * dy)
    if C.guardOn() and dist > C.stays.shotTiles then return end
    if T3.isShot(dist, radius) then C.shotAt = Kit.now() end
end

if type(Events) == "table" and Events.OnWorldSound ~= nil and type(Events.OnWorldSound.Add) == "function" then
    Events.OnWorldSound.Add(C.onSound)
end

function C.watch(win, now)
    if win.failed ~= nil or win.t3Closing ~= nil then return nil end
    if now < (win.t3NextAt or 0) then return nil end
    win.t3NextAt = now + T3.numbers.interruptCheckMs
    if C.stayOn() then
        if win.t3Opened ~= nil and now - win.t3Opened < C.stays.graceMs then return nil end
        if C.shotAt ~= nil and win.t3Opened ~= nil and C.shotAt < win.t3Opened then C.shotAt = nil end
    end
    local sample = { zombies = C.zombiesNear(win.player, win.shell), shotAgeMs = C.shotAt ~= nil and now - C.shotAt or nil }
    local reason = T3.threat(sample)
    if reason == nil then return nil end
    win.t3Closing, win.t3StatusAt = reason, now
    win.closeWhy = "threat:" .. tostring(reason) .. " zombies=" .. tostring(sample.zombies) .. " shotAgeMs=" .. tostring(sample.shotAgeMs)
    T3.metrics.interrupts = T3.metrics.interrupts + 1
    C.metrics.closed = C.metrics.closed + 1
    win:close()
    return reason
end

if Talk2 ~= nil and Talk2.Window ~= nil then
    C.previousUpdate = Talk2.Window.update

    function Talk2.Window.update(self)
        C.previousUpdate(self)
        if self.t3Opened == nil then self.t3Opened = Kit.now() end
        if T3.on("talk3_interrupt") and not (self.ux ~= nil and self.ux.closing ~= nil) then C.watch(self, Kit.now()) end
    end

    C.previousStatus = Talk2.statusText

    function Talk2.statusText(win, now)
        if win.t3Closing ~= nil and win.t3StatusAt ~= nil and now - win.t3StatusAt < T3.numbers.interruptStatusMs then
            return { text = string.upper(ProjectALife.Text.ui("Not now")), color = Talk2.theme().c.amber }
        end
        return C.previousStatus(win, now)
    end
end

C.closeLog = { cap = 40, lines = 0, by = {} }

function C.whyOn()
    local ex = ProjectALife.Experiments
    return ex ~= nil and type(ex.enabled) == "function" and ex.enabled("talk_close_why") == true
end

function C.threatBody(z, player)
    local out = {}
    if type(z.getOutfitName) == "function" then out[#out + 1] = "outfit=" .. tostring(z:getOutfitName()) end
    if type(z.getTarget) == "function" then out[#out + 1] = "targetsMe=" .. tostring(z:getTarget() == player) end
    if type(z.hasModData) == "function" then out[#out + 1] = "modData=" .. tostring(z:hasModData()) end
    if player ~= nil then
        local dx, dy = z:getX() - player:getX(), z:getY() - player:getY()
        out[#out + 1] = "dist=" .. tostring(math.floor(math.sqrt(dx * dx + dy * dy) * 10) / 10)
    end
    return " body[" .. table.concat(out, " ") .. "]"
end

function C.threatText(z, player)
    if z == nil then return "" end
    local ok, text = pcall(C.threatBody, z, player)
    if ok then return text end
    return ""
end

function C.noteClose(win)
    local now = Kit.now()
    local why = win.closeWhy
    if why == nil and win.failed ~= nil then why = "failed" end
    if why == nil then why = "other" end
    local stop = string.find(why, " ", 1, true)
    local key = stop ~= nil and string.sub(why, 1, stop - 1) or why
    local log = C.closeLog
    log.by[key] = (log.by[key] or 0) + 1
    if log.lines >= log.cap then return end
    log.lines = log.lines + 1
    local age = win.t3Opened ~= nil and (now - win.t3Opened) or -1
    local text = "talk closed why=" .. why .. " ageMs=" .. tostring(age) .. " npc=" .. tostring(win.uid)
    if string.sub(key, 1, 6) == "threat" then text = text .. C.threatText(C.lastThreat, win.player) end
    print("[ALIFE-UI2] " .. text)
    local box = ProjectALife.BlackBox
    local plus = ProjectALife.BlackBoxPlus
    if box ~= nil and box.enabled == true and plus ~= nil and type(plus.record) == "function" then pcall(plus.record, now, text) end
end

if Talk2 ~= nil and Talk2.Window ~= nil then
    C.previousClose = Talk2.Window.close

    function Talk2.Window.close(self)
        local fading = self.ux ~= nil and self.ux.closing ~= nil
        local result = C.previousClose(self)
        local deferred = not fading and self.ux ~= nil and self.ux.closing ~= nil and self.ux.hard ~= true
        if deferred then
            if self.closeWhyFirst == nil then self.closeWhyFirst = self.closeWhy end
        elseif self.closeNoted ~= true and C.whyOn() then
            self.closeNoted = true
            if self.closeWhyFirst ~= nil then self.closeWhy = self.closeWhyFirst end
            pcall(C.noteClose, self)
        end
        return result
    end
end

function C.paintFocus(layer, sw, sh, dt, now)
    local win = Talk2.active
    if win == nil or not T3.on("talk3_focus") or win.failed ~= nil or not win:isVisible() then return end
    if win.ux ~= nil and win.ux.closing ~= nil then return end
    local strength = T3.focusStrength(now - (win.t3Opened or now), Kit.animated())
    Kit.vignette(layer, sw, sh, ProjectALife.UI2Theme.skin("talk").black, strength)
end

ProjectALife.UI2Hud.register("talkFocus", 9, C.paintFocus)

function C.addLocked(win, list, tab)
    if not T3.on("talk3_locked") then return list end
    local state = win.ftState
    local ids = type(state) == "table" and type(state.hook) == "table" and state.hook.locked or nil
    if type(ids) ~= "table" then return list end
    local Hook = ProjectALife.TalkRowHook
    local visible = ProjectALife.FactionTalkData.limits.visible
    local locked = 0
    local present = {}
    for _, row in ipairs(list) do
        present[row.id] = true
        if row.locked == true then locked = locked + 1 end
    end
    for _, id in ipairs(ids) do
        local def = Hook.rows[id]
        if def ~= nil and def.tab == tab and #list < visible and locked < T3.numbers.lockedMax and not present["LOCK_" .. id] and not present[id] then
            list[#list + 1] = Pool.lockedRow(id, def)
            locked = locked + 1
            C.metrics.locked = C.metrics.locked + 1
        end
    end
    return list
end

if Pool ~= nil and Pool.on ~= nil then
    C.previousTalk, C.previousOrders = Pool.talk, Pool.orders

    function Pool.talk(win, previous)
        return C.addLocked(win, C.previousTalk(win, previous), "Personal")
    end

    function Pool.orders(win, previous)
        return C.addLocked(win, C.previousOrders(win, previous), "Orders")
    end
end

return C

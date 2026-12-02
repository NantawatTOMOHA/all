RealLimbsKick = RealLimbsKick or {}
local K = RealLimbsKick
local kickAt, kicker

if LuaEventManager and LuaEventManager.AddEvent then
    LuaEventManager.AddEvent("OnRealLimbsBody")
    LuaEventManager.AddEvent("OnRealLimbsKickKey")
    LuaEventManager.AddEvent("OnRealLimbsHit")
    LuaEventManager.AddEvent("OnRealLimbsCorpse")
    LuaEventManager.AddEvent("OnRealLimbsLetGo")
    LuaEventManager.AddEvent("OnRealLimbsThud")
    local hits = Events.OnRealLimbsHit
    if hits and hits.Add and not hits.realLimbsHeard then
        local add = hits.Add
        hits.Add = function(fn)
            if RealLimbs_hitHeard then RealLimbs_hitHeard() end
            return add(fn)
        end
        hits.realLimbsHeard = true
    end
end

local function shut(a, b)
    if not a or not b or a == b then return false end

    return a:isWallTo(b) or b:isWallTo(a) or (a:isDoorTo(b) or b:isDoorTo(a)) and (a:isDoorBlockedTo(b) or b:isDoorBlockedTo(a))
        or (a:isWindowTo(b) or b:isWindowTo(a)) and (a:isWindowBlockedTo(b) or b:isWindowBlockedTo(a))
end
local function blocked(p, z)
    local cell, a, b = getCell(), p:getCurrentSquare(), z:getCurrentSquare()
    if not a or not b or a == b then return false end
    local mx, my = math.floor((p:getX() + z:getX()) / 2), math.floor((p:getY() + z:getY()) / 2)
    local m = cell:getGridSquare(mx, my, a:getZ())
    if not m or m == a or m == b then return shut(a, b) end
    return shut(a, m) or shut(m, b)
end

local function inFront(p, reach)
    local f = p:getForwardDirection()
    local best, bestD
    local list = getCell():getZombieList()
    for i = 0, list:size() - 1 do
        local z = list:get(i)
        local dx, dy = z:getX() - p:getX(), z:getY() - p:getY()
        local d = math.sqrt(dx * dx + dy * dy)
        if d > 0.01 and d < reach and math.abs(z:getZ() - p:getZ()) < 0.5 and (dx * f:getX() + dy * f:getY()) / d > 0.64 and (not bestD or d < bestD) and not blocked(p, z) then
            best, bestD = z, d
        end
    end
    return best
end

local function keyPlayer()
    local n = getNumActivePlayers and getNumActivePlayers() or 1
    if n > 1 then
        for i = 0, n - 1 do
            local p = getSpecificPlayer(i)
            if p and p:getJoypadBind() == -1 then return p end
        end
    end
    return getPlayer()
end

function K.kick(p, charge)
    if not RealLimbs_kick or isClient() or not p or p:isDead() or p:getVehicle() or p:isSitOnGround() or p:isAsleep()
        or p:isRunning() or p:isSprinting() then return false end
    local snap = (charge and RealLimbs_kickCharged) and RealLimbs_kickCharged(p, charge) or RealLimbs_kick(p)
    if snap and snap >= 0 then kickAt, kicker = getTimestampMs() + snap * 1000, p end
    return true
end
local ourKick = K.kick

local function handOff()
    if not (RealLimbs_kickByAddon and RealLimbs_kickByAddon()) then return nil end
    if RealLimbs_kickToAddon and RealLimbs_kickToAddon() then return "event" end
    if K.kick ~= ourKick then return "replaced" end
    return nil
end

Events.OnTick.Add(function()
    if not kickAt or getTimestampMs() < kickAt then return end
    kickAt = nil
    local p = kicker or getPlayer()
    kicker = nil
    local z = p and inFront(p, 1.7)
    if z and RealLimbs_kickHit then RealLimbs_kickHit(z, p) end
end)

local MOUSE = 10000
local FILE = "RealLimbs_kick.txt"
local function kickBind() return RealLimbsSettings and RealLimbsSettings.kickKey end

local function modsDown()
    local s = isShiftKeyDown()
    local c = not s and isCtrlKeyDown()
    return s, c, not s and not c and isAltKeyDown()
end

local function readMods()
    local b = kickBind()
    if not b then return end
    local ok, f = pcall(getFileReader, FILE, false)
    local line = ok and f and f:readLine()
    if ok and f then f:close() end
    local key, s, c, a = string.match(line or "", "^(%d+) ([01]) ([01]) ([01])")
    local same = key ~= nil and tonumber(key) == tonumber(b.key)
    b.shift, b.ctrl, b.alt = same and s == "1", same and c == "1", same and a == "1"
end

local function writeMods(b)
    local f = getFileWriter(FILE, true, false)
    if not f then return end
    local function d(v) return v and "1" or "0" end
    f:write(tostring(tonumber(b.key) or 0) .. " " .. d(b.shift) .. " " .. d(b.ctrl) .. " " .. d(b.alt) .. "\r\n")
    f:close()
end

if PZAPI and PZAPI.ModOptions and PZAPI.ModOptions.load and PZAPI.ModOptions.save then
    local load, save = PZAPI.ModOptions.load, PZAPI.ModOptions.save
    function PZAPI.ModOptions:load(...)
        local r = load(self, ...)
        pcall(readMods)
        return r
    end

    local said = false
    local function setAside(mo)
        local out = {}
        local data = mo.Data or {}
        for i = #data, 1, -1 do
            local options = data[i]
            if type(options) ~= "table" or options.modOptionsID == nil then
                table.insert(out, { list = data, i = i, v = table.remove(data, i), mod = "?" })
            elseif type(options.data) == "table" then
                for j = #options.data, 1, -1 do
                    local o = options.data[j]
                    if type(o) ~= "table" or (o.getValue ~= nil and (o.type == nil or o.id == nil)) then
                        table.insert(out, { list = options.data, i = j, v = table.remove(options.data, j), mod = options.modOptionsID })
                    end
                end
            end
        end
        if #out > 0 and not said then
            said = true
            print("[RealLimbs] options: an option of " .. tostring(out[1].mod) .. " has no type or id: left out of the save so the rest saves")
        end
        return out
    end
    local function putBack(out)
        for k = #out, 1, -1 do table.insert(out[k].list, out[k].i, out[k].v) end
    end
    function PZAPI.ModOptions:save(...)
        local b = kickBind()
        local oldKey = b and b.key
        local aside = setAside(self)
        local ok, r = pcall(save, self, ...)
        putBack(aside)
        if not ok then error(r, 0) end
        local e = b and b.element
        if e then
            local alt = e.alt
            if alt == nil and e.keyCode == oldKey and e.shift == b.shift and e.ctrl == b.ctrl then alt = b.alt end
            b.shift, b.ctrl, b.alt = e.shift == true, e.ctrl == true, alt == true
            pcall(writeMods, b)
        end
        return r
    end
end

if ISSetKeybindDialog and MainOptions and ISSetKeybindDialog.onMouseButtonDown then
    local mouseDown = ISSetKeybindDialog.onMouseButtonDown
    function ISSetKeybindDialog:onMouseButtonDown(btn, ...)
        local b = kickBind()
        if not (self.isModBind and b and self.keybindName == b.name) then return mouseDown(self, btn, ...) end
        MainOptions.keyPressHandler(MOUSE + btn, modsDown())
    end
end

local function matches(key)
    local b = kickBind()
    if not b or key == nil or key == 0 or key ~= b:getValue() then return false end
    if (b.shift and not isShiftKeyDown()) or (b.ctrl and not isCtrlKeyDown()) or (b.alt and not isAltKeyDown()) then return false end

    if (ISChat and ISChat.focused) or (RealLimbs_typing and RealLimbs_typing()) then return false end
    return true
end

local chargeFrom
local canCharge = Events.OnKeyStartPressed ~= nil
local function chargeTime() return canCharge and RealLimbs_kickCharge and RealLimbs_kickCharge() or 0 end
local function startCharge(key)
    if key < MOUSE and chargeTime() > 0 and matches(key) and not handOff() then chargeFrom = getTimestampMs() end
end
local function pressed(key)
    if not matches(key) then chargeFrom = nil return end
    local to = handOff()
    if to then
        chargeFrom = nil
        local p = keyPlayer()
        if not p then return end
        if to == "event" then triggerEvent("OnRealLimbsKickKey", p) else K.kick(p, 1) end
        return
    end
    local t, charge = chargeTime(), 1
    if key < MOUSE and t > 0 then charge = chargeFrom and math.min(1, (getTimestampMs() - chargeFrom) / (t * 1000)) or 0 end
    chargeFrom = nil
    K.kick(keyPlayer(), charge)
end

function RealLimbs_kickCharge(player)
    if not chargeFrom then return nil end
    local t = chargeTime()
    if t <= 0 then return 1 end
    return math.min(1, (getTimestampMs() - chargeFrom) / (t * 1000))
end

if Events.OnKeyStartPressed then Events.OnKeyStartPressed.Add(startCharge) end
Events.OnKeyPressed.Add(pressed)
Events.OnTick.Add(function()
    if not chargeFrom then return end
    local p = keyPlayer()
    if not p or getTimestampMs() - chargeFrom > 5000 then chargeFrom = nil return end
    if RealLimbs_kickAddonBusy and RealLimbs_kickAddonBusy() then return end
    local slow = RealLimbs_kickChargeSlow and RealLimbs_kickChargeSlow() or 0
    if slow > 0 then
        p:setSlowFactor(slow)
        p:setSlowTimer(0.2)
    end
end)
if Events.OnRightMouseDown then Events.OnRightMouseDown.Add(function() pressed(MOUSE + 1) end) end


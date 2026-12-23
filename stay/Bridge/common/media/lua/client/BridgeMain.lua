
















if BridgeLog ~= nil and BridgeLog.on() then print("[Bridge] main loaded v225") end


local CFG = {}
CFG.START_AXE = { condition = 10, head = 10, sharpness = 0.6 }


CFG.SPAWN_SPEAK_GRACE = 5 * 60

Bridge = Bridge or {}

function Bridge.sharedReader(name)
    return getModStorage():reader(name)
end

function Bridge.sharedWriter(name)
    return getModStorage():writer(name)
end

function Bridge.sharedAppender(name)
    return getModStorage():appender(name)
end

local BridgeKeep = Bridge
Bridge.CFG = CFG

local bridgeRestoredLogged = false

local function keepBridge()
    if Bridge == nil then
        Bridge = BridgeKeep
        if not bridgeRestoredLogged then
            bridgeRestoredLogged = true
            print("[Bridge] global Bridge was nil; restored")
        end
    end
end

if BridgeData ~= nil then BridgeData.keepBridge = keepBridge end

Events.OnInitGlobalModData.Add(keepBridge)
Events.OnGameStart.Add(keepBridge)
Events.OnCreatePlayer.Add(keepBridge)
Events.OnTickEvenPaused.Add(keepBridge)
Events.OnTick.Add(keepBridge)
Events.OnSave.Add(keepBridge)
Events.OnPlayerUpdate.Add(keepBridge)
Events.OnZombieUpdate.Add(keepBridge)

Bridge.body = nil
Bridge.kind = nil
Bridge.follow = false
Bridge.mode = "follow"
Bridge.pose = nil
Bridge.target = nil
Bridge.ack = 0
Bridge.cmdWaitUntil = 0
Bridge.tick = 0





Bridge.time = 0
Bridge.prevTime = 0
Bridge.dt = 1
Bridge.lastPath = 0
Bridge.manualUpdate = false
Bridge.result = "loaded"
Bridge.skipped = false
Bridge.zombieTicks = 0
Bridge.bodyAiAt = 0
Bridge.idleSince = 0
Bridge.armedIdleSince = 0
Bridge.checked = setmetatable({}, { __mode = "k" })
Bridge.stash = nil
Bridge.stashAt = 0
Bridge.walkSpy = nil
Bridge.walk60 = 0
Bridge.red60 = 0
Bridge.stuckCount = 0
Bridge.wornSeen = nil
Bridge.itemsSeen = nil
Bridge.itemsCheckedTick = nil
Bridge.enginePosX = nil
Bridge.enginePosY = nil
Bridge.engineAcc = 0
Bridge.engineWalk = 0
Bridge.holdPos = nil
Bridge.nextIdleAnim = 0
Bridge.nextArmedIdleAnim = 0
Bridge.scareStopped = 0
Bridge.hiddenSince = nil
Bridge.speakGraceUntil = 0
Bridge.speechLines = {}
Bridge.subtitleLines = {}
Bridge.parked = false
Bridge.mp = false
Bridge.spawnAsked = nil
Bridge.creating = nil
Bridge.askedId = nil
Bridge.askedNext = nil
Bridge.lostId = nil
Bridge.lostSince = nil
Bridge.lostNext = nil
Bridge.lostTries = 0
Bridge.lostCall = nil
Bridge.panicSaved = nil
Bridge.seenIds = {}
Bridge.lastScare = -9999
Bridge.scareCount = 0
Bridge.othersNear = 0
Bridge.bodySeen = false
Bridge.respawnAt = nil
Bridge.touched = {}
Bridge.released = nil
Bridge.releasedTick = 0
Bridge.releasedByCommand = false
Bridge.groundTicks = 0
Bridge.floorStuck = 0
Bridge.floorTier = 0
Bridge.lastAsn = ""
Bridge.hitRestore = nil



Bridge.mortal = false
Bridge.hitClean = nil
Bridge.copyHit = {}
Bridge.wornTypes = nil
Bridge.world = nil
Bridge.seen = {}
Bridge.looks = {}
Bridge.bridgeOn = false
Bridge.bridgeCheckTick = -9999
Bridge.diagOn = false
Bridge.eventsOn = false
Bridge.eventBuf = {}
Bridge.warnAt = {}
Bridge.startTick = nil
Bridge.homeParked = false
Bridge.sleepParked = nil
Bridge.claimParked = nil
Bridge.gotData = false
Bridge.leaveAt = nil
Bridge.leaveTries = nil
Bridge.rebuildSnap = nil
Bridge.GENDER_SWAP_COOLDOWN = BridgeData.GENDER_SWAP_COOLDOWN or 60
Bridge.GENDER_COMBAT_GRACE = BridgeData.GENDER_COMBAT_GRACE or 15
Bridge.genderCooldownUntil = 0
Bridge.genderNoticeText = nil
Bridge.genderNoticeUntil = 0

CFG.IN_FILE = "bridge/in.txt"
CFG.OUT_FILE = "bridge/out.txt"
Bridge.outFile = CFG.OUT_FILE


Bridge.errBuf = Bridge.errBuf or {}
CFG.ERR_BUF_MAX = 50

local errIngameTick = -1
local errIngameText = "-"

local function errIngame()
    local gt = getGameTime()
    return string.format("Y%d M%d D%d %02d:%02d", gt:getYear(), gt:getMonth() + 1, gt:getDay(), gt:getHour(), gt:getMinutes())
end

local function errIngameStamp()
    local tick = tonumber(Bridge.tick) or 0
    if tick == errIngameTick then return errIngameText end
    local ok, text = pcall(errIngame)
    if ok and type(text) == "string" then errIngameText = text end
    errIngameTick = tick
    return errIngameText
end

function Bridge.pushError(source, msg, sig)
    if msg == nil then return end
    source = tostring(source or "?")
    msg = tostring(msg)
    if sig == nil then sig = msg end
    sig = tostring(sig)
    local tick = tonumber(Bridge.tick) or 0
    local buf = Bridge.errBuf
    for i = 1, #buf do
        local rec = buf[i]
        if rec.source == source and rec.sig == sig then
            rec.count = (rec.count or 1) + 1
            rec.last_tick = tick
            table.remove(buf, i)
            buf[#buf + 1] = rec
            return
        end
    end
    local lineCount = 1
    for _ in string.gmatch(msg, "\n") do lineCount = lineCount + 1 end
    buf[#buf + 1] = {
        source = source, msg = msg, sig = sig, text = msg,
        count = 1, first_tick = tick, last_tick = tick, ingame = errIngameStamp(),
        line_count = lineCount, bytes = #msg,
    }
    while #buf > CFG.ERR_BUF_MAX do table.remove(buf, 1) end
    local total = 0
    for i = 1, #buf do total = total + (buf[i].bytes or #(buf[i].msg or "")) end
    while #buf > 1 and total > (CFG.ERR_BUF_BYTES or 65536) do
        local gone = table.remove(buf, 1)
        total = total - (gone.bytes or #(gone.msg or ""))
    end
end

function Bridge.logError(source, msg, sig)
    pcall(Bridge.pushError, source, msg, sig)
end

CFG.ERR_FEED_MAX = 20
CFG.ERR_FEED_LINES = 6
CFG.ERR_FEED_CHARS = 400
CFG.ERR_RAW = "auto"
CFG.ERR_BUF_BYTES = 65536
CFG.ERR_REPORT_BYTES = 24576

function Bridge.isSwmError(msg)
    if type(msg) ~= "string" then return false end
    if string.find(msg, "MOD:Stay With Me", 1, true) then return true end
    if string.find(msg, "mods/Bridge", 1, true) then return true end
    if string.find(msg, "mods\\Bridge", 1, true) then return true end
    return false
end

local function isSpaceByte(b)
    return b == 32 or (b ~= nil and b >= 9 and b <= 13)
end

function Bridge.cleanLuaError(text, full)
    if type(text) ~= "string" then return nil end
    if full == true then
        local norm = string.gsub(text, "\r\n", "\n")
        norm = string.gsub(norm, "\r", "\n")
        local out = {}
        for line in string.gmatch(norm .. "\n", "(.-)\n") do
            local b1, b2, b3, b4 = string.byte(line, 1, 4)
            local skip = false
            if not string.find(line, "%S") then
                skip = true
            elseif b1 == 45 and b2 == 45 and b3 == 45 and b4 == 45 then
                skip = true
            end
            if not skip then
                if string.find(line, "\t", 1, true) then line = string.gsub(line, "\t", "  ") end
                line = string.gsub(line, "%s+$", "")
                if line ~= "" then out[#out + 1] = line end
            end
        end
        if #out == 0 then return nil end
        return table.concat(out, "\n")
    end
    local out = {}
    local capLines = CFG.ERR_FEED_LINES or 6
    local pos, len = 1, #text
    while pos <= len and #out < capLines do
        local nl = string.find(text, "\n", pos, true)
        local line = nl and string.sub(text, pos, nl - 1) or string.sub(text, pos)
        pos = nl and (nl + 1) or (len + 1)
        if string.find(line, "\t", 1, true) then line = string.gsub(line, "\t", "  ") end
        if isSpaceByte(string.byte(line, #line)) then line = string.gsub(line, "%s+$", "") end
        local b1, b2, b3, b4 = string.byte(line, 1, 4)
        if not string.find(line, "%S") then
        elseif b1 == 45 and b2 == 45 and b3 == 45 and b4 == 45 then
        elseif line == "STACK TRACE" then
        elseif string.find(line, "dumping Lua stack trace", 1, true) then
        else
            if isSpaceByte(b1) then line = string.gsub(line, "^%s+", "") end
            if line ~= "" then out[#out + 1] = line end
            if #out >= capLines then break end
        end
    end
    if #out == 0 then return nil end
    local msg = table.concat(out, " | ")
    local cap = CFG.ERR_FEED_CHARS or 400
    if #msg > cap then msg = msg:sub(1, cap) .. "..." end
    return msg
end

local function errCount()
    return tonumber(getLuaDebuggerErrorCount()) or 0
end

local function errList()
    return getLuaDebuggerErrors()
end

local function errSize(list)
    return tonumber(list:size()) or 0
end

local function errAt(list, i)
    return list:get(i)
end

function Bridge.feedLuaErrors()
    if type(getLuaDebuggerErrorCount) ~= "function" then return end
    if type(getLuaDebuggerErrors) ~= "function" then return end
    local count = 0
    local list = nil
    local okCount, vCount = pcall(errCount)
    if okCount then count = vCount end
    local okList, vList = pcall(errList)
    if okList then list = vList end
    if list == nil then return end
    local size = 0
    local okSize, vSize = pcall(errSize, list)
    if okSize then size = vSize end
    if count <= 0 then count = size end
    local seen = Bridge.errSeen
    if seen == nil then
        Bridge.errSeen = 0
        seen = 0
    end
    if count < seen then seen = 0 end
    if count <= seen then
        Bridge.errSeen = count
        return
    end
    if size <= 0 then
        Bridge.errSeen = count
        return
    end
    local maxNew = CFG.ERR_FEED_MAX or 20
    local fresh = count - seen
    if fresh > maxNew then fresh = maxNew end
    if fresh > size then fresh = size end
    local firstIndex = size - fresh
    local raw = CFG.ERR_RAW or "auto"
    if raw == "summary" then
        for k = fresh, 1, -1 do
            local ok, text = pcall(errAt, list, size - k)
            if not ok then text = nil end
            local msg = Bridge.cleanLuaError(text)
            if msg ~= nil and Bridge.isSwmError(msg) then
                Bridge.logError("lua", msg)
            end
        end
        Bridge.errSeen = count
        return
    end
    local entries = {}
    for idx = firstIndex, size - 1 do
        local ok, text = pcall(errAt, list, idx)
        entries[idx] = ok and text or nil
    end
    local function isFragment(text)
        if type(text) ~= "string" then return false end
        if string.find(text, "^Caused by:") then return true end
        if string.find(text, "^Callframe at:") then return true end
        if string.find(text, "java.lang.RuntimeException: attempted index:") then return true end
        if string.find(text, "^at se%.krka") then return true end
        return false
    end
    local function sigOf(full)
        local sig = nil
        for line in string.gmatch(full, "(.-)\n") do
            if line ~= "" then sig = line break end
        end
        if sig == nil then sig = full end
        local java = string.match(full, "java%.lang%.[^\n]+")
        if java ~= nil then sig = sig .. "|" .. java end
        return sig
    end
    local consumed = {}
    local swmFound = false
    for idx = firstIndex, size - 1 do
        if not consumed[idx] then
            local text = entries[idx]
            if type(text) == "string" and Bridge.isSwmError(text) then
                swmFound = true
                local parts = { text }
                consumed[idx] = true
                local back = 0
                local j = idx - 1
                while j >= firstIndex and back < 2 do
                    if entries[j] ~= nil and not consumed[j] and isFragment(entries[j]) then
                        table.insert(parts, 1, entries[j])
                        consumed[j] = true
                        back = back + 1
                        j = j - 1
                    else
                        break
                    end
                end
                local fwd = 0
                local k2 = idx + 1
                while k2 < size and fwd < 3 do
                    if entries[k2] ~= nil and not consumed[k2] and isFragment(entries[k2]) then
                        parts[#parts + 1] = entries[k2]
                        consumed[k2] = true
                        fwd = fwd + 1
                        k2 = k2 + 1
                    else
                        break
                    end
                end
                local joined = table.concat(parts, "\n")
                local full = Bridge.cleanLuaError(joined, true) or joined
                Bridge.logError("lua", full, sigOf(full))
            end
        end
    end
    if raw == "all" or swmFound then
        for idx = firstIndex, size - 1 do
            if not consumed[idx] then
                local text = entries[idx]
                if type(text) == "string" and not Bridge.isSwmError(text) then
                    local full = Bridge.cleanLuaError(text, true) or text
                    Bridge.logError("lua:other", full, sigOf(full))
                end
            end
        end
    end
    Bridge.errSeen = count
end

CFG.APPEAR_DELAY = 180


CFG.GONE_SOON = 600
CFG.BACKOFF = {}
CFG.BACKOFF.FIRST = 300
CFG.BACKOFF.MAX = 1800
CFG.BACKOFF.RESET = 1200
CFG.HOME = {}
CFG.HOME.NEAR = 35
CFG.HOME.FAR = 45
CFG.READ_EVERY = 30
CFG.WRITE_EVERY = 30
CFG.DIAG_EVERY = 300
CFG.EVENT_FLUSH_EVERY = 60
CFG.PATH_EVERY = 30
CFG.OUTFIT_EVERY = 5
CFG.HEALTH = {}
CFG.HEALTH.EVERY = 10
CFG.VOICE_EVERY = 10
CFG.FOLLOW_DIST = 2.5
CFG.BODY = {}
CFG.BODY.VAR = "NotAloneBody"
Bridge.BODY_VAR = CFG.BODY.VAR
CFG.ITEMS_DIRTY_DEBOUNCE = 20
CFG.STALE = {}
CFG.STALE.SWEEP_FALLBACK = 3600
CFG.MARKED_SCAN_EVERY = 15

Bridge.bodyVarCache = Bridge.bodyVarCache or setmetatable({}, { __mode = "k" })
Bridge.bodyVarAt = Bridge.bodyVarAt or setmetatable({}, { __mode = "k" })
Bridge.outfitCache = Bridge.outfitCache or setmetatable({}, { __mode = "k" })
Bridge.outfitAt = Bridge.outfitAt or setmetatable({}, { __mode = "k" })

local function perfAge(kind, fallback)
    if BridgePerf ~= nil and type(BridgePerf.age) == "function" then
        return BridgePerf.age(kind, fallback)
    end
    return 1
end

Bridge.applied = {}

function Bridge.resetApplied()
    Bridge.applied = {}
end

local function applyOnce(key, fn)
    if Bridge.applied[key] == true then return end
    local ok = pcall(fn)
    if ok then Bridge.applied[key] = true end
end

function Bridge.itemsChanged()
    Bridge.itemsDirty = true
    Bridge.itemsDirtyAt = Bridge.time
    Bridge.itemsChangedSeq = (Bridge.itemsChangedSeq or 0) + 1
    if BridgeBackup ~= nil then
        BridgeBackup.counter = (tonumber(BridgeBackup.counter) or 0) + 1
    end
    if BridgeGunRules ~= nil and type(BridgeGunRules.bumpItems) == "function" then
        BridgeGunRules.bumpItems()
    end
    if BridgeGunfight ~= nil and type(BridgeGunfight.invalidateAmmoPresence) == "function" then
        BridgeGunfight.invalidateAmmoPresence()
    end
end

function Bridge.invalidateBodyCaches(z)
    if z == nil then
        Bridge.bodyVarCache = setmetatable({}, { __mode = "k" })
        Bridge.bodyVarAt = setmetatable({}, { __mode = "k" })
        Bridge.outfitCache = setmetatable({}, { __mode = "k" })
        Bridge.outfitAt = setmetatable({}, { __mode = "k" })
        return
    end
    Bridge.bodyVarCache[z] = nil
    Bridge.bodyVarAt[z] = nil
    Bridge.outfitCache[z] = nil
    Bridge.outfitAt[z] = nil
end

local function bodyCacheOn()
    if BridgePerf ~= nil and type(BridgePerf.on) == "function" then return BridgePerf.on("bodyCache") end
    return true
end

local function zombieBodyVar(z)
    local cacheOn = bodyCacheOn()
    if cacheOn and BridgeZScan ~= nil and type(BridgeZScan.cachedBodyVar) == "function" then
        local hit = BridgeZScan.cachedBodyVar(z)
        if hit ~= nil then return hit end
    end
    local now = Bridge.tick or 0
    local ttl = perfAge("bodyVar", 3)
    local at = cacheOn and Bridge.bodyVarAt[z] or nil
    if at ~= nil and now - at < ttl then return Bridge.bodyVarCache[z] end
    local v = nil
    local ok, got = pcall(z.getVariableBoolean, z, CFG.BODY.VAR)
    if ok then v = got == true end
    if v == nil then return nil end
    if cacheOn then
        Bridge.bodyVarAt[z] = now
        Bridge.bodyVarCache[z] = v
    end
    return v
end

local function zombieOutfitId(z)
    local now = Bridge.tick or 0
    local ttl = perfAge("outfit", 5)
    local cacheOn = bodyCacheOn()
    local at = cacheOn and Bridge.outfitAt[z] or nil
    if at ~= nil and now - at < ttl then return Bridge.outfitCache[z] end
    local v = nil
    local ok, got = pcall(z.getPersistentOutfitID, z)
    if ok then v = got end
    if v == nil then return nil end
    if cacheOn then
        Bridge.outfitAt[z] = now
        Bridge.outfitCache[z] = v
    end
    return v
end



CFG.HEALTH.BUFFER_AT = 1000
local function healthBuffer()
    if BridgeGun ~= nil and BridgeGun.installed then return CFG.HEALTH.BUFFER_AT end
    return 1
end
Bridge.healthBuffer = healthBuffer

local lastLogText = nil
local function log(text)
    if BridgeLog == nil or not BridgeLog.on() then return end
    text = tostring(text)
    if text == lastLogText then return end
    lastLogText = text
    print("[Bridge] " .. text)
end
local function warn(text) print("[Bridge] " .. tostring(text)) end


function Bridge.warnReady(key, seconds)
    local now = Bridge.tick or 0
    local gap = math.max(1, tonumber(seconds) or 10) * 60
    Bridge.warnAt = Bridge.warnAt or {}
    if now - (Bridge.warnAt[key] or -99999) < gap then return false end
    Bridge.warnAt[key] = now
    return true
end





CFG.VERBOSE_FILE = "bridge/verbose.txt"
Bridge.verbose = false
Bridge.verboseCheckTick = -9999
Bridge.verboseOverride = nil


function Bridge.toggleVerbose()
    Bridge.verboseOverride = not (Bridge.verbose == true)
    Bridge.verbose = Bridge.verboseOverride
    log("verbose log " .. (Bridge.verbose and "on" or "off"))
    return Bridge.verbose
end


local function vlog(text)
    if Bridge.verbose then log(text) end
end

local function split(text)
    local parts = {}
    for word in string.gmatch(text, "%S+") do
        parts[#parts + 1] = word
    end
    return parts
end


local function tail(text, skip)
    local count, pos = 0, 1
    while count < skip do
        local s, e = string.find(text, "%S+", pos)
        if not s then return "" end
        pos = e + 1
        count = count + 1
    end
    return (string.gsub(string.sub(text, pos), "^%s+", ""))
end

local function decode(text)
    if string.sub(text, 1, 4) == "hex:" and BridgeChat ~= nil then
        return BridgeChat.fromHex(string.sub(text, 5))
    end
    return text
end

local function dist2d(a, b)
    local dx = a:getX() - b:getX()
    local dy = a:getY() - b:getY()
    return math.sqrt(dx * dx + dy * dy)
end

CFG.OWNER_DRIVE_RADIUS = 30
local function ownerNearBody(body, owner, radius)
    if body == nil or owner == nil then return false end
    local near = false
    pcall(function()
        near = not owner:isDead() and math.abs(owner:getZ() - body:getZ()) < 1
            and dist2d(owner, body) <= (radius or CFG.OWNER_DRIVE_RADIUS)
    end)
    return near
end
Bridge.ownerNearBody = ownerNearBody



local function aliveUncached()
    if Bridge.body == nil then return false end
    local ok, dead = pcall(function() return Bridge.body:isDead() end)



    if ok and dead and not Bridge.mp and not Bridge.mortal and Bridge.kind == "zombie" then
        local killed = true
        pcall(function() killed = Bridge.body:isOnKillDone() or Bridge.body:isOnDeathDone() end)
        if not killed then
            pcall(function() Bridge.body:setHealth(healthBuffer()) end)

            pcall(function() local bd = Bridge.body:getBodyDamage() if bd ~= nil and bd:getOverallBodyHealth() <= 0 then bd:RestoreToFullHealth() end end)
            pcall(function() dead = Bridge.body:isDead() end)
            if not dead and Bridge.time - (Bridge.hpLogAt or -99999) >= 60 then
                Bridge.hpLogAt = Bridge.time
                log("health 0 without a kill (set by something else): back to " .. tostring(healthBuffer()) .. ", same body")
            end
        end
    end
    if not ok or dead then return false end

    local okVar, marked = pcall(function() return Bridge.body:getVariableBoolean(CFG.BODY.VAR) end)
    if okVar and not marked and Bridge.kind == "zombie" then


        if Bridge.time - (Bridge.markLostLogAt or -99999) >= 60 then
            Bridge.markLostLogAt = Bridge.time
            log("body mark gone: the object is not hers any more (reused by the game or reset)")
            pcall(function()
                local md = Bridge.body:getModData()
                local keys = {}
                if type(md) == "table" then for k in pairs(md) do keys[#keys + 1] = tostring(k) end end
                table.sort(keys)
                log(string.format("markgone diag: onlineId=%s pid=%s storeId=%s inList=%s pos=%d,%d,%d md=[%s]",
                    tostring(Bridge.body:getOnlineID()), tostring(Bridge.body:getPersistentOutfitID()),
                    tostring(Bridge.store ~= nil and Bridge.store.bodyId or nil),
                    tostring(Bridge.bodyInClientList(Bridge.store ~= nil and Bridge.store.bodyId or nil)),
                    math.floor(Bridge.body:getX()), math.floor(Bridge.body:getY()), math.floor(Bridge.body:getZ()),
                    table.concat(keys, ",")))
            end)
        end
        return false
    end
    if Bridge.mp and Bridge.kind == "zombie" then
        local md = Bridge.store
        local okPid, pid = pcall(function() return Bridge.body:getPersistentOutfitID() end)
        if md == nil or md.bodyId == nil or not okPid or pid ~= md.bodyId then return false end
    end
    return true
end

local aliveMemoTick, aliveMemoBody, aliveMemoValue = nil, nil, false

function Bridge.alive()
    local body = Bridge.body
    if body == nil then return false end
    local tick = Bridge.tick or 0
    if aliveMemoTick == tick and aliveMemoBody == body then return aliveMemoValue end
    local v = aliveUncached()
    aliveMemoTick, aliveMemoBody, aliveMemoValue = tick, body, v
    return v
end


function Bridge.drivable()
    if not Bridge.alive() or Bridge.kind ~= "zombie" then return false end
    if not Bridge.mp then return true end
    local remote = true
    pcall(function() remote = Bridge.body:isRemoteZombie() end)
    if not remote then return true end
    return ownerNearBody(Bridge.body, BridgeData.owner())
end



function Bridge.isOwner()
    return Bridge.store ~= nil and BridgeData.me() ~= nil
end

function Bridge.ownerPlayer()
    return BridgeData.owner()
end


function Bridge.companionName()
    return BridgeData.nameOf(Bridge.store)
end



function Bridge.weaponVar(z)
    local v, rifle, bow = "", "", "none"
    local fletcherBow = false
    pcall(function()
        local item = z:getPrimaryHandItem()
        if item ~= nil and instanceof(item, "HandWeapon") then
            local compat = rawget(_G, "BridgeBowCompat")
            local isBow = false
            if compat ~= nil and type(compat.isBow) == "function" then
                local ok, yes = pcall(compat.isBow, item)
                isBow = ok and yes == true
                if isBow and type(compat.isFletcherBow) == "function" then
                    local okF, f = pcall(compat.isFletcherBow, item)
                    fletcherBow = okF and f == true
                end
            end
            if isBow then bow = fletcherBow and "fletcher" or "bow" end
            if fletcherBow then
                v = "bow"
                rifle = ""
            elseif item:isTwoHandWeapon() or item:isRequiresEquippedBothHands() then
                v = "2h"
                if item:isRanged() == true then rifle = "1" end
            elseif item:isRanged() == true then
                v = "handgun"
            end
        end
    end)
    pcall(function()
        if z:getVariableString("NotAloneWeapon") ~= v then z:setVariable("NotAloneWeapon", v) end
        if z:getVariableString("NotAloneRifle") ~= rifle then z:setVariable("NotAloneRifle", rifle) end
        if z:getVariableString("SWMBowRangedType") ~= bow then z:setVariable("SWMBowRangedType", bow) end
        local weapon = fletcherBow and "firearm" or ""
        if z:getVariableString("Weapon") ~= weapon then z:setVariable("Weapon", weapon) end
        if fletcherBow then z:setVariable("FletcherAimPitch", 0) end
    end)
    pcall(function()
        local compat = rawget(_G, "BridgeBowCompat")
        if compat ~= nil and type(compat.syncFletcherVisual) == "function" then
            compat.syncFletcherVisual(z)
        end
    end)
end



function Bridge.clearHitMarks(body)
    pcall(function()
        body:setKnockedDown(false)
        body:setStaggerBack(false)
        body:setOnFloor(false)
        body:setHitReaction("")
        body:setHitForce(0)
        body:setVariable("hitreaction", "")
        body:setVariable("bKnockedDown", false)
    end)
    pcall(function()
        local visual = body:getHumanVisual()
        for i = 1, BloodBodyPartType.MAX:index() do
            local part = BloodBodyPartType.FromIndex(i - 1)
            if visual:getBlood(part) > 0 then visual:setBlood(part, 0) end
        end
    end)
    pcall(function()
        local worn = body:getWornItems()
        for i = 0, worn:size() - 1 do
            local item = worn:getItemByIndex(i)
            if item ~= nil and instanceof(item, "Clothing") then
                local parts = BloodClothingType.getCoveredParts(item:getBloodClothingType())
                if parts ~= nil then
                    for j = 0, parts:size() - 1 do item:setBlood(parts:get(j), 0) end
                end
                pcall(function() item:setBloodLevel(0) end)
            end
        end
    end)
end



Bridge.POSE_DRIFT = 0.3
Bridge.POSE_DRIFT_SEAT = 0.12
Bridge.POSE_TOUCH = 1.0




function Bridge.poseNudged(body)
    local pose = Bridge.pose
    if pose == nil then return false end
    local near = nil
    local function test(p)
        if near ~= nil or p == nil or p == body then return end
        local ok, close = pcall(function()
            if p:isDead() or math.abs(p:getZ() - body:getZ()) > 0.5 then return false end
            local dx, dy = p:getX() - body:getX(), p:getY() - body:getY()
            return dx * dx + dy * dy < Bridge.POSE_TOUCH * Bridge.POSE_TOUCH
        end)
        if ok and close then near = p end
    end
    pcall(function() test(BridgeData.owner()) end)
    if near == nil and Bridge.mp then
        pcall(function()
            local list = getOnlinePlayers()
            for i = 0, list:size() - 1 do test(list:get(i)) end
        end)
    end
    if pose.origin == nil then
        local h = Bridge.holdPos
        pose.origin = h ~= nil and { h[1], h[2] } or { body:getX(), body:getY() }
    end
    local was = pose.nudged == true
    pose.nudged = near ~= nil
    if was ~= pose.nudged then
        local d = 0
        pcall(function()

            local h = Bridge.holdPos or { body:getX(), body:getY() }
            local ox, oy = h[1] - pose.origin[1], h[2] - pose.origin[2]
            d = math.sqrt(ox * ox + oy * oy)
        end)
        local who = "?"
        pcall(function() who = tostring(near and near:getUsername() or "") end)
        log(string.format("pose %s: %s, moved %.2f from seat (cap %.2f)", tostring(pose.anim),
            pose.nudged and ("someone close, " .. who) or "alone again, held here", d,
            pose.seat and Bridge.POSE_DRIFT_SEAT or Bridge.POSE_DRIFT))
    end
    return pose.nudged
end



function Bridge.sneakVar(z, on)
    if on and z ~= nil and BridgeGunfight ~= nil and BridgeGunfight.standHold ~= nil then
        local untilT = BridgeGunfight.standHold[z]
        if untilT ~= nil then
            if (Bridge.time or 0) < untilT then
                on = false
            else
                BridgeGunfight.standHold[z] = nil
            end
        end
    end
    pcall(function()
        if z:getVariableBoolean("NotAloneSneak") ~= on then z:setVariable("NotAloneSneak", on) end
    end)
end




Bridge.sneakSeen = nil
Bridge.sneakWatch = nil
function Bridge.sneakTrace(body, red, on)
    if not Bridge.verbose then Bridge.sneakSeen, Bridge.sneakWatch = on, nil return end
    local function snap()
        local d = -1
        if red ~= nil then
            local dx, dy = body:getX() - red:getX(), body:getY() - red:getY()
            d = math.sqrt(dx * dx + dy * dy)
        end
        return string.format("d=%.2f bump=%s asn=%s weapon=%s pathing=%s moving=%s walk=%s", d,
            tostring(body:getBumpType()), tostring(body:getActionStateName()),
            tostring(body:getVariableString("NotAloneWeapon")), tostring(BridgeMove.pathing),
            tostring(BridgeMove.moving), tostring(BridgeMove.walkType))
    end
    if Bridge.sneakSeen ~= nil and Bridge.sneakSeen ~= on then
        log("sneak " .. (on and "on" or "off") .. ": " .. snap())
        Bridge.sneakWatch = { start = Bridge.tick, last = nil }
    end
    Bridge.sneakSeen = on
    local w = Bridge.sneakWatch
    if w == nil then return end
    if Bridge.tick - w.start > 40 then Bridge.sneakWatch = nil return end
    local key = tostring(body:getBumpType()) .. "|" .. tostring(body:getActionStateName())
    if w.last ~= nil and key ~= w.last then log("sneak +" .. tostring(Bridge.tick - w.start) .. ": " .. snap()) end
    w.last = key
end






function Bridge.hideBody(z, hide)
    if z == nil then return end
    Bridge.invalidateBodyCaches(z)
    pcall(function() z:setInvisible(hide == true) end)



    Bridge.hiddenObjs = Bridge.hiddenObjs or {}
    Bridge.hiddenObjs[z] = hide == true or nil







    pcall(function() for i = 0, 3 do z:setAlphaAndTarget(i, hide and 0 or 1) end end)
end


function Bridge.keepHidden(body, where)
    if Bridge.hiddenSince == nil and not (BridgeCar ~= nil and BridgeCar.holdHidden()) then return end

    if Bridge.mp and not Bridge.drivable() then return end
    Bridge.hiddenLogN = (Bridge.hiddenLogN or 0) + 1
    if Bridge.verbose and where ~= nil and Bridge.hiddenLogN % 30 == 0 then
        local a, t, r = -1, -1, "?"
        pcall(function() a, t = body:getAlpha(0), body:getTargetAlpha(0) end)
        pcall(function() r = tostring(body:getDoRender()) end)
        vlog(string.format("hidden body at %s: alpha %.2f target %.2f render %s", tostring(where), a, t, r))
    end
    pcall(function() for i = 0, 3 do body:setAlphaAndTarget(i, 0) end end)
end

local function humanize(body)
    Bridge.invalidateBodyCaches(body)
    Bridge.resetApplied()
    pcall(BridgeVoice.applyPrefix, body)
    body:setVariable(CFG.BODY.VAR, true)

    pcall(function() BridgeInventory.bodyArrived(body) end)


    pcall(function() body:setReanimatedForGrappleOnly(false) end)



    body:setVariable("SurvivorNPC", true)
    pcall(function() Bridge.touched[body] = body:getPersistentOutfitID() end)
    pcall(function() body:getModData().notAloneBody = true end)
    pcall(function() if BridgeKnoxComp ~= nil then BridgeKnoxComp.markOurs(body) end end)
    pcall(function() if BridgeCompanion ~= nil then BridgeCompanion.mark(body) end end)
    pcall(function() if BridgeQuestSurvivors ~= nil then BridgeQuestSurvivors.markCompanion(body) end end)
    if BridgeGore ~= nil then pcall(BridgeGore.guard, body) end

    pcall(function() body:getModData().arcadiaRVAuthorizedDiscoveryZombie = true end)






    pcall(function() body:getModData().bScroungerorIncomprehensiveRolled = true end)

    pcall(function() BridgeInventory.gestureReset() end)
    body:setNoTeeth(true)


    pcall(function() body:getModData().ST_Ignore = true end)
    pcall(function() body:getModData().RandomZedsExcluded = true end)
    body:setVariable("LimpSpeed", 0.80)
    body:setVariable("RunSpeed", 0.65)
    body:setVariable("WalkSpeed", 1.0)

    body:setVariable("WalkInjury", 0.0)
    body:setVariable("NotAloneAnimOld", false)
    body:setWalkType("Walk")

    body:setVariable("ZombieHitReaction", "Chainsaw")
    body:setVariable("NoLungeTarget", true)
    body:setTurnAlertedValues(-5, 5)
    pcall(function() body:setSceneCulled(false) end)

    pcall(function() body:setDressInRandomOutfit(false) end)
    body:setUseless(true)
    body:setTarget(nil)
    body:clearAggroList()
    pcall(function() body:getEmitter():stopAll() end)
    pcall(BridgeVoice.suppress, body)




    pcall(function() body:setShootable(false) end)
    pcall(function() body:setInvulnerable(true) end)
    pcall(function() body:setGodMod(true) end)
    pcall(function() body:setHealth(healthBuffer()) end)


    pcall(function()
        if BridgeSkills ~= nil then
            BridgeSkills.applyCarry(body)
        else
            body:getInventory():setCapacity(BridgeData.carryForStrengthLevel(0))
        end
    end)
    pcall(function() body:getInventory():setExplored(true) end)
end











function Bridge.unhumanize(z, pooled)
    if BridgeKnoxComp ~= nil then BridgeKnoxComp.clearOurs(z) end
    pcall(function() if BridgeCompanion ~= nil then BridgeCompanion.unmark(z) end end)
    pcall(function() if BridgeQuestSurvivors ~= nil then BridgeQuestSurvivors.clearCompanion(z) end end)
    Bridge.invalidateBodyCaches(z)
    Bridge.resetApplied()

    pcall(function() BridgeInventory.forgetBody(z) end)
    for _, name in ipairs({ "WalkSpeed", "RunSpeed", "LimpSpeed", "ZombieHitReaction", "NoLungeTarget", "NotAloneWeapon", "NotAloneRifle",
                            "NotAloneStride", "WalkInjury", "NotAloneAnimOld", "NotAloneSneak", "SurvivorNPC" }) do
        pcall(function() z:clearVariable(name) end)
    end
    pcall(function() z:setVariable(CFG.BODY.VAR, false) end)
    pcall(function() if z:hasModData() then z:getModData().ST_Ignore = nil end end)
    pcall(function() if z:hasModData() then z:getModData().RandomZedsExcluded = nil end end)
    pcall(function() if z:hasModData() then z:getModData().notAloneBody = nil end end)
    if BridgeGore ~= nil then pcall(BridgeGore.release, z) end

    pcall(function() BridgeWeapon.release(z) end)
    pcall(function() z:clearAttachedItems() end)
    pcall(function() z:setPrimaryHandItem(nil) end)
    pcall(function() z:setSecondaryHandItem(nil) end)
    pcall(function() z:getWornItems():clear() end)
    pcall(function() z:getInventory():clear() end)
    pcall(function() z:setUseless(false) end)
    pcall(function() z:setShootable(true) end)
    pcall(function() z:setInvulnerable(false) end)
    pcall(function() z:setGodMod(false) end)
    Bridge.hideBody(z, false)


    pcall(function() z:setReanimatedForGrappleOnly(false) end)
    pcall(function() if BridgeFastForward ~= nil and BridgeFastForward.flagged == z then BridgeFastForward.flagged = nil end end)


    pcall(function() if z:isSittingOnFurniture() then z:setSittingOnFurniture(false) end end)
    pcall(function() z:setCollidable(true) end)
    pcall(function() z:setDressInRandomOutfit(true) end)


    if pooled then pcall(function() z:getItemVisuals():clear() end) end
    if not pooled then



        pcall(function()
            local pid = z:getPersistentOutfitID()
            if pid == nil or pid == 0 then
                z:dressInRandomOutfit()
            else
                z:dressInPersistentOutfitID(pid)
            end
        end)
        pcall(function() z:resetModelNextFrame() end)
    end
    pcall(BridgeVoice.restore, z)
    Bridge.touched[z] = nil
end














function Bridge.releaseForeign(z)
    if BridgeKnoxComp ~= nil then BridgeKnoxComp.clearOurs(z) end
    pcall(function() if BridgeQuestSurvivors ~= nil then BridgeQuestSurvivors.clearCompanion(z) end end)
    Bridge.invalidateBodyCaches(z)
    for _, name in ipairs({ "NotAloneWeapon", "NotAloneRifle", "NotAloneStride", "NotAloneAnimOld", "NotAloneSneak" }) do
        pcall(function() z:clearVariable(name) end)
    end
    local npc, brain = BridgeData.banditBrain(z, true)
    if npc then
        pcall(function() z:getInventory():clear() end)
        if brain ~= nil and type(Bandit) == "table" and type(Bandit.UpdateItemsToSpawnAtDeath) == "function" then
            pcall(Bandit.UpdateItemsToSpawnAtDeath, z, brain)
        end
    end
    pcall(function() z:setVariable(CFG.BODY.VAR, false) end)

    pcall(function()
        if z:hasModData() then
            z:getModData().ST_Ignore = nil
            z:getModData().RandomZedsExcluded = nil
            z:getModData().notAloneBody = nil
            z:getModData().arcadiaRVAuthorizedDiscoveryZombie = nil
        end
    end)
    pcall(function() BridgeWeapon.release(z) end)
    pcall(function() z:setShootable(true) end)
    pcall(function() z:setInvulnerable(false) end)
    pcall(function() z:setGodMod(false) end)
    Bridge.hideBody(z, false)
    pcall(function() z:setReanimatedForGrappleOnly(false) end)
    pcall(function() if BridgeFastForward ~= nil and BridgeFastForward.flagged == z then BridgeFastForward.flagged = nil end end)
    pcall(function() if z:isSittingOnFurniture() then z:setSittingOnFurniture(false) end end)
    pcall(function() z:setCollidable(true) end)
    pcall(BridgeVoice.restore, z)
    Bridge.touched[z] = nil
    log("old body object went to another mod's NPC: only own flags cleared")
end


local function release(z, pooled)
    Bridge.invalidateBodyCaches(z)
    Bridge.resetApplied()
    if BridgeData.foreign(z) then Bridge.releaseForeign(z) else Bridge.unhumanize(z, pooled) end
end


local function reusedBody(z)
    local was = Bridge.touched[z]
    if was == nil then return false end
    local now = nil
    pcall(function() now = z:getPersistentOutfitID() end)
    return now ~= was
end


local function bodyDeadOf(z) return z:isDead() == true end

local function bodyKillDoneOf(z) return z:isOnKillDone() == true end

local function bodyKilled(z)
    local ok, dead = pcall(bodyDeadOf, z)
    if ok and dead == true then return true end
    local ok2, done = pcall(bodyKillDoneOf, z)
    return ok2 and done == true
end






Bridge.store = nil



function Bridge.refreshStore()
    local w = Bridge.world
    if w == nil then return end
    if w.players == nil then w.players = {} end
    local me = BridgeData.me()
    if me == nil then
        Bridge.store = Bridge.store or {}
        return
    end
    if w.players[me] == nil then w.players[me] = {} end
    Bridge.store = w.players[me]


    if Bridge.mp then
        local incoming = Bridge.store.rel
        if Bridge.localRel ~= nil and incoming ~= Bridge.localRel then
            if type(incoming) == "table" and tonumber(incoming.giftAt) ~= nil
                and incoming.giftAt > (Bridge.localRel.giftAt or 0) then
                Bridge.localRel.giftAt = incoming.giftAt
            end
            Bridge.store.rel = Bridge.localRel
        elseif Bridge.localRel == nil and type(incoming) == "table" then
            Bridge.localRel = incoming
        end

        local incomingKills = tonumber(Bridge.store.kills) or 0
        if Bridge.localKills ~= nil and incomingKills < Bridge.localKills then
            Bridge.store.kills = Bridge.localKills
        elseif incomingKills > (Bridge.localKills or 0) then
            Bridge.localKills = incomingKills
        end
    end
    if BridgeHome ~= nil and BridgeHome.syncHandle then pcall(BridgeHome.syncHandle) end
end

local function initMemoryStore()
    if BridgeDayLog ~= nil and type(BridgeDayLog.init) == "function" then
        BridgeDayLog.init(Bridge.store)
    end
end

function Bridge.initStore()
    keepBridge()
    Bridge.mp = isClient()

    if Bridge.mp and Bridge.gotData and Bridge.world ~= nil then
        Bridge.refreshStore()
        initMemoryStore()
        return
    end
    local ok, md = pcall(function() return BridgeData.world(BridgeData.LOCAL) end)

    if ok and not Bridge.mp and BridgeBackup ~= nil then pcall(BridgeBackup.check, md) end
    if ok then
        Bridge.world = md
        if not Bridge.mp then Bridge.gotData = true end
        Bridge.refreshStore()
        initMemoryStore()
        if not Bridge.mp and Bridge.gotData and Bridge.store ~= nil then
            if BridgePregame ~= nil and type(BridgePregame.onStoreReady) == "function" then
                local okPre, errPre = pcall(BridgePregame.onStoreReady, Bridge.store)
                if not okPre then warn("pregame store ready failed: " .. tostring(errPre)) end
            end
        end
        if Bridge.startGenderStore ~= Bridge.store then
            Bridge.startGenderStore = Bridge.store
            Bridge.startGenderDone = false
        end
        if not Bridge.mp and not Bridge.staleLoaded and Bridge.store ~= nil then
            Bridge.staleLoaded = true
            local st = Bridge.store
            if st.bodyId ~= nil then
                BridgeData.notePrevBody(st, st.bodyId, st.lastBodyX, st.lastBodyY, st.lastBodyZ, true)
                st.lastBodyId = st.bodyId
                st.bodyId, st.onlineId = nil, nil
            end
            Bridge.sweepStaleBodies("load")
            Bridge.restartPass()
        end
        log("store ready, mp=" .. tostring(Bridge.mp))
    else
        warn("store failed: " .. tostring(md))
    end
    if Bridge.mp then pcall(function() ModData.request(BridgeData.KEY) end) end
end


function Bridge.onReceiveGlobalModData(key, data)
    if key ~= BridgeData.KEY or type(data) ~= "table" then return end
    Bridge.world = data
    Bridge.gotData = true
    Bridge.refreshStore()
    Bridge.indexBodies()



    if Bridge.iseq == nil and Bridge.store ~= nil and type(Bridge.store.iseq) == "number" then Bridge.iseq = Bridge.store.iseq end
    local id = Bridge.store and Bridge.store.bodyId
    if Bridge.released ~= nil and id ~= Bridge.released then Bridge.released = nil end
    log("store from server: bodyId=" .. tostring(id) .. " saved=" .. tostring(Bridge.store and Bridge.store.saved))
end

local function outfitStore()
    if Bridge.store ~= nil and Bridge.world ~= nil then return Bridge.store end
    Bridge.initStore()
    return Bridge.store
end



local function checkInventoryWarning()
    if BridgeWarn ~= nil and type(BridgeWarn.checkInventory) == "function" then
        pcall(BridgeWarn.checkInventory, BridgeItems.lastLength, BridgeItems.MAX_LENGTH, BridgeItems.truncated == true)
    end
end



















Bridge.wornKeep = nil
Bridge.wornKeepBody = nil
Bridge.wornKeepSkin = false
Bridge.dressedWorn = nil
Bridge.engineRedress = 0








































CFG.SCARE = {}
CFG.SCARE.RADIUS = 10





CFG.SCARE.CLOSE = 5
CFG.SCARE.SEE = 7
CFG.SCARE.QUIET = 600
CFG.SCARE.EVERY = 600
CFG.SEEN_EVERY = 15
CFG.WATCH_SCAN_AGE = 15






















local function watchOthers(red, body, around)
    local pn = 0
    pcall(function() pn = red:getPlayerNum() end)
    local seen, count, newClose, gameSeen = {}, 0, nil, 0
    local redRoom = nil
    pcall(function()
        local sq = red:getCurrentSquare()
        if sq ~= nil then redRoom = sq:getRoom() end
    end)
    pcall(function()
        local list = nil
        if BridgeZScan ~= nil then
            list = BridgeZScan.near(red:getX(), red:getY(), CFG.SCARE.RADIUS, { tag = "watch.others", age = CFG.WATCH_SCAN_AGE })
        end
        if list == nil then list = getCell():getZombieList() end
        local redZ = red:getZ()
        local zs = BridgeZScan
        local zsAlive = zs ~= nil and type(zs.isAlive) == "function"
        local zsComp = zs ~= nil and type(zs.isCompanion) == "function"
        local zsHarm = zs ~= nil and type(zs.isHarmless) == "function"
        for i = 0, list:size() - 1 do
            local z = list:get(i)


            local alive = false
            if z ~= nil then
                if zsAlive then alive = zs.isAlive(z) else alive = z:isAlive() end
            end
            local skip = true
            if z ~= nil and z ~= body and alive then
                local companion
                if zsComp then companion = zs.isCompanion(z) else companion = Bridge.isCompanion(z) end
                local harmless
                if zsHarm then harmless = zs.isHarmless(z) else harmless = BridgeData.harmless(z) end
                skip = math.abs(z:getZ() - redZ) >= 0.8 or companion or harmless
            end
            if not skip then
                local d = dist2d(z, red)
                if d < CFG.SCARE.RADIUS then
                    local sq = z:getCurrentSquare()
                    if sq ~= nil and sq:isCanSee(pn) then

                        seen[z] = true
                        count = count + 1
                        if d < CFG.SCARE.SEE and sq:getRoom() == redRoom then gameSeen = gameSeen + 1 end
                        if not Bridge.seenIds[z] and d < CFG.SCARE.CLOSE then newClose = z end
                    end
                end
            end
        end
    end)
    Bridge.seenIds = seen
    Bridge.othersNear = count
    Bridge.othersScanAt = Bridge.time
    local quietFor = Bridge.time - (Bridge.othersSeenAt or -99999)
    if gameSeen > 0 then Bridge.othersSeenAt = Bridge.time end
    if body ~= nil then
        pcall(function()
            local sq = body:getCurrentSquare()
            Bridge.bodySeen = sq ~= nil and sq:isCanSee(pn)
        end)
    end
    local vol = Bridge.scareVolume()

    if vol <= 0 and not Bridge.scareMuteLogged then
        Bridge.scareMuteLogged = true
        log("scare: jump scare volume is 0 in the game settings, no scare sound at all")
    end

    local asleep = false
    pcall(function() asleep = red:isAsleep() == true end)
    if BridgeSleep ~= nil and BridgeSleep.pending ~= nil then asleep = true end
    local play = around == true and not asleep and newClose ~= nil and quietFor >= CFG.SCARE.QUIET
        and (Bridge.time - Bridge.lastScare) > CFG.SCARE.EVERY and vol > 0
    if around == true and newClose ~= nil and not play and Bridge.verbose then

        pcall(function()
            log(string.format("scare skipped: zombie at %.1f, quiet %.1f s, since last %.1f s, volume %.2f, seen %d",
                dist2d(newClose, red), math.min(quietFor, 99999) / 60, math.min(Bridge.time - Bridge.lastScare, 99999) / 60, vol, gameSeen))
        end)
    end
    if play then
        Bridge.lastScare = Bridge.time
        Bridge.scareCount = Bridge.scareCount + 1
        if Bridge.verbose then
            pcall(function()
                log(string.format("scare played: zombie id=%s at %.1f", tostring(newClose:getPersistentOutfitID()), dist2d(newClose, red)))
            end)
        end
        pcall(function()
            local emitter = red:getEmitter()
            local id = emitter:playSound("ZombieSurprisedPlayer")
            emitter:setVolume(id, vol)
        end)
    end
end




function Bridge.anyBody()
    if Bridge.alive() and Bridge.kind == "zombie" then return Bridge.body end
    if not Bridge.mp then return nil end
    for z in pairs(Bridge.bodiesSeen()) do return z end
    return nil
end




local bodiesSeenTick, bodiesSeenValue = nil, nil

function Bridge.bodiesSeen()
    local tick = Bridge.tick or 0
    if bodiesSeenTick == tick and bodiesSeenValue ~= nil then return bodiesSeenValue end
    local out = {}
    for z, info in pairs(Bridge.seen) do
        local live = false
        pcall(function()








            local rec = info.rec
            local marked = false
            if rec == nil or rec.onlineId == nil then
                marked = true
            elseif z:getOnlineID() == rec.onlineId or z:getVariableBoolean(CFG.BODY.VAR) == true then
                marked = true
            end
            live = marked and (Bridge.time - info.tick) <= 60 and not z:isDead()
                and rec ~= nil and rec.bodyId ~= nil and z:getPersistentOutfitID() == rec.bodyId
        end)
        if live then out[z] = info else Bridge.seen[z] = nil end
    end
    bodiesSeenTick, bodiesSeenValue = tick, out
    return out
end




local function companionAround()
    if Bridge.alive() and Bridge.kind == "zombie" then return true end
    if Bridge.spawnAsked ~= nil or Bridge.respawnAt ~= nil or Bridge.lostCall then return true end
    if Bridge.mp and Bridge.store ~= nil and Bridge.store.bodyId ~= nil then return true end
    for _, info in pairs(Bridge.seen or {}) do
        if Bridge.time - (info.tick or -99999) <= 300 then return true end
    end
    local near, old = false, nil
    for z, s in pairs(Bridge.strays or {}) do
        if Bridge.time - (s.seenAt or s.since or -99999) <= 300 then near = true
        else old = old or {} old[#old + 1] = z end
    end
    if old ~= nil then for _, z in ipairs(old) do Bridge.unstray(z) end end
    return near
end
Bridge.companionAround = companionAround

function Bridge.onPlayerUpdate(red)
    if red == nil or red ~= BridgeData.owner() then return end




    local around = companionAround()
    if around then pcall(function() red:setTimeSinceLastStab(0) end) end
    local body = Bridge.anyBody()


    if Bridge.every(CFG.SEEN_EVERY) then watchOthers(red, body, around) end

    if BridgeMood ~= nil then pcall(BridgeMood.frame, red) end
    if body == nil then Bridge.restoreRed() return end

    if (Bridge.time - Bridge.lastScare) > 150 then Bridge.stopGameScare(red) end


    if Bridge.mp then return end
    if Bridge.othersNear > 0 then Bridge.restorePanic(red) return end



    pcall(function()
        local bd = red:getBodyDamage()
        if Bridge.panicSaved == nil then
            Bridge.panicSaved = bd:getPanicIncreaseValue()
            bd:setPanicIncreaseValue(0)
        end
    end)
end




local outlineSaid = nil

function Bridge.clearCompanionOutline(player)
    if player == nil then return end
    if Bridge.body == nil or Bridge.kind ~= "zombie" then return end

    local localPlayer = false
    pcall(function() localPlayer = player:isLocalPlayer() == true end)
    if not localPlayer then return end

    local pn = nil
    pcall(function() pn = player:getPlayerNum() end)
    if pn == nil then return end

    local lit = false
    local ok = pcall(function() lit = Bridge.body:isOutlineHighlight(pn) == true end)
    if not ok or not lit then return end

    pcall(function() Bridge.body:setOutlineHighlight(pn, false) end)

    if outlineSaid ~= Bridge.body then
        outlineSaid = Bridge.body
        if BridgeLog ~= nil and BridgeLog.on() then
            print("[BridgeOutline] companion melee outline suppressed")
        end
    end
end

function Bridge.adoptServerBody(zombie)
    Bridge.invalidateBodyCaches(zombie)
    Bridge.resetApplied()
    if BridgeEFZCompat ~= nil then pcall(BridgeEFZCompat.patchBody, zombie) end
    pcall(function() humanize(zombie) end)
    pcall(function() BridgeWash.stop("new body") end)
    pcall(function() BridgeWeapon.reset() end)
    Bridge.body = zombie
    Bridge.kind = "zombie"
    local adoptedId = -1
    pcall(function() adoptedId = zombie:getPersistentOutfitID() end)
    local adoptedOid = -1
    pcall(function() adoptedOid = zombie:getOnlineID() end)
    warn("adopted body id=" .. tostring(adoptedId)
        .. " [SWM-TRIPWIRE] side=client event=readopt storeId=" .. tostring(adoptedId)
        .. " onlineId=" .. tostring(adoptedOid)
        .. " lastCmds=" .. table.concat(Bridge.swmCmdRing or {}, ","))
    Bridge.companionCensus("adopt " .. tostring(adoptedId))
    pcall(function()
        local list = Bridge.companionBodies()
        for i = 1, #list do
            local b = list[i]
            if b ~= nil and b.z ~= nil and b.z ~= zombie and not b.current and not b.remote then
                pcall(function() b.z:removeFromSquare() end)
                pcall(function() b.z:removeFromWorld() end)
                log(string.format("removed stale companion body id=%s at %d,%d,%d",
                    tostring(b.id), math.floor(b.x), math.floor(b.y), math.floor(b.zz)))
            end
        end
    end)
    Bridge.clearSpeechOverlay()
    Bridge.noteSpawned()
    Bridge.target = nil
    Bridge.spawnAsked = nil
    if (Bridge.lostTries or 0) > 0 then log("body received after " .. tostring(Bridge.lostTries) .. " respawn asks") end
    Bridge.lostTries = 0
    Bridge.lostId, Bridge.lostSince, Bridge.lostNext, Bridge.lostCall = nil, nil, nil, nil
    BridgeMove.reset(nil)
    BridgeFight.reset(nil)
    Bridge.applyStoredMode()

    Bridge.hideBody(zombie, true)
    Bridge.hiddenSince = Bridge.tick
    Bridge.hiddenTicks = Bridge.zombieTicks
    local okDress, dressRes = pcall(function() return Bridge.dress(zombie) end)
    Bridge.result = "adopted server body: " .. tostring(okDress and dressRes or dressRes)
    log(Bridge.result)
    return true
end






local function standSquareOk(sq, from)
    if sq == nil then return false end
    local ok = false
    pcall(function() ok = sq:isFree(false) and not sq:isVehicleIntersecting() and not sq:isWaterSquare() end)
    if ok and from ~= nil and from ~= sq then
        pcall(function()
            if math.abs(from:getX() - sq:getX()) <= 1 and math.abs(from:getY() - sq:getY()) <= 1 and from:isBlockedTo(sq) then
                ok = false
            end
        end)
    end
    return ok
end
Bridge.standSquareOk = standSquareOk

local function teleportSquareOk(sq, from)
    if sq == nil then return false end
    local same = from ~= nil and from == sq
    if not same and from ~= nil then
        pcall(function()
            same = from:getX() == sq:getX() and from:getY() == sq:getY() and from:getZ() == sq:getZ()
        end)
    end
    if same then
        local free = false
        pcall(function() free = not sq:isVehicleIntersecting() and not sq:isWaterSquare() end)
        if not free then return false end
    elseif not standSquareOk(sq, from) then
        return false
    end
    if BridgeMove ~= nil and type(BridgeMove.vaultSafe) == "function" then
        local safe = BridgeMove.vaultSafe(Bridge.body, from, sq)
        if not safe then return false end
    end
    return true
end
Bridge.teleportSquareOk = teleportSquareOk











































































CFG.EVENTS_FILE = "bridge/events.txt"
Bridge.muteLines = false
Bridge.quietLines = false
Bridge.speechHook = nil
Bridge.dayKey = nil
Bridge.dayAcc = nil

function Bridge.noteEvent(kind, text)
    if kind ~= "day_summary" and BridgeDayLog ~= nil and type(BridgeDayLog.count) == "function" then
        BridgeDayLog.count(kind, text)
    end
    if Bridge.speechHook ~= nil then pcall(Bridge.speechHook, kind, tostring(text)) end
end







Bridge.lootBatch = Bridge.lootBatch or {}














function Bridge.bridgeEvent(kind, text)
    if not Bridge.eventsOn then return end
    Bridge.eventBuf = Bridge.eventBuf or {}
    if #Bridge.eventBuf >= 40 then Bridge.flushBridgeEvents(true) end
    Bridge.eventBuf[#Bridge.eventBuf + 1] = string.format("%d %s %s\r\n", Bridge.tick, tostring(kind),
        BridgeChat.toHex(tostring(text or "")))
end


function Bridge.flushBridgeEvents(force)
    local buf = Bridge.eventBuf
    if buf == nil or #buf == 0 then return end
    local now = Bridge.tick or 0
    if not force and now - (Bridge.eventFlushAt or -99999) < CFG.EVENT_FLUSH_EVERY then return end
    Bridge.eventFlushAt = now
    pcall(function()
        local w = getModStorage():appender(CFG.EVENTS_FILE)
        for i = 1, #buf do w:write(buf[i]) end
        w:close()
    end)
    for i = #buf, 1, -1 do buf[i] = nil end
end










local speechOptsTick, speechOptsValue = nil, nil



















































local wrapFonts = setmetatable({}, { __mode = "k" })
local wrapCount = 0





if Events ~= nil and Events.OnPreUIDraw ~= nil then
    Events.OnPreUIDraw.Add(function(...) if Bridge.speechOverlayDraw then Bridge.speechOverlayDraw(...) end end)
end














if Events ~= nil and Events.OnPostUIDraw ~= nil then
    Events.OnPostUIDraw.Add(function(...) if Bridge.subtitleDraw then Bridge.subtitleDraw(...) end end)
end























































































local function setWant(want)
    if Bridge.store ~= nil then Bridge.store.want = want end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { want = want }) end)
    end
end


function Bridge.call()
    log("call: " .. (Bridge.alive() and "already here" or "spawning"))
    if BridgeCallout ~= nil and type(BridgeCallout.homeReset) == "function" then pcall(BridgeCallout.homeReset) end
    setWant(true)
    Bridge.leaveAt = nil
    Bridge.leaveTries = nil
    Bridge.rebuildSnap = nil
    Bridge.homeParked = false
    Bridge.respawnAt = nil
    Bridge.setMode("follow")
    if Bridge.alive() then return "already here" end


    local inCar = false
    pcall(function() inCar = BridgeData.owner():getVehicle() ~= nil end)
    if inCar then
        Bridge.greetOnReveal = nil
        local okIn, marked = pcall(function() return BridgeCar.markInside(BridgeData.owner(), "called from the car") end)
        if okIn and marked then return "in his car" end
    end
    return Bridge.spawnZombie()
end



function Bridge.goodbye()
    log("goodbye: " .. (Bridge.alive() and "leaving" or "not here"))
    if BridgeCallout ~= nil and type(BridgeCallout.homeReset) == "function" then pcall(BridgeCallout.homeReset) end
    setWant(false)
    Bridge.respawnAt = nil
    Bridge.homeParked = false
    if not Bridge.alive() then return "not here" end
    Bridge.speak("Goodbye")
    Bridge.leaveTries = nil
    Bridge.rebuildSnap = nil
    Bridge.leaveAt = Bridge.time + 120
    return "leaving"
end






function Bridge.genderNotice(text, ticks)
    Bridge.genderNoticeText = text
    Bridge.genderNoticeUntil = (Bridge.time or 0) + (ticks or 600)
end


function Bridge.genderCooldownLeft()
    local st = Bridge.store
    local now = os.time()
    local left = 0
    if st ~= nil then
        local at = tonumber(st.genderAt)
        if at ~= nil and at > 0 then
            left = Bridge.GENDER_SWAP_COOLDOWN - (now - at)
        end
    end
    local localLeft = (Bridge.genderCooldownUntil or 0) - now
    if localLeft > left then left = localLeft end
    if left < 0 then left = 0 end
    if left > Bridge.GENDER_SWAP_COOLDOWN then left = Bridge.GENDER_SWAP_COOLDOWN end
    return math.ceil(left)
end


function Bridge.genderInVehicle()
    local red = BridgeData.owner()
    local body = Bridge.body
    local inCar = false
    pcall(function()
        inCar = (red ~= nil and red:getVehicle() ~= nil) or (body ~= nil and body:getVehicle() ~= nil)
    end)
    if inCar then return true end
    if Bridge.parked == true then return true end
    if BridgeCar ~= nil then
        if type(BridgeCar.busy) == "function" and BridgeCar.busy() then return true end
        if type(BridgeCar.inCarForMenu) == "function" and BridgeCar.inCarForMenu() then return true end
        if BridgeCar.state ~= nil and BridgeCar.state ~= "idle" then return true end
    end
    return false
end


function Bridge.genderTaskBusy()
    if BridgeTask ~= nil and BridgeTask.active == true then
        if BridgeTask.kind == "shower" or BridgeTask.kind == "bath" then return true, "shower" end
        return true, "job"
    end
    if BridgeWash ~= nil and BridgeWash.busy ~= nil and BridgeWash.busy() then return true, "shower" end
    if BridgeHeal ~= nil and BridgeHeal.active == true then return true, "heal" end
    return false
end


function Bridge.genderInCombat()
    local fighting = false
    pcall(function()
        if BridgeFight ~= nil then
            fighting = (BridgeFight.state == "swing")
                or (type(BridgeFight.playerFightUntil) == "number" and BridgeFight.playerFightUntil > (Bridge.time or 0))
        end
    end)
    if fighting then return true end
    local red = BridgeData.owner()
    local body = Bridge.body
    pcall(function()
        fighting = (red ~= nil and red:isAttacking() == true) or (body ~= nil and body:isAttacking() == true)
    end)
    if fighting then return true end
    local last = nil
    if BridgeCallout ~= nil then last = tonumber(BridgeCallout.lastCombatAt) end
    local weaponLast = nil
    if BridgeWeapon ~= nil then weaponLast = tonumber(BridgeWeapon.lastFight) end
    local sec = 60
    if BridgeCallout ~= nil and type(BridgeCallout.SEC) == "number" then sec = BridgeCallout.SEC end
    local grace = Bridge.GENDER_COMBAT_GRACE * sec
    if last ~= nil and last > 0 and (Bridge.time or 0) - last < grace then return true end
    if weaponLast ~= nil and weaponLast > 0 and (Bridge.time or 0) - weaponLast < grace then return true end
    return false
end


function Bridge.genderGate()
    local left = Bridge.genderCooldownLeft()
    if left > 0 then return "block", "cooldown", left end
    if Bridge.genderInVehicle() then return "block", "vehicle" end
    local busy, kind = Bridge.genderTaskBusy()
    if busy then return "block", kind or "job" end
    if Bridge.genderInCombat() then return "block", "combat" end
    if BridgeInventory ~= nil and type(BridgeInventory.herTransferBusy) == "function"
            and BridgeInventory.herTransferBusy() then
        return "defer", "transfer"
    end
    return nil
end


function Bridge.genderGateMessage(mode, reason, wait)
    if reason == "cooldown" then
        return string.format("Gender change available in %ds", math.max(0, math.floor(tonumber(wait) or 0)))
    end
    if reason == "vehicle" then return "Cannot change gender in a vehicle" end
    if reason == "job" then return "Cannot change gender during a job" end
    if reason == "shower" then return "Cannot change gender during a shower" end
    if reason == "heal" then return "Cannot change gender while she is being treated" end
    if reason == "combat" then return "Cannot change gender during combat" end
    if reason == "transfer" then return "Changing gender after the current item transfer" end
    return "Cannot change gender right now"
end


function Bridge.liveOutfitSnapshot()
    if not Bridge.alive() or Bridge.kind ~= "zombie" then return nil, "no body" end
    if BridgeInventory == nil or type(BridgeInventory.snapshot) ~= "function" then return nil, "inventory" end
    pcall(function() BridgeInventory.dropGone(Bridge.body) end)
    local unstable = false
    pcall(function()
        local items = Bridge.body:getInventory():getItems()
        for i = 0, items:size() - 1 do
            local it = items:get(i)
            if it ~= nil and it:getWorldItem() ~= nil then
                unstable = true
                return
            end
        end
    end)
    if unstable then return nil, "item state" end
    local ok, snap = pcall(function()
        return BridgeInventory.encode(BridgeInventory.snapshot(Bridge.body))
    end)
    checkInventoryWarning()
    if not ok or BridgeItems.truncated == true then return nil, "outfit" end
    local st = Bridge.store
    local saved = BridgeItems.get(st)
    if snap == "" and st ~= nil and type(saved) == "string" and saved ~= "" then
        return nil, "outfit not ready"
    end
    return snap
end


function Bridge.saveOutfitForRebuild()
    Bridge.rebuildSnap = nil
    local snap, why = Bridge.liveOutfitSnapshot()
    if snap == nil then return false, why end
    if not Bridge.saveOutfit(snap, true) then return false, "save" end
    Bridge.rebuildSnap = snap
    return true, snap
end


function Bridge.genderSnapshotMessage(why)
    if why == "inventory" then return "Cannot change gender: inventory unavailable" end
    if why == "item state" then return "Cannot change gender: an item is still on the ground" end
    if why == "outfit" then return "Cannot change gender: outfit snapshot failed" end
    if why == "outfit not ready" then return "Cannot change gender: outfit is not ready" end
    if why == "save" then return "Cannot change gender: outfit could not be saved" end
    return "Cannot change gender: outfit unavailable"
end


Bridge.genderRespawnAt = nil
Bridge.genderPending = nil







function Bridge.say(text, opts)
    Bridge.lastSpokeText = tostring(text)
    Bridge.lastSpokeWhere = "none"
    Bridge.lastSpokeShown = false
    local said = "none"
    if BridgeCar ~= nil and BridgeCar.holdHidden() and Bridge.carLine(text) then
        said = "car"
        Bridge.noteSpoken(getTimestampMs() + Bridge.speechHoldMs())
    elseif Bridge.alive() then
        local ok = Bridge.speechLineFor(Bridge.body, text)
        if not ok then warn("overhead line failed, falling back to Say") end
        if ok then
            said = "line"
            local untilMs = getTimestampMs() + Bridge.speechHoldMs()
            Bridge.noteSpoken(untilMs)
            if BridgeName ~= nil then BridgeName.spoke(Bridge.body, untilMs) end
        else
            local ok2 = pcall(function() Bridge.body:Say(text) end)
            said = ok2 and "say" or "failed"
        end
    elseif Bridge.carLine(text) then
        said = "car"
        Bridge.noteSpoken(getTimestampMs() + Bridge.speechHoldMs())
    end
    local inChat = false
    if BridgeChat ~= nil and BridgeChat.sayCompanion ~= nil then
        inChat = BridgeChat.sayCompanion(text)
    end
    local visible = (said == "car" or said == "line" or said == "say")
    local shown, where = visible == true, visible and "overhead" or "blocked"
    Bridge.lastSpokeShown = shown == true
    Bridge.lastSpokeWhere = where
    if opts ~= nil and opts.talk == true and Bridge.alive() and Bridge.body ~= nil then
        pcall(Bridge.speechNoise, Bridge.body)
    end
    return "say body=" .. said .. " chat=" .. tostring(inChat)
end








function Bridge.alife(parts)
    local red = BridgeData.owner()
    if red == nil then return "alife: no player" end

    if type(ProjectALife) ~= "table" then return "alife: Project A-Life not active" end
    local kind = parts[3]
    local x, y, z = math.floor(red:getX()), math.floor(red:getY()), math.floor(red:getZ())
    local function stanceArgs(args, stance)
        if stance ~= nil and stance ~= "" then
            args.playerStance = stance
            if stance == "friendly" or stance == "hostile" then args.hostileOverride = stance end
        end
        return args
    end
    local function send(command, args)


        if type(ProjectALife.MenuRules) == "table" and type(ProjectALife.MenuRules.apply) == "function" then
            pcall(function() ProjectALife.MenuRules.apply(red) end)
        end
        pcall(function()
            local service = ProjectALife.DebugService
            if service ~= nil and type(service.setDiagnostics) == "function" and not isClient() then
                service.setDiagnostics(red, true)
            end
        end)


        sendClientCommand(red, "ProjectALife", command, args)
        log("alife " .. command .. " " .. tostring(kind) .. " at " .. x .. "," .. y)
        return "alife " .. command .. " sent"
    end
    if kind == "squad" then
        local d = tonumber(parts[6]) or 4
        return send("debugSpawn", stanceArgs({ mode = "roam", animation = "normal", placementMode = "here",
            arrival = "foot", count = tonumber(parts[5]) or 2, x = x + d, y = y, z = z,
            requestId = "swm" .. tostring(parts[1]) }, parts[4]))
    elseif kind == "encounter" then
        return send("debugSpawnCatalog", stanceArgs({ encounterId = parts[4], animation = "normal",
            placementMode = "here", arrival = "foot", count = tonumber(parts[6]) or 0,
            x = x + 4, y = y, z = z, requestId = "swm" .. tostring(parts[1]) }, parts[5]))
    elseif kind == "outpost" then

        local args = stanceArgs({ presetId = parts[4], persistent = false, mode = "guard",
            animation = "normal", placementMode = "here", arrival = "foot", x = x, y = y, z = z,
            requestId = "swm" .. tostring(parts[1]) }, parts[5])
        if parts[6] ~= nil and parts[6] ~= "" then args.factionId = parts[6] end
        return send("debugBuildOutpost", args)
    elseif kind == "clear" then
        return send("debugPurgeActors", { radius = tonumber(parts[4]) or 40, x = x, y = y })
    end
    return "alife: squad|encounter|outpost|clear"
end


function Bridge.compat(parts)
    local module = rawget(_G, "BridgeALifeCompat")
    if type(module) ~= "table" then return "compat: BridgeALifeCompat not loaded" end
    if parts[3] == "selftest" and type(module.selftest) == "function" then return module.selftest() end
    if type(module.status) ~= "function" then return "compat: no status" end
    return module.status()
end


Bridge.swmCmdRing = Bridge.swmCmdRing or {}
Events.OnServerCommand.Add(function(module, command, args)
    if module == "Bridge" or module == "ProjectALife" then
        local ring = Bridge.swmCmdRing
        ring[#ring + 1] = tostring(module) .. "/" .. tostring(command)
        while #ring > 8 do table.remove(ring, 1) end
    end
end)

Events.OnServerCommand.Add(function(module, command, args)
    if module ~= "ProjectALife" or type(command) ~= "string" then return end
    if string.find(command, "Result", 1, true) == nil then return end
    pcall(function()
        local parts = {}
        for k, v in pairs(type(args) == "table" and args or {}) do
            if type(v) ~= "table" then parts[#parts + 1] = tostring(k) .. "=" .. tostring(v) end
        end
        table.sort(parts)
        log("alife reply " .. command .. ": " .. table.concat(parts, " "))
    end)
end)















function Bridge.voice(name)
    if not Bridge.alive() then return "no body" end
    return BridgeSound.voice(Bridge.body, name, 20)
end


function Bridge.soundInfo()
    if not Bridge.alive() or Bridge.body == nil then return "no body" end
    local info = BridgeVoice.info(Bridge.body)
    local voice = nil
    pcall(function() voice = BridgeData.voiceText(Bridge.store) end)
    if voice == nil then return info end
    return info .. " style=" .. voice
end




Bridge.swingSpy = nil
function Bridge.spySwing(owner, weapon)
    if not Bridge.verbose or owner == nil or owner ~= BridgeData.owner() then return end
    local b = Bridge.body
    if b == nil then return end
    local d = 99
    pcall(function() d = math.sqrt((b:getX() - owner:getX()) ^ 2 + (b:getY() - owner:getY()) ^ 2) end)
    if d > 3 then return end
    local w = "hands"
    pcall(function() if weapon ~= nil then w = weapon:getType() end end)
    Bridge.swingSpy = { t = Bridge.time, dHer = d, weapon = w, hits = {}, her = false }
end

function Bridge.spyHit(zombie, attacker, isBody)
    local spy = Bridge.swingSpy
    if spy == nil or attacker ~= BridgeData.owner() then return end
    if isBody then spy.her = true return end
    local rec = { z = zombie, hp = nil, d = 99 }
    pcall(function() rec.hp = zombie:getHealth() end)
    pcall(function()
        local b = Bridge.body
        rec.d = math.sqrt((zombie:getX() - b:getX()) ^ 2 + (zombie:getY() - b:getY()) ^ 2)
    end)
    spy.hits[#spy.hits + 1] = rec
end


function Bridge.spyTick()
    local spy = Bridge.swingSpy
    if spy == nil or Bridge.time - spy.t < 30 then return end
    Bridge.swingSpy = nil
    local parts = {}
    for _, h in ipairs(spy.hits) do
        local now = nil
        pcall(function() now = h.z:getHealth() end)
        parts[#parts + 1] = string.format("zombie %.1f from her hp %.2f->%s", h.d, h.hp or -1,
            now and string.format("%.2f", now) or "?")
    end
    local her = "?"
    pcall(function() her = tostring(Bridge.body and Bridge.body:isShootable()) end)
    vlog(string.format("player swing %s, her %.1f away: %s%s (her shootable now %s)", spy.weapon, spy.dHer,
        #parts > 0 and table.concat(parts, "; ") or "no zombie hit",
        spy.her and ", HER BODY HIT" or "", her))
end






function Bridge.onHitZombie(zombie, attacker, bodyPart, weapon)
    if instanceof(attacker, "IsoPlayer") then
        pcall(function() if BridgeKills ~= nil then BridgeKills.clear(zombie) end end)
    end
    local ok, isBody = pcall(function() return zombie:getVariableBoolean(CFG.BODY.VAR) end)
    if ok then pcall(function() Bridge.spyHit(zombie, attacker, isBody and not reusedBody(zombie)) end) end
    if not ok or not isBody or reusedBody(zombie) then return end
    if not Bridge.mp and Bridge.body ~= nil and zombie ~= Bridge.body then return end
    pcall(function() zombie:setAvoidDamage(true) end)
    if instanceof(attacker, "IsoPlayer") then
        local hp = nil
        pcall(function() hp = zombie:getHealth() end)
        if hp ~= nil then Bridge.hitRestore = { z = zombie, hp = hp, tick = Bridge.tick } end
        pcall(function()
            local w = attacker:getPrimaryHandItem()
            local ranged = w ~= nil and instanceof(w, "HandWeapon") and w:isRanged() == true
            log("hit: ranged=" .. tostring(ranged) .. " shootable=" .. tostring(zombie:isShootable()))
        end)




        if not Bridge.mortal then

            if zombie == Bridge.body then Bridge.hitClean = { tick = Bridge.tick } else Bridge.copyHit[zombie] = Bridge.time end
        end
        log("body hit by player " .. tostring(attacker:getUsername()))
        return
    end

    if zombie == Bridge.body then Bridge.voice("PainFromHitBlunt") end
end






function Bridge.protectBodies()
    local b = Bridge.body
    if b ~= nil and Bridge.kind == "zombie" then
        pcall(function() if b:isShootable() then b:setShootable(false) end end)
    end
    for z in pairs(Bridge.seen) do
        if z ~= b then
            pcall(function() if z:isShootable() then z:setShootable(false) end end)
        end
    end
end


function Bridge.keepHealth(body)
    local hp, dead = nil, false
    pcall(function() hp = body:getHealth() end)
    pcall(function() dead = body:isDead() or body:isOnKillDone() end)
    if hp == nil or dead or hp >= healthBuffer() then return false end
    pcall(function() body:setHealth(healthBuffer()) end)
    if hp <= 0 or Bridge.time - (Bridge.hpLogAt or -99999) >= 600 then
        Bridge.hpLogAt = Bridge.time
        log(string.format("health %.2f set by something else, back to %d", hp, healthBuffer()))
    end
    return true
end



Bridge.corpseWatch = nil
function Bridge.corpseSweep()
    local w = Bridge.corpseWatch
    if w == nil then return end
    if Bridge.time > w.untilT then Bridge.corpseWatch = nil return end
    local cell = getCell()
    if cell == nil then return end
    for dx = -1, 1 do
        for dy = -1, 1 do
            local sq = cell:getGridSquare(w.x + dx, w.y + dy, w.z)
            if sq ~= nil then
                local list = sq:getDeadBodys()
                for i = (list and list:size() or 0) - 1, 0, -1 do
                    local c = list:get(i)
                    local hers = false
                    local puppet = BridgeSeatPuppet ~= nil and type(BridgeSeatPuppet.isCorpse) == "function"
                        and BridgeSeatPuppet.isCorpse(c)
                    pcall(function()
                        if puppet then return end
                        local skin = nil
                        pcall(function() skin = c:getHumanVisual():getSkinTexture() end)


                        local marked = false
                        pcall(function() marked = c:hasModData() and c:getModData().notAloneBody == true end)

                        local female, mySkin = w.female, w.skin
                        if female == nil then female = BridgeData.isFemale(Bridge.store) end
                        if mySkin == nil then mySkin = BridgeData.skinOf(Bridge.store) end
                        hers = c:isZombie() and c:isFemale() == female and (tostring(skin or "") == mySkin or marked)
                            and Bridge.herOutfit(c)
                    end)
                    if hers then
                        pcall(function() sq:removeCorpse(c, false) end)
                        log(string.format("her corpse removed at %d,%d", w.x + dx, w.y + dy))
                    end
                end
            end
        end
    end
end











function Bridge.onZombieDead(zombie)
    if BridgeSeatPuppet ~= nil and type(BridgeSeatPuppet.is) == "function" and BridgeSeatPuppet.is(zombie) then return end
    local ok, isBody = pcall(function() return zombie:getVariableBoolean(CFG.BODY.VAR) end)
    if not ok or not isBody or reusedBody(zombie) then return end


    pcall(function()
        local by = zombie:getAttackedBy()
        local who = "nil"
        if by ~= nil then
            who = instanceof(by, "IsoPlayer") and "player" or (instanceof(by, "IsoZombie") and "zombie" or "other")
        end
        local uid = nil


        if by ~= nil then pcall(function() uid = by:getModData().ProjectALifeUID end) end
        log(string.format("body killed: attacker=%s alife=%s health=%.2f", who, tostring(uid), zombie:getHealth()))
    end)

    pcall(function() if zombie:isSittingOnFurniture() then zombie:setSittingOnFurniture(false) end end)
    if zombie == Bridge.body then BridgeMove.seatFlag = false end
        pcall(function() BridgeSound.voiceAuto(zombie, "DeathAlone", 0) end)
    if Bridge.mp then
        pcall(function() zombie:setPrimaryHandItem(nil) end)
        pcall(function() zombie:setSecondaryHandItem(nil) end)
        pcall(function() zombie:clearItemsToSpawnAtDeath() end)
        pcall(function()
            local inv = zombie:getInventory()
            local items = inv:getItems()
            for i = items:size() - 1, 0, -1 do
                local item = items:get(i)
                if item ~= nil and not zombie:isEquippedClothing(item) then inv:Remove(item) end
            end
        end)
    elseif zombie == Bridge.body then





        local n = 0
        pcall(function() n = #BridgeInventory.decode(Bridge.store.items or "") end)
        log("body died: snapshot kept, " .. tostring(n) .. " items come back with her")
        Bridge.wornTypes = nil


        pcall(function() zombie:setPrimaryHandItem(nil) end)
        pcall(function() zombie:setSecondaryHandItem(nil) end)
        pcall(function() zombie:getWornItems():clear() end)
        pcall(function() zombie:getItemVisuals():clear() end)
        pcall(function() zombie:clearAttachedItems() end)
        pcall(function() zombie:clearItemsToSpawnAtDeath() end)
        pcall(function() zombie:getInventory():clear() end)
        pcall(function()
            Bridge.corpseWatch = { x = math.floor(zombie:getX()), y = math.floor(zombie:getY()), z = math.floor(zombie:getZ()),
                                   untilT = Bridge.time + 300, female = BridgeData.isFemale(Bridge.store),
                                   skin = BridgeData.skinOf(Bridge.store) }
        end)
    end
    Bridge.seen[zombie] = nil
    local id = nil
    pcall(function() id = zombie:getPersistentOutfitID() end)
    if Bridge.mp then


        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "died", { id = id }) end)
    end
    local mine = (zombie == Bridge.body) or (Bridge.mp and Bridge.store ~= nil and id ~= nil and id == Bridge.store.bodyId)
    if not mine then return end
    Bridge.restoreRed()
    pcall(function() BridgeHeal.stop("body died") end)
    pcall(function() BridgeWash.stop("body died") end)
    if Bridge.store ~= nil and not Bridge.mp then Bridge.store.bodyId, Bridge.store.onlineId = nil, nil end
    Bridge.body = nil
    Bridge.kind = nil
    Bridge.hiddenSince = nil
    Bridge.holdPos = nil
    Bridge.walkTypeSet = nil
    Bridge.pose = nil
    Bridge.target = nil
    BridgeMove.reset(nil)
    BridgeFight.reset(nil)
    Bridge.groundTicks = 0
    Bridge.floorStuck = 0
    Bridge.floorTier = 0
    Bridge.hitRestore = nil
    Bridge.respawnAt = Bridge.time + 600
    Bridge.result = "body died, back in 10 s"

    pcall(function() BridgeBandits.forgetCorpse(zombie:getX(), zombie:getY(), zombie:getZ()) end)

    pcall(function() BridgeInventory.forgetBody(zombie) end)


    pcall(function()
        zombie:removeFromWorld()
        zombie:removeFromSquare()
    end)
    log("body died, corpse removed")
    Bridge.notePoseFail("died")
end


CFG.FAILSAFE = {}
CFG.FAILSAFE.LIMIT, CFG.FAILSAFE.WINDOW, CFG.FAILSAFE.COOLDOWN = 3, 3600, 600

function Bridge.notePoseFail(why)
    if Bridge.mp then return false end
    local fs = Bridge.failSafe
    if fs == nil then
        fs = { count = 0, at = nil, tripAt = nil }
        Bridge.failSafe = fs
    end
    if Bridge.time - (fs.at or -1e18) > CFG.FAILSAFE.WINDOW then fs.count = 0 end
    fs.at = Bridge.time
    fs.count = fs.count + 1
    if fs.count < CFG.FAILSAFE.LIMIT then return false end
    fs.count = 0
    if fs.tripAt ~= nil and Bridge.time - fs.tripAt < CFG.FAILSAFE.COOLDOWN then return false end
    fs.tripAt = Bridge.time
    Bridge.failSafeRespawn(why)
    return true
end

function Bridge.failSafeRespawn(why)
    log("fail-safe: " .. tostring(why) .. " " .. tostring(CFG.FAILSAFE.LIMIT) .. "x, putting her back at the player")
    Bridge.result = "fail-safe respawn: " .. tostring(why)
    local body = Bridge.body
    pcall(function() if BridgeTask ~= nil then BridgeTask.cancel("fail-safe") end end)
    pcall(function() if BridgeMove ~= nil and BridgeMove.sitFlagOff ~= nil then BridgeMove.sitFlagOff(body) end end)
    if body ~= nil then
        pcall(function() body:setBumpType("") end)
        pcall(function() Bridge.unhumanize(body) end)
        pcall(function() body:removeFromSquare() end)
        pcall(function() body:removeFromWorld() end)
    end
    if body ~= nil and BridgeBandits ~= nil then
        pcall(function() BridgeBandits.forgetCorpse(body:getX(), body:getY(), body:getZ()) end)
    end
    if Bridge.store ~= nil and not Bridge.mp then Bridge.store.bodyId, Bridge.store.onlineId = nil, nil end
    Bridge.body = nil
    Bridge.kind = nil
    Bridge.hiddenSince = nil
    Bridge.holdPos = nil
    Bridge.walkTypeSet = nil
    Bridge.pose = nil
    Bridge.target = nil
    Bridge.hitRestore = nil
    Bridge.groundTicks = 0
    Bridge.floorStuck = 0
    Bridge.floorTier = 0
    pcall(function() BridgeMove.reset(nil) end)
    pcall(function() BridgeFight.reset(nil) end)
    pcall(function() BridgeHeal.stop("fail-safe") end)
    pcall(function() BridgeWash.stop("fail-safe") end)
    pcall(function() Bridge.restoreRed() end)
    Bridge.leaveAt = nil
    Bridge.stash = nil
    if Bridge.store ~= nil then Bridge.store.want = true end
    Bridge.respawnAt = Bridge.time
end






CFG.ENGINE_STATES = { "climbfence", "climbwindow", "getup", "onground", "staggerback", "hitreaction", "falldown",
                        "knockeddown", "falling", "sitting" }
local function engineState(asn)
    if asn == nil then return false end
    for _, name in ipairs(CFG.ENGINE_STATES) do
        if string.sub(asn, 1, #name) == name then return true end
    end
    return false
end




local function traceState(body)
    if Bridge.tick >= BridgeMove.traceUntil then return end
    local asn, bump, alerted, flag, bumped = "?", "?", "?", "?", "?"
    pcall(function() asn = tostring(body:getActionStateName()) end)
    pcall(function() bump = tostring(body:getBumpType()) end)

    pcall(function() alerted = tostring(body:getVariableBoolean("alerted")) end)
    pcall(function() bumped = tostring(body:getVariableBoolean("bumped")) end)
    pcall(function() flag = tostring(body:isReanimatedForGrappleOnly()) end)
    local fin, moving, pf = "?", "?", "?"
    pcall(function() fin = tostring(body:getVariableBoolean("BumpAnimFinished")) end)
    pcall(function() moving = tostring(body:getVariableBoolean("bMoving")) end)
    pcall(function() pf = tostring(body:getVariableBoolean("bPathfind")) end)
    local x, y = body:getX(), body:getY()
    local sig = string.format("%s|%s|%s|%s|%s|%s|%s|%s|%s|%.1f|%.1f",
        asn, bump, bumped, fin, moving, pf, alerted, flag, tostring(Bridge.hiddenSince ~= nil), x, y)
    if sig == Bridge.traceSig then return end
    Bridge.traceSig = sig
    log(string.format("state t=%d asn=%s bump=%s bumped=%s fin=%s moving=%s pathfind=%s alerted=%s flag=%s hidden=%s x=%.2f y=%.2f",
        Bridge.tick, asn, bump, bumped, fin, moving, pf, alerted, flag, tostring(Bridge.hiddenSince ~= nil), x, y))
end




local function handProbe(body, where)
    if not Bridge.verbose then return end
    pcall(function()
        local now = body:getPrimaryHandItem()
        local was = Bridge.handSeen
        if now ~= was then
            if Bridge.handSeenSet then
                local keys = {}
                local data = body:getModData()
                if type(data) == "table" then
                    for k, _ in pairs(data) do
                        if string.find(tostring(k), "ALife", 1, true) ~= nil then keys[#keys + 1] = tostring(k) end
                    end
                end
                table.sort(keys)
                vlog(string.format("hand changed at %s: %s -> %s state=%s bump=%s fight=%s alife=[%s]", where,
                    was and tostring(was:getType()) or "nil", now and tostring(now:getType()) or "nil",
                    tostring(body:getActionStateName()), tostring(body:getBumpType()),
                    tostring(BridgeFight.state), table.concat(keys, ",")))
            end
            Bridge.handSeen = now
        end
        Bridge.handSeenSet = true
    end)
end





CFG.LOOK = {}
CFG.LOOK.ONCE = {}
for _, n in ipairs({ "BandageHead", "BandageLeftArm", "BandageLeftLeg", "BandageLowerBody", "BandageRightArm",
    "BandageRightLeg", "BandageUpperBody", "ChewNails", "EmoteClap", "EmoteComeHere", "EmoteNo", "EmoteNoThankYou",
    "EmoteShrug", "EmoteThankYou", "EmoteUndecided", "EmoteWaveHi", "EmoteYes", "PainHead", "PullAtCollar",
    "ShiftWeight", "TreatHigh", "TreatLow", "TreatMid", "WeaponAttachBack", "WeaponAttachBeltLeft",
    "WeaponAttachBeltRight", "WeaponDetachBack", "WeaponDetachBeltLeft", "WeaponDetachBeltRight", "WipeBrow",
    "WipeHead", "WindowOpen", "IdleExt01_1H", "IdleExt02_1H", "IdleExt03_1H", "IdleExt01_2H", "IdleExt02_2H",
    "IdleExt03_2H", "IdleExt01_Handgun", "IdleExt02_Handgun", "IdleExt03_Handgun", "IdleExt01_Rifle",
    "IdleExt02_Rifle", "IdleExt03_Rifle", "NAPghugHigh2", "NAPghugLow2", "NAPghugHigh1", "NAPghugHigh3",
    "NAPGDance2Lead", "NAPGDance2Follow", "NAPGMassageL", "NAPGMassageF", "NAPGKissL", "NAPGDanceLead",
    "NAPGbump1", "NAPGbump2", "NAPGbump3", "NAPGshake1", "NAPGshake2", "NAPGshake3", "NAPGKissF" }) do CFG.LOOK.ONCE[n] = true end
function Bridge.isLookOnce(name) return type(name) == "string" and CFG.LOOK.ONCE[name] == true end










local snapshotMemoTick, snapshotMemoBody, snapshotMemoList = nil, nil, nil


CFG.ARMED = {}
CFG.ARMED.STILL = 1500
CFG.ARMED.CALM = 1800
CFG.ARMED.COOLDOWN = 3600
CFG.ARMED.COOLDOWN_RAND = 3600

CFG.ARMED.IDLE = {
    none = { "ShiftWeight", "ChewNails", "WipeBrow", "PullAtCollar", "WipeHead" },
    ["1h"] = { "IdleExt01_1H", "IdleExt02_1H", "IdleExt03_1H" },
    ["2h"] = { "IdleExt01_2H", "IdleExt02_2H", "IdleExt03_2H" },
    handgun = { "IdleExt01_Handgun", "IdleExt02_Handgun", "IdleExt03_Handgun" },
    rifle = { "IdleExt01_Rifle", "IdleExt02_Rifle", "IdleExt03_Rifle" },
}



Bridge.probe = Bridge.probe == true
Bridge.probeAcc = Bridge.probeAcc or {}
Bridge.probeCnt = Bridge.probeCnt or {}

local function probeT()
    if not Bridge.probe then return nil end
    local v = nil
    pcall(function() v = getTimestampMs() end)
    return v
end

local function probeAdd(key, t0, t1)
    if not Bridge.probe or t0 == nil or t1 == nil then return end
    local ms = t1 - t0
    if ms < 0 then return end
    Bridge.probeAcc[key] = (Bridge.probeAcc[key] or 0) + ms
    Bridge.probeCnt[key] = (Bridge.probeCnt[key] or 0) + 1
end




local SHOVE_CONTACT = 0.5
local SHOVE_CONTACT_FAST = 0.8
local SHOVE_APPROACH = 0.3
































CFG.LOOK.RUN_ON, CFG.LOOK.RUN_OFF = 0.046, 0.041
CFG.LOOK.GAP_RUN, CFG.LOOK.GAP_WALK = 3.5, 2.5
CFG.LOOK.GAIT_HOLD = 24


CFG.COPY = {}
CFG.COPY.FALL = { "hitreaction", "staggerback", "falldown", "knockeddown", "onground", "getup" }
CFG.COPY.AGGRO = { ["lunge-network"] = true, ["attack-network"] = true, ["face-target"] = true, lunge = true,
    attack = true, turnalerted = true }









Bridge.copySwing = {}



Events.OnTickEvenPaused.Add(function()
    if Bridge == nil then return end
    if type(Bridge.every) == "function" and not Bridge.every(4) then return end
    pcall(Bridge.copyStaleEnd)
end)








Bridge.strays = {}








Bridge.bodyIndex = {}








Bridge.guestWatch = {}

CFG.BODY.AI_GAP = 1









local function updatePlayerBody()
    if Bridge.manualUpdate then
        pcall(function() Bridge.body:update() end)
    end
    if Bridge.follow and (Bridge.tick - Bridge.lastPath) >= CFG.PATH_EVERY then
        Bridge.lastPath = Bridge.tick
        local red = BridgeData.owner()
        if red ~= nil and dist2d(Bridge.body, red) > CFG.FOLLOW_DIST then
            pcall(function() Bridge.body:pathToCharacter(red) end)
        end
    end
    if Bridge.target and (Bridge.tick - Bridge.lastPath) >= CFG.PATH_EVERY then
        Bridge.lastPath = Bridge.tick
        local t = Bridge.target
        pcall(function() Bridge.body:pathToLocationF(t.x, t.y, t.z) end)
    end
end











CFG.SAFE_COMMANDS = { say = true, voice = true, quiet = true, come = true, follow = true, go = true, wait = true,
    rest = true, stop = true, mode = true, sit = true, stand = true, sleep = true, anim = true, walk = true,
    keep = true, far = true, combat = true, ["goto"] = true, chop = true, trace = true, sq = true, doors = true, status = true,
    items = true, wounds = true, heal = true, wash = true, name = true, call = true, goodbye = true, menu = true,
    kills = true, lose = true, despawn = true, rel = true, gift = true, places = true, home = true, itemselftest = true,
    gunselftest = true, targetselftest = true, banditselftest = true, guntalk = true, zscan = true, zsselftest = true, ffselftest = true, bathselftest = true,
    homeselftest = true, sleepselftest = true, sleepfix = true, depositselftest = true,
    friendselftest = true, knoxselftest = true, knoxsurvivorsselftest = true, livingworldselftest = true, theodoreselftest = true, thecompat = true, light = true, sight = true,
    exercise = true, endurance = true, exhaustion = true, skills = true, task = true, shower = true, bath = true, sound = true, meet = true,
    perf = true, gunstate = true, loscombatselftest = true, mourn = true, diag = true, events = true, logdump = true, farmdebug = true,
    homecache = true,
    look = true, take = true, sizeselftest = true, chores = true, choresselftest = true,
    questsurvivorsselftest = true, questsurvivors = true, corpsespot = true, read = true, readselftest = true, eatreset = true,
    job = true, target = true, ["assert"] = true, scenario = true, wait = true, verbose = true, help = true, waitfor = true, shot = true, profile = true, give = true, wear = true, knockdown = true, memory = true }



CFG.DEV_MP_COMMANDS = { mood = true, rel = true, gift = true, car = true, places = true, corpsespot = true }
























































































































































































































































































































































































Events.OnTickEvenPaused.Add(function() if Bridge.noShootTick then Bridge.noShootTick() end end)

Events.OnTick.Add(function() if Bridge.noFireTick then Bridge.noFireTick() end end)




















Events.OnTick.Add(function()
    if Bridge.kind ~= "zombie" or Bridge.body == nil then return end
    Bridge.keepHidden(Bridge.body, "tick")
end)


















function Bridge.dropLostBody()
    local old = Bridge.body
    if old == nil or Bridge.mp then return false end
    local ours, inWorld = false, false
    pcall(function() ours = old:getVariableBoolean(CFG.BODY.VAR) end)
    pcall(function() inWorld = old:isExistInTheWorld() end)
    if not ours or not inWorld then return false end
    pcall(function() old:setPrimaryHandItem(nil) end)
    pcall(function() old:setSecondaryHandItem(nil) end)
    pcall(function() old:getWornItems():clear() end)
    pcall(function() old:getItemVisuals():clear() end)
    pcall(function() old:clearAttachedItems() end)
    pcall(function() old:clearItemsToSpawnAtDeath() end)
    pcall(function() old:getInventory():clear() end)
    pcall(function() BridgeInventory.forgetBody(old) end)
    pcall(function()
        old:removeFromWorld()
        old:removeFromSquare()
    end)
    Bridge.seen[old] = nil
    Bridge.body, Bridge.kind = nil, nil
    log("lost body still in the world: stripped and removed before a new one")
    return true
end





function Bridge.nowMs()
    local ms = nil
    pcall(function() ms = getTimestampMs() end)
    if type(ms) ~= "number" then ms = math.floor(Bridge.time * 1000 / 60) end
    return ms
end


function Bridge.spawnSelectorStagingAt(x, y)
    local ss = SpawnSelector
    if type(ss) ~= "table" or type(ss.STAGING_X) ~= "number" or type(ss.STAGING_Y) ~= "number" then return false end
    return math.floor(x) == ss.STAGING_X and math.floor(y) == ss.STAGING_Y
end


function Bridge.spawnSelectorStaging(red)
    local at = false
    pcall(function()
        if red:getModData().SpawnSelectorComplete == true then return end
        at = Bridge.spawnSelectorStagingAt(red:getX(), red:getY())
    end)
    return at
end



function Bridge.arrivalHoldStart(why)
    local grace = 15000
    pcall(function() if type(SpawnSelector.ARRIVAL_GRACE_MS) == "number" then grace = SpawnSelector.ARRIVAL_GRACE_MS end end)
    Bridge.arrivalHold = Bridge.nowMs() + grace + 500
    log(string.format("%s: Spawn Selector removes zombies around the arrival point for %.1f s, companion waits",
        tostring(why), grace / 1000))
end









CFG.LOST = {}
CFG.LOST.AFTER = 180
CFG.LOST.EXISTED = 600
CFG.LOST.RETRY = { 180, 300, 600 }








CFG.STALE.ID_CAP = 256


















CFG.TELEPORT = {}
CFG.TELEPORT.JUMP = 100
CFG.TELEPORT.FAR = 150

CFG.CLIMB = {}
CFG.CLIMB.GRACE = 15
CFG.MAX_PENDING = 600
CFG.MISMATCH = {}
CFG.MISMATCH.TICKS = 300
CFG.MISMATCH.STILL = 0.3
CFG.LADDER = {}
CFG.LADDER.RADIUS = 1
CFG.LADDER.RETRY = 10
CFG.PULL_RETRY = 30

Bridge.floorPull = nil
Bridge.floorMismatchSince = nil
Bridge.zPrev = nil
Bridge.xyPrev = nil



CFG.LADDER.FLAGS = {
    "ladderN", "ladderS", "ladderE", "ladderW",
    "climbSheetN", "climbSheetS", "climbSheetE", "climbSheetW",
    "climbSheetTopN", "climbSheetTopS", "climbSheetTopE", "climbSheetTopW",
}

CFG.LADDER.SPRITES = {
    "industry_railroad_05_20", "industry_railroad_05_21", "industry_railroad_05_36",
    "industry_railroad_05_37", "industry_railroad_05_56", "industry_railroad_05_57",
    "industry_railroad_05_58", "industry_railroad_05_59",
    "carpentry_02_84", "carpentry_02_85", "carpentry_02_86", "carpentry_02_87",
    "location_sewer_01_32", "location_sewer_01_33", "location_sewer_01_48", "location_sewer_01_49",
    "advertising_01_6", "advertising_01_14",
    "ladders_01_",
    "basement_objects_02_",
    "recreational_sports_01_32", "recreational_sports_01_33",
    "pur_ladderw", "pur_hatchw",
}

CFG.CLIMB.FLAGS = { "ClimbRope", "ClimbLadder", "AparosaLadder" }

local function playerIsClimbingRope(red)
    return red:isClimbingRope() == true
end

local function playerIsClimbing(red)
    return red:isClimbing() == true
end

local function playerHasVar(red, flag)
    return red:getVariableBoolean(flag) == true
end

local function playerIclnClimbing(red)
    if not red:hasModData() then return false end
    local md = red:getModData()
    return md ~= nil and md.ICLNClimbState ~= nil
end

local climbMemoTick, climbMemoRed, climbMemoValue = nil, nil, nil

function Bridge.climbSignal(red)
    if red == nil then return nil end
    local tick = Bridge ~= nil and Bridge.tick or 0
    if climbMemoTick == tick and climbMemoRed == red then return climbMemoValue end
    local value = nil
    local okRope, rope = pcall(playerIsClimbingRope, red)
    if okRope and rope == true then
        value = "rope"
    else
        local okClimb, climbing = pcall(playerIsClimbing, red)
        if okClimb and climbing == true then
            value = "ladder"
        else
            for i = 1, #CFG.CLIMB.FLAGS do
                local okVar, on = pcall(playerHasVar, red, CFG.CLIMB.FLAGS[i])
                if okVar and on == true then value = "ladder" break end
            end
            if value == nil then
                local okIcln, icln = pcall(playerIclnClimbing, red)
                if okIcln and icln == true then value = "ladder" end
            end
        end
    end
    climbMemoTick, climbMemoRed, climbMemoValue = tick, red, value
    return value
end

function Bridge.onStairs(square)
    if square == nil then return false end
    local on = false
    pcall(function() on = square:HasStairs() == true end)
    return on
end

function Bridge.barrierClimb(red)
    if red == nil then return false end
    local on = false
    pcall(function()
        local asn = tostring(red:getActionStateName())
        if asn == "climbwindow" or asn == "climbfence" then on = true end
    end)
    if on then return true end
    pcall(function()
        local bump = tostring(red:getBumpType())
        if bump == "ClimbWindow" or bump == "ClimbFenceEnd" or bump == "ClimbFenceTall" then on = true end
    end)
    return on
end










Bridge.drive = nil
CFG.DRIVE_ROUTES = {
    line = { { 0, -15 }, { pause = 90 } },
    startstop = { { 0, -5 }, { pause = 40 }, { 0, -10 }, { pause = 40 }, { 0, -15 }, { pause = 90 } },
    zigzag = { { 3, -3 }, { -3, -6 }, { 3, -9 }, { -3, -12 }, { pause = 90 } },
    uturn = { { 0, -8 }, { pause = 20 }, { 0, 0 }, { pause = 90 } },
}
CFG.DRIVE_ROUTES.circle = (function()
    local t = {}
    for i = 1, 16 do
        local a = i / 16 * 2 * math.pi
        t[#t + 1] = { 4 * math.sin(a), -4 + 4 * math.cos(a) }
    end
    t[#t + 1] = { pause = 90 }
    return t
end)()








local function carTick(red)
    if BridgeCar == nil then return end
    red = red or BridgeData.owner()
    local ok, err = pcall(BridgeCar.tick, red)
    if not ok and Bridge.every(600) then warn("car tick failed: " .. tostring(err)) end
    if BridgeHeal ~= nil and type(BridgeHeal.parkedTick) == "function" then
        local okH, errH = pcall(BridgeHeal.parkedTick, red)
        if not okH and Bridge.every(600) then warn("parked heal tick failed: " .. tostring(errH)) end
    end
    if BridgeSeatPuppet ~= nil and type(BridgeSeatPuppet.tick) == "function" then
        local okP, errP = pcall(BridgeSeatPuppet.tick)
        if not okP and Bridge.every(600) then warn("seat puppet tick failed: " .. tostring(errP)) end
    end
end

local function driveTick(red)
    if BridgeDrive == nil then return end
    local ok, err = pcall(BridgeDrive.tick, red)
    if not ok and Bridge.every(600) then warn("drive tick failed: " .. tostring(err)) end
end




function Bridge.every(n, phase)
    phase = phase or 0
    return math.floor((Bridge.time - phase) / n) > math.floor((Bridge.prevTime - phase) / n)
end


function Bridge.view3D(pn)
    if pn ~= nil and pn ~= 0 then return false end
    if type(getNumActivePlayers) == "function" then
        local ok, n = pcall(getNumActivePlayers)
        if ok and type(n) == "number" and n > 1 then return false end
    end
    local mode = 0
    pcall(function() if PZ3D ~= nil and PZ3D.cameraMode ~= nil then mode = PZ3D.cameraMode() or 0 end end)
    if mode ~= 0 then return true end
    local v = Viewpoint and Viewpoint.View
    if v ~= nil and type(v.next) == "function" then
        local ok, n = pcall(v.next)
        if ok and (n == "third" or n == "isometric") then return true end
        if ok and n == "first" then return false end
    end
    return false
end

function Bridge.screenPoint(pn, x, y, z, lift)
    lift = lift or 0
    if Bridge.screenProject ~= nil and Bridge.view3D(pn) then
        local sx, sy = Bridge.screenProject(pn, x, y, z, lift)
        if sx ~= nil and sy ~= nil then return sx, sy end
        return nil
    end
    return isoToScreenX(pn, x, y, z + lift), isoToScreenY(pn, x, y, z + lift)
end


function Bridge.onTick()
    if Bridge == nil then Bridge = BridgeKeep end
    Bridge.tick = Bridge.tick + 1
    local dt = 1
    pcall(function() dt = getGameTime():getRealworldSecondsSinceLastUpdate() * 60 end)
    if type(dt) ~= "number" or dt ~= dt or dt <= 0 then dt = 1 end
    if dt > 5 then dt = 5 end
    Bridge.dt = dt
    Bridge.prevTime = Bridge.time
    Bridge.time = Bridge.time + dt
    pcall(Bridge.lootFlushTick)
    if type(getLuaDebuggerErrorCount) == "function" then
        local errN = 0
        local okN, vN = pcall(errCount)
        if okN then errN = vN end
        if errN ~= (Bridge.errSeen or 0) then pcall(Bridge.feedLuaErrors) end
    end
    if BridgeHorse ~= nil and not BridgeHorse.softDisabled and type(BridgeHorse.tick) == "function" then pcall(BridgeHorse.tick) end
    if BridgeInventory ~= nil and type(BridgeInventory.outfitSaveTick) == "function" then
        pcall(BridgeInventory.outfitSaveTick)
    end
    if BridgeBackup ~= nil then pcall(BridgeBackup.tick) end
    pcall(Bridge.mournTick)
    if Bridge.corpseWatch ~= nil then pcall(Bridge.corpseSweep) end
    pcall(Bridge.newLifeTick)
    if Bridge.swingSpy ~= nil then pcall(Bridge.spyTick) end

    Bridge.clockFrames = (Bridge.clockFrames or 0) + 1
    if Bridge.every(600) then
        local span = Bridge.time - (Bridge.clockFrom or 0)
        vlog(string.format("clock: frames=%d time=%.1f dt=%.3f fps=%.0f", Bridge.clockFrames, span,
            span / Bridge.clockFrames, 60 * Bridge.clockFrames / math.max(span, 1)))
        Bridge.clockFrames, Bridge.clockFrom = 0, Bridge.time
    end
    local red = BridgeData.owner()
    pcall(Bridge.driveStep)
    pcall(Bridge.pullOnTeleport, red)
    pcall(Bridge.floorPullTick, red)
    carTick(red)
    driveTick(red)


    if Bridge.every(300) and BridgeCallout ~= nil and type(BridgeCallout.cityTick) == "function" then
        pcall(BridgeCallout.cityTick, Bridge.body)
    end




    local spyDue = red ~= nil and (Bridge.walkSpy == nil or (Bridge.tick - Bridge.walkSpy.tick) >= 60)
    if spyDue and Bridge.drivable() then
        if red ~= nil then
            local spy = Bridge.walkSpy
            if spy == nil or (Bridge.tick - spy.tick) >= 60 then
                if spy ~= nil then
                    local bdx = Bridge.body:getX() - spy.bx
                    local bdy = Bridge.body:getY() - spy.by
                    local rdx = red:getX() - spy.rx
                    local rdy = red:getY() - spy.ry
                    Bridge.walk60 = math.sqrt(bdx * bdx + bdy * bdy)
                    Bridge.red60 = math.sqrt(rdx * rdx + rdy * rdy)
                    Bridge.engineWalk = Bridge.engineAcc
                    Bridge.engineAcc = 0



                    local bbx, bby = Bridge.body:getX(), Bridge.body:getY()
                    local far = math.sqrt((bbx - red:getX()) ^ 2
                                        + (bby - red:getY()) ^ 2) > 6
                    local goalFar = true
                    if BridgeMove.goal ~= nil then
                        local gx, gy = tonumber(BridgeMove.goal.x), tonumber(BridgeMove.goal.y)
                        if gx ~= nil and gy ~= nil then
                            goalFar = math.sqrt((gx - bbx) ^ 2 + (gy - bby) ^ 2) > 5
                        end
                    end
                    local trying = BridgeMove.pathing or BridgeMove.moving



                    local climbingNow = BridgeMove.cross ~= nil or Bridge.time < (BridgeMove.climbUntil or 0)
                    pcall(function()
                        if engineState(tostring(Bridge.body:getActionStateName())) then climbingNow = true end
                    end)
                    if climbingNow then Bridge.stuckCount = 0 end



                    local fightingNow = false
                    pcall(function() fightingNow = BridgeFight.target ~= nil or BridgeFight.state == "swing" end)
                    if BridgeGunfight ~= nil
                        and (BridgeGunfight.target ~= nil or BridgeGunfight.drawn == true) then
                        fightingNow = true
                    end
                    if fightingNow then Bridge.stuckCount = 0 end


                    if BridgeCar ~= nil and BridgeCar.busy() then
                        fightingNow = true
                        Bridge.stuckCount = 0
                    end
                    if far and goalFar and trying and not climbingNow and not fightingNow and Bridge.walk60 < 0.3 then
                        Bridge.stuckCount = Bridge.stuckCount + 1
                        local n = Bridge.stuckCount
                        local detail = nil
                        pcall(function() detail = Bridge.stuckDiagnostics() end)
                        if detail ~= nil then log("stuck sample " .. tostring(n) .. ": " .. detail) end
                        if n >= 3 and Bridge.autoTeleportAllowed() then
                            Bridge.stuckCount = 0
                            if detail ~= nil then log("stuck, teleporting: " .. detail) end
                            Bridge.teleportToRed()
                        end
                    else
                        Bridge.stuckCount = 0
                    end
                end
                Bridge.walkSpy = { tick = Bridge.tick, bx = Bridge.body:getX(), by = Bridge.body:getY(),
                                   rx = red:getX(), ry = red:getY() }
            end
        end
    end



    if Bridge.tick % 60 == 0 and Bridge.autoTeleportAllowed() and Bridge.drivable()
        and not (BridgeCar ~= nil and BridgeCar.busy()) then
        if red ~= nil then
            local dx = Bridge.body:getX() - red:getX()
            local dy = Bridge.body:getY() - red:getY()
            local flat = math.sqrt(dx * dx + dy * dy)
            local dz = math.abs(Bridge.body:getZ() - red:getZ())
            local playerBusy = Bridge.climbSignal(red) ~= nil or Bridge.onStairs(red:getCurrentSquare())
            local climbing = BridgeMove.cross ~= nil or BridgeMove.pendingClimb ~= nil
            if not playerBusy and (flat > 20 or (dz >= 0.9 and flat > 8 and not climbing)) then
                Bridge.teleportToRed()
            end
        end
    end

    if BridgeMeet ~= nil and type(BridgeMeet.tick) == "function" then pcall(BridgeMeet.tick) end

    if Bridge.every(60) then Bridge.ensurePresent() end

    if Bridge.every(60) and BridgeDayLog ~= nil and type(BridgeDayLog.rollover) == "function" then
        BridgeDayLog.rollover()
    end


    if Bridge.every(60, 10) then pcall(Bridge.goneCheck) end
    if Bridge.mp and Bridge.every(30, 15) then pcall(Bridge.lostBodyCheck) end

    if Bridge.target ~= nil and Bridge.targetSince ~= nil and (Bridge.time - Bridge.targetSince) > 900 then
        Bridge.target = nil
        Bridge.targetSince = nil
        Bridge.waitRetryAt = Bridge.time + 3600
        log("waiting place not reachable")
    end
    if Bridge.every(60, 30) then
        Bridge.bodiesSeen()
        Bridge.parkAtHome()
    end

    if Bridge.leaveAt ~= nil and Bridge.time >= Bridge.leaveAt then
        Bridge.leaveAt = nil
        if not Bridge.alive() then
            Bridge.leaveTries = nil
            log("goodbye: no body left")
        else
            local ok, why = Bridge.saveOutfitForRebuild()
            if not ok then
                Bridge.leaveTries = (Bridge.leaveTries or 0) + 1
                if Bridge.leaveTries <= 5 then
                    Bridge.leaveAt = Bridge.time + 60
                    if Bridge.leaveTries == 1 then pcall(function() Bridge.speak("Wait") end) end
                    log("goodbye delayed: " .. tostring(why))
                else
                    Bridge.leaveTries = nil
                    Bridge.result = "goodbye cancelled: " .. tostring(why)
                    log(Bridge.result)
                    setWant(true)
                end
            else
                Bridge.leaveTries = nil
                log("left after goodbye")
                Bridge.despawnByCommand = true
                Bridge.despawn(true)
                Bridge.despawnByCommand = false
            end
        end
    end
    if Bridge.spawnAsked ~= nil and (Bridge.time - Bridge.spawnAsked) > 600 then Bridge.spawnAsked = nil end

    if Bridge.mp and Bridge.released ~= nil and (Bridge.time - Bridge.releasedTick) > 300 then
        if Bridge.store ~= nil and Bridge.store.bodyId == Bridge.released and Bridge.isOwner() then
            Bridge.releasedTick = Bridge.time
            pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "despawn", { byCommand = Bridge.releasedByCommand, id = Bridge.released }) end)
            log("despawn repeated: server still has body " .. tostring(Bridge.released))
        else
            Bridge.released = nil
        end
    end


    if BridgeBandits ~= nil and BridgeBandits.corpseTick ~= nil and Bridge.every(4) then pcall(BridgeBandits.corpseTick) end






    if Bridge.respawnAt ~= nil and Bridge.time >= Bridge.respawnAt then
        Bridge.respawnAt = nil
        Bridge.result = "body back after death"
    end





    if Bridge.startGenderDone ~= true and Bridge.store ~= nil and Bridge.gotData then
        pcall(Bridge.pickStartGender)
        local waiting = BridgePregame ~= nil and type(BridgePregame.shouldWait) == "function"
            and BridgePregame.shouldWait(Bridge.store)
        if not BridgeData.neverSpawned(Bridge.store) and not waiting then Bridge.startGenderDone = true end
    end
    if Bridge.genderPending ~= nil then
        if not Bridge.alive() then
            Bridge.genderPending = nil
        elseif Bridge.time - (Bridge.genderPending.at or Bridge.time) > 600 then
            Bridge.genderPending = nil
            Bridge.genderNotice("Gender change cancelled: she is still busy", 300)
            log("gender deferred: gave up waiting for her to be free")
        else
            local mode, reason, wait = Bridge.genderGate()
            if mode == "block" then
                Bridge.genderPending = nil
                Bridge.genderNotice(Bridge.genderGateMessage(mode, reason, wait), 300)
                log("gender deferred: cancelled, " .. tostring(reason))
            elseif mode == nil then
                local want = Bridge.genderPending.gender
                Bridge.genderPending = nil
                Bridge.setGender(want)
            end
        end
    end
    if Bridge.genderRespawnAt ~= nil and Bridge.time >= Bridge.genderRespawnAt then
        if Bridge.alive() then
            Bridge.genderRespawnAt = nil
        elseif Bridge.store == nil or not BridgeData.wants(Bridge.store) then
            Bridge.genderRespawnAt = nil
        else
            local red = BridgeData.owner()
            local inCar = false
            pcall(function() inCar = red ~= nil and red:getVehicle() ~= nil end)
            if inCar or Bridge.released ~= nil or Bridge.spawnAsked ~= nil then
                Bridge.genderRespawnAt = Bridge.time + 60
            else
                Bridge.genderRespawnAt = nil
                local res = Bridge.spawnZombie()
                Bridge.result = "gender respawn: " .. tostring(res)
                log("gender respawn: " .. tostring(res))
            end
        end
    end




    if Bridge.sleepParked ~= nil and Bridge.every(30) and not (BridgeSleep ~= nil and BridgeSleep.pending ~= nil) then
        local red = BridgeData.owner()
        local awake = false
        pcall(function() awake = red ~= nil and not red:isAsleep() end)
        if awake and not Bridge.alive() then
            local at = Bridge.sleepParked
            Bridge.sleepParked = nil
            local res
            if at.mode == "follow" then
                res = Bridge.spawnZombie()
            else
                res = Bridge.spawnZombie(at.x, at.y, at.z)
            end
            Bridge.result = "body back after sleep: " .. tostring(res)
            log("body back after sleep")
        elseif awake then
            Bridge.sleepParked = nil
        end
    end


    if Bridge.claimParked ~= nil and Bridge.every(15) then pcall(Bridge.claimTick) end



    if Bridge.parked and Bridge.every(30) and not (BridgeCar ~= nil and BridgeCar.busy()) then
        local red = BridgeData.owner()
        if red ~= nil and red:getVehicle() == nil and not Bridge.alive() then
            Bridge.parked = false
            local res = Bridge.spawnZombie()
            Bridge.result = "body back after car: " .. tostring(res)
            log("body back after car")
        end
    end


    if Bridge.stash ~= nil and (Bridge.time - Bridge.stashAt) > 60 then
        Bridge.onPostSave()
    end


    if (Bridge.time - Bridge.verboseCheckTick) >= 300 then
        Bridge.verboseCheckTick = Bridge.time
        local on = false
        pcall(function()
            local reader = getModStorage():reader(CFG.VERBOSE_FILE)
            if reader ~= nil then
                on = true
                reader:close()
            end
        end)
        if Bridge.verboseOverride == nil then
            if on ~= Bridge.verbose then
                Bridge.verbose = on
                log("verbose log " .. (on and "on" or "off"))
            end
        end
    end

    if (Bridge.time - Bridge.bridgeCheckTick) >= 300 then
        Bridge.bridgeCheckTick = Bridge.time
        local on = false
        pcall(function()
            local reader = Bridge.sharedReader(CFG.IN_FILE)
            if reader ~= nil then
                on = true
                reader:close()
            end
        end)
        if on ~= Bridge.bridgeOn then
            Bridge.bridgeOn = on
            log("bridge " .. (on and "on" or "off"))
        end
    end
    if Bridge.bridgeOn then
        if Bridge.every(CFG.READ_EVERY) then Bridge.readCommands() end
    end
    if Bridge.bridgeOn and Bridge.diagOn and Bridge.every(CFG.DIAG_EVERY) then Bridge.writeState(false) end
    Bridge.flushBridgeEvents()

    if not Bridge.mp then
        if Bridge.alive() and Bridge.kind == "zombie" and Bridge.store ~= nil
                and Bridge.time >= (Bridge.lastBodyAt or 0) then
            Bridge.lastBodyAt = Bridge.time + 60
            pcall(function()
                Bridge.store.lastBodyX = Bridge.body:getX()
                Bridge.store.lastBodyY = Bridge.body:getY()
                Bridge.store.lastBodyZ = Bridge.body:getZ()
            end)
        end
        if Bridge.staleSweepWanted == true or Bridge.time >= (Bridge.staleSweepAt or 0) then
            Bridge.staleSweepWanted = nil
            Bridge.staleSweepAt = Bridge.time + CFG.STALE.SWEEP_FALLBACK
            pcall(Bridge.sweepStaleBodies, "tick")
        end
        if Bridge.time >= (Bridge.staleRestartAt or 0) then
            Bridge.staleRestartAt = Bridge.time + 30
            pcall(Bridge.restartPass)
        end
    end

    if Bridge.kind == "player" and Bridge.alive() then
        updatePlayerBody()
    end
end







function Bridge.onSave()
    if Bridge == nil then return end
    if Bridge.mp then return end
    if not Bridge.alive() or Bridge.kind ~= "zombie" then return end
    if BridgeHorse ~= nil and type(BridgeHorse.release) == "function" then pcall(BridgeHorse.release, "save", false) end
    if Bridge.mourning ~= nil then
        Bridge.mournEnd("save")
        return
    end

    pcall(Bridge.guardOutfit, Bridge.body)
    Bridge.saveOutfit()
    Bridge.stash = { items = BridgeInventory.snapshot(Bridge.body), mode = Bridge.mode,
                     x = Bridge.body:getX(), y = Bridge.body:getY(), z = Bridge.body:getZ(),
                     follow = Bridge.follow, pose = Bridge.pose, fight = BridgeFight.enabled,
                     guardOnly = BridgeFight.guardOnly, target = Bridge.target, gender = BridgeData.genderOf(Bridge.store) }
    Bridge.stashAt = Bridge.time
    if Bridge.store ~= nil then
        pcall(function()
            Bridge.store.lastBodyX = Bridge.body:getX()
            Bridge.store.lastBodyY = Bridge.body:getY()
            Bridge.store.lastBodyZ = Bridge.body:getZ()
        end)
    end
    Bridge.despawn()
    if Bridge.store ~= nil then Bridge.store.bodyId, Bridge.store.onlineId = nil, nil end
    Bridge.result = "body hidden for save"
    log("body hidden for save")
end





function Bridge.onPostSave()
    if Bridge.stash == nil then return end
    if Bridge.alive() then Bridge.stash = nil return end
    local stash = Bridge.stash
    Bridge.stash = nil

    local res = Bridge.spawnZombie(stash.x, stash.y, stash.z)
    if Bridge.alive() then

        if stash.gender == BridgeData.genderOf(Bridge.store) then
            pcall(function() BridgeInventory.restore(Bridge.body, stash.items) end)
        end

        Bridge.applyStoredMode()
        if stash.follow == false then Bridge.follow = false end
        Bridge.target = stash.target
        if stash.pose ~= nil then Bridge.pose = stash.pose end
        if stash.fight ~= nil then BridgeFight.enabled = stash.fight end
        if stash.guardOnly ~= nil then BridgeFight.guardOnly = stash.guardOnly end
    end
    Bridge.result = "body back after save: " .. tostring(res)
    log("body back after save")
end











CFG.CLAIM_WAIT = 180


























Events.OnServerCommand.Add(function(m, c, a) if Bridge.onServerCommand then return Bridge.onServerCommand(m, c, a) end end)
Events.OnReceiveGlobalModData.Add(Bridge.onReceiveGlobalModData)
Events.OnInitGlobalModData.Add(Bridge.initStore)
Events.OnGameStart.Add(Bridge.initStore)
Events.OnSave.Add(Bridge.onSave)
Events.OnTick.Add(Bridge.onTick)
Events.OnPlayerUpdate.Add(Bridge.onPlayerUpdate)
Events.OnPlayerUpdate.Add(function(player) pcall(Bridge.clearCompanionOutline, player) end)
local function timedZombieUpdate(z)
    local t0 = nil
    if Bridge.probe then t0 = probeT() end
    Bridge.onZombieUpdate(z)
    if t0 ~= nil then probeAdd("zupd", t0, probeT()) end
    if Bridge.probe and Bridge.every(300) then pcall(Bridge.probeFlush) end
end
Bridge.zombieUpdateHandler = timedZombieUpdate

local function onZombieCreateVoice(z)
    if Bridge.creating and z ~= nil then pcall(BridgeVoice.ensure, z) end
    if z == nil then return end
    local mine, mark = false, -1
    pcall(function() mine = z:getVariableBoolean(CFG.BODY.VAR) == true end)
    pcall(function() mark = z:getPersistentOutfitID() end)
    local issued = false
    if mark > 0 and BridgeRemnant ~= nil and type(BridgeRemnant.hasMark) == "function" then
        pcall(function() issued = BridgeRemnant.hasMark(mark) == true end)
    end
    if mine or issued then Bridge.companionCensus("create id=" .. tostring(mark)) end
end

Events.OnZombieUpdate.Add(Bridge.zombieUpdateHandler)


Events.OnGameStart.Add(function()
    keepBridge()
    pcall(function()
        Bridge.floorPull = nil
        Bridge.floorMismatchSince = nil
        Bridge.zPrev = nil
        Bridge.xyPrev = nil
        Events.OnZombieUpdate.Remove(Bridge.zombieUpdateHandler)
Events.OnZombieUpdate.Add(Bridge.zombieUpdateHandler)
Events.OnZombieCreate.Remove(onZombieCreateVoice)
Events.OnZombieCreate.Add(onZombieCreateVoice)
    end)
end)








Events.OnHitZombie.Add(Bridge.onHitZombie)
Events.OnWeaponSwing.Add(function(owner, weapon)
    Bridge.protectBodies()
    pcall(function() Bridge.spySwing(owner, weapon) end)
end)
Events.OnWeaponSwingHitPoint.Add(function() Bridge.protectBodies() end)
Events.OnZombieDead.Add(Bridge.onZombieDead)

















































CFG.LEAVE = {}
CFG.LEAVE.DIST = { 1.5, 2, 2.5, 3, 4, 5, 6, 8 }
CFG.LEAVE.RING = { 2, 3, 4, 5, 6, 8 }



























































Events.OnPlayerDeath.Add(function(p) if Bridge.onPlayerDeath then return Bridge.onPlayerDeath(p) end end)
Events.OnCreatePlayer.Add(function(playerIndex)
    keepBridge()

    if playerIndex ~= nil and playerIndex ~= 0 then return end



Bridge.checked = setmetatable({}, { __mode = "k" })
    Bridge.holdPos = nil
    Bridge.walkTypeSet = nil

    if Bridge.mourning ~= nil then pcall(function() Bridge.mournEnd("new player") end) end
    Bridge.mourning = nil
    if Bridge.body ~= nil then
        pcall(function() Bridge.body:setVariable(CFG.BODY.VAR, false) end)
        Bridge.body = nil
        Bridge.kind = nil
        if Bridge.store ~= nil and not Bridge.mp then Bridge.store.bodyId, Bridge.store.onlineId = nil, nil end
        log("dropped stale body reference")
    end
    Bridge.stash = nil
    Bridge.startTick = nil
    Bridge.hiddenObjs = nil
    Bridge.arrivalHold = nil
    Bridge.ssComplete = nil
    Bridge.spawnBackoff = nil
    Bridge.createdTime = nil
    Bridge.seen = {}
    Bridge.looks = {}
    if Bridge.world ~= nil then Bridge.refreshStore() end
    BridgeMove.reset(nil)
    BridgeFight.reset(nil)
    pcall(function() BridgeHeal.stop("new player") end)
    pcall(function() BridgeWash.stop("new player") end)
    log("player created, bridge ready, ack=" .. tostring(Bridge.ack))
    Bridge.writeState()
end)

log("subscribed")

pcall(function() require "BridgePregame" end)
if type(Events) == "table" and Events.OnGameBoot ~= nil and type(Events.OnGameBoot.Add) == "function" then
    Events.OnGameBoot.Add(function()
        if BridgePregame == nil then
            print("[Stay With Me] BridgePregame.lua did not load from the active mod copy")
        end
    end)
end

Bridge.log = log
Bridge.vlog = vlog
Bridge.warn = warn
Bridge.split = split
Bridge.decode = decode
Bridge.dist2d = dist2d
Bridge.tail = tail
Bridge.isFragment = isFragment
Bridge.sigOf = sigOf
Bridge.perfAge = perfAge
Bridge.bodyCacheOn = bodyCacheOn
Bridge.zombieBodyVar = zombieBodyVar
Bridge.zombieOutfitId = zombieOutfitId
Bridge.aliveUncached = aliveUncached
Bridge.engineState = engineState
Bridge.traceState = traceState
Bridge.handProbe = handProbe
Bridge.probeT = probeT
Bridge.probeAdd = probeAdd
Bridge.setWant = setWant
Bridge.outfitStore = outfitStore
Bridge.checkInventoryWarning = checkInventoryWarning
Bridge.updatePlayerBody = updatePlayerBody
Bridge.carTick = carTick
Bridge.driveTick = driveTick
Bridge.humanize = humanize
Bridge.release = release
Bridge.reusedBody = reusedBody
Bridge.applyOnce = applyOnce
Bridge.bodyKilled = bodyKilled

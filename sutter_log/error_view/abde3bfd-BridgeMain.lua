
















if BridgeLog ~= nil and BridgeLog.on() then print("[Bridge] main loaded v225") end


local CFG = {}
CFG.START_AXE = { condition = 10, head = 10, sharpness = 0.6 }


CFG.SPAWN_SPEAK_GRACE = 5 * 60

Bridge = Bridge or {}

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
    local v, rifle = "", ""
    pcall(function()
        local item = z:getPrimaryHandItem()
        if item ~= nil and instanceof(item, "HandWeapon") then
            if item:isTwoHandWeapon() or item:isRequiresEquippedBothHands() then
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
    pcall(function() z:setInvisible(hide == true, true) end)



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
    pcall(function() body:setGodMod(true, true) end)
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
    pcall(function() z:setGodMod(false, true) end)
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
    pcall(function() z:setGodMod(false, true) end)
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

function Bridge.initStore()
    keepBridge()
    Bridge.mp = isClient()

    if Bridge.mp and Bridge.gotData and Bridge.world ~= nil then
        Bridge.refreshStore()
        return
    end
    local ok, md = pcall(function() return BridgeData.world(BridgeData.LOCAL) end)

    if ok and not Bridge.mp and BridgeBackup ~= nil then pcall(BridgeBackup.check, md) end
    if ok then
        Bridge.world = md
        if not Bridge.mp then Bridge.gotData = true end
        Bridge.refreshStore()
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


local function logSnapshotState(key, text)
    Bridge.snapshotLogSeen = Bridge.snapshotLogSeen or {}
    if Bridge.snapshotLogSeen[key] then return end
    Bridge.snapshotLogSeen[key] = true
    log(text)
end


function Bridge.saveOutfit(encoded, force)
    if not Bridge.alive() or Bridge.kind ~= "zombie" then return false end
    local md = outfitStore()
    if md == nil then return false end

    if not force and Bridge.redressedByGame(Bridge.body) then
        logSnapshotState("redressed", "snapshot skipped: body re-dressed by the game")
        return false
    end
    local snapList = nil
    if encoded == nil then
        local snapOk, snap, list = pcall(function()
            local l
            if type(Bridge.snapshotBodyFor) == "function" then
                l = Bridge.snapshotBodyFor(Bridge.body)
            else
                l = BridgeInventory.snapshot(Bridge.body)
            end
            return BridgeInventory.encode(l), l
        end)
        if not snapOk then
            log("snapshot failed: " .. tostring(snap))
            return false
        end
        encoded = snap
        snapList = list
    end
    checkInventoryWarning()
    local saved = BridgeItems.get(md)
    if not force and type(saved) == "string" and saved ~= "" and md.saved == 1 then
        if encoded == "" then
            logSnapshotState("empty", "snapshot refused: empty while a save exists (kept last)")
            return false
        end
        if BridgeItems.truncated == true then
            logSnapshotState("truncated", "snapshot refused: truncated while a save exists (kept last)")
            return false
        end
    end
    local ok = pcall(function()
        BridgeItems.set(md, encoded)
        md.saved = 1
        md.cut = (BridgeItems.truncated == true) and 1 or nil


        if Bridge.mp and not force then sendClientCommand(BridgeData.owner(), "Bridge", "outfit", { items = BridgeItems.store(encoded), iseq = Bridge.iseq }) end
    end)
    if ok then
        Bridge.itemsSeen = encoded
        Bridge.itemsSavedTick = Bridge.time
        Bridge.itemsSpentAt = nil
        local snapSig, snapN = nil, nil
        if snapList ~= nil and BridgeItems.truncated ~= true then
            pcall(function()
                snapN = #snapList
                snapSig = BridgeItems.signature(snapList)
            end)
            pcall(function() Bridge.noteWornList(snapList) end)
        else
            pcall(function()
                local list = BridgeItems.decode(encoded)
                snapN = #list
                snapSig = BridgeItems.signature(list)
            end)
            pcall(function() Bridge.noteWorn(encoded) end)
        end
        if snapSig ~= nil then Bridge.itemsSign = snapSig end
        if not Bridge.mp and BridgeBackup ~= nil then pcall(BridgeBackup.noteItems, Bridge.body, encoded, snapSig, snapN) end
    end
    return ok
end




function Bridge.noteWorn(encoded)
    Bridge.noteWornList(BridgeItems.decode(encoded or ""))
end


function Bridge.noteWornList(list)
    local now = {}
    for _, r in ipairs(list or {}) do
        if r.p == nil and r.w then now[#now + 1] = r.t end
    end
    table.sort(now)
    local was = Bridge.wornTypes
    Bridge.wornTypes = now
    if was == nil then return end
    local have = {}
    for _, t in ipairs(now) do have[t] = (have[t] or 0) + 1 end
    local lost = {}
    for _, t in ipairs(was) do
        if (have[t] or 0) > 0 then have[t] = have[t] - 1 else lost[#lost + 1] = t end
    end
    if #lost > 0 then
        log("worn lost: " .. table.concat(lost, ",") .. " now=" .. table.concat(now, ",")
            .. " last=" .. tostring(Bridge.lastItemAction) .. " result=" .. tostring(Bridge.result))

        if #lost >= 2 then
            local b, info = Bridge.body, "?"
            pcall(function()
                info = string.format("init=%s random=%s pid=%s outfit=%s touched=%s state=%s z=%.1f car=%s visuals=%s",
                    tostring(b:isPersistentOutfitInit()), tostring(b:shouldDressInRandomOutfit()),
                    tostring(b:getPersistentOutfitID()), tostring(b:getOutfitName()), tostring(Bridge.touched[b]),
                    tostring(b:getActionStateName()), b:getZ(), tostring(b:getVehicle() ~= nil),
                    tostring(b:getItemVisuals():size()))
            end)
            log("worn lost at once: " .. info)
        end
    end
end









Bridge.wornKeep = nil
Bridge.wornKeepBody = nil
Bridge.wornKeepSkin = false
Bridge.dressedWorn = nil
Bridge.engineRedress = 0

local function skinOf(b)
    local okHv, hv = pcall(b.getHumanVisual, b)
    if not okHv or hv == nil then return nil end
    local okSkin, skin = pcall(hv.getSkinTexture, hv)
    if okSkin then return skin end
    return nil
end

local function collectWorn(b, list)
    local worn = b:getWornItems()
    if worn == nil then return end
    for i = 0, worn:size() - 1 do
        local item = worn:getItemByIndex(i)
        if item ~= nil then list[#list + 1] = item end
    end
end

local function wornNow(b)
    local list = {}
    pcall(collectWorn, b, list)
    return list
end

local function visualCount(b)
    local vis = b:getItemVisuals()
    if vis == nil then return nil end
    return vis:size()
end

local function wornCount(b)
    local worn = b:getWornItems()
    if worn == nil then return nil end
    return worn:size()
end


function Bridge.keepWorn(b)
    Bridge.wornKeep = wornNow(b)
    Bridge.wornKeepBody = b
    Bridge.wornKeepSkin = skinOf(b) == BridgeData.skinOf(Bridge.store)
    Bridge.wornKeepVisuals = 0
    pcall(function() Bridge.wornKeepVisuals = b:getItemVisuals():size() end)
end



function Bridge.redressedByGame(b)
    if b == nil or Bridge.wornKeepBody ~= b then return false end
    local skin, now = skinOf(b), wornNow(b)
    return Bridge.wornKeepSkin and skin ~= BridgeData.skinOf(Bridge.store) and #now < #(Bridge.wornKeep or {}), now, skin
end


function Bridge.guardOutfit(b)
    if b == nil then return false end
    if Bridge.wornKeepBody ~= b then
        Bridge.keepWorn(b)
        return false
    end
    local hit, now, skin = Bridge.redressedByGame(b)
    if hit then
        local okM, marked = pcall(function() return b:getVariableBoolean(CFG.BODY.VAR) end)
        log(string.format("guardOutfit re-dress: skin=%s marked=%s", tostring(skin), tostring(okM and marked)))
    end
    if not hit then
        local visuals = -1
        pcall(function() visuals = b:getItemVisuals():size() end)

        if Bridge.wornKeepSkin and skin ~= BridgeData.skinOf(Bridge.store) and visuals == 0 and (Bridge.wornKeepVisuals or 0) > 0 and #now >= 1 then
            pcall(function() BridgeInventory.skin(b, outfitStore()) end)
            pcall(function() BridgeInventory.redress(b, true) end)
            Bridge.engineRedress = (Bridge.engineRedress or 0) + 1
            log(string.format("body look wiped by the game (skin %s): worn %d kept, look back", tostring(skin), #now))
            Bridge.keepWorn(b)
            return true
        end
        Bridge.wornKeep = now
        Bridge.wornKeepSkin = skin == BridgeData.skinOf(Bridge.store)
        Bridge.wornKeepVisuals = visuals
        return false
    end
    local keep = Bridge.wornKeep or {}
    local inv = b:getInventory()
    local back = 0
    for _, item in ipairs(keep) do
        pcall(function()
            if item:getContainer() == inv and not b:isEquippedClothing(item) and BridgeInventory.putOn(b, item) then
                back = back + 1
            end
        end)
    end
    pcall(function() BridgeInventory.skin(b, outfitStore()) end)
    pcall(function() BridgeInventory.redress(b, true) end)
    Bridge.engineRedress = (Bridge.engineRedress or 0) + 1
    log(string.format("body re-dressed by the game (skin %s): worn %d -> %d, put back %d",
        tostring(skin), #keep, #now, back))
    Bridge.keepWorn(b)
    return true
end


function Bridge.reassertHair(b)
    if b == nil or Bridge.store == nil or BridgeData == nil then return end
    pcall(function()
        local hv = b:getHumanVisual()
        if hv == nil then return end
        hv:setHairModel(BridgeData.hairOf(Bridge.store))
        local hc = BridgeData.hairColorOf(Bridge.store)
        if hc ~= nil then hv:setHairColor(ImmutableColor.new(hc.r, hc.g, hc.b)) end
    end)
end




function Bridge.showReady(b)
    local worn, visuals = 0, 0
    pcall(function() worn = b:getWornItems():size() end)
    pcall(function() visuals = b:getItemVisuals():size() end)
    local want = Bridge.dressedWorn
    local dressed
    if want == nil then
        dressed = worn > 0 and visuals >= worn
    else
        dressed = worn >= want and visuals >= worn
    end
    local skinOk = skinOf(b) == BridgeData.skinOf(Bridge.store)
    local age = Bridge.tick - (Bridge.hiddenSince or Bridge.tick)
    if dressed and skinOk and (Bridge.zombieTicks - (Bridge.hiddenTicks or 0)) >= 20 then return true, "dressed" end
    if age < 90 then return false, "waiting" end
    if not skinOk and age < 120 then
        pcall(function() BridgeInventory.skin(b, outfitStore()) end)
        pcall(function() b:resetModelNextFrame() end)
        return false, "skin"
    end
    return true, string.format("timeout: worn %d of %s, visuals %d, skin %s", worn, tostring(want), visuals, tostring(skinOk))
end



local function wearSaved(body)


    if Bridge.dressFresh then return nil end
    local md = outfitStore()

    if md ~= nil and BridgeBackup ~= nil then pcall(BridgeBackup.dedupe, md) end
    if md == nil or md.saved ~= 1 or md.items == nil then return nil end
    if md.items == "" then





        return "0 worn 0 hands 0 bag (empty save)"
    end
    local list = BridgeInventory.decode(md.items)
    if #list == 0 then return nil end
    local worn, hands, bag = BridgeInventory.restore(body, list)
    return string.format("%d worn %d hands %d bag", worn, hands, bag)
end

Bridge.wearSaved = wearSaved





local function migrateLook(body, st)
    if st == nil then return "" end
    local flags, out = {}, ""
    if not st.beltGiven then
        pcall(function()
            local inv = body:getInventory()
            local belt = inv:AddItem("Base.Belt2")
            if belt == nil then return end
            local loc = belt:getBodyLocation()
            local busy = false
            local worn = body:getWornItems()
            for i = 0, worn:size() - 1 do
                local w = worn:getItemByIndex(i)
                if w ~= nil and w:getBodyLocation() == loc then busy = true end
            end
            if busy then inv:Remove(belt) return end
            body:setWornItem(loc, belt)
            out = out .. " +belt"
        end)
        st.beltGiven = true
        flags.beltGiven = true
    end
    if not st.armsSet then
        if BridgeWeapon.assignedId == nil then
            local pick, best = nil, -1
            pcall(function()
                local hand = body:getPrimaryHandItem()
                if BridgeWeapon.isMelee(hand) then pick = hand return end
                local items = body:getInventory():getItems()
                for i = 0, items:size() - 1 do
                    local it = items:get(i)
                    if BridgeWeapon.isMelee(it) then
                        local dmg = 0
                        pcall(function() dmg = it:getMaxDamage() or 0 end)
                        if dmg > best then pick, best = it, dmg end
                    end
                end
            end)
            if pick ~= nil then
                BridgeWeapon.assignedId = pick:getID()
                out = out .. " +assigned " .. tostring(pick:getType())
            end
        end
        st.armsSet = true
        flags.armsSet = true
    end


    local anyFlag = false
    for _ in pairs(flags) do anyFlag = true break end
    if Bridge.mp and anyFlag then
        local okS, errS = pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", flags) end)
        if not okS then warn("migrateLook state failed: " .. tostring(errS)) end
    end
    return out
end



local function dressBody(body)
    if not BridgeInventory.skin(body, outfitStore()) then return "no HumanVisual" end

    body:getItemVisuals():clear()
    body:getWornItems():clear()

    local inv = body:getInventory()


    local restored = wearSaved(body)
    if BridgeShower ~= nil and BridgeShower.restorePersisted ~= nil then
        pcall(function()
            if BridgeShower.restorePersisted(body) and restored == nil then restored = "shower resume" end
        end)
    end
    if restored ~= nil then
        local extra = migrateLook(body, outfitStore())


        if BridgeSocial ~= nil and BridgeSocial.markGiven ~= nil then
            pcall(function()
                local worn = body:getWornItems()
                for i = 0, worn:size() - 1 do BridgeSocial.markGiven(worn:getItemByIndex(i)) end
            end)
        end
        pcall(function() BridgeInventory.redress(body) end)
        if BridgeInventory.customKeys ~= nil then BridgeInventory.customKeys[body] = nil end
        pcall(function() BridgeInventory.custom(body, outfitStore()) end)
        pcall(function() if BridgeAppearance ~= nil and BridgeAppearance.fixFurVariant ~= nil then BridgeAppearance.fixFurVariant() end end)
        return "dressed from save: " .. restored .. extra
    end
    BridgeWeapon.assignedId = nil








    local st = outfitStore()
    local gender = BridgeData.genderOf(st)
    local first = st == nil or not st.outfitGiven or Bridge.dressFresh == true
    if Bridge.dressFresh == true and st ~= nil then st.items, st.saved = nil, nil end
    Bridge.dressFresh = nil
    local outfit = {}
    local custom = (first and type(st) == "table" and type(st.pregameOutfit) == "table") and st.pregameOutfit or nil
    if custom ~= nil then
        outfit = custom
    else
        for _, e in ipairs(BridgeData.STARTER[gender]) do
            if first or not e.first then outfit[#outfit + 1] = e end
        end
    end
    local worn = 0
    for i = 1, #outfit do
        pcall(function()
            local item = inv:AddItem(outfit[i].t)
            local tint = outfit[i].tint
            if item == nil and outfit[i].alt ~= nil then
                item = inv:AddItem(outfit[i].alt)
                tint = outfit[i].altTint or outfit[i].tint
            end
            if item == nil then return end
            if outfit[i].tc ~= nil then
                pcall(function() item:getVisual():setTextureChoice(outfit[i].tc) end)
            end
            if outfit[i].bt ~= nil then
                pcall(function() item:getVisual():setBaseTexture(outfit[i].bt) end)
            end
            if tint ~= nil then
                pcall(function() item:getVisual():setTint(ImmutableColor.new(tint[1], tint[2], tint[3], 1)) end)
            end
            local loc = nil
            if item:IsClothing() then loc = item:getBodyLocation() end
            if loc == nil then loc = item:canBeEquipped() end
            if loc ~= nil then body:setWornItem(loc, item) end

            if BridgeSocial ~= nil and BridgeSocial.markGiven ~= nil then BridgeSocial.markGiven(item) end
            worn = worn + 1
        end)
    end
    if custom ~= nil and st ~= nil then st.pregameOutfit = nil end
    if first then
        if not BridgeData.optionOf(st, "startUnarmed") then
            pcall(function()
                local weapon = inv:AddItem(BridgeData.STARTER_WEAPON[gender])
                if weapon ~= nil and gender == "male" then

                    body:setPrimaryHandItem(weapon)
                    BridgeWeapon.assignedId = weapon:getID()
                elseif weapon ~= nil then




                    pcall(function() weapon:setCondition(CFG.START_AXE.condition) end)
                    pcall(function() if weapon.setHeadCondition ~= nil then weapon:setHeadCondition(CFG.START_AXE.head) end end)
                    pcall(function() if weapon.setSharpness ~= nil then weapon:setSharpness(CFG.START_AXE.sharpness) end end)
                    body:setPrimaryHandItem(weapon)
                    body:setSecondaryHandItem(weapon)
                    BridgeWeapon.assignedId = weapon:getID()
                end
            end)
        end
        if st ~= nil then st.outfitGiven = true end
        if Bridge.mp then
            pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { outfitGiven = true }) end)
        end
    end

    if st ~= nil then
        st.beltGiven = true
        st.armsSet = true
        if Bridge.mp then
            pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { beltGiven = true, armsSet = true }) end)
        end
    end
    pcall(function() BridgeInventory.redress(body) end)
    if BridgeInventory.customKeys ~= nil then BridgeInventory.customKeys[body] = nil end
    pcall(function() BridgeInventory.custom(body, outfitStore()) end)
    pcall(function() if BridgeAppearance ~= nil and BridgeAppearance.fixFurVariant ~= nil then BridgeAppearance.fixFurVariant() end end)
    return "dressed " .. tostring(worn)
end


local function dress(body)
    Bridge.dressedWorn = nil
    local res = dressBody(body)
    pcall(function()
        Bridge.keepWorn(body)
        Bridge.dressedWorn = #Bridge.wornKeep
    end)
    return res
end








CFG.SCARE = {}
CFG.SCARE.RADIUS = 10





CFG.SCARE.CLOSE = 5
CFG.SCARE.SEE = 7
CFG.SCARE.QUIET = 600
CFG.SCARE.EVERY = 600
CFG.SEEN_EVERY = 15
CFG.WATCH_SCAN_AGE = 15





local function stopGameScare(red)
    pcall(function()
        local emitter = red:getEmitter()
        if emitter:isPlaying("ZombieSurprisedPlayer") then
            emitter:stopSoundByName("ZombieSurprisedPlayer")
            Bridge.scareStopped = Bridge.scareStopped + 1
        end
    end)
end

local function scareVolume()
    local v = 10
    pcall(function() v = getCore():getOptionJumpScareVolume() end)
    if v == nil then return 1 end
    if v > 10 then return v / 100 end
    return v / 10
end

local function restorePanic(red)
    if Bridge.panicSaved == nil then return end
    local v = Bridge.panicSaved
    Bridge.panicSaved = nil
    pcall(function() red:getBodyDamage():setPanicIncreaseValue(v) end)
end


function Bridge.restoreRed()
    pcall(function() restorePanic(BridgeData.owner()) end)
end






local function herOutfit(z)
    if BridgeBanditsCompat ~= nil then return BridgeBanditsCompat.isHerOutfit(z) end
    local name = nil
    pcall(function() name = z:getOutfitName() end)
    return name == "Naked"
end


function Bridge.isCompanion(z)
    if BridgeSeatPuppet ~= nil and type(BridgeSeatPuppet.is) == "function" and BridgeSeatPuppet.is(z) then
        return false
    end
    local yes = false
    pcall(function()
        if z:getVariableBoolean(CFG.BODY.VAR) then yes = true return end
        if not Bridge.mp then return end
        local pid = z:getPersistentOutfitID()
        if Bridge.bodyIndex[pid] ~= nil or (Bridge.store ~= nil and Bridge.store.bodyId == pid) then yes = true return end
        if BridgeRemnant ~= nil and BridgeRemnant.hasMark(pid) and z:isFemale() == BridgeData.isFemale(Bridge.store) and herOutfit(z) then yes = true end
    end)
    return yes
end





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
    local vol = scareVolume()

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

    if (Bridge.time - Bridge.lastScare) > 150 then stopGameScare(red) end


    if Bridge.mp then return end
    if Bridge.othersNear > 0 then restorePanic(red) return end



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
    local okDress, dressRes = pcall(function() return dress(zombie) end)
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




function Bridge.spawnSpot(cx, cy, z, aroundPlayer)
    if BridgeRoute ~= nil then BridgeRoute.reset() end
    local cell = getCell()
    if cell == nil then return nil end
    local from = nil
    pcall(function() from = cell:getGridSquare(cx, cy, z) end)

    if aroundPlayer then
        local spot, sz = nil, nil
        pcall(function()
            local red = BridgeData.owner()
            local zones = BridgeMove.seatZones(red)
            if zones ~= nil and zones.z == z then
                spot = BridgeMove.seatSpot(red, zones, cx + 0.5, cy + 0.5, nil, nil)
                sz = zones.z
            end
        end)
        if spot ~= nil then return spot.x, spot.y, sz end
    end
    local tries = { aroundPlayer and { 1, 1 } or { 0, 0 } }
    for r = 1, 3 do
        local ring = {}
        for dx = -r, r do
            for dy = -r, r do
                if math.max(math.abs(dx), math.abs(dy)) == r then ring[#ring + 1] = { dx, dy } end
            end
        end
        table.sort(ring, function(a, b) return a[1] * a[1] + a[2] * a[2] < b[1] * b[1] + b[2] * b[2] end)
        for _, d in ipairs(ring) do tries[#tries + 1] = d end
    end
    for _, d in ipairs(tries) do
        local sq = nil
        pcall(function() sq = cell:getGridSquare(cx + d[1], cy + d[2], z) end)
        if standSquareOk(sq, from) then return cx + d[1], cy + d[2], z end
    end
    return nil
end

local function spawnDiag(body, stage)
    if body == nil then log("spawn diag " .. tostring(stage) .. ": body=nil") return end
    local asn, onFloor, knocked, fallFront, fakeDead, crawler, sitting = "?", "?", "?", "?", "?", "?", "?"
    local bump, fallVar, x, y, z = "?", "?", "?", "?", "?"
    local sqTxt = "?"
    pcall(function() asn = tostring(body:getActionStateName()) end)
    pcall(function() onFloor = tostring(body:isOnFloor()) end)
    pcall(function() knocked = tostring(body:isKnockedDown()) end)
    pcall(function() fallFront = tostring(body:isFallOnFront()) end)
    pcall(function() fakeDead = tostring(body:isFakeDead()) end)
    if type(body.isCrawler) == "function" then pcall(function() crawler = tostring(body:isCrawler()) end) end
    pcall(function() sitting = tostring(body:isSitting()) end)
    pcall(function() bump = tostring(body:getBumpType()) end)
    pcall(function() fallVar = tostring(body:getVariableBoolean("fallonfront")) end)
    pcall(function() x, y, z = body:getX(), body:getY(), body:getZ() end)
    pcall(function()
        local sq = body:getCurrentSquare()
        if sq == nil then sqTxt = "nil" return end
        local floor, free, veh, water = "?", "?", "?", "?"
        pcall(function() floor = tostring(sq:getFloor() ~= nil) end)
        pcall(function() free = tostring(sq:isFree(false)) end)
        pcall(function() veh = tostring(sq:isVehicleIntersecting()) end)
        pcall(function() water = tostring(sq:isWaterSquare()) end)
        sqTxt = string.format("floor=%s free=%s veh=%s water=%s", floor, free, veh, water)
    end)
    log(string.format(
        "spawn diag %s: asn=%s onFloor=%s knocked=%s fallFront=%s fakeDead=%s crawler=%s sitting=%s bump=%s fallVar=%s pos=%.2f,%.2f,%.2f sq[%s] tick=%s zt=%s",
        tostring(stage), asn, onFloor, knocked, fallFront, fakeDead, crawler, sitting, bump, fallVar,
        tonumber(x) or -1, tonumber(y) or -1, tonumber(z) or -1, sqTxt,
        tostring(Bridge.tick), tostring(Bridge.zombieTicks)))
end

function Bridge.spawnZombie(px, py, pz)
    if BridgeParked ~= nil and BridgeParked.active then pcall(BridgeParked.exit, "spawn") end
    local red = BridgeData.owner()
    if red == nil then return "no player" end




    if Bridge.redDead(red) then return "owner dead" end
    if Bridge.alive() then return "already alive" end
    pcall(Bridge.pickStartGender)
    if BridgePregame ~= nil and type(BridgePregame.shouldWait) == "function"
        and BridgePregame.shouldWait(Bridge.store) then
        return "waiting for pregame appearance"
    end

    local x = math.floor(px or red:getX())
    local y = math.floor(py or red:getY())
    local z = math.floor(pz or red:getZ())
    local sx, sy, sz = Bridge.spawnSpot(x, y, z, px == nil)
    if sx ~= nil then
        x, y, z = sx, sy, sz
    elseif px == nil then
        x, y = x + 1, y + 1
    end

    if Bridge.mp then
        Bridge.spawnAsked = Bridge.time
        Bridge.askedNext = true
        sendClientCommand(red, "Bridge", "spawn", { x = x, y = y, z = z, newLife = Bridge.newLifePending == true or nil })
        return "spawn asked from server"
    end

    local failed = nil
    local created = nil
    local setupErr = nil
    local ok, err = pcall(function()

        local chance = BridgeData.isFemale(Bridge.store) and 100 or 0
        Bridge.creating = true
        log(string.format("spawn args: isCrawler=false isFallOnFront=false isFakeDead=false isKnockedDown=false isInvulnerable=false isSitting=false health=1 chance=%s outfit=%s",
            tostring(chance), tostring(BridgeBanditsCompat ~= nil and BridgeBanditsCompat.outfit() or "Naked")))
        local okAdd, list = pcall(addZombiesInOutfit, x, y, z, 1, (BridgeBanditsCompat ~= nil and BridgeBanditsCompat.outfit() or "Naked"), chance, false, false, false, false, false, false, 1)
        Bridge.creating = false
        if not okAdd then failed = "addZombiesInOutfit failed: " .. tostring(list) return end
        if list == nil or list:size() == 0 then failed = "addZombiesInOutfit returned nothing" return end
        local body = list:get(0)
        spawnDiag(body, "raw")
        pcall(BridgeVoice.ensure, body)
        created = body


        local bodySq = nil
        pcall(function() bodySq = body:getCurrentSquare() end)
        if bodySq == nil then
            pcall(function() body:removeFromWorld() end)
            failed = "new body has no square yet, removed; will try again"
            return
        end



        if BridgeRemnant ~= nil then pcall(function() BridgeRemnant.mark(body) end) end


        Bridge.body = body
        Bridge.kind = "zombie"
        Bridge.clearSpeechOverlay()
        Bridge.noteSpawned()
        pcall(function() body:setVariable(CFG.BODY.VAR, true) end)
        Bridge.hideBody(body, true)
        Bridge.hiddenSince = Bridge.tick
        Bridge.hiddenTicks = Bridge.zombieTicks
        Bridge.floorStuck = 0
        Bridge.floorTier = 0
        Bridge.createdTime = Bridge.time
        Bridge.target = nil


        local okSetup, errSetup = pcall(function()
            humanize(body)
            BridgeMove.reset(nil)
            BridgeFight.reset(nil)


            if not Bridge.parked and Bridge.sleepParked == nil and Bridge.claimParked == nil then BridgeFight.applyStamina(Bridge.store) end
            Bridge.applyStoredMode()
        end)
        if not okSetup then
            setupErr = tostring(errSetup)
            pcall(function()
                body:setNoTeeth(true)
                body:setUseless(true)
                body:setTarget(nil)
                body:clearAggroList()
                body:setInvulnerable(true)
                body:setGodMod(true, true)
            end)
        end
        spawnDiag(Bridge.body, "humanized")
    end)
    if not ok or failed ~= nil then
        if created ~= nil and Bridge.body ~= created then
            pcall(function() Bridge.unhumanize(created) end)
            pcall(function() created:removeFromSquare() end)
            pcall(function() created:removeFromWorld() end)
        end
        if setupErr ~= nil then warn("companion setup failed: " .. tostring(setupErr)) end
        return "spawn zombie failed: " .. tostring(failed or err)
    end

    if Bridge.store ~= nil then
        pcall(function()
            Bridge.store.bodyId = Bridge.body:getPersistentOutfitID()
            Bridge.store.onlineId = nil
        end)
    end

    local okDress, dressRes = pcall(function() return dress(Bridge.body) end)
    if not okDress then dressRes = "dress failed: " .. tostring(dressRes) end
    if okDress and type(Bridge.store) == "table" then
        local fur = Bridge.store.pregameFur
        if type(fur) == "string" and fur ~= "" and fur ~= "Hooman"
            and BridgeAppearance ~= nil and type(BridgeAppearance.setFur) == "function" then
            pcall(BridgeAppearance.setFur, fur)
        end
        if fur ~= nil then Bridge.store.pregameFur = nil end
    end

    spawnDiag(Bridge.body, "dressed")

    return string.format("spawned zombie at %d %d %d, %s", x, y, z, tostring(dressRes))
end


function Bridge.spawnPlayer()
    local red = BridgeData.owner()
    if red == nil then return "no player" end
    if Bridge.alive() then return "already alive" end

    local cell = getCell()
    if cell == nil then return "no cell" end

    local x = red:getX() + 1
    local y = red:getY() + 1
    local z = red:getZ()

    local ok, err = pcall(function()
        local desc = SurvivorFactory.CreateSurvivor()
        local body = IsoPlayer.new(cell, desc, x, y, z)
        body:setUsername(Bridge.companionName())
        body:setSceneCulled(false)
        pcall(function() body:setNpc(true) end)

        local square = cell:getGridSquare(x, y, z)
        if square ~= nil then
            body:setCurrent(square)
        else
            body:setCurrentSquareFromPosition()
        end

        pcall(function() cell:addMovingObject(body) end)
        pcall(function() cell:addToProcessIsoObject(body) end)

        Bridge.body = body
        Bridge.kind = "player"
        Bridge.clearSpeechOverlay()
        Bridge.noteSpawned()
    end)

    if not ok then return "spawn player failed: " .. tostring(err) end
    return string.format("spawned player at %.1f %.1f %.0f", x, y, z)
end

function Bridge.despawn(skipSave)
    if BridgeHorse ~= nil and type(BridgeHorse.release) == "function" then pcall(BridgeHorse.release, "despawn", false) end
    Bridge.clearSpeechOverlay()
    if not Bridge.mp and Bridge.alive() then
        pcall(function() if BridgeTask ~= nil and BridgeTask.closeOpenedDoors ~= nil then BridgeTask.closeOpenedDoors() end end)
    end
    pcall(function() BridgeWash.stop("despawn") end)
    if Bridge.alive() then pcall(function() BridgeFight.persistStamina(Bridge.store) end) end
    if not skipSave and Bridge.alive() and Bridge.kind == "zombie"
            and type(Bridge.saveOutfitForRebuild) == "function" then
        pcall(function() Bridge.saveOutfitForRebuild() end)
    end
    if Bridge.mp then
        Bridge.restoreRed()
        local id = Bridge.store and Bridge.store.bodyId or nil
        local items = Bridge.rebuildSnap
        log("despawn ask id=" .. tostring(id) .. " byCommand=" .. tostring(Bridge.despawnByCommand == true)
            .. " mine=" .. tostring(Bridge.body ~= nil))
        Bridge.companionCensus("despawn ask")
        pcall(function()
            sendClientCommand(BridgeData.owner(), "Bridge", "despawn",
                { byCommand = Bridge.despawnByCommand == true, id = id, items = BridgeItems.store(items) })
        end)
        Bridge.rebuildSnap = nil


        Bridge.released = Bridge.store and Bridge.store.bodyId or nil
        Bridge.releasedTick = Bridge.time
        Bridge.releasedByCommand = Bridge.despawnByCommand == true
        if Bridge.body ~= nil then Bridge.seen[Bridge.body] = nil end





        local mine = Bridge.body
        if mine ~= nil then
            pcall(function() Bridge.unhumanize(mine) end)
            pcall(function() mine:removeFromSquare() end)
            pcall(function() mine:removeFromWorld() end)
            log("own body object removed on client")
        end
        Bridge.body = nil
        Bridge.staleSweepWanted = true
        Bridge.kind = nil
        Bridge.hiddenSince = nil
        Bridge.holdPos = nil
        Bridge.follow = false
        BridgeMove.reset(nil)
        BridgeFight.reset(nil)


        if not Bridge.parked and Bridge.sleepParked == nil and Bridge.claimParked == nil then BridgeFight.resetFatigue() end
        return "despawn asked from server"
    end
    if Bridge.body == nil then return "no body" end
    Bridge.restoreRed()
    local dying = Bridge.body






    local wasId = Bridge.touched[dying]
    local taken = reusedBody(dying)



    if taken then
        local still = false
        pcall(function() still = dying:getVariableBoolean(CFG.BODY.VAR) == true end)
        if still then
            taken = false
            log("despawn: outfit id changed by someone else, the object is still hers: removed as usual")
        end
    end
    local ok, err = pcall(function()
        if taken then
            local nowId = nil
            pcall(function() nowId = dying:getPersistentOutfitID() end)


            release(dying, nowId == 0)
            log(string.format("body was already taken by the game (population): id=%s now=%s at %.1f %.1f %.0f",
                tostring(wasId), tostring(nowId), dying:getX(), dying:getY(), dying:getZ()))
            return
        end
        pcall(function() if dying:getVehicle() ~= nil then BridgeMove.exitCar(dying) end end)

        if Bridge.store ~= nil and Bridge.kind == "zombie" then
            pcall(function()
                BridgeData.notePrevBody(Bridge.store, dying:getPersistentOutfitID(),
                    dying:getX(), dying:getY(), dying:getZ(), false)
            end)
        end

        Bridge.unhumanize(dying)
        dying:removeFromSquare()
        dying:removeFromWorld()
    end)
    if Bridge.store ~= nil then Bridge.store.bodyId, Bridge.store.onlineId = nil, nil end
    Bridge.body = nil
    Bridge.staleSweepWanted = true
    Bridge.kind = nil
    Bridge.hiddenSince = nil
    Bridge.holdPos = nil
    Bridge.walkTypeSet = nil
    Bridge.follow = false
    Bridge.mode = "follow"
    if Bridge.despawnByCommand then Bridge.parked = false end
    Bridge.pose = nil
    Bridge.target = nil
    BridgeMove.reset(nil)
    BridgeFight.reset(nil)
    if not ok then return "despawn with errors: " .. tostring(err) end
    return "despawned"
end





function Bridge.goneCheck()
    if not Bridge.alive() or Bridge.kind ~= "zombie" or Bridge.mp then
        Bridge.goneChecks = nil
        return "not driven"
    end
    if Bridge.goneBody ~= Bridge.body then
        Bridge.goneBody = Bridge.body
        Bridge.goneChecks = nil
        Bridge.goneFarLogged = nil
    end
    local inList, square = true, nil
    pcall(function() inList = getCell():getZombieList():contains(Bridge.body) end)
    pcall(function() square = Bridge.body:getCurrentSquare() end)
    if inList then
        Bridge.goneChecks = nil
        if square == nil then log("body in cell list without a square") end

        if Bridge.spawnBackoff ~= nil and Bridge.createdTime ~= nil and Bridge.time - Bridge.createdTime > CFG.BACKOFF.RESET then
            Bridge.spawnBackoff = nil
        end
        return "in world"
    end
    log(string.format("body not in world: inCellList=false square=%s", tostring(square ~= nil)))
    Bridge.goneChecks = (Bridge.goneChecks or 0) + 1




    if Bridge.goneChecks >= 2 and (Bridge.hiddenSince == nil or Bridge.tick - Bridge.hiddenSince > 180) then
        return Bridge.bodyGone()
    end
    return "not in list"
end






function Bridge.bodyGone()
    local gone = Bridge.body
    if gone == nil then return "no body" end
    local near = false
    pcall(function()
        local red = BridgeData.owner()
        if red == nil or red:getVehicle() ~= nil then return end
        local dx, dy = gone:getX() - red:getX(), gone:getY() - red:getY()
        near = dx * dx + dy * dy <= 30 * 30
    end)
    if not near then
        if not Bridge.goneFarLogged then
            Bridge.goneFarLogged = true
            log("body not in world, player far or in a vehicle: left to the population path")
        end
        Bridge.goneChecks = nil
        return "far"
    end




    local fresh = nil
    pcall(function() fresh = BridgeInventory.encode(BridgeInventory.snapshot(gone)) end)
    local saved = nil
    pcall(function() saved = outfitStore().items end)
    if fresh ~= nil and fresh == "" and saved ~= nil and saved ~= "" then
        log("body was stripped before removal: keeping the last saved outfit")
    else
        pcall(function() Bridge.saveOutfit(fresh) end)
    end

    pcall(function() BridgeHeal.stop("body gone") end)
    pcall(function() BridgeWash.stop("body gone") end)
    pcall(function() Bridge.restoreRed() end)

    pcall(function() Bridge.unhumanize(gone, true) end)
    if Bridge.store ~= nil then Bridge.store.bodyId, Bridge.store.onlineId = nil, nil end
    Bridge.body = nil
    Bridge.staleSweepWanted = true
    Bridge.kind = nil
    Bridge.hiddenSince = nil
    Bridge.holdPos = nil
    Bridge.walkTypeSet = nil
    Bridge.pose = nil
    Bridge.target = nil
    Bridge.goneChecks = nil
    pcall(function() BridgeMove.reset(nil) end)
    pcall(function() BridgeFight.reset(nil) end)


    local age = Bridge.createdTime ~= nil and (Bridge.time - Bridge.createdTime) or nil
    Bridge.createdTime = nil
    if age ~= nil and age < CFG.GONE_SOON then
        Bridge.spawnBackoff = math.min((Bridge.spawnBackoff or (CFG.BACKOFF.FIRST / 2)) * 2, CFG.BACKOFF.MAX)
        Bridge.startTick = Bridge.time
        log(string.format("body removed %.1f s after creation: something clears zombies here, next attempt in %d s",
            age / 60, math.floor((CFG.APPEAR_DELAY + Bridge.spawnBackoff) / 60)))
    end
    log("body removed by another mod: she comes back from the saved outfit")
    return "gone"
end




function Bridge.autoTeleportAllowed()
    if not Bridge.follow or Bridge.mode ~= "follow" then return false end
    if BridgeTask ~= nil and BridgeTask.active == true then return false end
    if BridgeCar ~= nil and BridgeCar.taskHold == true then return false end
    return true
end


function Bridge.teleportToRed(prefer)
    local red = BridgeData.owner()
    if red == nil then return "no player" end
    if BridgeHorse ~= nil and type(BridgeHorse.blocksFollow) == "function" and BridgeHorse.blocksFollow() then
        return "riding"
    end
    if not Bridge.drivable() then return "no body or driven by another client" end
    Bridge.pose = nil
    if BridgeGunfight ~= nil and type(BridgeGunfight.interruptReload) == "function" then
        pcall(function() BridgeGunfight.interruptReload(Bridge.body, "teleport", true) end)
    end
    if BridgeGunfight ~= nil and type(BridgeGunfight.clearManualEjectHold) == "function" then
        pcall(function() BridgeGunfight.clearManualEjectHold() end)
    end
    if BridgeGunfight ~= nil then
        BridgeGunfight.ejectOnly = false
        BridgeGunfight.ejectItemId = nil
        BridgeGunfight.ejectItem = nil
        BridgeGunfight.ejectDesc = nil
        BridgeGunfight.ejectFamily = nil
        BridgeGunfight.ejectApplied = false
    end
    pcall(function()
        if BridgeGunfight ~= nil and type(BridgeGunfight.hasGun) == "function" and BridgeGunfight.hasGun()
            and type(BridgeGunfight.stow) == "function" then
            BridgeGunfight.stow(Bridge.body)
        end
    end)



    local square = nil
    if prefer ~= nil and teleportSquareOk(prefer, red:getCurrentSquare()) then square = prefer end
    if square == nil then pcall(function()
        local cell = getCell()
        local rx, ry, rz = math.floor(red:getX()), math.floor(red:getY()), math.floor(red:getZ())
        local redSq = cell:getGridSquare(rx, ry, rz)

        pcall(function()
            local zones = BridgeMove.seatZones(red)
            if zones == nil then return end
            local spot = BridgeMove.seatSpot(red, zones, red:getX(), red:getY(), nil, nil)
            if spot ~= nil then
                square = cell:getGridSquare(spot.x, spot.y, zones.z)
                log(string.format("teleport: player %s, to %d,%d (ring %d)", zones.why, spot.x, spot.y, spot.ring))
            end
        end)
        local spots = { {1, 0}, {-1, 0}, {0, 1}, {0, -1}, {1, 1}, {-1, -1}, {1, -1}, {-1, 1} }
        for i = 1, square == nil and #spots or 0 do
            local sq = cell:getGridSquare(rx + spots[i][1], ry + spots[i][2], rz)

            if teleportSquareOk(sq, redSq) then square = sq break end
        end
        if square == nil then
            local sq = cell:getGridSquare(rx, ry, rz)
            if teleportSquareOk(sq, redSq) then square = sq end
        end
    end) end
    if square == nil then return "teleport failed: no safe square near player" end

    local x, y = square:getX() + 0.5, square:getY() + 0.5
    local moved = pcall(function()
        Bridge.body:setX(x)
        Bridge.body:setY(y)
        Bridge.body:setZ(square:getZ())
    end)
    pcall(function() Bridge.body:setLastX(x) end)
    pcall(function() Bridge.body:setLastY(y) end)
    local attached = pcall(function() Bridge.body:setCurrent(square) end)
    if not attached then
        pcall(function() Bridge.body:setCurrentSquareFromPosition() end)
    end


    BridgeMove.reset(Bridge.body)
    if BridgeRoute ~= nil then BridgeRoute.reset() end
    BridgeFight.reset(Bridge.body)
    Bridge.holdPos = nil

    if not moved then return "teleport failed: cannot set position" end
    Bridge.result = "teleported to player"
    log("teleported to player")
    return "teleported"
end


function Bridge.teleportTo(x, y, z)
    if Bridge.body == nil then return "no body" end
    local square = nil
    pcall(function() square = getCell():getGridSquare(math.floor(x), math.floor(y), math.floor(z)) end)
    local moved = pcall(function()
        Bridge.body:setX(x)
        Bridge.body:setY(y)
        Bridge.body:setZ(z)
    end)
    pcall(function() Bridge.body:setLastX(x) end)
    pcall(function() Bridge.body:setLastY(y) end)
    local attached = false
    if square ~= nil then attached = pcall(function() Bridge.body:setCurrent(square) end) end
    if not attached then pcall(function() Bridge.body:setCurrentSquareFromPosition() end) end
    pcall(function() BridgeMove.reset(Bridge.body) end)
    pcall(function() BridgeRoute.reset() end)
    pcall(function() BridgeFight.reset(Bridge.body) end)
    Bridge.holdPos = nil
    if not moved then return "teleport failed: cannot set position" end
    Bridge.result = string.format("teleported to %.1f,%.1f,%.1f", x, y, z)
    log(Bridge.result)
    return Bridge.result
end




function Bridge.setMode(mode)
    if mode == "waitcar" then mode = "wait" end
    if not BridgeData.MODES[mode] then return "unknown mode " .. tostring(mode) end
    local homeAnchor = nil
    if mode == "home" then
        if BridgeHome == nil or type(BridgeHome.anchor) ~= "function" then return "no home" end
        local az = nil
        local hb = Bridge.alive() and Bridge.body or nil
        if hb ~= nil then az = math.floor(hb:getZ()) end
        local ax, ay, awz = BridgeHome.anchor(az)
        if ax == nil then return "no home" end
        homeAnchor = { x = ax, y = ay, z = awz }
    end
    if BridgeHorse ~= nil and type(BridgeHorse.release) == "function" then pcall(BridgeHorse.release, "mode", true) end
    if BridgeTask ~= nil and BridgeTask.active then BridgeTask.cancel("mode") end

    Bridge.newLifePending = nil
    Bridge.mode = mode
    if mode ~= "follow" and mode ~= "wait" then
        Bridge.floorPull = nil
    end
    Bridge.floorMismatchSince = nil
    Bridge.zPrev = nil
    Bridge.xyPrev = nil
    Bridge.follow = (mode == "follow")
    Bridge.target = nil
    BridgeMove.moving = false
    if BridgeRoute ~= nil then BridgeRoute.reset() end
    BridgeFight.guardOnly = (mode ~= "follow")
    if Bridge.alive() then BridgeMove.stopPath(Bridge.body) end
    if Bridge.alive() and BridgeMove.follow ~= nil
            and (BridgeMove.follow.back ~= nil or BridgeMove.backActive) then
        pcall(BridgeMove.backEnd, Bridge.body, BridgeMove.follow, "mode", nil)
    end
    local wx, wy, wz = nil, nil, nil

    local seated = Bridge.pose ~= nil and Bridge.pose.seat == true
    if mode == "follow" then

        if not seated then Bridge.pose = nil end
    elseif mode == "home" and homeAnchor ~= nil then
        wx, wy, wz = homeAnchor.x, homeAnchor.y, homeAnchor.z
        Bridge.pose = nil
    else
        local b = Bridge.alive() and Bridge.body or BridgeData.owner()
        if b ~= nil then wx, wy, wz = b:getX(), b:getY(), b:getZ() end


        pcall(function()
            local c = BridgeMove.seat and BridgeMove.seat.chair
            if seated and c ~= nil then wx, wy = c.ax, c.ay end
        end)
        Bridge.pose = (mode == "rest") and { anim = "Sit" } or nil
    end
    local st = Bridge.store
    if st ~= nil and st.ladder ~= nil and BridgeMove ~= nil and type(BridgeMove.sendLadder) == "function" then
        pcall(BridgeMove.sendLadder, nil)
    end


    local wasLeft = st ~= nil and st.left == true
    if st ~= nil then
        st.mode = mode
        st.waitX, st.waitY, st.waitZ = wx, wy, wz
        st.left = nil
    end
    if BridgeChores ~= nil then
        if mode == "home" and type(BridgeChores.arm) == "function" then
            pcall(BridgeChores.arm)
        elseif type(BridgeChores.disarm) == "function" then
            pcall(BridgeChores.disarm)
        end
    end
    if BridgeCar ~= nil then BridgeCar.leftLocal = nil end
    if Bridge.mp then
        pcall(function()
            local args = { mode = mode }
            if wx ~= nil then args.waitX, args.waitY, args.waitZ = wx, wy, wz else args.clearWait = true end
            if wasLeft then args.left = false end
            sendClientCommand(BridgeData.owner(), "Bridge", "state", args)
        end)
    end
    return "mode=" .. mode
end



function Bridge.setKeep(side)
    if not BridgeData.keepAllowed(side) then return "unknown side " .. tostring(side) end
    local st = Bridge.store
    if st ~= nil then st.keep = side end
    pcall(function() BridgeMove.spotReset() end)
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { keep = side }) end)
    end
    return "keep=" .. side
end


function Bridge.setFar(far)
    far = far == true
    local st = Bridge.store
    if st ~= nil then st.far = far end
    pcall(function() BridgeMove.spotReset() end)
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { far = far }) end)
    end
    return "far=" .. tostring(far)
end


function Bridge.setCombat(mode)
    if not BridgeData.COMBAT_MODES[mode] then return "unknown combat " .. tostring(mode) end
    local st = Bridge.store
    if st ~= nil then st.combat = mode end
    pcall(function() BridgeFight.reset(Bridge.body) end)
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { combat = mode }) end)
    end
    return "combat=" .. mode
end


function Bridge.applyStoredMode()
    local mode = BridgeData.modeOf(Bridge.store)
    Bridge.mode = mode
    Bridge.follow = (mode == "follow")
    BridgeFight.guardOnly = (mode ~= "follow")
    Bridge.pose = (mode == "rest") and { anim = "Sit" } or nil
    if mode == "home" and BridgeChores ~= nil and type(BridgeChores.arm) == "function" then
        pcall(BridgeChores.arm)
    end
end


function Bridge.saveHome(h)
    local clean = BridgeData.cleanHome(h)
    if clean == nil then
        log("home save rejected: bad home")
        return "bad home"
    end
    local st = Bridge.store
    if st ~= nil then st.home = clean end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { home = clean }) end)
    end
    if BridgeHome ~= nil and type(BridgeHome.invalidate) == "function" then BridgeHome.invalidate() end
    log(string.format("home saved %d,%d z%s..z%s %dx%d bld=%s mp=%s", clean.x, clean.y,
        tostring(clean.z1 or clean.z), tostring(clean.z2 or clean.z), clean.w, clean.h,
        tostring(clean.bld), tostring(Bridge.mp == true)))
    return "home set"
end


function Bridge.setHome(rect)
    if type(rect) == "table" then
        log(string.format("home set request %s,%s z%s %sx%s", tostring(rect.x), tostring(rect.y),
            tostring(rect.z), tostring(rect.w), tostring(rect.h)))
    end
    local h = BridgeData.cleanHome(rect)
    if h == nil then
        log("home set rejected: bad home")
        return "bad home"
    end
    local minSide, maxSide = BridgeData.homeLimits()
    if h.w < minSide or h.h < minSide or h.w > maxSide or h.h > maxSide then
        log(string.format("home set rejected: size %dx%d outside %d-%d", h.w, h.h, minSide, maxSide))
        return "bad home"
    end
    if BridgeHome ~= nil and type(BridgeHome.computeRange) == "function" then
        local z1, z2, bld = BridgeHome.computeRange(h)
        if z1 ~= nil then
            h.z1, h.z2, h.bld = z1, z2, bld
        else
            h.z1, h.z2, h.bld = h.z, h.z, nil
            log(string.format("home set: no range for %d,%d z%d, saved as single floor", h.x, h.y, h.z))
        end
    end
    return Bridge.saveHome(h)
end


function Bridge.clearHome()
    local st = Bridge.store
    local prev = st ~= nil and st.home or nil
    if st ~= nil then st.home = nil end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { clearHome = true }) end)
    end
    Bridge.clearCorpseSpot()
    if type(prev) == "table" then
        log(string.format("home cleared %s,%s z%s %sx%s", tostring(prev.x), tostring(prev.y),
            tostring(prev.z), tostring(prev.w), tostring(prev.h)))
    else
        log("home cleared: none set")
    end
    return "home cleared"
end


function Bridge.saveCorpseSpot(spot)
    local clean = BridgeData.cleanCorpseSpot(spot)
    if clean == nil then
        log("corpse spot save rejected: bad spot")
        return "bad spot"
    end
    local st = Bridge.store
    if st ~= nil then st.corpseSpot = clean end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { corpseSpot = clean }) end)
    end
    log(string.format("corpse spot saved %d,%d z%d %dx%d mp=%s", clean.x, clean.y, clean.z,
        clean.w, clean.h, tostring(Bridge.mp == true)))
    return "corpse spot set"
end


function Bridge.clearCorpseSpot()
    local st = Bridge.store
    if st ~= nil then st.corpseSpot = nil end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { clearCorpseSpot = true }) end)
    end
    log("corpse spot cleared")
    return "corpse spot cleared"
end


function Bridge.bedObject()
    local st = Bridge.store
    if st == nil or type(st.bed) ~= "table" then return nil end
    local bed = st.bed
    local sq = nil
    pcall(function() sq = getCell():getGridSquare(bed.x, bed.y, bed.z) end)
    if sq == nil then return nil end
    local found = nil
    pcall(function()
        local objs = sq:getObjects()
        if objs == nil then return end
        local n = objs:size()
        for i = 0, n - 1 do
            local o = objs:get(i)
            if o ~= nil and BridgeTask ~= nil and BridgeTask.layTarget ~= nil
                    and BridgeTask.layTarget(o) == true then
                found = o
                return
            end
        end
    end)
    return found
end


function Bridge.saveBed(t)
    local clean = BridgeData.cleanBed(t)
    if clean == nil then
        log("bed save rejected: bad bed")
        return "bad bed"
    end
    local st = Bridge.store
    if st ~= nil then st.bed = clean end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { bed = clean }) end)
    end
    log(string.format("bed saved %d,%d z%d mp=%s", clean.x, clean.y, clean.z, tostring(Bridge.mp == true)))
    return "bed set"
end


function Bridge.setBed(obj)
    if obj == nil then return false end
    local ok = false
    pcall(function()
        ok = BridgeTask ~= nil and BridgeTask.sitIsRealBed ~= nil and BridgeTask.sitIsRealBed(obj) == true
    end)
    if not ok then return false end
    local sq = nil
    pcall(function() sq = obj:getSquare() end)
    if sq == nil then return false end
    local res = Bridge.saveBed({ x = sq:getX(), y = sq:getY(), z = sq:getZ() })
    return res == "bed set"
end


function Bridge.clearBed()
    local st = Bridge.store
    if st ~= nil then st.bed = nil end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { clearBed = true }) end)
    end
    log("bed cleared")
    return "bed cleared"
end



function Bridge.speak(key, a, b)
    local text = key
    pcall(function() text = BridgeSpeech.getSay(key, a, b) end)
    return Bridge.speakText(text)
end


function Bridge.speakJob(key, a, b)
    if Bridge ~= nil and type(Bridge.speechAllowed) == "function"
        and not Bridge.speechAllowed(key, "ambient") then return false end
    local red = BridgeData ~= nil and type(BridgeData.owner) == "function" and BridgeData.owner() or nil
    local body = Bridge ~= nil and Bridge.body or nil
    if red ~= nil and body ~= nil then
        local dx, dy = red:getX() - body:getX(), red:getY() - body:getY()
        if dx * dx + dy * dy > 144 or math.abs(red:getZ() - body:getZ()) >= 1 then
            return false
        end
    end
    local T = BridgeTask
    if T ~= nil then
        local stamp = T.jobId or 0
        if T.jobSayStamp ~= stamp then
            T.jobSayStamp = stamp
            T.jobSay = 0
        end
        if (T.jobSay or 0) >= (T.JOB_SAY_MAX or 2) then return false end
        T.jobSay = (T.jobSay or 0) + 1
    end
    return Bridge.speak(key, a, b)
end


function Bridge.speakJobText(text)
    if text == nil then return false end
    if Bridge ~= nil and type(Bridge.speechAllowed) == "function"
        and not Bridge.speechAllowed(tostring(text), "ambient") then return false end
    local red = BridgeData ~= nil and type(BridgeData.owner) == "function" and BridgeData.owner() or nil
    local body = Bridge ~= nil and Bridge.body or nil
    if red ~= nil and body ~= nil then
        local dx, dy = red:getX() - body:getX(), red:getY() - body:getY()
        if dx * dx + dy * dy > 144 or math.abs(red:getZ() - body:getZ()) >= 1 then
            return false
        end
    end
    local T = BridgeTask
    if T ~= nil then
        local stamp = T.jobId or 0
        if T.jobSayStamp ~= stamp then
            T.jobSayStamp = stamp
            T.jobSay = 0
        end
        if (T.jobSay or 0) >= (T.JOB_SAY_MAX or 2) then return false end
        T.jobSay = (T.jobSay or 0) + 1
    end
    return Bridge.speakText(text)
end





CFG.EVENTS_FILE = "bridge/events.txt"
Bridge.muteLines = false
Bridge.quietLines = false

function Bridge.quiet()
    return Bridge.muteLines == true or Bridge.quietLines == true
end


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
        local w = getFileWriter(CFG.EVENTS_FILE, true, true)
        for i = 1, #buf do w:write(buf[i]) end
        w:close()
    end)
    for i = #buf, 1, -1 do buf[i] = nil end
end




function Bridge.carLine(text)
    local red = BridgeData.owner()
    if BridgeCar == nil or red == nil or not BridgeCar.withRed(red) then return false end
    local name = tostring(Bridge.companionName())
    local line = name .. ": " .. tostring(text)
    return Bridge.speechLineFor(red, line) == true
end


function Bridge.speechGraced()
    return Bridge.time < (Bridge.speakGraceUntil or 0)
end


function Bridge.noteSpawned()
    Bridge.speakGraceUntil = Bridge.time + CFG.SPAWN_SPEAK_GRACE
end


local speechOptsTick, speechOptsValue = nil, nil

local function speechOpts()
    local tick = Bridge ~= nil and Bridge.tick or 0
    if speechOptsTick == tick and speechOptsValue ~= nil then return speechOptsValue end
    local o = { mode = 1, maxLines = 5, fontIndex = 1, fontTypeIndex = 1, seconds = 1 }
    if BridgeData ~= nil and type(BridgeData.sandboxNumber) == "function" then
        local ok, v = pcall(BridgeData.sandboxNumber, "CompanionSpeech", 1, 1, 3)
        if ok then o.mode = tonumber(v) or 1 end
        ok, v = pcall(BridgeData.sandboxNumber, "MaxSpeechLines", 5, 1, 5)
        if ok then o.maxLines = tonumber(v) or 5 end
        ok, v = pcall(BridgeData.sandboxNumber, "SpeechFont", 1, 1, 3)
        if ok then o.fontIndex = tonumber(v) or 1 end
        ok, v = pcall(BridgeData.sandboxNumber, "SpeechFontType", 1, 1, 8)
        if ok then o.fontTypeIndex = tonumber(v) or 1 end
        ok, v = pcall(BridgeData.sandboxNumber, "SpeechDuration", 1, 1, 3)
        if ok then o.seconds = tonumber(v) or 1 end
    end
    o.mode = math.floor(o.mode)
    if o.mode < 1 then o.mode = 1 elseif o.mode > 3 then o.mode = 3 end
    o.maxLines = math.floor(o.maxLines)
    if o.maxLines < 1 then o.maxLines = 1 elseif o.maxLines > 5 then o.maxLines = 5 end
    o.fontIndex = math.floor(o.fontIndex)
    if o.fontIndex < 1 then o.fontIndex = 1 elseif o.fontIndex > 3 then o.fontIndex = 3 end
    o.fontTypeIndex = math.floor(o.fontTypeIndex)
    if o.fontTypeIndex < 1 then o.fontTypeIndex = 1 elseif o.fontTypeIndex > 8 then o.fontTypeIndex = 8 end
    o.seconds = math.floor(o.seconds)
    if o.seconds < 1 then o.seconds = 1 elseif o.seconds > 3 then o.seconds = 3 end
    speechOptsTick, speechOptsValue = tick, o
    return o
end

function Bridge.speechFontIndex()
    return speechOpts().fontIndex
end


function Bridge.speechFont()
    local face = Bridge.speechFontType()
    if face ~= nil then return face end
    local index = Bridge.speechFontIndex()
    local fonts = { UIFont.Dialogue, UIFont.Large, UIFont.Massive }
    return fonts[index] or UIFont.Dialogue
end


Bridge.SPEECH_FACES = {
    { font = nil, name = "Default" },
    { font = UIFont.Handwritten, name = "Handwritten" },
    { font = UIFont.SdfRobertoSans, name = "Roberto Sans" },
    { font = UIFont.SdfOldRegular, name = "Old Style" },
    { font = UIFont.SdfBold, name = "Bold" },
    { font = UIFont.Title, name = "Title" },
    { font = UIFont.CodeMedium, name = "Monospace" },
    { font = UIFont.SdfItalic, name = "Italic" },
}


function Bridge.speechFontTypeIndex()
    return speechOpts().fontTypeIndex
end


function Bridge.speechFontType()
    local index = Bridge.speechFontTypeIndex()
    if index <= 1 then return nil end
    local face = Bridge.SPEECH_FACES[index]
    if face == nil or face.font == nil then
        if Bridge.speechFaceWarned ~= true then
            Bridge.speechFaceWarned = true
            warn("speech font type unavailable: " .. tostring(face ~= nil and face.name or index))
        end
        return nil
    end
    return face.font
end


Bridge.SPEECH_COLOR_DEFAULT = { 242, 140, 191 }


local speechColorRawTick, speechColorRawValue = nil, nil

function Bridge.speechColorRaw()
    local tick = Bridge ~= nil and Bridge.tick or 0
    if speechColorRawTick == tick then return speechColorRawValue end
    local raw = nil
    if BridgeData ~= nil then
        local sandbox = nil
        pcall(function() sandbox = BridgeData.sandbox() end)
        if type(sandbox) == "table" then
            if sandbox.SpeechColorR ~= nil or sandbox.SpeechColorG ~= nil or sandbox.SpeechColorB ~= nil then
                local r = math.floor(BridgeData.sandboxNumber("SpeechColorR", Bridge.SPEECH_COLOR_DEFAULT[1], 0, 255))
                local g = math.floor(BridgeData.sandboxNumber("SpeechColorG", Bridge.SPEECH_COLOR_DEFAULT[2], 0, 255))
                local b = math.floor(BridgeData.sandboxNumber("SpeechColorB", Bridge.SPEECH_COLOR_DEFAULT[3], 0, 255))
                raw = string.format("%d,%d,%d", r, g, b)
            else
                local text = sandbox.SpeechColor
                if type(text) == "string" then raw = text end
            end
        end
    end
    speechColorRawTick, speechColorRawValue = tick, raw
    return raw
end


function Bridge.speechColor()
    local raw = Bridge.speechColorRaw()
    if raw == nil then return 0.95, 0.55, 0.75 end
    local cache = Bridge.speechColorCache
    if cache ~= nil and cache.raw == raw then return cache.r, cache.g, cache.b end
    local values = {}
    for value in string.gmatch(raw, "%d+") do
        values[#values + 1] = tonumber(value)
        if #values >= 3 then break end
    end
    if #values < 3 then
        if Bridge.speechColorWarned ~= raw then
            Bridge.speechColorWarned = raw
            warn("speech color invalid: " .. tostring(raw) .. " (expected R,G,B)")
        end
        return 0.95, 0.55, 0.75
    end
    local r = math.min(255, math.max(0, values[1]))
    local g = math.min(255, math.max(0, values[2]))
    local b = math.min(255, math.max(0, values[3]))
    local nr, ng, nb = r / 255, g / 255, b / 255
    Bridge.speechColorCache = { raw = raw, r = nr, g = ng, b = nb }
    return nr, ng, nb
end


function Bridge.speechShadow()
    local r, g, b = Bridge.speechColor()
    local luminance = 0.299 * r + 0.587 * g + 0.114 * b
    if luminance < 0.35 then return 1, 1, 1, 0.55 end
    return 0, 0, 0, 0.65
end


CFG.SPEECH = {}
CFG.SPEECH.FONT_NAMES = { "Normal", "Large", "Huge" }
CFG.SPEECH.SECONDS = { 5.25, 7, 9 }


function Bridge.speechSeconds()
    return CFG.SPEECH.SECONDS[speechOpts().seconds] or 5.25
end


function Bridge.speechHoldMs()
    local seconds = Bridge.speechSeconds()
    local multiplier = 1
    pcall(function()
        local gameTime = getGameTime()
        if gameTime ~= nil then multiplier = tonumber(gameTime:getTrueMultiplier()) or 1 end
    end)
    if multiplier <= 0 then multiplier = 1 end
    local ms = seconds * 1000 / multiplier
    if ms < 1000 then ms = 1000 end
    if ms > 20000 then ms = 20000 end
    return ms + math.min(250, ms * 0.05)
end


function Bridge.speechTag(text)
    return "[cdt=" .. tostring(Bridge.speechSeconds()) .. "]" .. tostring(text)
end


function Bridge.speechMaxLines()
    return speechOpts().maxLines
end


function Bridge.companionSpeechMode()
    local mode = speechOpts().mode
    if Bridge.speechLoggedMode ~= mode then
        Bridge.speechLoggedMode = mode
        log("companion speech mode=" .. tostring(mode))
    end
    return mode
end


function Bridge.speechBubblesOn()
    local mode = Bridge.companionSpeechMode()
    return mode == 1 or mode == 3
end


function Bridge.subtitlesOn()
    local mode = Bridge.companionSpeechMode()
    return mode == 2 or mode == 3
end


function Bridge.clearSpeechOverlay()
    Bridge.speechLines = {}
end


local function speechOverlayApplies(z)
    if z == nil or z ~= Bridge.body then return false end
    if BridgeCar ~= nil and type(BridgeCar.withRed) == "function" then
        local ok, inCar = pcall(BridgeCar.withRed, BridgeData.owner())
        if ok and inCar then return false end
    end
    return true
end


local function speechClean(text)
    local s = tostring(text or "")
    s = s:gsub("%[img=[^%]]*%]", "")
    s = s:gsub("%[/?col[^%]]*%]", "")
    s = s:gsub("<[^>]*>", "")
    return s
end


function Bridge.speechOverlayAdd(z, text)
    local limit = Bridge.speechMaxLines()
    local s = speechClean(text)
    if s == "" then return end
    while #Bridge.speechLines >= limit do
        table.remove(Bridge.speechLines, 1)
    end
    pcall(function() z:addLineChatElement("", 1, 1, 1) end)
    Bridge.speechLines[#Bridge.speechLines + 1] = {
        text = s,
        untilMs = getTimestampMs() + Bridge.speechHoldMs(),
    }
end


function Bridge.speechOverlayPrune()
    local now = 0
    local okNow, nowGot = pcall(getTimestampMs)
    if okNow and nowGot ~= nil then now = nowGot end
    for i = #Bridge.speechLines, 1, -1 do
        if now >= Bridge.speechLines[i].untilMs then
            table.remove(Bridge.speechLines, i)
        end
    end
end


CFG.SPEECH.MAX_CHARS = 75
CFG.SPEECH.FADE_MS = 500
CFG.SPEECH.ANCHOR_Z = 0.6667


local function speechWrap(text)
    local rows = {}
    local source = tostring(text or "") .. "\n"
    for paragraph in source:gmatch("(.-)\n") do
        if paragraph == "" then
            rows[#rows + 1] = ""
        else
            local line = ""
            for word in paragraph:gmatch("%S+") do
                local attempt = line == "" and word or (line .. " " .. word)
                if line ~= "" and #attempt > CFG.SPEECH.MAX_CHARS then
                    rows[#rows + 1] = line
                    line = word
                else
                    line = attempt
                end
                while #line > CFG.SPEECH.MAX_CHARS do
                    rows[#rows + 1] = string.sub(line, 1, CFG.SPEECH.MAX_CHARS)
                    line = string.sub(line, CFG.SPEECH.MAX_CHARS + 1)
                end
            end
            if line ~= "" then rows[#rows + 1] = line end
        end
    end
    if #rows == 0 then rows[1] = "" end
    return rows
end


local wrapFonts = setmetatable({}, { __mode = "k" })
local wrapCount = 0

local function wrapRowsFor(font, maxWidth, hardSplit)
    local perFont = wrapFonts[font]
    if perFont == nil then perFont = {} wrapFonts[font] = perFont end
    local perWidth = perFont[maxWidth]
    if perWidth == nil then perWidth = {} perFont[maxWidth] = perWidth end
    local perSplit = perWidth[hardSplit]
    if perSplit == nil then perSplit = {} perWidth[hardSplit] = perSplit end
    return perSplit
end

local function speechWrapMeasured(font, text, maxWidth, hardSplit)
    maxWidth = maxWidth or 420
    local key = text or ""
    local cache = wrapRowsFor(font, maxWidth, hardSplit == true)
    local hit = cache[key]
    if hit ~= nil then return hit end
    local rows = {}
    local tm = getTextManager()
    local source = tostring(text or "") .. "\n"
    for paragraph in source:gmatch("(.-)\n") do
        if paragraph == "" then
            rows[#rows + 1] = ""
        else
            local line = ""
            for word in paragraph:gmatch("%S+") do
                local attempt = line == "" and word or (line .. " " .. word)
                local width = 0
                pcall(function() width = tm:MeasureStringX(font, attempt) end)
                if line ~= "" and width > maxWidth then
                    rows[#rows + 1] = line
                    line = word
                else
                    line = attempt
                end
                if hardSplit then
                    while #line > 1 do
                        local lineWidth = 0
                        pcall(function() lineWidth = tm:MeasureStringX(font, line) end)
                        if lineWidth <= maxWidth then break end
                        local cut = #line - 1
                        while cut > 1 do
                            local pieceWidth = 0
                            pcall(function() pieceWidth = tm:MeasureStringX(font, string.sub(line, 1, cut)) end)
                            if pieceWidth <= maxWidth then break end
                            cut = cut - 1
                        end
                        rows[#rows + 1] = string.sub(line, 1, cut)
                        line = string.sub(line, cut + 1)
                    end
                end
            end
            if line ~= "" then rows[#rows + 1] = line end
        end
    end
    if #rows == 0 then rows[1] = "" end
    wrapCount = wrapCount + 1
    if wrapCount > 256 then
        wrapFonts = setmetatable({}, { __mode = "k" })
        wrapCount = 0
        cache = wrapRowsFor(font, maxWidth, hardSplit == true)
    end
    cache[key] = rows
    return rows
end

function Bridge.speechOverlayDraw()
    if Bridge == nil then return end
    if not Bridge.speechBubblesOn() then
        if #Bridge.speechLines > 0 then Bridge.clearSpeechOverlay() end
        return
    end
    local body = Bridge.body
    local owner = BridgeData.owner()
    if body == nil or owner == nil then return end
    Bridge.speechOverlayPrune()
    if #Bridge.speechLines == 0 then return end
    if Bridge.speechMaxLines() <= 1 then Bridge.clearSpeechOverlay() return end
    if BridgeCar ~= nil and type(BridgeCar.withRed) == "function" then
        local carOK, inCar = pcall(BridgeCar.withRed, owner)
        if carOK and inCar then Bridge.clearSpeechOverlay() return end
    end
    if dist2d(body, owner) > 30 then return end
    local ok, err = pcall(function()
        local bx = body:getX()
        local by = body:getY()
        local sx, anchorY = Bridge.screenPoint(0, bx, by, body:getZ(), CFG.SPEECH.ANCHOR_Z)
        if sx == nil or anchorY == nil then return end
        sx = math.floor(sx)
        anchorY = math.floor(anchorY)
        local font = Bridge.speechFont()
        local typed = Bridge.speechFontType() ~= nil
        local cr, cg, cb = Bridge.speechColor()
        local sr, sg, sb, sa = Bridge.speechShadow()
        local tm = getTextManager()
        local fontH = tm:getFontHeight(font)
        local lineH = fontH + 1
        local now = 0
        local okNow, nowGot = pcall(getTimestampMs)
        if okNow and nowGot ~= nil then now = nowGot end
        local entries = {}
        local totalH = 0
        for i = 1, #Bridge.speechLines do
            local line = Bridge.speechLines[i]
            local alpha = 1
            local remaining = (line.untilMs or 0) - now
            if remaining < CFG.SPEECH.FADE_MS then
                alpha = remaining / CFG.SPEECH.FADE_MS
                if alpha < 0 then alpha = 0 end
            end
            local rows = typed and speechWrapMeasured(font, line.text) or speechWrap(line.text)
            for r = 1, #rows do
                entries[#entries + 1] = { text = rows[r], alpha = alpha }
                totalH = totalH + lineH
            end
        end
        local y = anchorY - totalH
        for i = 1, #entries do
            local entry = entries[i]
            local a = sa * entry.alpha
            tm:DrawStringCentre(font, sx - 1, y, entry.text, sr, sg, sb, a)
            tm:DrawStringCentre(font, sx + 1, y, entry.text, sr, sg, sb, a)
            tm:DrawStringCentre(font, sx, y - 1, entry.text, sr, sg, sb, a)
            tm:DrawStringCentre(font, sx, y + 1, entry.text, sr, sg, sb, a)
            tm:DrawStringCentre(font, sx, y, entry.text, cr, cg, cb, entry.alpha)
            y = y + lineH
        end
    end)
    if not ok then warn("speech overlay draw failed: " .. tostring(err)) end
end


if Events ~= nil and Events.OnPreUIDraw ~= nil then
    Events.OnPreUIDraw.Add(Bridge.speechOverlayDraw)
end


function Bridge.clearSubtitles()
    Bridge.subtitleLines = {}
end


function Bridge.subtitleApplies(z)
    if z == nil then return false end
    if z == Bridge.body then return true end
    if z == BridgeData.owner() then return true end
    return false
end


function Bridge.subtitleAdd(z, text)
    local s = speechClean(text)
    if s == "" then return false end
    local name = tostring(Bridge.companionName())
    local prefix = name .. ": "
    if string.sub(s, 1, #prefix) ~= prefix then s = prefix .. s end
    local limit = Bridge.speechMaxLines()
    while #Bridge.subtitleLines >= limit do
        table.remove(Bridge.subtitleLines, 1)
    end
    Bridge.subtitleLines[#Bridge.subtitleLines + 1] = {
        text = s,
        untilMs = getTimestampMs() + Bridge.speechHoldMs(),
    }
    return true
end


function Bridge.subtitlePrune()
    local now = 0
    local okNow, nowGot = pcall(getTimestampMs)
    if okNow and nowGot ~= nil then now = nowGot end
    for i = #Bridge.subtitleLines, 1, -1 do
        if now >= Bridge.subtitleLines[i].untilMs then
            table.remove(Bridge.subtitleLines, i)
        end
    end
end


function Bridge.subtitlesBlockedByUI()
    local blocked = false
    pcall(function()
        if UIManager ~= nil and UIManager.isModalVisible ~= nil
            and UIManager.isModalVisible() then blocked = true end
        if not blocked and ISWorldMap_instance ~= nil
            and ISWorldMap_instance:isVisible() then blocked = true end
    end)
    return blocked
end


function Bridge.subtitleDraw()
    if Bridge == nil then return end
    if not Bridge.subtitlesOn() then
        if #Bridge.subtitleLines > 0 then Bridge.clearSubtitles() end
        return
    end
    Bridge.subtitlePrune()
    if #Bridge.subtitleLines == 0 then return end
    if Bridge.subtitlesBlockedByUI() then return end
    if BridgeData == nil or BridgeData.owner() == nil then return end
    local ok, err = pcall(function()
        local sw = getCore():getScreenWidth()
        local sh = getCore():getScreenHeight()
        local font = Bridge.speechFont()
        local cr, cg, cb = Bridge.speechColor()
        local sr, sg, sb, sa = Bridge.speechShadow()
        local tm = getTextManager()
        local lineH = tm:getFontHeight(font) + 1
        local maxWidth = sw * 0.55
        local now = 0
        local okNow, nowGot = pcall(getTimestampMs)
        if okNow and nowGot ~= nil then now = nowGot end
        local entries = {}
        for i = 1, #Bridge.subtitleLines do
            local line = Bridge.subtitleLines[i]
            local alpha = 1
            local remaining = (line.untilMs or 0) - now
            if remaining < CFG.SPEECH.FADE_MS then
                alpha = remaining / CFG.SPEECH.FADE_MS
                if alpha < 0 then alpha = 0 end
            end
            if alpha > 0 then
                local rows = speechWrapMeasured(font, line.text, maxWidth, true)
                for r = 1, #rows do
                    if rows[r] ~= "" then
                        entries[#entries + 1] = { text = rows[r], alpha = alpha }
                    end
                end
            end
        end
        while #entries > 6 do
            table.remove(entries, 1)
        end
        if #entries == 0 then return end
        local y = math.floor(sh * 0.82) - #entries * lineH
        local cx = sw / 2
        for i = 1, #entries do
            local entry = entries[i]
            tm:DrawStringCentre(font, cx + 1, y + 1, entry.text, sr, sg, sb, sa * entry.alpha)
            tm:DrawStringCentre(font, cx, y, entry.text, cr, cg, cb, entry.alpha)
            y = y + lineH
        end
    end)
    if not ok and Bridge.subtitleWarned ~= true then
        Bridge.subtitleWarned = true
        warn("subtitle draw failed: " .. tostring(err))
    end
end


if Events ~= nil and Events.OnPostUIDraw ~= nil then
    Events.OnPostUIDraw.Add(Bridge.subtitleDraw)
end


function Bridge.speechLineFor(z, text, expectId)
    if z == nil then return false, "no body" end
    if expectId ~= nil then
        local pid = nil
        pcall(function() pid = z:getPersistentOutfitID() end)
        if pid ~= expectId then return false, "wrong body" end
        local marked = false
        pcall(function() marked = z:getVariableBoolean(Bridge.BODY_VAR) == true end)
        if not marked then return false, "not companion" end
    end
    local mode = Bridge.companionSpeechMode()
    local subtitles = (mode == 2 or mode == 3)
    local bubbles = (mode == 1 or mode == 3)
    local subtitleOK = false
    if subtitles and Bridge.subtitleApplies(z) then
        subtitleOK = Bridge.subtitleAdd(z, text) == true
    end
    local maxLines = Bridge.speechMaxLines()
    if bubbles and speechOverlayApplies(z) then
        if maxLines > 1 then
            Bridge.speechOverlayAdd(z, text)
            return true
        end
        Bridge.clearSpeechOverlay()
    end
    if not bubbles then
        if subtitleOK then return true end
        if subtitles and Bridge.subtitleApplies(z) and tostring(text or "") ~= "" then
            return true
        end
        return false, "speech display off"
    end
    local fontIndex = Bridge.speechFontIndex()
    local seconds = Bridge.speechSeconds()
    local typeIndex = Bridge.speechFontTypeIndex()
    local typeFace = Bridge.SPEECH_FACES[typeIndex]
    local typeName = typeFace ~= nil and typeFace.name or "Default"
    local rawColor = Bridge.speechColorRaw()
    if Bridge.speechLoggedFont ~= fontIndex or Bridge.speechLoggedSeconds ~= seconds
        or Bridge.speechLoggedType ~= typeIndex or Bridge.speechLoggedColor ~= rawColor then
        Bridge.speechLoggedFont, Bridge.speechLoggedSeconds = fontIndex, seconds
        Bridge.speechLoggedType, Bridge.speechLoggedColor = typeIndex, rawColor
        local cr, cg, cb = Bridge.speechColor()
        log(string.format("speech settings font=%s type=%s color=%d,%d,%d duration=%s s",
            tostring(CFG.SPEECH.FONT_NAMES[fontIndex] or "Dialogue"), tostring(typeName),
            math.floor(cr * 255 + 0.5), math.floor(cg * 255 + 0.5), math.floor(cb * 255 + 0.5),
            tostring(seconds)))
    end
    local cr, cg, cb = Bridge.speechColor()
    local displayText = Bridge.speechTag(text)
    local ok, err = pcall(function()
        z:addLineChatElement(displayText, cr, cg, cb,
            Bridge.speechFont(), 30.0, "default",
            true, false, false, false, false, true)
    end)
    if ok then return true end
    return false, err
end


function Bridge.speechBusy()
    Bridge.speechOverlayPrune()
    if #Bridge.speechLines > 0 then return true end
    if Bridge.subtitlesOn() then
        Bridge.subtitlePrune()
        if #Bridge.subtitleLines > 0 then return true end
    end
    local now = 0
    pcall(function() now = getTimestampMs() end)
    return now < (Bridge.speakUntilMs or 0)
end


function Bridge.noteSpoken(untilMs)
    Bridge.speakUntilMs = untilMs
end


function Bridge.speechInfo()
    local now = 0
    pcall(function() now = getTimestampMs() end)
    local remaining = math.max(0, (Bridge.speakUntilMs or 0) - now)
    local typeIndex = Bridge.speechFontTypeIndex()
    local typeFace = Bridge.SPEECH_FACES[typeIndex]
    local typeName = typeFace ~= nil and typeFace.name or "Default"
    local cr, cg, cb = Bridge.speechColor()
    if Bridge.subtitlesOn() then Bridge.subtitlePrune() end
    return string.format("font=%s type=%s color=%d,%d,%d seconds=%s remaining=%dms mode=%d subtitles=%d overlay=%d",
        tostring(CFG.SPEECH.FONT_NAMES[Bridge.speechFontIndex()] or "Dialogue"),
        tostring(typeName),
        math.floor(cr * 255 + 0.5), math.floor(cg * 255 + 0.5), math.floor(cb * 255 + 0.5),
        tostring(Bridge.speechSeconds()), remaining,
        Bridge.companionSpeechMode(), #Bridge.subtitleLines, #Bridge.speechLines)
end


-- bridge-speech-gap begin
Bridge.speechGapAt = Bridge.speechGapAt or {}

CFG.SPEECH.GAP_FOOT = 8 * 60
CFG.SPEECH.GAP_CAR = 12 * 60

CFG.SPEECH.HEALTH_EVENTS = {
    EvHealthHalf = true, EvDying = true, EvDyingLast = true,
    EvBite = true, EvBullet = true, EvBulletNoTools = true,
    EvGlass = true, EvGlassNoTweezers = true, EvDeep = true, EvDeepNoSuture = true,
    EvFracture = true, EvFractureNoSplint = true, EvBurn = true, EvCut = true,
    EvScratch = true, EvBleed = true, EvBleedNoBandage = true, EvHurtAsk = true,
    EvFightBite = true, EvFightHurt = true, EvPlayerHit = true,
}

function Bridge.speechContext()
    local owner = nil
    pcall(function() owner = BridgeData ~= nil and BridgeData.owner() or nil end)
    if owner == nil then return "foot" end
    local car = false
    pcall(function()
        if BridgeCar ~= nil and type(BridgeCar.withRed) == "function" then
            car = BridgeCar.withRed(owner) == true
        end
    end)
    if not car then
        pcall(function() car = owner:getVehicle() ~= nil end)
    end
    return car and "car" or "foot"
end

function Bridge.markSpeech(ctx)
    if Bridge.speechGapAt == nil then Bridge.speechGapAt = {} end
    ctx = ctx or Bridge.speechContext()
    Bridge.speechGapAt[ctx] = tonumber(Bridge.time) or 0
end

local function speechGapFor(ctx)
    return ctx == "car" and CFG.SPEECH.GAP_CAR or CFG.SPEECH.GAP_FOOT
end

function Bridge.speechGapActive(ctx)
    ctx = ctx or Bridge.speechContext()
    local at = Bridge.speechGapAt ~= nil and Bridge.speechGapAt[ctx] or nil
    if at == nil then return false end
    return (tonumber(Bridge.time) or 0) - at < speechGapFor(ctx)
end

function Bridge.speechGapRemaining(ctx)
    ctx = ctx or Bridge.speechContext()
    local at = Bridge.speechGapAt ~= nil and Bridge.speechGapAt[ctx] or nil
    if at == nil then return 0 end
    local left = speechGapFor(ctx) - ((tonumber(Bridge.time) or 0) - at)
    if left < 0 then left = 0 end
    return left / 60
end

function Bridge.isHealthSpeech(event)
    local name = tostring(event or "")
    if name == "" then return false end
    name = name:gsub("Quiet$", "")
    if name:sub(1, 5) == "Heal_" or name:sub(1, 5) == "Fire_" or name:sub(1, 3) == "We_" then
        return true
    end
    return CFG.SPEECH.HEALTH_EVENTS[name] == true
end

function Bridge.speechInCombat()
    if BridgeFight == nil then return false end
    if BridgeFight.state ~= nil and BridgeFight.state ~= "idle" then return true end
    return BridgeFight.target ~= nil
end

function Bridge.speechAllowed(event, kind, ctx)
    kind = kind or "ambient"
    if kind == "health" or Bridge.isHealthSpeech(event) then return true end
    ctx = ctx or Bridge.speechContext()
    if ctx == "car" then
        if kind ~= "drive" then return false end
    elseif kind == "drive" then
        return false
    end
    if Bridge.speechGapActive(ctx) then return false end
    if ctx == "foot" and Bridge.speechInCombat() then return kind == "combat" end
    return true
end
-- bridge-speech-gap end


function Bridge.speakText(text)
    Bridge.lastSpokeText = tostring(text)
    Bridge.lastSpokeWhere = "none"
    Bridge.lastSpokeShown = false

    local inCar = BridgeCar ~= nil and BridgeCar.withRed(BridgeData.owner())
        and (not Bridge.alive() or BridgeCar.holdHidden())

    if Bridge.speechGraced() and not inCar then
        Bridge.lastSpokeWhere = "grace"
        log("speech held during spawn grace (" .. tostring(math.ceil((Bridge.speakGraceUntil or 0) - Bridge.time)) .. "t): " .. tostring(text))
        return text
    end

    if type(Bridge.markSpeech) == "function" then Bridge.markSpeech() end

    Bridge.lastSpokeAt = Bridge.time

    if BridgeSocial ~= nil and type(BridgeSocial.noteSaid) == "function" then
        pcall(function() BridgeSocial.noteSaid(text) end)
    end


    pcall(function() log("line hex:" .. BridgeChat.toHex(tostring(text))) end)


    local shown, where = false, "blocked"
    if inCar then
        shown = Bridge.carLine(text) == true
        where = shown and "car" or "blocked"
        if shown then
            local untilMs = getTimestampMs() + Bridge.speechHoldMs()
            Bridge.noteSpoken(untilMs)
        end
    elseif Bridge.alive() then
        local okLine, lineErr = Bridge.speechLineFor(Bridge.body, text)
        if not okLine then warn("overhead line failed: " .. tostring(lineErr)) end
        shown = okLine == true
        where = shown and "overhead" or "blocked"
        if shown then
            local untilMs = getTimestampMs() + Bridge.speechHoldMs()
            Bridge.noteSpoken(untilMs)
            if BridgeName ~= nil then BridgeName.spoke(Bridge.body, untilMs) end
        end
    end
    if Bridge.mp then

        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "say", { text = text, chat = false, car = inCar or nil }) end)
        shown, where = true, "mp"
    elseif BridgeChat ~= nil and BridgeChat.sayCompanion ~= nil then
        pcall(function() BridgeChat.sayCompanion(text) end)
    end
    Bridge.lastSpokeShown = shown == true
    Bridge.lastSpokeWhere = where
    return text
end


function Bridge.setName(text)
    local name = BridgeData.cleanName(text)
    if Bridge.store ~= nil then
        if BridgeData.isMale(Bridge.store) then
            Bridge.store.maleName = name
        else
            Bridge.store.name = name
        end
    end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { name = name or "" }) end)
    end
    return "name=" .. tostring(BridgeData.nameOf(Bridge.store))
end


function Bridge.setOption(key, value)
    if BridgeData.OPTIONS[key] == nil then return "no such option: " .. tostring(key) end
    value = value == true
    if Bridge.store ~= nil then Bridge.store[key] = value end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { [key] = value }) end)
    end

    if key == "redKit" and BridgeHeal ~= nil then BridgeHeal.emptySig = nil end
    log("option " .. tostring(key) .. "=" .. tostring(value))
    return tostring(key) .. "=" .. tostring(value)
end




function Bridge.setTorchMode(mode)
    mode = BridgeData.cleanTorchMode(mode)
    if mode == nil then return "unknown torch mode " .. tostring(mode) end
    if Bridge.store ~= nil then Bridge.store.torch = mode end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { torch = mode }) end)
    end
    log("torch=" .. mode)
    return "torch=" .. mode
end


function Bridge.setGunUse(mode)
    mode = BridgeData.cleanGunUse(mode)
    if mode == nil then return "unknown gun use " .. tostring(mode) end
    if Bridge.store ~= nil then Bridge.store.gunUse = mode end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { gunUse = mode }) end)
    end
    log("gunUse=" .. mode)
    return "gunUse=" .. mode
end


function Bridge.setAmmoReserve(mode)
    mode = BridgeData.cleanAmmoReserve(mode)
    if mode == nil then return "unknown ammo reserve " .. tostring(mode) end
    if Bridge.store ~= nil then Bridge.store.ammoReserve = mode end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { ammoReserve = mode }) end)
    end
    log("ammoReserve=" .. mode)
    return "ammoReserve=" .. mode
end


function Bridge.setEquipScale(value)
    local scale = BridgeData.cleanEquipScale(value)
    if scale == nil then return "unknown equip scale " .. tostring(value) end
    if Bridge.store ~= nil then Bridge.store.equipScale = scale end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { equipScale = scale }) end)
    end
    if BridgeEquip ~= nil and type(BridgeEquip.applyScale) == "function" then pcall(BridgeEquip.applyScale) end
    log("equipScale=" .. tostring(scale))
    return "equipScale=" .. tostring(scale)
end


function Bridge.setAimSense(value)
    local v = BridgeData.cleanAimSense(value)
    if v == nil then return "unknown aim sense " .. tostring(value) end
    if Bridge.store ~= nil then Bridge.store.aimSense = v end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { aimSense = v }) end)
    end
    log("aimSense=" .. tostring(v))
    return "aimSense=" .. tostring(v)
end


function Bridge.setMenuOrder(list)
    local order = BridgeData.cleanMenuOrder(list)
    if order == nil then return "bad menu order" end
    if Bridge.store ~= nil then Bridge.store.menuOrder = order end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { menuOrder = order }) end)
    end
    log("menuOrder=" .. table.concat(order, ","))
    return "menuOrder=" .. table.concat(order, ",")
end


function Bridge.resetMenuOrder()
    return Bridge.setMenuOrder(BridgeData.MENU_ORDER_IDS)
end


function Bridge.setMenuShown(id, on)
    if type(id) ~= "string" or not BridgeData.MENU_ORDER_SET[id] then return "bad menu item" end
    local hidden = BridgeData.menuHidden(Bridge.store)
    local nextHidden = {}
    for i = 1, #hidden do
        if hidden[i] ~= id then nextHidden[#nextHidden + 1] = hidden[i] end
    end
    if on ~= true then nextHidden[#nextHidden + 1] = id end
    nextHidden = BridgeData.cleanMenuHidden(nextHidden)
    if Bridge.store ~= nil then Bridge.store.menuHidden = nextHidden end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { menuHidden = nextHidden }) end)
    end
    log("menuShown " .. id .. "=" .. tostring(on == true))
    return id .. "=" .. tostring(on == true)
end


function Bridge.setWorkOrder(list)
    local order = BridgeData.cleanWorkOrder(list)
    if order == nil then return "bad work order" end
    if Bridge.store ~= nil then Bridge.store.workOrder = order end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { workOrder = order }) end)
    end
    log("workOrder=" .. table.concat(order, ","))
    return "workOrder=" .. table.concat(order, ",")
end


function Bridge.resetWorkOrder()
    return Bridge.setWorkOrder(BridgeData.WORK_ORDER_IDS)
end


function Bridge.setWorkShown(id, on)
    if type(id) ~= "string" or not BridgeData.WORK_ORDER_SET[id] then return "bad work item" end
    local hidden = BridgeData.workHidden(Bridge.store)
    local nextHidden = {}
    for i = 1, #hidden do
        if hidden[i] ~= id then nextHidden[#nextHidden + 1] = hidden[i] end
    end
    if on ~= true then nextHidden[#nextHidden + 1] = id end
    nextHidden = BridgeData.cleanWorkHidden(nextHidden)
    if Bridge.store ~= nil then Bridge.store.workHidden = nextHidden end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { workHidden = nextHidden }) end)
    end
    log("workShown " .. id .. "=" .. tostring(on == true))
    return id .. "=" .. tostring(on == true)
end


function Bridge.setChore(id, on)
    if type(id) ~= "string" or not BridgeData.CHORE_SET[id] then return "bad chore: " .. tostring(id) end
    local map = BridgeData.choresOf(Bridge.store)
    map[id] = on == true
    local clean = BridgeData.cleanChores(map) or {}
    if Bridge.store ~= nil then Bridge.store.chores = clean end
    if BridgeChores ~= nil and type(BridgeChores.clearStatus) == "function" then
        pcall(BridgeChores.clearStatus)
    end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { chores = clean }) end)
    end
    log("chore " .. id .. "=" .. tostring(on == true))
    return tostring(id) .. "=" .. tostring(on == true)
end


function Bridge.setLightHours(id, which, hour)
    if id ~= "lightsOn" and id ~= "lightsOff" then return "bad light row: " .. tostring(id) end
    if which ~= "from" and which ~= "to" then return "bad light field: " .. tostring(which) end
    local h = tonumber(hour)
    if h == nil or h ~= h then return "bad hour: " .. tostring(hour) end
    local hours = BridgeData.lightHoursOf(Bridge.store)
    local sub = hours[id]
    if sub == nil then sub = { from = 0, to = 0 } end
    sub[which] = math.floor(h)
    local clean = BridgeData.cleanLightHours(hours)
    if clean == nil then return "bad light hours" end
    if Bridge.store ~= nil then Bridge.store.lightHours = clean end
    if BridgeChores ~= nil and type(BridgeChores.clearStatus) == "function" then
        pcall(BridgeChores.clearStatus)
    end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { lightHours = clean }) end)
    end
    log("lightHours " .. id .. "." .. which .. "=" .. tostring(clean[id][which]))
    return id .. "." .. which .. "=" .. tostring(clean[id][which])
end


function Bridge.setLootCat(cat, on)
    if type(cat) ~= "string" or not BridgeData.LOOT_CAT_SET[cat] then
        return "no such loot category: " .. tostring(cat)
    end
    local cats = BridgeData.lootCatsOf(Bridge.store)
    if on == true then cats[cat] = nil else cats[cat] = false end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { lootCats = cats }) end)
    end
    log("lootCat " .. cat .. "=" .. tostring(on == true))
    return tostring(cat) .. "=" .. tostring(on == true)
end

function Bridge.setStoreCat(cat, on)
    if type(cat) ~= "string" or not BridgeData.LOOT_CAT_SET[cat] then
        return "no such storage category: " .. tostring(cat)
    end
    local cats = BridgeData.storeCatsOf(Bridge.store)
    if on == true then cats[cat] = nil else cats[cat] = false end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { storeCats = cats }) end)
    end
    log("storeCat " .. cat .. "=" .. tostring(on == true))
    return tostring(cat) .. "=" .. tostring(on == true)
end

function Bridge.setDoorIgnore(x, y, z, north, ignore, key)
    if Bridge.store == nil then return nil end
    if type(key) ~= "string" or key == "" then
        key = tostring(x) .. "," .. tostring(y) .. "," .. tostring(z) .. (north and "N" or "W")
    end
    local set = Bridge.store.doorIgnore
    if type(set) ~= "table" then set = {} end
    if ignore == true then set[key] = true else set[key] = nil end
    local clean = BridgeData.cleanDoorIgnore(set) or {}
    Bridge.store.doorIgnore = clean
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { doorIgnore = clean }) end)
    end
    log("doorIgnore " .. key .. "=" .. tostring(ignore == true))
    return key
end

function Bridge.setLootOption(key, value)
    if key ~= "lootCorpses" and key ~= "lootVehicles" then
        return "no such loot option: " .. tostring(key)
    end
    value = value == true
    if Bridge.store ~= nil then Bridge.store[key] = value end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { [key] = value }) end)
    end
    log("lootOption " .. tostring(key) .. "=" .. tostring(value))
    return tostring(key) .. "=" .. tostring(value)
end

function Bridge.setLootMaxWeight(value)
    local v = BridgeData.cleanLootMaxWeight(value)
    if Bridge.store ~= nil then Bridge.store.lootMaxWeight = v end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { lootMaxWeight = v }) end)
    end
    log("lootMaxWeight=" .. tostring(v))
    return "lootMaxWeight=" .. tostring(v)
end


function Bridge.setHutchFertCap(value)
    local v = BridgeData.cleanHutchFertCap(value)
    if v == nil then return "bad hutch egg cap" end
    if Bridge.store ~= nil then Bridge.store.hutchFertCap = v end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { hutchFertCap = v }) end)
    end
    log("hutchFertCap=" .. tostring(v))
    return "hutchFertCap=" .. tostring(v)
end



function Bridge.setHair(style)
    local hair = BridgeData.cleanHair(style)
    if hair == nil then return "bad hair: " .. tostring(style) end
    if Bridge.store ~= nil then BridgeData.appearanceOf(Bridge.store).hair = hair end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { hair = hair }) end)
    end
    if Bridge.alive() and Bridge.kind == "zombie" then
        pcall(function()
            BridgeInventory.skin(Bridge.body, Bridge.store)
            Bridge.body:resetModelNextFrame()
            Bridge.body:resetModel()
        end)
    end
    log("hair=" .. hair)
    return "hair=" .. hair
end

function Bridge.setBeard(name)
    local beard = BridgeData.cleanBeard(name)
    if beard == nil then return "bad beard: " .. tostring(name) end
    if Bridge.store ~= nil then BridgeData.appearanceOf(Bridge.store).beard = beard end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { beard = beard }) end)
    end
    if Bridge.alive() and Bridge.kind == "zombie" then
        pcall(function()
            BridgeInventory.skin(Bridge.body, Bridge.store)
            Bridge.body:resetModelNextFrame()
            Bridge.body:resetModel()
        end)
    end
    log("beard=" .. tostring(beard))
    return "beard=" .. tostring(beard)
end

function Bridge.setBeardColor(r, g, b)
    local color = BridgeData.cleanHairColor({ r = r, g = g, b = b })
    if color == nil then return "bad beard color" end
    if Bridge.store ~= nil then BridgeData.appearanceOf(Bridge.store).beardColor = color end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state",
            { beardColor = { r = color.r, g = color.g, b = color.b } }) end)
    end
    if Bridge.alive() and Bridge.kind == "zombie" then
        pcall(function()
            BridgeInventory.skin(Bridge.body, Bridge.store)
            Bridge.body:resetModelNextFrame()
            Bridge.body:resetModel()
        end)
    end
    log(string.format("beardColor=%.2f,%.2f,%.2f", color.r, color.g, color.b))
    return "beardColor"
end

function Bridge.setSkin(name)
    local gender = BridgeData.genderOf(Bridge.store)
    local skin = BridgeData.cleanSkinFor(name, gender)
    if skin == nil then return "bad skin: " .. tostring(name) end
    if Bridge.store ~= nil then BridgeData.appearanceOf(Bridge.store).skin = skin end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { skin = skin }) end)
    end
    if Bridge.alive() and Bridge.kind == "zombie" then
        pcall(function()
            BridgeInventory.skin(Bridge.body, Bridge.store)
            Bridge.body:resetModelNextFrame()
            Bridge.body:resetModel()
        end)
    end
    log("skin=" .. skin)
    return "skin=" .. skin
end


function Bridge.setAnimSet(id)
    local clean = BridgeData.cleanAnimSet(id) or "default"
    if Bridge.store ~= nil then BridgeData.appearanceOf(Bridge.store).animSet = clean end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { animSet = clean }) end)
    end
    if Bridge.alive() and Bridge.kind == "zombie" then
        pcall(function()
            BridgeInventory.skin(Bridge.body, Bridge.store)
            Bridge.body:resetModelNextFrame()
            Bridge.body:resetModel()
        end)
    end
    log("animSet=" .. clean)
    return "animSet=" .. clean
end


function Bridge.setHairColor(r, g, b)
    local color = BridgeData.cleanHairColor({ r = r, g = g, b = b })
    if color == nil then return "bad hair color" end
    if Bridge.store ~= nil then BridgeData.appearanceOf(Bridge.store).hairColor = color end
    if Bridge.mp then
        pcall(function()
            sendClientCommand(BridgeData.owner(), "Bridge", "state",
                { hairColor = { r = color.r, g = color.g, b = color.b } })
        end)
    end
    if Bridge.alive() and Bridge.kind == "zombie" then
        pcall(function()
            BridgeInventory.skin(Bridge.body, Bridge.store)
            Bridge.body:resetModelNextFrame()
            Bridge.body:resetModel()
        end)
    end
    log(string.format("hairColor=%.2f,%.2f,%.2f", color.r, color.g, color.b))
    return "hairColor"
end


function Bridge.setFace(name)
    local face = BridgeData.cleanFace(name, BridgeData.genderOf(Bridge.store))
    if BridgeInventory ~= nil and BridgeInventory.dbg ~= nil then
        BridgeInventory.dbg("setFace " .. tostring(name) .. " -> " .. tostring(face) ..
            " alive=" .. tostring(Bridge.alive()) .. " kind=" .. tostring(Bridge.kind))
    end
    if Bridge.store ~= nil then BridgeData.appearanceOf(Bridge.store).face = face end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { face = face or "" }) end)
    end
    if Bridge.alive() and Bridge.kind == "zombie" then
        pcall(function()
            BridgeInventory.skin(Bridge.body, Bridge.store)
            Bridge.body:resetModelNextFrame()
            Bridge.body:resetModel()
        end)
    end
    log("face=" .. tostring(face))
    return "face=" .. tostring(face)
end


function Bridge.setDetails(list)
    local details = BridgeData.cleanDetails(list, BridgeData.genderOf(Bridge.store))
    if details == nil then return "bad details" end
    if Bridge.store ~= nil then BridgeData.appearanceOf(Bridge.store).details = details end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { details = details }) end)
    end
    if Bridge.alive() and Bridge.kind == "zombie" then
        pcall(function()
            BridgeInventory.skin(Bridge.body, Bridge.store)
            Bridge.body:resetModelNextFrame()
            Bridge.body:resetModel()
        end)
    end
    log("details=" .. tostring(#details))
    return "details=" .. tostring(#details)
end


function Bridge.setMuscle(level)
    local m = tonumber(level)
    if m == nil or m ~= m then return "bad muscle" end
    m = math.floor(m)
    if m < 0 then m = 0 end
    if m > BridgeData.MUSCLE_MAX then m = BridgeData.MUSCLE_MAX end
    if BridgeInventory ~= nil and BridgeInventory.dbg ~= nil then
        BridgeInventory.dbg("setMuscle " .. tostring(m) .. " alive=" .. tostring(Bridge.alive()) .. " kind=" .. tostring(Bridge.kind))
    end
    if Bridge.store ~= nil then BridgeData.appearanceOf(Bridge.store).muscle = m end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { muscle = m }) end)
    end
    if Bridge.alive() and Bridge.kind == "zombie" then
        pcall(function()
            BridgeInventory.skin(Bridge.body, Bridge.store)
            Bridge.body:resetModelNextFrame()
            Bridge.body:resetModel()
        end)
    end
    log("muscle=" .. tostring(m))
    return "muscle=" .. tostring(m)
end


function Bridge.setVsmBody(profile)
    local clean = nil
    if BridgeSizeMatterCompat ~= nil and type(BridgeSizeMatterCompat.cleanProfile) == "function" then
        clean = BridgeSizeMatterCompat.cleanProfile(profile)
    end
    if clean == nil then return "bad size" end
    if Bridge.store ~= nil then BridgeData.appearanceOf(Bridge.store).vsmBody = clean end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { vsmBody = clean }) end)
    end
    if Bridge.alive() and Bridge.kind == "zombie" then
        pcall(function()
            BridgeInventory.skin(Bridge.body, Bridge.store)
            Bridge.body:resetModelNextFrame()
            Bridge.body:resetModel()
        end)
    end
    log(string.format("vsmBody height=%d shape=%d muscle=%d", clean.height, clean.shape, clean.muscle))
    return string.format("size height=%d shape=%d muscle=%d", clean.height, clean.shape, clean.muscle)
end

function Bridge.setRbsShape(weight, height)
    if Bridge.store == nil then return "no store" end
    local compat = BridgeRealBodyShapeCompat
    local w = nil
    local h = nil
    if compat ~= nil then
        if type(compat.cleanWeight) == "function" then w = compat.cleanWeight(weight) end
        if type(compat.cleanHeight) == "function" then h = compat.cleanHeight(height) end
    end
    local app = BridgeData.appearanceOf(Bridge.store)
    app.rbsWeight = w
    app.rbsHeight = h
    if Bridge.mp then
        pcall(function()
            sendClientCommand(BridgeData.owner(), "Bridge", "state", {
                rbsWeight = w or 0,
                rbsHeight = h or 0,
            })
        end)
    end
    if Bridge.alive() and Bridge.kind == "zombie" then
        pcall(function()
            BridgeInventory.skin(Bridge.body, Bridge.store)
            Bridge.body:resetModelNextFrame()
            Bridge.body:resetModel()
        end)
    end
    if type(BridgeAppearance) == "table" and type(BridgeAppearance.refreshPreview) == "function" then
        pcall(BridgeAppearance.refreshPreview)
        if type(BridgeAppearance.schedulePreviewRefresh) == "function" then
            pcall(BridgeAppearance.schedulePreviewRefresh)
        end
    end
    log(string.format("rbs weight=%s height=%s", tostring(w), tostring(h)))
    return string.format("rbs weight=%s height=%s", tostring(w), tostring(h))
end


function Bridge.setMakeup(list)
    local makeup = BridgeData.cleanMakeup(list)
    if makeup == nil then return "bad makeup" end
    if BridgeInventory ~= nil and BridgeInventory.dbg ~= nil then
        BridgeInventory.dbg("setMakeup n=" .. tostring(#makeup) .. " alive=" .. tostring(Bridge.alive()) .. " kind=" .. tostring(Bridge.kind))
    end
    if Bridge.store ~= nil then BridgeData.appearanceOf(Bridge.store).makeup = makeup end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { makeup = makeup }) end)
    end
    if Bridge.alive() and Bridge.kind == "zombie" then
        pcall(function()
            BridgeInventory.skin(Bridge.body, Bridge.store)
            Bridge.body:resetModelNextFrame()
            Bridge.body:resetModel()
        end)
    end
    log("makeup=" .. tostring(#makeup))
    return "makeup=" .. tostring(#makeup)
end


function Bridge.setVoice(voice)
    local gender = BridgeData.genderOf(Bridge.store)
    local clean = BridgeData.cleanVoice(voice, gender)
    if clean == nil then return "bad voice" end
    if Bridge.store ~= nil then BridgeData.appearanceOf(Bridge.store).voice = clean end
    if Bridge.mp then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { voice = clean }) end)
    end
    if Bridge.alive() and Bridge.kind == "zombie" and BridgeVoice ~= nil and type(BridgeVoice.applyStyle) == "function" then
        pcall(BridgeVoice.applyStyle, Bridge.body, clean)
    end
    log(string.format("voice name=%s prefix=%s type=%d pitch=%d", clean.name, clean.prefix, clean.type, clean.pitch))
    return string.format("voice %s type=%d pitch=%d", tostring(clean.prefix), clean.type, clean.pitch)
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

function Bridge.setGender(gender)
    gender = BridgeData.cleanGender(gender)
    local st = Bridge.store
    if st == nil then return "no store" end
    if BridgeData.genderOf(st) == gender then
        Bridge.genderPending = nil
        return "gender=" .. gender
    end

    Bridge.genderPending = nil
    Bridge.rebuildSnap = nil
    local wasAlive = Bridge.alive()
    local canSnap = wasAlive and Bridge.kind == "zombie"

    local mode, reason, wait = Bridge.genderGate()
    if mode == "defer" then
        Bridge.genderPending = { gender = gender, at = Bridge.time or 0 }
        Bridge.genderNotice(Bridge.genderGateMessage(mode, reason, wait), 300)
        log("gender deferred: " .. tostring(reason))
        return "gender deferred: " .. tostring(reason)
    elseif mode == "block" then
        Bridge.genderNotice(Bridge.genderGateMessage(mode, reason, wait), 300)
        log("gender blocked: " .. tostring(reason))
        return "gender blocked: " .. tostring(reason)
    end

    local fresh = false
    local snap = nil

    if canSnap then
        local saved, why = Bridge.saveOutfitForRebuild()
        if not saved then
            Bridge.genderNotice(Bridge.genderSnapshotMessage(why), 300)
            log("gender blocked: " .. tostring(why))
            return "gender blocked: " .. tostring(why)
        end
        snap = Bridge.rebuildSnap
    else
        local canReset = false
        pcall(function()
            canReset = st.outfitGiven ~= true and st.items == nil
        end)
        if canReset then pcall(function() fresh = BridgeData.untouched(st) end) end
    end

    st.gender = gender
    if not Bridge.mp then
        st.genderAt = os.time()
    end
    Bridge.genderCooldownUntil = os.time() + Bridge.GENDER_SWAP_COOLDOWN
    Bridge.genderNotice(nil, 0)


    if BridgeAppearance ~= nil and type(BridgeAppearance.close) == "function" then
        pcall(BridgeAppearance.close)
    end


    BridgeData.appearanceOf(st)


    if Bridge.mp then
        pcall(function()
            sendClientCommand(BridgeData.owner(), "Bridge", "state",
                { gender = gender, resetOutfit = fresh or nil, items = snap })
        end)
    end
    Bridge.dressFresh = fresh or nil

    if wasAlive then
        setWant(true)
        Bridge.setMode("follow")

        Bridge.parked = false
        pcall(function() Bridge.despawn(true) end)
        Bridge.genderRespawnAt = Bridge.time + 30
    end
    if fresh then

        st.items, st.saved, st.outfitGiven = nil, nil, nil
    end
    log("gender=" .. gender .. " alive=" .. tostring(wasAlive) .. " fresh=" .. tostring(fresh))
    return "gender=" .. gender
end



function Bridge.pickStartGender()
    local st = Bridge.store
    local status = nil
    if not Bridge.mp and st ~= nil and BridgePregame ~= nil
        and type(BridgePregame.consumeInto) == "function" then
        local okPre, res = pcall(BridgePregame.consumeInto, st)
        if okPre then status = res end
    end
    if st == nil or not Bridge.gotData then return false end
    if (status == "wait" or status == "retry" or status == "invalid")
        and BridgePregame ~= nil and type(BridgePregame.shouldWait) == "function"
        and BridgePregame.shouldWait(st) then
        return false
    end
    if not BridgeData.neverSpawned(st) then return false end
    local owner = BridgeData.owner()
    if owner == nil then return false end
    local fem = nil
    pcall(function() fem = owner:isFemale() end)
    if fem == nil then return false end
    local g = fem and "male" or "female"
    st.gender = g
    if Bridge.mp then
        pcall(function() sendClientCommand(owner, "Bridge", "state", { gender = g }) end)
    end
    log("start gender: " .. g)
    return true
end


function Bridge.setPose(anim, seconds)
    if anim == nil then
        Bridge.pose = nil
        return "pose=none"
    end
    Bridge.pose = { anim = anim, untilTick = seconds and (Bridge.time + seconds * 60) or nil }
    if Bridge.alive() then
        BridgeMove.stopPath(Bridge.body)
        pcall(function() Bridge.body:setBumpType(anim) end)
    end
    return "pose=" .. anim .. (seconds and (" for " .. tostring(seconds) .. "s") or "")
end

function Bridge.say(text)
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
                            and herOutfit(c)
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
    pcall(function() BridgeSound.voice(zombie, "DeathAlone", 0) end)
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


local function lookShare(body)
    if not Bridge.mp then return end
    local b = ""
    pcall(function() b = tostring(body:getBumpType()) end)
    if b == Bridge.lookSent then return end
    Bridge.lookSent = b
    if CFG.LOOK.ONCE[b] then pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "look", { a = b }) end) end
end
Bridge.lookShare = lookShare

local function readAlifeMarks(body)
    local keys = {}
    local data = body:getModData()
    if type(data) == "table" then
        for k in pairs(data) do
            if string.find(tostring(k), "ALife", 1, true) ~= nil then keys[#keys + 1] = tostring(k) end
        end
    end
    table.sort(keys)
    local text = table.concat(keys, ",")
    if text ~= (Bridge.alifeMarks or "") then
        vlog("alife marks on body: [" .. text .. "] state=" .. tostring(body:getActionStateName()))
        Bridge.alifeMarks = text
    end
end

local function clearBodyFlags(body)
    if body:isBecomeCrawler() then body:setBecomeCrawler(false) end
    if body:isCrawling() then
        body:setCrawler(false)
        body:setCanWalk(true)
    end
    if body:isFakeDead() then body:setFakeDead(false) end
end

local function fixBodyOutfit(body)
    local fixed = nil
    if not body:isPersistentOutfitInit() then
        body:setPersistentOutfitID(body:getPersistentOutfitID(), true)
        fixed = "outfit init"
    end
    if body:shouldDressInRandomOutfit() then
        body:setDressInRandomOutfit(false)
        fixed = (fixed and (fixed .. ", ") or "") .. "random outfit"
    end
    if fixed ~= nil and Bridge.time - (Bridge.outfitFixLogAt or -99999) >= 600 then
        Bridge.outfitFixLogAt = Bridge.time
        log("her body was set to be re-dressed (" .. fixed .. "), kept hers: another mod?")
    end
end

local function clearBodyEat(body)
    body:setBodyToEat(nil)
    if body:getEatBodyTarget() ~= nil then body:setEatBodyTarget(nil, false) end
end

local function clearForceFakeDead(body)
    if body:isForceFakeDead() then body:setForceFakeDead(false) end
end

local function readBodySkin(body)
    return body:getHumanVisual():getSkinTexture()
end

local function refreshWornModel(body)
    BridgeInventory.applyWorn(body)
    body:resetModelNextFrame()
    body:resetModel()
    Bridge.reassertHair(body)
end

local snapshotMemoTick, snapshotMemoBody, snapshotMemoList = nil, nil, nil

local function snapshotBody(body)
    local tick = Bridge.tick or 0
    if snapshotMemoTick == tick and snapshotMemoBody == body and snapshotMemoList ~= nil then
        return snapshotMemoList
    end
    local list = BridgeInventory.snapshot(body)
    snapshotMemoTick, snapshotMemoBody, snapshotMemoList = tick, body, list
    return list
end
Bridge.snapshotBodyFor = snapshotBody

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

local function armedIdleBlocked(body, red)
    if Bridge.pose ~= nil then return true end
    if BridgeMove.pathing or BridgeMove.moving or BridgeMove.steering or BridgeMove.redMoving then return true end
    if BridgeTask ~= nil and BridgeTask.active == true then return true end
    if BridgeHeal ~= nil and (BridgeHeal.active == true or BridgeHeal.current ~= nil) then return true end
    if BridgeWash ~= nil and BridgeWash.busy ~= nil and BridgeWash.busy() then return true end
    if BridgeInventory ~= nil and BridgeInventory.gestures ~= nil and BridgeInventory.gestures[1] ~= nil then return true end
    if BridgeCar ~= nil and BridgeCar.state ~= "idle" then return true end
    if BridgeFastForward ~= nil and BridgeFastForward.active() then return true end
    if BridgeWeapon.move ~= nil or BridgeWeapon.busy() then return true end
    if BridgeFight ~= nil and (BridgeFight.state ~= "idle" or BridgeFight.target ~= nil) then return true end
    if BridgeGunfight ~= nil then
        if BridgeGunfight.state ~= "idle" or BridgeGunfight.reloadStage ~= nil
            or BridgeGunfight.magCareStage ~= nil or BridgeGunfight.ammoItem ~= nil
            or BridgeGunfight.pendingShot ~= nil or Bridge.time < (BridgeGunfight.fireUntil or 0) then
            return true
        end
    end
    if red ~= nil then
        local aiming, attacking, car = false, false, nil
        pcall(function() aiming = red:isAiming() == true end)
        pcall(function() attacking = red:isAttacking() == true end)
        pcall(function() car = red:getVehicle() end)
        if aiming or attacking or car ~= nil then return true end
    end
    local car = nil
    pcall(function() car = body:getVehicle() end)
    if car ~= nil then return true end
    return false
end

local function armedIdleReady(body, kind)
    local red = BridgeData.owner()
    local now = Bridge.time
    local lastCombat = math.max(BridgeWeapon.lastFight or -1e9,
        BridgeFight ~= nil and BridgeFight.playerFightUntil or 0)
    if now - lastCombat < CFG.ARMED.CALM then
        Bridge.armedIdleSince = now
        return false
    end
    if armedIdleBlocked(body, red) then
        Bridge.armedIdleSince = now
        return false
    end
    if now - (Bridge.armedIdleSince or now) < CFG.ARMED.STILL then return false end
    if now < (Bridge.nextArmedIdleAnim or 0) then return false end
    return true
end
Bridge.armedIdleReady = armedIdleReady

Bridge.probe = Bridge.probe ~= false
Bridge.probeAcc = Bridge.probeAcc or {}
Bridge.probeCnt = Bridge.probeCnt or {}

local function probeT()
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

function Bridge.probeFlush()
    if not Bridge.probe then return end
    local acc, cnt = Bridge.probeAcc, Bridge.probeCnt
    local keys = {}
    for k in pairs(acc) do keys[#keys + 1] = k end
    if #keys == 0 then return end
    table.sort(keys)
    local parts = {}
    for i = 1, #keys do
        local k = keys[i]
        parts[#parts + 1] = string.format("%s=%.1f/%d", k, acc[k], cnt[k] or 0)
    end
    Bridge.probeAcc, Bridge.probeCnt = {}, {}
    log("probe " .. table.concat(parts, " "))
end

local function bodyGestureGuard(b)
    BridgeInventory.gestureGuard(b)
end

local function readPlayerMoving(r)
    return r:isPlayerMoving()
end

local SHOVE_CONTACT = 0.5
local SHOVE_CONTACT_FAST = 0.8
local SHOVE_APPROACH = 0.3

local function bodyShoved(r, b)
    local rx, ry = r:getX() - b:getX(), r:getY() - b:getY()
    local d2 = rx * rx + ry * ry
    local fast = false
    pcall(function() fast = r:isRunning() == true or r:isSprinting() == true end)
    local sh = d2 < 1.3 * 1.3 and fast
    local moving = false
    pcall(function() moving = r:isPlayerMoving() == true end)
    if not sh and d2 < 0.9 * 0.9 and moving then sh = true end

    local contact = false
    local d = math.sqrt(d2)
    if (moving or fast) and d <= (fast and SHOVE_CONTACT_FAST or SHOVE_CONTACT) then
        contact = true
        local fx, fy = BridgeMove ~= nil and (BridgeMove.redVx or 0) or 0,
                       BridgeMove ~= nil and (BridgeMove.redVy or 0) or 0
        local vl = math.sqrt(fx * fx + fy * fy)
        if d > 0.01 and vl > 0.01 then
            local dot = (fx * (b:getX() - r:getX()) + fy * (b:getY() - r:getY())) / (vl * d)
            contact = dot > SHOVE_APPROACH
        end
    end
    return sh, contact
end

local function bodyHoldPos(b, hx, hy)
    b:setX(hx)
    b:setY(hy)
    b:setLastX(hx)
    b:setLastY(hy)
end

local function bodyCarUpdate(b)
    return BridgeCar.update(b)
end

local function readAsleep(r)
    return r ~= nil and r:isAsleep()
end

local function bodyFightUpdate(b)
    return BridgeFight.update(b)
end

local function bodyGestureTick(b)
    return BridgeInventory.gestureTick(b)
end

local function bodyWeaponBusy()
    return BridgeWeapon.busy()
end

local function bodyClearPath(b)
    local pf = b:getPathFindBehavior2()
    pf:cancel()
    pf:reset()
    b:setPath2(nil)
end

local function readIdleKind(b)
    return BridgeWeapon.idleKind(b)
end

local function updateZombieBody(body)
    if BridgeGore ~= nil then pcall(BridgeGore.guard, body) end
    Bridge.zombieTicks = Bridge.zombieTicks + 1
    local red = BridgeData.owner()
    local g0 = probeT()
    Bridge.keepHidden(body)

    local okGuard, errGuard = true, nil
    if Bridge.wornKeepBody ~= body or Bridge.zombieTicks % CFG.OUTFIT_EVERY == 0 then
        okGuard, errGuard = pcall(Bridge.guardOutfit, body)
    end
    if not okGuard then warn("guardOutfit failed: " .. tostring(errGuard)) end


    if not Bridge.mp and not Bridge.mortal and Bridge.zombieTicks % CFG.HEALTH.EVERY == 5 then
        pcall(Bridge.keepHealth, body)
    end
    lookShare(body)
    probeAdd("guard", g0, probeT())

    if BridgeHorse ~= nil and not BridgeHorse.softDisabled and type(BridgeHorse.frame) == "function" and BridgeHorse.frame(body) then
        if BridgeVoice ~= nil and type(BridgeVoice.ensure) == "function" then pcall(BridgeVoice.ensure, body) end
        return
    end

    pcall(bodyGestureGuard, body)
    handProbe(body, "frame start")

    if Bridge.verbose and Bridge.every(60, 40) then
        pcall(readAlifeMarks, body)
    end
    traceState(body)

    applyOnce("shootable", function() body:setShootable(false) end)

    pcall(clearBodyFlags, body)
    local hr = Bridge.hitRestore
    if hr ~= nil then
        Bridge.hitRestore = nil
        if hr.z == body and (Bridge.tick - hr.tick) <= 3 then
            pcall(function()
                if not body:isOnKillDone() and not body:isDead() and body:getHealth() < hr.hp then
                    body:setHealth(hr.hp)
                    log("body health restored after player hit")
                end
            end)
        end
    end
    pcall(body.setUseless, body, true)



    local okTeeth, hasTeeth = pcall(body.isNoTeeth, body)
    if okTeeth and not hasTeeth then pcall(body.setNoTeeth, body, true) end




    pcall(fixBodyOutfit, body)
    body:setTarget(nil)
    pcall(body.setVariable, body, "NoLungeTarget", true)




    applyOnce("eat", function() clearBodyEat(body) end)

    if not Bridge.mortal then applyOnce("avoidDamage", function() body:setAvoidDamage(true) end) end
    Bridge.noFire(body)


    if Bridge.hitClean ~= nil and not Bridge.mortal then
        local age = Bridge.tick - Bridge.hitClean.tick


        if age <= 60 then
            Bridge.clearHitMarks(body)
            if age == 3 or age == 20 or age == 60 then
                pcall(body.resetModelNextFrame, body)
                pcall(BridgeInventory.redress, body)
            end
        else
            Bridge.hitClean = nil
        end
    end



    pcall(clearForceFakeDead, body)
    if Bridge.zombieTicks % 15 == 0 then Bridge.weaponVar(body) end
    do
        local sneak = false
        if Bridge.follow == true and red ~= nil then
            local okSneak, sn = pcall(red.isSneaking, red)
            if okSneak then sneak = sn end
        end
        Bridge.sneakVar(body, sneak == true)
        pcall(Bridge.sneakTrace, body, red, sneak == true)
    end
    local walk = BridgeMove.walkType
    local walkDist = nil
    if red ~= nil then walkDist = dist2d(body, red) end
    if walk == "Run" and type(BridgeMove.exhaustionRunBlocked) == "function"
            and BridgeMove.exhaustionRunBlocked(walkDist, Bridge.follow == true) then
        walk = "Walk"
    end
    body:setWalkType(walk)
    if walk ~= Bridge.walkTypeSet then


        Bridge.walkTypeSet = walk
        pcall(body.setSpeedTypeFromWalkType, body)
        pcall(body.setVariable, body, "WalkSpeed", (walk == "SlowWalk") and 0.75 or 1.0)
    end
    body:setSpeedMod((BridgeMove.moving and Bridge.follow) and BridgeMove.speed or 1)


    if BridgeMove.tallFence then
        local bump, asn0 = "", ""
        local okBump0, bumpRaw = pcall(body.getBumpType, body)
        if okBump0 then bump = tostring(bumpRaw) end
        local okAsn0, asnRaw = pcall(body.getActionStateName, body)
        if okAsn0 then asn0 = tostring(asnRaw) end
        if bump ~= "ClimbFenceTall" and asn0 ~= "climbfence" then
            pcall(body.setCollidable, body, true)
            BridgeMove.tallFence = false
        end
    end




    if Bridge.hiddenSince ~= nil and not (BridgeCar ~= nil and BridgeCar.holdHidden()) then
        local age = Bridge.tick - Bridge.hiddenSince
        local okReady, ready, why = pcall(Bridge.showReady, body)
        if not okReady then ready, why = age >= 90, "showReady failed: " .. tostring(ready) end
        if ready then
            Bridge.hideBody(body, false)
            Bridge.hiddenSince = nil
            log("body revealed after " .. tostring(age) .. " ticks, " .. tostring(why))
            if Bridge.greetOnReveal then
                Bridge.greetOnReveal = nil
                if why == "dressed" then
                    Bridge.speakGraceUntil = 0
                    Bridge.speak("Hello")
                    Bridge.noteSpawned()
                else
                    log("greet skipped: " .. tostring(why))
                end
            end
        end
    end
    local footBump = nil
    local okFootBump, footBumpRaw = pcall(body.getBumpType, body)
    if okFootBump then footBump = tostring(footBumpRaw) end
    local followBack = BridgeMove ~= nil and BridgeMove.backActive == true
    if not followBack and not (BridgeFight ~= nil and BridgeFight.state == "step" and BridgeFight.stepBump ~= nil
            and footBump == BridgeFight.stepBump) then
        pcall(body.setAnimatingBackwards, body, false)
    end
    pcall(BridgeVoice.applyPrefix, body)
    if Bridge.zombieTicks % CFG.VOICE_EVERY == 3 then pcall(BridgeVoice.suppress, body) end



    if Bridge.zombieTicks % 5 == 2 then
        local fewer = false
        local okV, v = pcall(visualCount, body)
        local okW, w = pcall(wornCount, body)
        if okV and okW and v ~= nil and w ~= nil then fewer = v < w end
        if fewer then
            local okFell, fell = pcall(BridgeInventory.dropFallen, body)
            if okFell and fell ~= nil and #fell > 0 then
                Bridge.wornSeen = nil
            elseif not okFell then
                warn("dropFallen failed: " .. tostring(fell))
            end
        end
    end




    local okMB, mb = pcall(BridgeInventory.modelBusy, body)
    local modelBusy = okMB and mb == true
    if Bridge.time < BridgeInventory.redressUntil and Bridge.zombieTicks % 30 == 0 and not modelBusy then
        pcall(refreshWornModel, body)
    end




    local itemsDirtyDue = Bridge.itemsDirty == true
        and (Bridge.time - (Bridge.itemsDirtyAt or 0)) >= CFG.ITEMS_DIRTY_DEBOUNCE
    local i0 = probeT()
    if Bridge.zombieTicks % 30 == 15 or itemsDirtyDue then
        local ok, now = pcall(BridgeInventory.wornList, body)


        local lost = false
        local okVa, va = pcall(visualCount, body)
        local okWa, wa = pcall(wornCount, body)
        if okVa and okWa and va ~= nil and wa ~= nil then lost = va < wa end
        if lost and not modelBusy then Bridge.wornSeen = nil end
        if ok and now ~= Bridge.wornSeen and not modelBusy then
            Bridge.wornSeen = now
            pcall(refreshWornModel, body)
        end


        handProbe(body, "before dropGone")
        local okGone, gone = pcall(BridgeInventory.dropGone, body)
        handProbe(body, "dropGone")
        if okGone and gone and not modelBusy then
            pcall(refreshWornModel, body)
        end





        local zt = Bridge.zombieTicks or 0
        local fullDue = (zt - (Bridge.snapshotFullAt or 0)) >= 300
        if fullDue then Bridge.snapshotFullAt = zt end
        local seq = Bridge.itemsChangedSeq or 0
        local changed = seq ~= (Bridge.snapshotSeq or -1)
        local transferActive = BridgeTask ~= nil and BridgeTask.active == true
            and (BridgeTask.kind == "deposit" or BridgeTask.kind == "lootArea")
        local transferSnap = false
        if transferActive then
            Bridge.transferSnapPending = true
        elseif Bridge.transferSnapPending == true then
            Bridge.transferSnapPending = nil
            transferSnap = true
        end
        local showering = BridgeTask ~= nil and BridgeTask.active == true and (BridgeTask.kind == "shower" or BridgeTask.kind == "bath")
        local transferBusy = type(BridgeInventory.herTransferBusy) == "function" and BridgeInventory.herTransferBusy()
        local busy = showering or transferBusy
        local wantSnap = transferSnap or itemsDirtyDue or changed or fullDue
        if transferActive then wantSnap = false end
        local okSnap, list = nil, nil
        if wantSnap then
            Bridge.itemsDirty = nil
            Bridge.itemsDirtyAt = nil
            if busy then
                Bridge.transferSnapPending = true
            else
                okSnap, list = pcall(snapshotBody, body)
            end
        end
        if okSnap then
            Bridge.snapshotSeq = seq
            local sign = BridgeItems.signature(list)
            if sign ~= Bridge.itemsSign then
                Bridge.itemsSign = sign
                Bridge.saveOutfit(BridgeInventory.encode(list))






            elseif (Bridge.time - (Bridge.itemsSavedTick or 0)) > (Bridge.mp and 3600 or 300)
                    or (Bridge.itemsSpentAt ~= nil and Bridge.time - Bridge.itemsSpentAt > 600) then
                local stale = (Bridge.time - (Bridge.itemsSavedTick or 0)) > (Bridge.mp and 3600 or 300)
                local spent = (Bridge.itemsSpentAt ~= nil and Bridge.time - Bridge.itemsSpentAt > 600)
                local checked = (Bridge.time - (Bridge.itemsCheckedTick or 0)) >= (Bridge.mp and 3600 or 300)
                if spent or (stale and checked) then
                    Bridge.itemsCheckedTick = Bridge.time
                    vlog("snapshot full check: stale=" .. tostring(stale) .. " spent=" .. tostring(spent))
                    local full = BridgeInventory.encode(list)

                    if full ~= Bridge.itemsSeen then Bridge.saveOutfit(full) else Bridge.itemsSpentAt = nil end
                end
            end
        end
    end
    probeAdd("inv", i0, probeT())



    do
        local px, py = body:getX(), body:getY()
        if Bridge.enginePosX ~= nil then
            local dx = px - Bridge.enginePosX
            local dy = py - Bridge.enginePosY
            local step = math.sqrt(dx * dx + dy * dy)
            if step < 1 and not BridgeMove.pathing and not BridgeMove.moving then
                Bridge.engineAcc = Bridge.engineAcc + step
            end
        end
        Bridge.enginePosX = px
        Bridge.enginePosY = py
    end




    if body:getVehicle() ~= nil then
        Bridge.holdPos = nil
        BridgeMove.pathing = false
        BridgeMove.moving = false
        pcall(function()
            local pf = body:getPathFindBehavior2()
            pf:cancel()
            pf:reset()
            body:setPath2(nil)
        end)
        pcall(function()
            local st = body:getActionStateName()
            if st == "walktoward" or st == "pathfind" then body:changeState(ZombieIdleState.instance()) end
        end)
        body:clearAggroList()



        BridgeMove.obstacle = "car: " .. tostring(BridgeMove.exitCar(body))
        return
    end

    local asn = body:getActionStateName()
    if asn == "turnalerted" or asn == "lunge" or asn == "lunge-network" or asn == "attack" or asn == "attack-network"
        or asn == "thump" or asn == "face-target" or asn == "eatbody" or asn == "getdown" or asn == "fakedead" then




        Bridge.quenched = (Bridge.quenched or 0) + 1
        if Bridge.verbose and Bridge.time - (Bridge.quenchLog or -9999) >= 120 then
            pcall(function()
                local r = red
                local dx, dy = body:getX() - r:getX(), body:getY() - r:getY()
                log(string.format("engine state quenched: %s x%d d=%.2f bump=%s", tostring(asn), Bridge.quenched,
                    math.sqrt(dx * dx + dy * dy), tostring(body:getBumpType())))
            end)
            Bridge.quenched = 0
            Bridge.quenchLog = Bridge.time
        end
        pcall(function() body:changeState(ZombieIdleState.instance()) end)
        body:clearAggroList()
        return
    end

    local fallen = asn ~= nil and (string.sub(asn, 1, 8) == "onground" or string.sub(asn, 1, 8) == "falldown"
        or string.sub(asn, 1, 11) == "staggerback" or string.sub(asn, 1, 11) == "hitreaction"
        or string.sub(asn, 1, 11) == "knockeddown" or string.sub(asn, 1, 5) == "getup")
    if asn ~= Bridge.lastAsn and fallen then
        local onFloor, grapple, bumpFall, knocked, bump, fin = "?", "?", "?", "?", "?", "?"
        local fallFront, crawler, fakeDead, sitting, z, fallVar = "?", "?", "?", "?", "?", "?"
        pcall(function() onFloor = tostring(body:isOnFloor()) end)
        pcall(function() grapple = tostring(body:isReanimatedForGrappleOnly()) end)
        pcall(function() bumpFall = tostring(body:isBumpFall()) end)
        pcall(function() knocked = tostring(body:isKnockedDown()) end)
        pcall(function() bump = tostring(body:getBumpType()) end)
        pcall(function() fin = tostring(body:getVariableBoolean("BumpAnimFinished")) end)
        pcall(function() fallFront = tostring(body:isFallOnFront()) end)
        if type(body.isCrawler) == "function" then pcall(function() crawler = tostring(body:isCrawler()) end) end
        pcall(function() fakeDead = tostring(body:isFakeDead()) end)
        pcall(function() sitting = tostring(body:isSitting()) end)
        pcall(function() z = tostring(body:getZ()) end)
        pcall(function() fallVar = tostring(body:getVariableBoolean("fallonfront")) end)
        local sinceSpawn = Bridge.zombieTicks - (Bridge.hiddenTicks or Bridge.zombieTicks)
        log(string.format("body state %s after %s (onFloor=%s grapple=%s bumpFall=%s knocked=%s bump=%s fin=%s fallFront=%s crawler=%s fakeDead=%s sitting=%s z=%s fallVar=%s sinceSpawn=%s)",
            tostring(asn), tostring(Bridge.lastAsn), onFloor, grapple, bumpFall, knocked, bump, fin,
            fallFront, crawler, fakeDead, sitting, z, fallVar, tostring(sinceSpawn)))
        if string.sub(asn, 1, 8) == "falldown" or string.sub(asn, 1, 8) == "onground" then
            local posed = false
            if BridgeTask ~= nil then
                if BridgeTask.isSeated ~= nil and BridgeTask.isSeated(body) then posed = true end
                if BridgeTask.isLying ~= nil and BridgeTask.isLying(body) then posed = true end
                if BridgeTask.active == true and (BridgeTask.kind == "sit" or BridgeTask.kind == "lay") then
                    local ph = BridgeTask.phase
                    if ph == "down" or ph == "up" or ph == "sit" or ph == "lie" then posed = true end
                end
                if BridgeTask.active == true and BridgeTask.kind == "read"
                        and BridgeTask.readPosture == "chair"
                        and (BridgeTask.readPhase == "down" or BridgeTask.readPhase == "read") then posed = true end
            end
            if posed then
                local where = "while seated"
                if BridgeTask.isLying ~= nil and BridgeTask.isLying(body) then where = "while lying" end
                if Bridge.keepHealth ~= nil then pcall(Bridge.keepHealth, body) end
                if BridgeTask.active == true then
                    BridgeTask.failCount = (BridgeTask.failCount or 0) + 1
                    pcall(function() BridgeTask.cancel("pose-fell") end)
                end
                if BridgeMove ~= nil and type(BridgeMove.sitFlagOff) == "function" then pcall(BridgeMove.sitFlagOff, body) end
                if Bridge.notePoseFail("fell " .. where) then return end
            end
        end
    end
    Bridge.lastAsn = asn
    if asn ~= nil and (string.sub(asn, 1, 8) == "onground" or string.find(asn, "ragdoll", 1, true) ~= nil) then




        local groundWas = Bridge.groundTicks
        Bridge.groundTicks = Bridge.groundTicks + (Bridge.dt or 1)
        if Bridge.groundTicks >= 90 and math.floor(Bridge.groundTicks / 30) > math.floor(groundWas / 30) then
            pcall(function() body:setReanimateTimer(0) end)
        end
        if Bridge.groundTicks >= 180 and groundWas < 180 then
            local stepped = nil
            pcall(function() stepped = body:isBeingSteppedOn() end)
            log("body on ground 180 ticks, steppedOn=" .. tostring(stepped) .. ", getting up")
            pcall(function() body:changeState(ZombieGetUpState.instance()) end)
        end
    else
        Bridge.groundTicks = 0
    end

    local floorOn = false
    pcall(function() floorOn = body:isOnFloor() == true end)
    local floorExempt = false
    if not floorExempt and BridgeTask ~= nil then
        if type(BridgeTask.isLying) == "function" then
            local lying = false
            pcall(function() lying = BridgeTask.isLying(body) == true end)
            if lying then floorExempt = true end
        end
        if not floorExempt and type(BridgeTask.isSeated) == "function" then
            local seated = false
            pcall(function() seated = BridgeTask.isSeated(body) == true end)
            if seated then floorExempt = true end
        end
    end
    if not floorExempt and Bridge.pose ~= nil then floorExempt = true end
    if not floorExempt and BridgeFastForward ~= nil and BridgeFastForward.flagged ~= nil then floorExempt = true end
    if not floorExempt and BridgeCar ~= nil and type(BridgeCar.busy) == "function" then
        local busy = false
        pcall(function() busy = BridgeCar.busy() == true end)
        if busy then floorExempt = true end
    end
    if not floorExempt and BridgeFight ~= nil and BridgeFight.target ~= nil then floorExempt = true end
    if not floorExempt and BridgeGunfight ~= nil and BridgeGunfight.target ~= nil then floorExempt = true end
    if not floorExempt and (Bridge.hitRestore ~= nil or Bridge.hitClean ~= nil) then floorExempt = true end
    if not floorExempt and BridgeMove ~= nil then
        if BridgeMove.pendingClimb ~= nil or Bridge.time < (BridgeMove.climbUntil or 0) then floorExempt = true end
    end
    if not floorExempt then
        local dead = false
        pcall(function() dead = body:isDead() == true end)
        if dead then floorExempt = true end
    end

    local mpFloor = Bridge.mp == true
    local mpGetUp = false
    if mpFloor and floorOn and not floorExempt then
        pcall(function() mpGetUp = Bridge.drivable() == true end)
    end

    if floorOn and not floorExempt and (not mpFloor or mpGetUp) then
        Bridge.floorStuck = (Bridge.floorStuck or 0) + (Bridge.dt or 1)
        local tier = Bridge.floorTier or 0
        if tier < 1 and Bridge.floorStuck >= 300 then
            Bridge.floorTier = 1
            if Bridge.verbose then
                local asnNow, onFloorNow, knockedNow, bumpNow, fallNow, steppedNow = "?", "?", "?", "?", "?", "?"
                pcall(function() asnNow = tostring(body:getActionStateName()) end)
                pcall(function() onFloorNow = tostring(body:isOnFloor()) end)
                pcall(function() knockedNow = tostring(body:isKnockedDown()) end)
                pcall(function() bumpNow = tostring(body:getBumpType()) end)
                pcall(function() fallNow = tostring(body:isFallOnFront()) end)
                pcall(function() steppedNow = tostring(body:isBeingSteppedOn()) end)
                log(string.format("floor-stuck tier1: asn=%s onFloor=%s knocked=%s bump=%s fallFront=%s steppedOn=%s since=%.0f",
                    asnNow, onFloorNow, knockedNow, bumpNow, fallNow, steppedNow, Bridge.floorStuck))
            end
            pcall(function() Bridge.clearHitMarks(body) end)
            pcall(function() body:setBumpType("") body:setVariable("BumpAnimFinished", true) end)
            pcall(function() body:setReanimateTimer(0) end)
            pcall(function() body:changeState(ZombieGetUpState.instance()) end)
        elseif not mpFloor and tier < 2 and Bridge.floorStuck >= 600 then
            Bridge.floorTier = 2
            if Bridge.verbose then
                local asnNow, onFloorNow = "?", "?"
                pcall(function() asnNow = tostring(body:getActionStateName()) end)
                pcall(function() onFloorNow = tostring(body:isOnFloor()) end)
                log(string.format("floor-stuck tier2: asn=%s onFloor=%s since=%.0f",
                    asnNow, onFloorNow, Bridge.floorStuck))
            end
            local res = nil
            pcall(function() res = Bridge.teleportToRed() end)
            if Bridge.verbose then log("floor-stuck tier2 teleport=" .. tostring(res)) end
            pcall(function() Bridge.clearHitMarks(body) end)
            pcall(function() body:setBumpType("") body:setVariable("BumpAnimFinished", true) end)
            pcall(function() body:changeState(ZombieGetUpState.instance()) end)
        elseif not mpFloor and tier < 3 and Bridge.floorStuck >= 900 then
            Bridge.floorTier = 3
            if Bridge.verbose then
                local asnNow, onFloorNow = "?", "?"
                pcall(function() asnNow = tostring(body:getActionStateName()) end)
                pcall(function() onFloorNow = tostring(body:isOnFloor()) end)
                log(string.format("floor-stuck tier3 respawn: asn=%s onFloor=%s since=%.0f",
                    asnNow, onFloorNow, Bridge.floorStuck))
            end
            pcall(function() Bridge.failSafeRespawn("floor-stuck") end)
            return
        end
    else
        Bridge.floorStuck = 0
        Bridge.floorTier = 0
    end

    if asn == "climbwindow" or asn == "climbfence" then
        BridgeMove.pendingClimb = nil
        BridgeMove.climbUntil = Bridge.time + 30

        if BridgeMove.cross ~= nil then BridgeMove.cross.started = true end

        if Bridge.climbSoundAsn ~= asn then
            Bridge.climbSoundAsn = asn
            if asn == "climbfence" then
                pcall(function() BridgeSound.fence(body, "ClimbOverFenceLow", false) end)
                pcall(function() BridgeSound.voice(body, "JumpLow", 30) end)
            else
                pcall(function() BridgeSound.voice(body, "ClimbWindow", 30) end)
            end
        end
    else
        Bridge.climbSoundAsn = nil
    end

    local knocked = string.sub(asn or "", 1, 11) == "staggerback"
    if knocked and not Bridge.wasKnocked then
        pcall(function() BridgeSound.voice(body, "PainFromFallLow", 120) end)
    end
    Bridge.wasKnocked = knocked


    if Bridge.zombieTicks % 30 == 0 and Bridge.hiddenSince == nil then
        local okSkin, skin = pcall(readBodySkin, body)
        if not okSkin then skin = nil end
        if skin ~= nil and tostring(skin) ~= BridgeData.skinOf(Bridge.store) then
            pcall(BridgeInventory.skin, body, Bridge.store)
            pcall(body.resetModelNextFrame, body)
            log("skin restored, was " .. tostring(skin))
        end
    end

    if engineState(asn) then return end


    if Bridge.zombieTicks % 5 == 0 then
        local okDoor, errDoor = pcall(BridgeMove.closeBehind, body)
        if not okDoor then BridgeMove.doorLast = "error: " .. tostring(errDoor) Bridge.logError("move.door", errDoor) end
        if BridgeTask ~= nil and BridgeTask.active then
            pcall(BridgeMove.closeWindows, body)
        end
    end


    local ownerDead = Bridge.mourning ~= nil or Bridge.redDead(red)
    local t0 = probeT()
    if not ownerDead then
        handProbe(body, "before weapon")
        if BridgeTask == nil or not BridgeTask.active then pcall(BridgeWeapon.update, body) end
        handProbe(body, "weapon")

        local okSoc, errSoc = pcall(BridgeSocial.update, body)
        if not okSoc and BridgeSocial ~= nil then BridgeSocial.info = "error: " .. tostring(errSoc) end
        if not okSoc then Bridge.logError("social", errSoc) end

        local okMom, errMom = pcall(BridgeMoments.update, body)
        if not okMom and BridgeMoments ~= nil then BridgeMoments.info = "error: " .. tostring(errMom) end
        if not okMom then Bridge.logError("moments", errMom) end

        local okCall, errCall = pcall(BridgeCallout.update, body)
        if not okCall and BridgeCallout ~= nil then BridgeCallout.info = "error: " .. tostring(errCall) end
        if not okCall then Bridge.logError("callout", errCall) end

        local okAmb, errAmb = pcall(BridgeAmbient.update, body)
        if not okAmb and BridgeAmbient ~= nil then BridgeAmbient.info = "error: " .. tostring(errAmb) end
        if not okAmb then Bridge.logError("ambient", errAmb) end

        local okTorch, errTorch = true, nil
        if BridgeTorch ~= nil then okTorch, errTorch = pcall(BridgeTorch.update, body) end
        if not okTorch and BridgeTorch ~= nil then BridgeTorch.info = "error: " .. tostring(errTorch) end
        if not okTorch then Bridge.logError("torch", errTorch) end
    end


    probeAdd("talk", t0, probeT())
    pcall(BridgeWeapon.animStep, body)


    pcall(BridgeMove.passTick, body, red)

    if not ownerDead then pcall(BridgeMove.runGuard, body, red) end

    if not ownerDead then pcall(BridgeMove.pushCheck, body, red) end






    local bump = ""
    local okBump, bumpRaw = pcall(body.getBumpType, body)
    if okBump then bump = tostring(bumpRaw) end
    local climbing = (bump == "ClimbFenceEnd" or bump == "ClimbFenceTall" or bump == "ClimbWindow"
        or bump == "Scramble") or Bridge.time < (BridgeMove.climbUntil or 0)
    local engineDriven = climbing or engineState(asn)
    local ladderTask = BridgeTask ~= nil and BridgeTask.active and BridgeTask.kind == "climbLadder"
    if not BridgeMove.pathing and not BridgeMove.moving and not engineDriven and not ladderTask then
        if Bridge.holdPos == nil then
            Bridge.holdPos = { body:getX(), body:getY(), body:getZ() }
        end
        if bump == "" or bump == "nil" then

            pcall(body.setBumpType, body, "Stand")
        end
        local hx, hy = Bridge.holdPos[1], Bridge.holdPos[2]
        local dx, dy = body:getX() - hx, body:getY() - hy


        local limit = (Bridge.pose ~= nil) and 0.0025 or 0.16



        local shoved = bump == "left" or bump == "right"
        local bumpContact = (bump == "left" or bump == "right")
        if not shoved and Bridge.pose == nil then
            local okShoved, sh, contact = pcall(bodyShoved, red, body)
            if okShoved then shoved, bumpContact = sh, contact == true end
        end
        if Bridge.pose ~= nil and Bridge.pose.move then


            Bridge.holdPos = { body:getX(), body:getY(), body:getZ() }
        elseif shoved and Bridge.pose == nil then
            Bridge.holdPos = { body:getX(), body:getY(), body:getZ() }
            if bumpContact then
                pcall(function()
                    if BridgeCallout ~= nil and type(BridgeCallout.bumpPush) == "function" then
                        BridgeCallout.bumpPush()
                    end
                end)
            end
        elseif Bridge.pose ~= nil and Bridge.poseNudged(body) then




            local o = Bridge.pose.origin
            local cap = Bridge.pose.seat and Bridge.POSE_DRIFT_SEAT or Bridge.POSE_DRIFT
            local ox, oy = body:getX() - o[1], body:getY() - o[2]
            local d = math.sqrt(ox * ox + oy * oy)
            if d > cap then
                local nx, ny = o[1] + ox * cap / d, o[2] + oy * cap / d
                pcall(function()
                    body:setX(nx)
                    body:setY(ny)
                    body:setLastX(nx)
                    body:setLastY(ny)
                end)
            end
            Bridge.holdPos = { body:getX(), body:getY(), body:getZ() }
        elseif (dx * dx + dy * dy) > limit then
            pcall(bodyHoldPos, body, hx, hy)
        end
    else
        Bridge.holdPos = nil
    end

    local redCar = red and red:getVehicle() or nil




    if ownerDead then
        if Bridge.mourning ~= nil or Bridge.mournAware(body, red) then
            local m0 = probeT()
    if not Bridge.mournFrame(body, red) then BridgeRoute.step(body) end
    probeAdd("move", m0, probeT())
            return
        end
        pcall(function() BridgeHeal.stop("player died far away") end)
        Bridge.mournVanish("player died far away")
        return
    end





    do
        local okCar, carBusy = pcall(bodyCarUpdate, body)
        if not okCar then
            if Bridge.warnReady("car", 10) then warn("car failed: " .. tostring(carBusy)) end
            Bridge.logError("car", carBusy)

            if redCar ~= nil and Bridge.mode == "follow" then
                local saved = false
                pcall(function() saved = Bridge.saveOutfitForRebuild() end)
                Bridge.parked = true
                if BridgeParked ~= nil then pcall(BridgeParked.enter, redCar, "car failed") end
                Bridge.hideBody(body, true)
                Bridge.despawn(saved == true)
                Bridge.result = "body parked: player in car"
                return
            end
        elseif carBusy then


            if BridgeTask ~= nil and BridgeTask.active and Bridge.mode == "follow" then pcall(BridgeTask.cancel, "car")
            elseif BridgeTask ~= nil and BridgeTask.active and BridgeTask.hold ~= nil then pcall(BridgeTask.hold) end
            Bridge.pose = nil
            pcall(function() BridgeMove.seatGuard(body) end)
            return
        end
    end





    local asleep = false
    local okAsleep, a = pcall(readAsleep, red)
    if okAsleep then asleep = a end
    if asleep and Bridge.sleepParked == nil then
        local near = false
        pcall(function()
            local dx, dy = body:getX() - red:getX(), body:getY() - red:getY()
            near = dx * dx + dy * dy < 20 * 20 and math.abs(body:getZ() - red:getZ()) < 2
        end)
        if near then
            if BridgeTask ~= nil and BridgeTask.active then pcall(BridgeTask.cancel, "sleep") end
            Bridge.sleepPark(body, "player asleep")
            return
        end
    end



    pcall(function() BridgeMove.seatGuard(body) end)
    pcall(function() BridgeMove.staySitTick(body) end)



    local okHeal, healing = true, false
    if not ownerDead then okHeal, healing = pcall(function() return BridgeHeal.update(body) end) end
    if not okHeal then BridgeHeal.info = "error: " .. tostring(healing) Bridge.logError("heal", healing) end
    if okHeal and healing then
        Bridge.pose = nil
        return
    end

    if not ownerDead and BridgeChores ~= nil and type(BridgeChores.tick) == "function" then
        local okCh, chErr = pcall(BridgeChores.tick, body)
        if not okCh then
            BridgeChores.info = "error " .. tostring(chErr)
            Bridge.logError("chores", chErr)
        end
    end

    if not ownerDead and BridgeTask ~= nil and BridgeTask.active then
        local okTask, taskBusy = pcall(function() return BridgeTask.update(body) end)
        if not okTask then BridgeTask.info = "error: " .. tostring(taskBusy) Bridge.logError("task", taskBusy) end
        if okTask and taskBusy then
            Bridge.pose = nil
            pcall(bodyGestureTick, body)
            return
        end
    end

    handProbe(body, "before fight")
    pcall(BridgeFight.staminaTick, body)
    local followPriority = false
    if Bridge.follow and BridgeMove ~= nil and type(BridgeMove.followPriority) == "function" then
        local okPri, pri = pcall(BridgeMove.followPriority, body, red)
        if okPri then followPriority = pri == true end
    end
    local okFight, fighting = true, false
    if followPriority then
        if BridgeFight ~= nil and type(BridgeFight.releaseForFollow) == "function" then
            pcall(BridgeFight.releaseForFollow, body, "player sprint")
        end
        if BridgeGunfight ~= nil and type(BridgeGunfight.followTick) == "function" then
            pcall(BridgeGunfight.followTick, body)
        end
    else
        okFight, fighting = pcall(bodyFightUpdate, body)
    end
    handProbe(body, "fight")
    if not okFight then BridgeFight.info = "error: " .. tostring(fighting) Bridge.logError("fight", fighting) end
    if okFight and fighting then
        Bridge.pose = nil
        return
    end


    local okGesture, gesturing = pcall(bodyGestureTick, body)
    if okGesture and gesturing then return end




    local okMove, moving = pcall(bodyWeaponBusy)
    if okMove and moving then
        local leave = false
        pcall(function() leave = Bridge.follow and dist2d(body, red) > 10 end)
        if not leave then return end
        pcall(function() BridgeWeapon.cancelMove(body) end)
    end


    if Bridge.mode ~= "follow" and Bridge.mode ~= "home" and Bridge.target == nil and Bridge.zombieTicks % 60 == 0
        and Bridge.time >= (Bridge.waitRetryAt or 0)
        and not (BridgeAim ~= nil and BridgeAim.zone.on) then
        local st = Bridge.store
        if st ~= nil and st.waitX ~= nil and math.abs(body:getZ() - (st.waitZ or 0)) < 0.5 then
            local dx, dy = body:getX() - st.waitX, body:getY() - st.waitY

            local blocked = false
            pcall(function() blocked = BridgeMove.seatBlocks(st.waitX, st.waitY, st.waitZ or 0) end)
            if dx * dx + dy * dy > 4 and not blocked then
                local target = { x = st.waitX, y = st.waitY, z = st.waitZ or 0 }
                local spec = { owner = "wait", body = body, target = target, reach = 0.7, onTarget = false }
                local wst = BridgeRoute.request(spec)
                if wst == "walking" then
                    BridgeRoute.state.spec = spec
                    Bridge.target = target
                    Bridge.targetSince = Bridge.time
                end


                Bridge.pose = nil
            end
        end
    end


    if Bridge.mode ~= "follow" and Bridge.mode ~= "home" and Bridge.target == nil
            and not (Bridge.pose ~= nil and Bridge.pose.staySit == true) then
        pcall(function() BridgeRoute.seatAside(body) end)
    end

    if Bridge.follow then
        local okSeat, errSeat = pcall(function() BridgeMove.seatPose(body) end)
        if not okSeat then BridgeMove.seatInfo = "error: " .. tostring(errSeat) Bridge.logError("move.seat", errSeat) end
    end

    if Bridge.pose == nil and Bridge.mode == "rest" and Bridge.target == nil then Bridge.pose = { anim = "Sit" } end

    if Bridge.pose ~= nil then
        local pose = Bridge.pose
        if pose.untilTick ~= nil and Bridge.time > pose.untilTick then
            Bridge.pose = nil
        else
            if BridgeMove.onPath() then BridgeMove.stopPath(body) end


            local cur = tostring(body:getBumpType())
            local alt = BridgeFastForward ~= nil and BridgeFastForward.POSE_ALT ~= nil and BridgeFastForward.POSE_ALT[pose.anim] or nil
            if cur ~= pose.anim and (alt == nil or cur ~= alt) then
                pcall(function() body:setBumpType(pose.anim) end)
            end
            return
        end
    end





    if not BridgeMove.pathing and not BridgeMove.steering then
        pcall(bodyClearPath, body)
        body:clearAggroList()
        pcall(function() body:setTargetSeenTime(0) end)
        if asn == "walktoward" or asn == "pathfind" then
            pcall(function() body:changeState(ZombieIdleState.instance()) end)
        end
    end



    local moving = BridgeMove.pathing or BridgeMove.moving or BridgeMove.steering or BridgeMove.redMoving
    if moving then
        Bridge.idleSince = Bridge.time
        Bridge.armedIdleSince = Bridge.time
    end

    local kind = "none"
    local okKind, k = pcall(readIdleKind, body)
    if okKind then kind = k end
    local idleReady = Bridge.pose == nil and (asn == "idle" or bump == "Stand")
        and not (BridgeFastForward ~= nil and BridgeFastForward.active())

    if not moving and idleReady then
        if (Bridge.time - Bridge.idleSince) > 600 and Bridge.time >= Bridge.nextIdleAnim then
            if kind == "none" then
                local out = false
                pcall(function() out = BridgeWeapon.isOut(body) end)
                if not out then
                    local anims = CFG.ARMED.IDLE.none
                    local pick = anims[1 + ZombRand(#anims)]
                    pcall(function() body:setBumpType(pick) end)
                    log(string.format("idle start %s kind=none t=%d", pick, Bridge.tick))
                end
            end
            Bridge.nextIdleAnim = Bridge.time + 900 + ZombRand(900)
        end
        if kind == "none" then
            Bridge.armedIdleSince = Bridge.time
        elseif armedIdleReady(body, kind) then
            local pool = CFG.ARMED.IDLE[kind]
            if pool ~= nil then
                local pick = pool[1 + ZombRand(#pool)]
                pcall(function() body:setBumpType(pick) end)
                log(string.format("idle start %s kind=%s t=%d", pick, tostring(kind), Bridge.tick))
                Bridge.nextArmedIdleAnim = Bridge.time + CFG.ARMED.COOLDOWN + ZombRand(CFG.ARMED.COOLDOWN_RAND)
            end
        end
    elseif not moving then
        Bridge.armedIdleSince = Bridge.time
    end

    if Bridge.mode ~= "follow" and Bridge.target == nil then
        BridgeMove.followDebug("main-exit", body, "not-follow")
        if BridgeMove.onPath() then BridgeMove.stopPath(body) end
        if red ~= nil and Bridge.zombieTicks % 30 == 0 and dist2d(body, red) < 6 then
            pcall(function() body:faceLocationF(red:getX(), red:getY()) end)
        end
        return
    end

    BridgeMove.followDebug("main-before-update", body, "call")
    local m1 = probeT()
    BridgeRoute.step(body)
    probeAdd("move", m1, probeT())
    handProbe(body, "frame end")
end



function Bridge.sleepPark(body, why)
    Bridge.saveOutfit()
    Bridge.sleepParked = { x = body:getX(), y = body:getY(), z = body:getZ(), mode = Bridge.mode }
    Bridge.despawn()
    Bridge.result = "body parked: " .. tostring(why)
    log("body parked: " .. tostring(why))
end



function Bridge.sleepParkNow()
    if not Bridge.alive() or Bridge.kind ~= "zombie" or Bridge.sleepParked ~= nil then return false end
    Bridge.sleepPark(Bridge.body, "before sleep")
    return true
end









local function lookOf(z)
    local l = Bridge.looks[z]
    if l == nil then
        l = { tick = -9999, speed = 0, pathTick = -9999 }
        Bridge.looks[z] = l
    end
    return l
end







CFG.LOOK.RUN_ON, CFG.LOOK.RUN_OFF = 0.046, 0.041
CFG.LOOK.GAP_RUN, CFG.LOOK.GAP_WALK = 3.5, 2.5
CFG.LOOK.GAIT_HOLD = 24


CFG.COPY = {}
CFG.COPY.FALL = { "hitreaction", "staggerback", "falldown", "knockeddown", "onground", "getup" }
CFG.COPY.AGGRO = { ["lunge-network"] = true, ["attack-network"] = true, ["face-target"] = true, lunge = true,
    attack = true, turnalerted = true }
local function copyFallen(st)
    for _, p in ipairs(CFG.COPY.FALL) do if string.sub(st, 1, #p) == p then return true end end
    return false
end

local function applyLook(z, visuals, rec, who)
    z:setVariable(CFG.BODY.VAR, true)
    if BridgeSizeMatterCompat ~= nil then pcall(BridgeSizeMatterCompat.neutralize, z, rec) end

    pcall(function()
        local laying = BridgeTask ~= nil and BridgeTask.active and BridgeTask.kind == "lay"
        if not laying then
            local seated = false
            local okSeat, seat = pcall(z.isSittingOnFurniture, z)
            if okSeat then seated = seat == true end
            if not seated and z:getVariableBoolean("SitOnFurnitureStarted") then
                z:clearVariable("SitOnFurnitureStarted")
                z:clearVariable("SitOnFurnitureDirection")
            end
        end
    end)




    pcall(function()
        if not z:getVariableBoolean("SurvivorNPC") then z:setVariable("SurvivorNPC", true) end
        local md = z:getModData()
        if md.ST_Ignore ~= true then md.ST_Ignore = true end
        if md.notAloneBody ~= true then md.notAloneBody = true end
        if md.arcadiaRVAuthorizedDiscoveryZombie ~= true then md.arcadiaRVAuthorizedDiscoveryZombie = true end
        if md.RandomZedsExcluded ~= true then md.RandomZedsExcluded = true end
    end)
    pcall(function() if BridgeCompanion ~= nil then BridgeCompanion.mark(z) end end)
    pcall(function() if BridgeQuestSurvivors ~= nil then BridgeQuestSurvivors.markCompanion(z) end end)
    local okPid, pid = pcall(z.getPersistentOutfitID, z)
    if okPid then Bridge.touched[z] = pid end
    pcall(z.setNoTeeth, z, true)
    pcall(z.setVariable, z, "ZombieHitReaction", "Chainsaw")
    pcall(z.setVariable, z, "NoLungeTarget", true)

    pcall(z.setVariable, z, "WalkInjury", 0.0)
    pcall(z.setVariable, z, "NotAloneAnimOld", false)


    local hitAt = Bridge.copyHit[z]
    if hitAt ~= nil then
        if Bridge.time - hitAt <= 60 then
            Bridge.clearHitMarks(z)
            pcall(function() if copyFallen(tostring(z:getActionStateName())) then z:changeState(ZombieIdleState.instance()) end end)
        else
            Bridge.copyHit[z] = nil
        end
    end

    pcall(function()
        if z:isRemoteZombie() then
            if z:getTarget() ~= nil then z:setTarget(nil) end
            if CFG.COPY.AGGRO[tostring(z:getActionStateName())] then z:changeState(ZombieIdleState.instance()) end
        end
    end)
    pcall(z.setDressInRandomOutfit, z, false)




    local hide = false
    if BridgeSleep ~= nil and type(BridgeSleep.hidingCopies) == "function" then
        local okHide, hid = pcall(BridgeSleep.hidingCopies)
        if okHide and hid == true then hide = true end
    end



    if type(rec) == "table" and type(rec.car) == "table" and rec.car.inside == true then hide = true end




    local now = nil
    local okInv, invNow = pcall(z.isInvisible, z)
    if okInv then now = invNow end
    if now ~= hide then Bridge.hideBody(z, hide) end
    pcall(z.setShootable, z, false)
    pcall(z.setInvulnerable, z, true)
    pcall(function() if not z:isGodMod() then z:setGodMod(true, true) end end)
    pcall(function() if z:getHealth() < healthBuffer() then z:setHealth(healthBuffer()) end end)






    pcall(BridgeVoice.ensure, z)

    local l = lookOf(z)
    local px, py = z:getX(), z:getY()
    if l.x ~= nil then
        local dx, dy = px - l.x, py - l.y
        local step = math.sqrt(dx * dx + dy * dy)

        local dt = math.max(Bridge.dt or 1, 0.05)
        if step < 1 then
            local a = 1 - 0.85 ^ dt
            l.speed = l.speed * (1 - a) + (step / dt) * a
        end
    end
    l.x, l.y = px, py
    local owner = nil
    if who ~= nil then
        pcall(function() owner = who == BridgeData.me() and BridgeData.owner() or getPlayerFromUsername(who) end)
    end
    local follow = false
    pcall(function()
        follow = owner ~= nil and not owner:isDead() and BridgeData.modeOf(rec) == "follow"
            and math.abs(owner:getZ() - z:getZ()) < 1
    end)
    local ws = 1.0
    if follow then
        local ownerRuns, ownerWs = false, nil
        local okRun, running = pcall(owner.isRunning, owner)
        local okSprint, sprinting = pcall(owner.isSprinting, owner)
        if okRun then ownerRuns = running == true end
        if not ownerRuns and okSprint then ownerRuns = sprinting == true end
        local okWs, wsVal = pcall(owner.getVariableFloat, owner, "WalkSpeed", 1.0)
        if okWs then ownerWs = wsVal end
        local gap = dist2d(z, owner)
        local want = ownerRuns or gap > CFG.LOOK.GAP_RUN or (l.run == true and gap > CFG.LOOK.GAP_WALK)
        if want ~= (l.run == true) and Bridge.time - (l.gaitAt or -9999) >= CFG.LOOK.GAIT_HOLD then
            l.run, l.gaitAt = want, Bridge.time
        end

        if ownerRuns and type(ownerWs) == "number" and ownerWs >= 0.3 then l.runBlend = ownerWs end
        if l.run then
            ws = (ownerRuns and ownerWs) or l.runBlend or 1.0
        else
            ws = ((not ownerRuns) and ownerWs) or 1.0
        end
        if type(ws) ~= "number" or ws < 0.3 then ws = 1.0 end
    else
        if l.speed > CFG.LOOK.RUN_ON then l.run = true elseif l.speed < CFG.LOOK.RUN_OFF then l.run = false end
    end
    pcall(z.setVariable, z, "WalkSpeed", ws)
    pcall(z.setWalkType, z, l.run and "Run" or "Walk")
    Bridge.weaponVar(z)


    if who ~= nil then
        local sneak = false
        if follow and owner ~= nil then
            local okSneak, sn = pcall(owner.isSneaking, owner)
            if okSneak then sneak = sn end
        end
        Bridge.sneakVar(z, sneak == true)
    end

    if BridgeData.modeOf(rec) == "rest" and l.speed < 0.01 then
        pcall(function() if z:getBumpType() ~= "Sit" then z:setBumpType("Sit") end end)
    end


    local sit = rec and rec.sit or nil
    local layBump = (sit == "bedasleep" and "LayAsleep") or (sit == "bedawake" and "LayAwake") or nil
    if (sit == "chair" or sit == "chairsleep") and l.speed < 0.02 then
        local chairBump = sit == "chairsleep" and "SitChairSleep" or "SitChair"
        pcall(z.setCollidable, z, false)
        pcall(function() if z:getBumpType() ~= chairBump then z:setBumpType(chairBump) end end)
        pcall(z.setVariable, z, "SitOnFurnitureStarted", true)
    elseif layBump ~= nil and l.speed < 0.02 then
        pcall(z.setCollidable, z, false)
        pcall(function() if z:getBumpType() ~= layBump then z:setBumpType(layBump) end end)
    else
        pcall(function() if z:isSittingOnFurniture() then z:setSittingOnFurniture(false) end end)
        pcall(z.clearVariable, z, "SitOnFurnitureStarted")
        if sit == "floor" and l.speed < 0.01 then
            pcall(function() if z:getBumpType() ~= "Sit" then z:setBumpType("Sit") end end)
        elseif sit == nil and BridgeData.modeOf(rec) ~= "rest" then

            pcall(function()
                local b = tostring(z:getBumpType())
                if b == "SitChair" or b == "Sit" or b == "SitChairSleep" then z:setBumpType("") end
                if b == "LayAwake" or b == "LayAsleep" then
                    z:setCollidable(true)
                    z:setBumpType("")
                end
            end)
        end
    end

    local remote = false
    pcall(function() remote = z:isRemoteZombie() == true end)
    if remote then
        local ladderPhase = rec and rec.ladder or nil
        if ladderPhase ~= nil then
            pcall(z.setVariable, z, "SWMLadderPhase", ladderPhase)
            pcall(z.setCollidable, z, false)
        else
            local hadLadder = false
            pcall(function() hadLadder = z:getVariableString("SWMLadderPhase") ~= nil end)
            if hadLadder then
                pcall(z.clearVariable, z, "SWMLadderPhase")
                pcall(z.setCollidable, z, true)
            end
        end
    end

    if not visuals then return end
    local items = (rec and rec.items) or ""


    if items ~= l.raw then
        l.raw = items
        l.key = BridgeItems.lookKey(BridgeItems.decode(items))
    end

    local hair = BridgeData.hairOf(rec)
    if hair ~= l.hair then
        l.hair = hair
        l.applied = nil
    end
    local hc = BridgeData.hairColorOf(rec)
    local hckey = tostring(hc.r) .. "," .. tostring(hc.g) .. "," .. tostring(hc.b)
    if hckey ~= l.hairColorKey then
        l.hairColorKey = hckey
        l.applied = nil
    end
    local faceApp = BridgeData.appearanceOf(rec)
    local faceKey = tostring(faceApp ~= nil and faceApp.face or "") .. "|" ..
        table.concat(BridgeData.cleanDetails(faceApp ~= nil and faceApp.details or nil, BridgeData.genderOf(rec)) or {}, ",") .. "|" .. tostring(BridgeData.muscleOf(rec)) ..
        "|" .. table.concat(BridgeData.makeupOf(rec), ",")
    if faceKey ~= l.faceKey then
        l.faceKey = faceKey
        l.applied = nil
    end
    local skin = nil
    local okSkin, skinVal = pcall(readBodySkin, z)
    if okSkin then skin = skinVal end
    local stale = l.applied ~= l.key or tostring(skin or "") ~= BridgeData.skinOf(rec)
    if stale and (Bridge.time - l.tick) >= 30 then
        l.tick = Bridge.time
        l.applied = l.key
        BridgeInventory.dressVisual(z, items, rec)
        local okHandP, handP = pcall(z.getPrimaryHandItem, z)
        local okHandS, handS = pcall(z.getSecondaryHandItem, z)
        if okHandP and okHandS then l.hands = { p = handP, s = handS } end
    elseif l.hands ~= nil and l.applied == l.key then


        pcall(function()
            if l.hands.p ~= nil and z:getPrimaryHandItem() ~= l.hands.p then z:setPrimaryHandItem(l.hands.p) end
            if l.hands.s ~= nil and z:getSecondaryHandItem() ~= l.hands.s then z:setSecondaryHandItem(l.hands.s) end
        end)
    end
end





local function guestDrive(z, who, rec)
    applyLook(z, true, rec, who)
    z:setUseless(true)
    z:setTarget(nil)
    z:clearAggroList()



    pcall(function()
        z:setBodyToEat(nil)
        if z:getEatBodyTarget() ~= nil then z:setEatBodyTarget(nil, false) end
        if z:isFakeDead() then z:setFakeDead(false) end
        if z:isForceFakeDead() then z:setForceFakeDead(false) end
        if z:isBecomeCrawler() then z:setBecomeCrawler(false) end
        if z:isCrawling() then z:setCrawler(false) end
    end)
    local asn = z:getActionStateName()
    if asn == "turnalerted" or asn == "lunge" or asn == "walktoward" or asn == "attack" or asn == "thump" or asn == "face-target"
        or asn == "eatbody" or asn == "getdown" or asn == "fakedead" then
        pcall(function() z:changeState(ZombieIdleState.instance()) end)
    end
    local owner = nil
    pcall(function() owner = getPlayerFromUsername(who) end)


    if ownerNearBody(z, owner) then return end
    local pf = z:getPathFindBehavior2()


    local ownerDead = false
    pcall(function() ownerDead = owner ~= nil and owner:isDead() end)
    if ownerDead then owner = nil end

    local sneak = false
    pcall(function() sneak = owner ~= nil and BridgeData.modeOf(rec) == "follow" and owner:isSneaking() end)
    Bridge.sneakVar(z, sneak == true)
    if BridgeData.modeOf(rec) ~= "follow" or owner == nil or math.abs(owner:getZ() - z:getZ()) >= 1 then
        pcall(function() pf:cancel() pf:reset() z:setPath2(nil) end)
        return
    end
    local l = lookOf(z)
    local d = dist2d(z, owner)
    if d > 2.5 then
        local walk = d > 5 and "Run" or "Walk"
        z:setWalkType(walk)
        pcall(function() z:setSpeedTypeFromWalkType() end)

        if (Bridge.time - l.pathTick) >= 30 then
            l.pathTick = Bridge.time
            pf:pathToLocationF(owner:getX(), owner:getY(), owner:getZ())
        end
        pf:update()
    else
        pcall(function() pf:cancel() pf:reset() z:setPath2(nil) end)
    end
end



Bridge.copySwing = {}
function Bridge.lookSwing(args)
    if not Bridge.mp or args == nil or BridgeFight == nil then return false end
    if not BridgeFight.isAttackNode(args.a) and not Bridge.isLookOnce(args.a) then return false end
    for z, e in pairs(Bridge.seen) do
        if e.who == args.owner then
            local ok = false
            pcall(function() ok = z:getPersistentOutfitID() == args.id and z:isRemoteZombie() and not z:isDead() end)
            if ok then
                pcall(function()
                    z:setVariable("BumpAnimFinished", false)
                    z:setBumpType(args.a)
                end)
                Bridge.copySwing[z] = { a = args.a, at = Bridge.time }
                return true
            end
        end
    end
    return false
end



function Bridge.copyStaleEnd()
    for z, s in pairs(Bridge.copySwing) do
        if Bridge.time - s.at > 14 then
            Bridge.copySwing[z] = nil
        else
            pcall(function()
                if z:getVariableBoolean("BumpAnimFinished") and tostring(z:getActionStateName()) == "bumped"
                    and tostring(z:getBumpType()) == s.a then
                    z:setVariable("BumpAnimFinished", false)
                end
            end)
        end
    end
end
Events.OnTickEvenPaused.Add(function()
    if Bridge == nil then return end
    if type(Bridge.every) == "function" and not Bridge.every(4) then return end
    pcall(Bridge.copyStaleEnd)
end)








Bridge.strays = {}




function Bridge.unstray(z)
    if Bridge.strays[z] == nil then return end
    Bridge.strays[z] = nil
    Bridge.hideBody(z, false)
end

function Bridge.strayCheck(z, pid, oid)
    local sign = false
    if BridgeRemnant ~= nil and BridgeRemnant.hasMark(pid) then
        pcall(function() sign = z:isFemale() == BridgeData.isFemale(Bridge.store) and herOutfit(z) and not z:isDead() end)
    end
    if not sign then
        Bridge.unstray(z)
        return false
    end

    if Bridge.staleIds ~= nil and Bridge.staleIds[pid] ~= nil then
        Bridge.strays[z] = nil

        if z == Bridge.body then Bridge.body, Bridge.kind = nil, nil end
        pcall(function() Bridge.unhumanize(z, true) end)
        pcall(function() z:removeFromSquare() end)
        pcall(function() z:removeFromWorld() end)
        log("stale companion body id=" .. tostring(pid) .. " arrived late, removed")
        return true
    end
    pcall(function() z:setUseless(true) end)
    pcall(function() z:setNoTeeth(true) end)
    pcall(function() z:setTarget(nil) end)
    pcall(function() z:clearAggroList() end)
    Bridge.hideBody(z, true)
    local s = Bridge.strays[z]
    if s == nil or s.pid ~= pid then
        s = { pid = pid, since = Bridge.time }
        Bridge.strays[z] = s
    end
    s.seenAt = Bridge.time
    if Bridge.time - s.since >= 600 and Bridge.time - (Bridge.strayAskAt or -99999) >= 3600 then
        Bridge.strayAskAt = Bridge.time
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "stray", { id = pid, oid = oid }) end)
        log("companion body without record id=" .. tostring(pid) .. " hidden, reported to server")
    end
    return true
end



Bridge.bodyIndex = {}

function Bridge.indexBodies()
    local idx = {}
    local w = Bridge.world
    if w ~= nil and w.players ~= nil then
        for who, rec in pairs(w.players) do
            if rec.bodyId ~= nil then idx[rec.bodyId] = who end
        end
    end
    Bridge.bodyIndex = idx
end







Bridge.guestWatch = {}
function Bridge.watchGuest(z, who, remote)
    if not Bridge.verbose then return end
    local w = Bridge.guestWatch[z]
    local x, y = z:getX(), z:getY()
    local asn = tostring(z:getActionStateName())
    if w == nil then
        w = { x = x, y = y, asn = asn, jumps = 0, far = 0, since = Bridge.time }
        Bridge.guestWatch[z] = w
        return
    end
    local dx, dy = x - w.x, y - w.y
    local step = math.sqrt(dx * dx + dy * dy)
    if step > 0.5 then
        w.jumps = w.jumps + 1
        if step > w.far then w.far = step end
    end
    w.x, w.y = x, y
    if asn ~= w.asn then
        local fallen = string.sub(asn, 1, 8) == "onground" or string.sub(asn, 1, 8) == "falldown"
            or string.sub(asn, 1, 11) == "staggerback" or string.sub(asn, 1, 11) == "hitreaction"
            or string.sub(asn, 1, 11) == "knockeddown" or string.sub(asn, 1, 5) == "getup"
        if fallen then
            log(string.format("guest body of %s: state %s after %s, bump=%s remote=%s at %.1f %.1f", tostring(who), asn,
                tostring(w.asn), tostring(z:getBumpType()), tostring(remote), x, y))
        end
        w.asn = asn
    end
    if Bridge.time - w.since >= 120 then
        if w.jumps > 0 then
            local red = BridgeData.owner()
            local d = -1
            if red ~= nil then d = math.sqrt((x - red:getX()) ^ 2 + (y - red:getY()) ^ 2) end
            log(string.format("guest body of %s: %d position jumps in 2 s, longest %.2f, state=%s bump=%s remote=%s, %.1f tiles from me",
                tostring(who), w.jumps, w.far, asn, tostring(z:getBumpType()), tostring(remote), d))
        end
        w.jumps, w.far, w.since = 0, 0, Bridge.time
    end
end

CFG.BODY.AI_GAP = 1

function Bridge.companionUpdateGap()
    local idx = 1
    if BridgeData ~= nil and type(BridgeData.sandboxNumber) == "function" then
        local ok, v = pcall(BridgeData.sandboxNumber, "CompanionUpdateRate", 1, 1, 4)
        if ok and v ~= nil then
            idx = math.max(1, math.min(4, math.floor(tonumber(v) or 1)))
        end
    end
    if idx == 4 then return 2 end
    if idx == 3 then return 1.5 end
    if idx == 2 then return 1.2 end
    return CFG.BODY.AI_GAP
end

function Bridge.companionUpdateDue(state, key, gap)
    local now = tonumber(Bridge.time)
    if now == nil then return true end
    gap = tonumber(gap) or 1
    local nextAt = state[key]
    if nextAt == nil or now < nextAt - gap * 2 then nextAt = now end
    if now < nextAt then return false end
    nextAt = nextAt + gap
    if nextAt < now - gap then nextAt = now + gap end
    state[key] = nextAt
    return true
end

local function bodyAiDue(body, red)
    local now = tonumber(Bridge.time)
    if now == nil then return true end
    if now < (Bridge.bodyAiAt or 0) then
        Bridge.bodyAiAt = now
        return true
    end
    if BridgeFight ~= nil then
        if BridgeFight.state ~= nil and BridgeFight.state ~= "idle" then return true end
        if BridgeFight.target ~= nil then return true end
    end
    if BridgeGunfight ~= nil then
        if BridgeGunfight.state ~= nil and BridgeGunfight.state ~= "idle"
                and BridgeGunfight.state ~= "open" then
            return true
        end
        if BridgeGunfight.reloadStage ~= nil then
            return true
        end
    end
    if BridgeTask ~= nil and BridgeTask.active then return true end
    if Bridge.mourning ~= nil then return true end
    if Bridge.hiddenSince ~= nil then return true end
    if Bridge.hitRestore ~= nil or Bridge.hitClean ~= nil then return true end
    if (Bridge.groundTicks or 0) > 0 then return true end
    if BridgeMove ~= nil then
        if BridgeMove.pendingClimb ~= nil or BridgeMove.cross ~= nil then return true end
        if BridgeMove.climbUntil ~= nil and now < BridgeMove.climbUntil then return true end
        if BridgeMove.tallFence then return true end
    end
    if red == nil then pcall(function() red = BridgeData.owner() end) end
    if red ~= nil then
        local veh = nil
        pcall(function() veh = red:getVehicle() end)
        if veh ~= nil then return true end
        local asleep = false
        pcall(function() asleep = red:isAsleep() == true end)
        if asleep then return true end
    end
    return Bridge.companionUpdateDue(Bridge, "bodyAiNext", Bridge.companionUpdateGap())
end

local function runBodyUpdate(zombie, red)
    if not bodyAiDue(zombie, red) then return end
    local now = Bridge.time or 0
    local elapsed = now - (Bridge.bodyAiAt or now)
    if elapsed < 0 or elapsed > 5 then elapsed = Bridge.dt or 1 end
    Bridge.bodyAiAt = now
    local savedDt = Bridge.dt
    if elapsed > (savedDt or 1) then Bridge.dt = elapsed end
    local r0 = probeT()
    local ok, err = pcall(updateZombieBody, zombie)
    probeAdd("body", r0, probeT())
    Bridge.dt = savedDt
    if not ok then
        BridgeMove.pathResult = "update error: " .. tostring(err)
        Bridge.logError("body.update", err)
    end
end

local function onlineIdOf(z)
    return z:getOnlineID()
end

local function sameBodyRecord(rec, pid, oid)
    return rec ~= nil and rec.bodyId == pid and (rec.onlineId == nil or rec.onlineId == oid)
end

function Bridge.onZombieUpdate(zombie)
    if BridgeSeatPuppet ~= nil and BridgeSeatPuppet.p ~= nil
            and type(BridgeSeatPuppet.is) == "function" and BridgeSeatPuppet.is(zombie) then return end
    local isBody = zombieBodyVar(zombie)

    if not isBody and Bridge.hiddenObjs ~= nil and Bridge.hiddenObjs[zombie] then Bridge.hideBody(zombie, false) end



    if isBody and zombie == Bridge.body and BridgeSleep ~= nil and BridgeSleep.speedKeepEnabled then
        pcall(function() BridgeSleep.keepSpeed("body") end)
    end
    if reusedBody(zombie) then

        release(zombie)
        if Bridge.body == zombie then
            Bridge.body = nil
            Bridge.kind = nil
            if Bridge.store ~= nil and not Bridge.mp then Bridge.store.bodyId, Bridge.store.onlineId = nil, nil end
        end
        Bridge.seen[zombie] = nil
        Bridge.looks[zombie] = nil
        Bridge.guestWatch[zombie] = nil
        return
    end
    if Bridge.mp then

        local okPid, pid = pcall(zombieOutfitId, zombie)
        if not okPid then pid = nil end
        if pid == nil then return end
        local st = Bridge.store


        local oid = nil
        local okOid, gotOid = pcall(onlineIdOf, zombie)
        if okOid then oid = gotOid end
        local mine = st ~= nil and st.bodyId ~= nil and sameBodyRecord(st, pid, oid)
        local who, rec = nil, nil
        if mine then
            who, rec = BridgeData.me(), st
        else
            who = Bridge.bodyIndex[pid]





            if who == nil or Bridge.world == nil or Bridge.world.players == nil then
                Bridge.strayCheck(zombie, pid, oid)
                return
            end
            rec = Bridge.world.players[who]
            if not sameBodyRecord(rec, pid, oid) then
                Bridge.strayCheck(zombie, pid, oid)
                return
            end
        end


        Bridge.unstray(zombie)
        local okDead, dead = pcall(function() return zombie:isDead() end)
        if not okDead or dead then return end

        if mine and pid == Bridge.released then return end
        Bridge.seen[zombie] = { who = who, rec = rec, tick = Bridge.time }
        local remote = true
        pcall(function() remote = zombie:isRemoteZombie() end)
        if mine then
            if remote then






                if not ownerNearBody(zombie, BridgeData.owner()) then
                    local keep = false
                    if Bridge.mourning ~= nil and Bridge.mournDrivable ~= nil then
                        pcall(function() keep = Bridge.mournDrivable(zombie, BridgeData.owner()) == true end)
                    end
                    if not keep then
                        if BridgeGore ~= nil then pcall(BridgeGore.guard, zombie) end
                        pcall(function() applyLook(zombie, Bridge.body ~= zombie, rec, who) end)

                        Bridge.walkTypeSet = nil
                        return
                    end
                    if not Bridge.mournKeepLogged then
                        Bridge.mournKeepLogged = true
                        local d = -1
                        pcall(function()
                            d = math.sqrt((zombie:getX() - BridgeData.owner():getX()) ^ 2
                                + (zombie:getY() - BridgeData.owner():getY()) ^ 2)
                        end)
                        log(string.format("mourning: keeping remote body while owner dead, %.1f away", d))
                    end
                end
                if Bridge.remoteClaim ~= zombie then
                    Bridge.remoteClaim = zombie
                    vlog("own body is remote but the owner is near: keeping control")
                end
            end
            Bridge.remoteClaim = nil
            if Bridge.body ~= zombie then Bridge.adoptServerBody(zombie) end
            runBodyUpdate(zombie, BridgeData.owner())
            return
        end
        pcall(function() Bridge.watchGuest(zombie, who, remote) end)
        if BridgeGore ~= nil then pcall(BridgeGore.guard, zombie) end
        if remote then
            pcall(function() applyLook(zombie, true, rec, who) end)
            if BridgeHorse ~= nil and not BridgeHorse.softDisabled and type(BridgeHorse.pinRemote) == "function" then
                local pinned = false
                pcall(function() pinned = BridgeHorse.pinRemote(zombie, rec, who) == true end)
                if pinned then return end
            end
        else
            local okG, errG = pcall(function() guestDrive(zombie, who, rec) end)
            if not okG then Bridge.result = "guest error: " .. tostring(errG) Bridge.logError("guest", errG) end
        end
        return
    end
    if not isBody then
        if Bridge.body ~= nil and (Bridge.tick % CFG.MARKED_SCAN_EVERY) ~= 0 then return end
        local okPid, pid = pcall(zombieOutfitId, zombie)
        if not okPid then pid = nil end
        if Bridge.checked[zombie] == pid then return end
        Bridge.checked[zombie] = pid
        if not BridgeInventory.isMarked(zombie) then return end

        if BridgeData.foreign(zombie) then return end
        if Bridge.body ~= nil and Bridge.alive() then

            pcall(function() zombie:removeFromSquare() end)
            pcall(function() zombie:removeFromWorld() end)
            log("removed duplicate body from save")
            return
        end
        pcall(function() humanize(zombie) end)
        Bridge.hideBody(zombie, false)
        Bridge.body = zombie
        Bridge.kind = "zombie"
        Bridge.clearSpeechOverlay()
        Bridge.noteSpawned()
        Bridge.follow = true
        Bridge.mode = "follow"
        Bridge.pose = nil
        BridgeMove.reset(nil)
        BridgeFight.reset(nil)


        if not Bridge.parked and Bridge.sleepParked == nil and Bridge.claimParked == nil then BridgeFight.applyStamina(Bridge.store) end
        BridgeFight.guardOnly = false
        pcall(function() BridgeInventory.skin(zombie, Bridge.store) end)
        pcall(function() BridgeInventory.redress(zombie) end)
        Bridge.result = "restored body from save"
        log("restored body from save")
        return
    end
    if bodyKilled(zombie) then return end
    if Bridge.body == nil then

        pcall(function() if BridgeKnoxComp ~= nil then BridgeKnoxComp.markOurs(zombie) end end)
        pcall(function() if BridgeQuestSurvivors ~= nil then BridgeQuestSurvivors.markCompanion(zombie) end end)
        Bridge.body = zombie
        Bridge.kind = "zombie"
        Bridge.clearSpeechOverlay()
        Bridge.noteSpawned()
        Bridge.follow = true
        Bridge.hideBody(zombie, false)
        log("adopted existing body")
    end
    runBodyUpdate(zombie, BridgeData.owner())
end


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
    job = true, target = true, ["assert"] = true, scenario = true, wait = true, verbose = true, help = true, waitfor = true, shot = true, profile = true, give = true, wear = true, knockdown = true }



CFG.DEV_MP_COMMANDS = { mood = true, rel = true, gift = true, car = true, places = true, corpsespot = true }


local function itemselftest()
    local fails, checks = {}, 0
    local function check(name, cond)
        checks = checks + 1
        if not cond then fails[#fails + 1] = name end
    end

    local N = 250
    local flat = {}
    for i = 1, N do flat[i] = { t = "Base.Axe", h = 4, c = 2, w = false } end
    local text1 = BridgeItems.encodeOriginal(flat)
    check("flat: one coalesced part", select(2, string.gsub(text1, ",", "")) == 0)
    check("flat: q=" .. N .. " present", string.find(text1, ";q=" .. N, 1, true) ~= nil)
    local got1 = BridgeItems.decode(text1)
    check("flat: decode length " .. #got1, #got1 == N)
    check("flat: re-encode stable", BridgeItems.encode(got1) == BridgeItems.encode(flat))
    local compact1 = BridgeItems.encode(flat)
    check("compact: prefix", string.sub(compact1, 1, 2) == "B2")
    check("compact: roundtrip", #BridgeItems.decode(compact1) == N)

    local mixed = {}
    for _ = 1, 3 do mixed[#mixed + 1] = { t = "Base.Axe", h = 4, c = 2 } end
    mixed[#mixed + 1] = { t = "Base.Hammer", h = 2, c = 3 }
    for _ = 1, 2 do mixed[#mixed + 1] = { t = "Base.Axe", h = 4, c = 2 } end
    local text2 = BridgeItems.encodeOriginal(mixed)
    check("mixed: two runs separated", select(2, string.gsub(text2, ",", "")) == 2)
    local got2 = BridgeItems.decode(text2)
    check("mixed: length", #got2 == #mixed)
    check("mixed: type at 4", got2[4] ~= nil and got2[4].t == "Base.Hammer")
    check("mixed: type at 5", got2[5] ~= nil and got2[5].t == "Base.Axe")
    check("mixed: re-encode stable", BridgeItems.encode(got2) == BridgeItems.encode(mixed))

    local nested = {
        { t = "Base.Bag_BigHikingBag", h = 10, c = 0, w = true },
        { t = "Base.Apple", h = 1, p = 1, c = 0 },
        { t = "Base.Apple", h = 1, p = 1, c = 0 },
        { t = "Base.WaterBottleFull", h = 3, p = 1, c = 0 },
    }
    local got3 = BridgeItems.decode(BridgeItems.encode(nested))
    check("nested: length", #got3 == #nested)
    check("nested: parent p nil", got3[1] ~= nil and got3[1].p == nil)
    check("nested: child p map", got3[2] ~= nil and got3[2].p == 1 and got3[3] ~= nil and got3[3].p == 1 and got3[4] ~= nil and got3[4].p == 1)
    check("nested: re-encode stable", BridgeItems.encode(got3) == BridgeItems.encode(nested))
    if got3[2] ~= nil then
        got3[2].h = 999
        check("nested: expanded clones independent", got3[3] ~= nil and got3[3].h ~= 999)
    end

    local got4 = BridgeItems.decode("Base.Axe;1;5;2;0.1;0.2;0.3;0.5;0.8")
    check("oldfmt: length", #got4 == 1)
    if got4[1] ~= nil then
        check("oldfmt: t", got4[1].t == "Base.Axe")
        check("oldfmt: w", got4[1].w == true)
        check("oldfmt: h", got4[1].h == 5)
        check("oldfmt: c", got4[1].c == 2)
    end

    check("empty: encode", BridgeItems.encode({}) == "")
    check("empty: decode", #BridgeItems.decode("") == 0)

    local shortText = "short inventory"
    check("chunk: short unchanged", BridgeItems.store(shortText) == shortText)
    check("chunk: nil", BridgeItems.store(nil) == nil and BridgeItems.text(nil) == nil)
    local longText = string.rep("a", BridgeItems.CHUNK * 3 + 17)
    local stored = BridgeItems.store(longText)
    check("chunk: long is table", type(stored) == "table" and #stored >= 4)
    check("chunk: roundtrip", BridgeItems.text(stored) == longText)
    local rec = {}
    BridgeItems.set(rec, longText)
    check("chunk: set long", type(rec.items) == "table" and BridgeItems.get(rec) == longText)
    BridgeItems.set(rec, shortText)
    check("chunk: set short", rec.items == shortText)
    check("chunk: decode table", #BridgeItems.decode(stored) == 1)

    local foodRec = { t = "Base.GranolaBar", h = 4, a = 12.5, fp = 0.5 }
    local got5 = BridgeItems.decode(BridgeItems.encode({ foodRec }))
    check("food: length", #got5 == 1)
    check("food: fp kept", got5[1] ~= nil and math.abs((got5[1].fp or 0) - 0.5) < 0.001)
    check("food: re-encode stable", BridgeItems.encode(got5) == BridgeItems.encode({ foodRec }))

    local gotLa = BridgeItems.decode(BridgeItems.encode({ { t = "Base.GranolaBar", h = 4, a = 12.5, la = 321.25, fp = 0.5 } }))
    check("food: la kept", gotLa[1] ~= nil and math.abs((gotLa[1].la or 0) - 321.25) < 0.001)
    check("signature: la ignored",
        BridgeItems.signature({ { t = "Base.GranolaBar", a = 12.5, la = 100 } }) ==
        BridgeItems.signature({ { t = "Base.GranolaBar", a = 12.5, la = 200 } }))

    local gotC = BridgeItems.decode(BridgeItems.encode({ { t = "Base.Axe", h = 4, c = 3 } }))
    check("condition kept", gotC[1] ~= nil and gotC[1].c == 3)

    local gotU = BridgeItems.decode(BridgeItems.encode({ { t = "Base.DuctTape", h = 4, u = 0.4 } }))
    check("uses kept", gotU[1] ~= nil and math.abs((gotU[1].u or 0) - 0.4) < 0.001)

    local probe = nil
    pcall(function() probe = instanceItem("Base.Apple") end)
    local laRead = false
    pcall(function() laRead = probe ~= nil and type(probe:getLastAged()) == "number" end)
    local laWrite = false
    pcall(function() probe:setLastAged(0) laWrite = true end)
    check("food: lastAged API present", laRead and laWrite)

    local savedCap, savedCut = BridgeItems.MAX_LENGTH, BridgeItems.truncated
    BridgeItems.MAX_LENGTH = 40
    local big = {}
    for i = 1, 50 do big[i] = { t = "Base.Item" .. i, h = 4, c = 2 } end
    local ttext = BridgeItems.encode(big)
    local cutFlag = BridgeItems.truncated
    local tgot = BridgeItems.decode(ttext)
    BridgeItems.MAX_LENGTH, BridgeItems.truncated = savedCap, savedCut
    check("trunc: flag set", cutFlag == true)
    check("trunc: fewer than list", #tgot < #big)

    if #fails == 0 then return string.format("itemselftest PASS (%d checks)", checks) end
    return string.format("itemselftest FAIL (%d of %d): %s", #fails, checks, table.concat(fails, "; "))
end
Bridge.itemselftest = itemselftest

function Bridge.run(line)
    local parts = split(line)
    local cmd = parts[2]
    if cmd == nil then return "empty" end
    local dev = BridgeBuild ~= nil and BridgeBuild.test == true
    local devMp = dev and Bridge.mp and CFG.DEV_MP_COMMANDS[cmd] == true
    if not devMp and (Bridge.mp or not dev) and (not CFG.SAFE_COMMANDS[cmd] or (cmd == "call" and parts[3] ~= nil)) then
        return cmd .. (dev and ": not in multiplayer" or ": test build only")
    end

    if cmd == "meet" then
        if BridgeMeet == nil or type(BridgeMeet.run) ~= "function" then return "meet: not loaded" end
        return BridgeMeet.run(parts, line)
    end
    if cmd == "spawn" or cmd == "call" then
        if parts[3] == "player" then return Bridge.spawnPlayer() end
        return Bridge.call()
    end
    if cmd == "goodbye" then return Bridge.goodbye() end
    if cmd == "despawn" then
        pcall(function() Bridge.saveOutfit() end)
        setWant(false)
        Bridge.respawnAt = nil
        Bridge.leaveAt = nil
        Bridge.despawnByCommand = true
        local r = Bridge.despawn()
        Bridge.despawnByCommand = false
        return r
    end
    if cmd == "rest" then return Bridge.setMode("rest") end
    if cmd == "mode" then return Bridge.setMode(parts[3] or "follow") end
    if cmd == "name" then return Bridge.setName(decode(tail(line, 2))) end
    if cmd == "mourn" then return Bridge.mournCommand(parts) end

    if cmd == "talk" then return BridgeSocial.talk(parts[3] or "Chat") end
    if cmd == "ask" then return BridgeSocial.ask() end
    if cmd == "rel" then return BridgeSocial.relCommand(parts[3], parts[4], parts[5]) end
    if cmd == "gift" then return BridgeSocial.giftCommand(parts[3], parts[4], parts[5]) end
    if cmd == "places" then return BridgeCallout.placesCommand(parts[3], parts[4], parts[5]) end
    if cmd == "cities" then return BridgeCallout.citiesCommand(parts[3], parts[4]) end
    if cmd == "home" then return BridgeCallout.homeCommand(parts) end

    if cmd == "corpsespot" then
        local sub = parts[3]
        if sub == "here" then
            local p = BridgeData.owner()
            local sq = p ~= nil and p:getCurrentSquare() or nil
            if sq == nil then return "corpsespot: no square" end
            return Bridge.saveCorpseSpot({ x = sq:getX(), y = sq:getY(), z = sq:getZ() })
        elseif sub == "set" then
            return Bridge.saveCorpseSpot({ x = tonumber(parts[4]), y = tonumber(parts[5]), z = tonumber(parts[6]),
                w = tonumber(parts[7]), h = tonumber(parts[8]) })
        elseif sub == "clear" then
            return Bridge.clearCorpseSpot()
        elseif sub == "status" then
            local spot = BridgeData.corpseSpotOf(Bridge.store)
            if spot == nil then return "corpsespot: none" end
            return string.format("corpsespot: %d,%d z%d %dx%d", spot.x, spot.y, spot.z,
                tonumber(spot.w) or 1, tonumber(spot.h) or 1)
        end
        return "corpsespot: here|set x y z [w h]|clear|status"
    end

    if BridgeAgent ~= nil and BridgeAgent.handles(cmd) then return BridgeAgent.run(cmd, parts, line) end





































    if cmd == "stop" then
        Bridge.follow = false
        Bridge.target = nil
        if BridgeTask ~= nil and BridgeTask.active then BridgeTask.cancel("command") end
        if Bridge.alive() then
            BridgeMove.reset(Bridge.body)
            BridgeFight.reset(Bridge.body)
            pcall(function() Bridge.body:StopAllActionQueueWalking() end)
        end
        return "stopped"
    end
    if cmd == "follow" then
        if parts[3] == "on" then return Bridge.setMode("follow") end
        return Bridge.setMode("wait")
    end
    if cmd == "go" then return Bridge.setMode("follow") end
    if cmd == "wait" then
        local n = tonumber(parts[3])
        if n ~= nil then
            Bridge.cmdWaitUntil = (Bridge.tick or 0) + n
            return "wait " .. n
        end
        if parts[3] == "car" then return "car disabled: crash in engine with body inside" end
        return Bridge.setMode("wait")
    end
    if cmd == "car" then
        if parts[3] == "out" then
            if not Bridge.alive() then return "no body" end
            return BridgeMove.exitCar(Bridge.body)
        end


        local red = BridgeData.owner()
        local car = nil
        pcall(function() car = red:getVehicle() end)
        if car == nil then


            pcall(function()
                local cell, best = getCell(), 10
                local rx, ry, rz = math.floor(red:getX()), math.floor(red:getY()), math.floor(red:getZ())
                for dx = -10, 10 do
                    for dy = -10, 10 do
                        local sq = cell:getGridSquare(rx + dx, ry + dy, rz)
                        local v = sq and sq:getVehicleContainer() or nil
                        if v ~= nil then
                            local d = dist2d(v, red)
                            if d < best then car, best = v, d end
                        end
                    end
                end
            end)
        end
        if car == nil then return "no car within 10 tiles; " .. BridgeCar.describe() end
        if parts[3] == "lock" or parts[3] == "unlock" then
            local lock = parts[3] == "lock"
            if Bridge.mp then
                pcall(function() sendClientCommand(red, "Bridge", "testCar", { v = car:getId(), lock = lock }) end)
                return "asked server to " .. parts[3] .. " passenger doors"
            end
            local n = 0
            pcall(function()
                for i = 1, car:getMaxPassengers() - 1 do
                    local p = car:getPassengerDoor(i)
                    if p ~= nil and p:getDoor() ~= nil then
                        p:getDoor():setLocked(lock)
                        n = n + 1
                    end
                end
            end)
            return parts[3] .. "ed " .. n .. " passenger doors"
        end
        local seats = {}
        pcall(function()
            for _, s in ipairs(BridgeCar.layout(car, nil, nil)) do
                local p = nil
                pcall(function() p = car:getPassengerDoor(s.i) end)
                local lock = false
                pcall(function() lock = p ~= nil and p:getDoor() ~= nil and p:getDoor():isLocked() end)
                seats[#seats + 1] = string.format("%d:%s%s%s%s%s%s", s.i, s.id or "?", s.person and " person" or "",
                    s.items and " items" or "", s.blocked and " wall" or "", s.reserved and " taken" or "", lock and " locked" or "")
            end
        end)
        return string.format("car %s seats [%s]; %s", tostring(car:getId()), table.concat(seats, ", "), BridgeCar.describe())
    end
    if cmd == "sit" then return Bridge.setPose("Sit", nil) end
    if cmd == "sleep" then return Bridge.setPose("Sleep", nil) end
    if cmd == "stand" then return Bridge.setPose(nil) end
    if cmd == "anim" then
        if parts[3] == nil then return "anim needs a name" end
        return Bridge.setPose(parts[3], tonumber(parts[4]) or 4)
    end
    if cmd == "fight" then

        if parts[3] == "tired" then
            BridgeFight.fatigue = math.max(0, math.min(1, tonumber(parts[4]) or 1))
            return "fatigue=" .. tostring(BridgeFight.fatigue)
        end
        BridgeFight.enabled = (parts[3] ~= "off")
        if not BridgeFight.enabled then BridgeFight.reset(Bridge.body) end
        return "fight=" .. tostring(BridgeFight.enabled)
    end
    if cmd == "exhaustion" then
        if BridgeFight == nil or type(BridgeFight.setExhaustion) ~= "function" then return "no fight module" end
        return BridgeFight.setExhaustion(parts[3])
    end
    if cmd == "stamina" then
        if BridgeFight == nil then return "no fight module" end
        local cur = BridgeFight.fatigue or 0
        local function clampf(v) return math.max(0, math.min(1, v)) end
        local a = parts[3]
        if a == nil then
            return string.format("stamina=%.0f%% (fatigue=%.2f)", (1 - cur) * 100, cur)
        end
        local n = tonumber(parts[4]) or 10
        if a == "set" then
            local pct = tonumber(parts[4])
            if pct == nil then return "stamina set needs a percent 0-100" end
            BridgeFight.fatigue = clampf(1 - pct / 100)
        elseif a == "reduce" or a == "lower" or a == "down" or a == "-" then
            BridgeFight.fatigue = clampf(cur + n / 100)
        elseif a == "increase" or a == "raise" or a == "add" or a == "restore" or a == "up" or a == "+" then
            BridgeFight.fatigue = clampf(cur - n / 100)
        else
            local delta = tonumber(a)
            if delta == nil then return "stamina: set <pct> | reduce <n> | increase <n> | <+/-n>" end
            BridgeFight.fatigue = clampf(cur - delta / 100)
        end
        return string.format("stamina=%.0f%% (fatigue=%.2f)", (1 - BridgeFight.fatigue) * 100, BridgeFight.fatigue)
    end
    if cmd == "kills" then
        if BridgeKills == nil then return "no kills module" end
        local sub = parts[3]
        if sub == nil then return "kills=" .. tostring(BridgeKills.count()) end
        if sub == "reset" or sub == "clear" then
            return "kills=" .. tostring(BridgeKills.setCount(0))
        end
        local n = tonumber(parts[4])
        if n == nil then return "kills [[set|add] <n>] | kills reset" end
        if sub == "set" then
            n = BridgeKills.setCount(n)
        elseif sub == "add" then
            n = BridgeKills.setCount(BridgeKills.count() + n)
        else
            return "kills [[set|add] <n>] | kills reset"
        end
        pcall(function() if BridgeCallout ~= nil then BridgeCallout.forceMilestone(n) end end)
        return "kills=" .. tostring(n)
    end
    if cmd == "update" then
        Bridge.manualUpdate = (parts[3] == "on")
        return "manualUpdate=" .. tostring(Bridge.manualUpdate)
    end
    if cmd == "target" then cmd = "goto" end
    if cmd == "tp" then
        local x, y, z = tonumber(parts[3]), tonumber(parts[4]), tonumber(parts[5])
        if x == nil or y == nil then return "tp <x> <y> <z>" end
        if not Bridge.alive() then return "no body" end
        return Bridge.teleportTo(x, y, z or 0)
    end
    if cmd == "ptp" then
        local x, y, z = tonumber(parts[3]), tonumber(parts[4]), tonumber(parts[5])
        if x == nil or y == nil then return "ptp <x> <y> <z>" end
        local red = BridgeData.owner()
        if red == nil then return "no player" end
        pcall(function() red:setX(x) red:setY(y) red:setZ(z or 0) end)
        pcall(function() red:setLastX(x) red:setLastY(y) red:setLastZ(z or 0) end)
        return string.format("player teleported to %.1f,%.1f,%.1f", x, y, z or 0)
    end
    if cmd == "job" then
        if BridgeTask == nil then return "no task module" end
        local kind = parts[3]
        local x, y, z = tonumber(parts[4]), tonumber(parts[5]), tonumber(parts[6])
        if kind == nil or x == nil or y == nil then return "job <kind> <x> <y> <z>" end
        if BridgeTask.kinds == nil or BridgeTask.kinds[kind] == nil then return "job: unknown kind " .. tostring(kind) end
        if not Bridge.alive() then return "no body" end
        return BridgeTask.start(kind, { { x = x, y = y, z = z or 0 } })
    end
    if cmd == "assert" then
        local name = parts[3] or "bestd"
        local st = BridgeRoute ~= nil and BridgeRoute.state or nil
        local target = Bridge.target or (st ~= nil and st.target) or nil
        local body = Bridge.body
        local function dist()
            if body == nil or target == nil then return nil end
            local dx, dy = body:getX() - target.x, body:getY() - target.y
            return math.sqrt(dx * dx + dy * dy)
        end
        if name == "arrived" then
            local d = dist()
            if d == nil then return "assert arrived FAIL no_target" end
            local reach = (st ~= nil and st.spec ~= nil and tonumber(st.spec.reach)) or 0.7
            return string.format("assert arrived %s d=%.2f reach=%.2f", d <= reach and "PASS" or "FAIL", d, reach)
        elseif name == "moving" then
            local ok = BridgeMove ~= nil and BridgeMove.pathing == true and BridgeMove.pathResult == "Working"
            return "assert moving " .. (ok and "PASS" or "FAIL") .. " pathing=" .. tostring(BridgeMove ~= nil and BridgeMove.pathing) .. " res=" .. tostring(BridgeMove ~= nil and BridgeMove.pathResult)
        elseif name == "stuck" then
            local still = st ~= nil and (st.still or 0) or 0
            return string.format("assert stuck %s still=%d", still >= 60 and "PASS" or "FAIL", still)
        elseif name == "nostuck" then
            local still = st ~= nil and (st.still or 0) or 0
            return string.format("assert nostuck %s still=%d", still < 60 and "PASS" or "FAIL", still)
        elseif name == "clear" then
            local ok = (BridgeTask == nil or BridgeTask.active ~= true) and (BridgeMove == nil or BridgeMove.pathing ~= true)
            return "assert clear " .. (ok and "PASS" or "FAIL")
        else
            local d = dist()
            return string.format("assert bestd d=%s bestD=%s dSpot=%s still=%s pathFails=%s",
                d ~= nil and string.format("%.2f", d) or "-", tostring(st ~= nil and st.bestD or nil),
                tostring(st ~= nil and st.dSpot or nil), tostring(st ~= nil and st.still or 0),
                tostring(st ~= nil and st.pathFails or 0))
        end
    end
    if cmd == "scenario" then
        local name = parts[3]
        if name == nil then return "scenario <name>" end
        local reader = getFileReader("bridge/scenario-" .. name .. ".txt", false)
        if reader == nil then return "scenario: no bridge/scenario-" .. name .. ".txt" end
        local n, firstErr = 0, nil
        while true do
            local line = reader:readLine()
            if line == nil then break end
            line = string.gsub(line, "^%s+", "")
            line = string.gsub(line, "%s+$", "")
            if line ~= "" and string.sub(line, 1, 1) ~= "#" then
                local ok, res = pcall(function() return Bridge.run("0 " .. line) end)
                n = n + 1
                if not ok and firstErr == nil then firstErr = tostring(res) end
            end
        end
        reader:close()
        if firstErr ~= nil then return "scenario " .. name .. ": " .. n .. " commands, error: " .. firstErr end
        return "scenario " .. name .. ": " .. n .. " commands"
    end
    if cmd == "verbose" then
        Bridge.verbose = (parts[3] ~= "off") Bridge.verboseOverride = Bridge.verbose
        return "verbose=" .. tostring(Bridge.verbose)
    end
    if cmd == "goto" then
        local x, y, z = tonumber(parts[3]), tonumber(parts[4]), tonumber(parts[5])
        if x == nil or y == nil then return "goto needs x y z" end
        if not Bridge.alive() then return "no body" end
        Bridge.follow = false
        local target = { x = x, y = y, z = z or 0 }
        local spec = { owner = "goto", body = Bridge.body, target = target, reach = 0.7, onTarget = false }
        local gst = BridgeRoute.request(spec)
        if gst == "walking" then
            BridgeRoute.state.spec = spec
            Bridge.target = target
        end
        BridgeMove.pathing = false
        Bridge.holdPos = nil
        return "going"
    end
    if cmd == "walk" then
        if parts[3] == nil or parts[3] == "auto" then
            BridgeMove.forcedWalk = nil
            return "walkType=auto"
        end
        BridgeMove.forcedWalk = parts[3]
        BridgeMove.walkType = parts[3]
        return "walkType=" .. BridgeMove.walkType
    end
    if cmd == "chop" then
        if BridgeTask == nil then return "no task module" end
        if not Bridge.alive() then return "no body" end
        local red = BridgeData.owner()
        if red == nil then return "no player" end
        local sq = nil
        pcall(function()
            local rx, ry, rz = math.floor(red:getX()), math.floor(red:getY()), math.floor(red:getZ())
            local best, bestD = nil, 100000
            for dx = -12, 12 do
                for dy = -12, 12 do
                    local s = getCell():getGridSquare(rx + dx, ry + dy, rz)
                    if s ~= nil then
                        local t = s:getTree()
                        if t ~= nil and t:getObjectIndex() >= 0 then
                            local d = dx * dx + dy * dy
                            if d < bestD then best, bestD = s, d end
                        end
                    end
                end
            end
            sq = best
        end)
        if sq == nil then return "no tree within 12" end
        return BridgeTask.start("chopTree", { { x = sq:getX(), y = sq:getY(), z = sq:getZ() } })
    end
    if cmd == "say" then return Bridge.say(decode(tail(line, 2))) end
    if cmd == "voice" then return Bridge.voice(parts[3] or "ShoutHey") end
    if cmd == "sound" then return Bridge.soundInfo() end



    if cmd == "alife" then return Bridge.alife(parts) end
    if cmd == "compat" then return Bridge.compat(parts) end
    if cmd == "clean" then
        local killed = 0
        local ok, err = pcall(function()
            local list = getCell():getZombieList()
            local doomed = {}
            for i = 0, list:size() - 1 do
                local z = list:get(i)
                if z ~= Bridge.body and BridgeInventory.isMarked(z) and not BridgeData.foreign(z) then doomed[#doomed + 1] = z end
            end
            for i = 1, #doomed do
                pcall(function()
                    doomed[i]:removeFromSquare()
                    doomed[i]:removeFromWorld()
                    killed = killed + 1
                end)
            end
        end)
        if not ok then return "clean failed: " .. tostring(err) end
        return "cleaned " .. tostring(killed)
    end



    if cmd == "lose" then
        if not Bridge.mp then return "lose: multiplayer only" end
        local b = Bridge.body
        if b == nil then return "lose: no body" end
        Bridge.body = nil
        Bridge.kind = nil
        pcall(function() Bridge.unhumanize(b) end)
        pcall(function() b:removeFromSquare() end)
        pcall(function() b:removeFromWorld() end)
        log("body object dropped on client only (lose)")
        return "lose: body object removed on client, server keeps id " .. tostring(Bridge.store and Bridge.store.bodyId)
    end
    if cmd == "come" then return Bridge.teleportToRed() end
    if cmd == "knockdown" then
        if Bridge.body == nil then return "knockdown: no body" end
        local ok = false
        pcall(function()
            Bridge.body:setKnockedDown(true)
            Bridge.body:setOnFloor(true)
            Bridge.body:setVariable("BumpAnimFinished", false)
            ok = true
        end)
        if not ok then return "knockdown: failed" end
        Bridge.floorStuck = 0
        Bridge.floorTier = 0
        return "knockdown: on floor"
    end

    if cmd == "keep" then return Bridge.setKeep(parts[3]) end
    if cmd == "far" then return Bridge.setFar(parts[3] == "on") end
    if cmd == "combat" then return Bridge.setCombat(parts[3]) end
    if cmd == "set" then return BridgeMove.set(parts[3], parts[4]) end
    if cmd == "heal" then
        if not Bridge.alive() or Bridge.kind ~= "zombie" then return "no body" end
        if parts[3] == "stop" then BridgeHeal.stop("command") return "heal stopped" end
        if not Bridge.drivable() then return "body driven by another client, heal later" end
        local red = BridgeData.owner()
        if red == nil then return "no player" end
        return "heal: " .. tostring(BridgeHeal.start(Bridge.body, red, true))
    end
    if cmd == "wounds" then
        local red = BridgeData.owner()
        if red == nil then return "no player" end
        return BridgeHeal.describe(BridgeHeal.scan(red))
    end

    if cmd == "shower" then
        if BridgeShower == nil then return "no shower module" end
        local sub = parts[3]
        if sub == "reset" or sub == "clear" then
            BridgeShower.resetCooldown()
            return "shower cooldown cleared"
        end
        if sub == "stop" or sub == "off" or sub == "cancel" then
            return "shower " .. tostring(BridgeShower.stop())
        end
        if sub == "start" then
            return "shower " .. tostring(BridgeShower.startAtNearest())
        end
        local cd = 0
        pcall(function() cd = BridgeShower.cooldownLeft(nil) end)
        local active = BridgeShower.showing() and "yes" or "no"
        local phase = "-"
        if BridgeTask ~= nil and BridgeTask.kind == "shower" then phase = tostring(BridgeTask.showerPhase) end
        return string.format("showering=%s phase=%s cooldown_h=%.1f tabas=%s", active, phase, cd or 0,
            tostring(BridgeShower.isTabas()))
    end

    if cmd == "bath" then
        if BridgeBath == nil then return "no bath module" end
        local sub = parts[3]
        if sub == "reset" or sub == "clear" then
            BridgeShower.resetBathCooldown()
            return "bath cooldown cleared"
        end
        if sub == "stop" or sub == "off" or sub == "cancel" then
            if BridgeTask ~= nil and BridgeTask.active and BridgeTask.kind == "bath" then
                return "bath " .. tostring(BridgeTask.cancel("command"))
            end
            return "not bathing"
        end
        if sub == "start" then
            local faucet, tub, sq, facing = BridgeBath.findNearest()
            if faucet == nil then return "no bath nearby" end
            return "bath " .. tostring(BridgeBath.startBath(faucet, tub, nil, sq, facing))
        end
        local cd = 0
        pcall(function() cd = BridgeShower.cooldownLeft(nil) end)
        local active = BridgeTask ~= nil and BridgeTask.active and BridgeTask.kind == "bath" and "yes" or "no"
        local phase = "-"
        if BridgeTask ~= nil and BridgeTask.kind == "bath" then phase = tostring(BridgeTask.bathPhase) end
        return string.format("bathing=%s phase=%s cooldown_h=%.1f tabas=%s", active, phase, cd or 0,
            tostring(BridgeBath.active()))
    end

    if cmd == "exercise" then
        if BridgeExercise == nil then return "no exercise module" end
        local sub = parts[3]
        if sub == "off" or sub == "stop" or sub == "cancel" then
            if BridgeTask ~= nil and BridgeTask.active and BridgeTask.kind == "exercise" then
                return "exercise " .. tostring(BridgeTask.cancel("menu"))
            end
            return "not exercising"
        end
        if not Bridge.alive() or Bridge.kind ~= "zombie" then return "no body" end
        if sub == "mirror" then return "exercise " .. tostring(BridgeExercise.start(true)) end
        return "exercise " .. tostring(BridgeExercise.start(false))
    end

    if cmd == "endurance" then
        if BridgeExercise == nil then return "no exercise module" end
        local sub = parts[3]
        local cd = 0
        pcall(function() cd = BridgeExercise.cooldownLeft(nil) end)
        if sub == nil or sub == "get" then
            local bank = 0
            pcall(function() if BridgeExercise.bankOf ~= nil then bank = BridgeExercise.bankOf(nil) end end)
            return string.format("stamina=%.2f fatigue=%.3f cooldown_h=%.1f bank=%.3f",
                1 - BridgeExercise.fatigue(), BridgeExercise.fatigue(), cd or 0, bank or 0)
        end
        if sub == "reset" or sub == "clear" then
            pcall(function() if Bridge.store ~= nil then Bridge.store.exerciseUntil = nil end end)
            if Bridge.mp and BridgeData ~= nil and BridgeData.owner ~= nil then
                pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "state", { exerciseUntil = 0 }) end)
            end
            return "cooldown cleared"
        end
        if sub == "set" then
            local v = tonumber(parts[4])
            if v == nil then return "endurance set needs 0-1 (stamina)" end
            pcall(function() BridgeFight.fatigue = math.max(0, math.min(1, 1 - v)) end)
        elseif sub == "add" or sub == "raise" or sub == "up" or sub == "+" then
            pcall(function() BridgeFight.fatigue = math.max(0, (tonumber(BridgeFight.fatigue) or 0) - (tonumber(parts[4]) or 0.1)) end)
        elseif sub == "sub" or sub == "reduce" or sub == "lower" or sub == "down" or sub == "-" then
            pcall(function() BridgeFight.fatigue = math.min(1, (tonumber(BridgeFight.fatigue) or 0) + (tonumber(parts[4]) or 0.1)) end)
        else
            return "endurance [get | set <0-1 stamina> | add <n> | sub <n> | reset]"
        end
        return string.format("stamina=%.2f fatigue=%.3f", 1 - BridgeExercise.fatigue(), BridgeExercise.fatigue())
    end

    if cmd == "skills" then
        if BridgeSkills == nil then return "no skills module" end
        local want = {}
        for i = 3, #parts do want[#want + 1] = parts[i] end
        if #want == 0 then want = { "Fitness", "Strength" } end
        local out = {}
        for i = 1, #want do
            local perk = want[i]
            out[#out + 1] = string.format("%s=L%s xp=%.1f", tostring(perk),
                tostring(BridgeSkills.level(perk)), tonumber(BridgeSkills.get(perk)) or 0)
        end
        local ex = ""
        if BridgeExercise ~= nil then
            local c = BridgeExercise.count(Bridge.store)
            ex = string.format(" | conditioning=%s sessions=%d mult=%.2f drain=%.2f", tostring(BridgeExercise.tierLabel(c)),
                c, BridgeExercise.mult(Bridge.store), BridgeExercise.drainMult(Bridge.store))
        end
        local cf = ""
        if BridgeExercise ~= nil and BridgeExercise.catchup ~= nil then
            local a, b = 1, 1
            pcall(function() a = BridgeExercise.catchup("Fitness") end)
            pcall(function() b = BridgeExercise.catchup("Strength") end)
            cf = string.format(" catchup=%.2f/%.2f", a, b)
        end
        return "skills " .. table.concat(out, "; ") .. ex .. cf
    end

    if cmd == "task" then
        if BridgeTask == nil then return "no task module" end
        local line = string.format("active=%s kind=%s state=%s phase=%s info=%s",
            tostring(BridgeTask.active), tostring(BridgeTask.kind), tostring(BridgeTask.state),
            tostring(BridgeTask.phase), tostring(BridgeTask.info))
        if BridgeTask.kind == "exercise" or BridgeTask.exercisePhase ~= nil then
            line = line .. string.format(" ex_phase=%s mirror=%s reps=%s anim=%s", tostring(BridgeTask.exercisePhase),
                tostring(BridgeTask.exerciseMirror), tostring(BridgeTask.exerciseReps), tostring(BridgeTask.exerciseAnim))
        end
        if BridgeExercise ~= nil then
            line = line .. string.format(" stamina=%.2f cd_h=%.1f", 1 - BridgeExercise.fatigue(),
                BridgeExercise.cooldownLeft(nil) or 0)
        end
        if BridgeTask.statusLine ~= nil then
            line = line .. " " .. tostring(BridgeTask.statusLine())
        end
        if BridgeTask.bodyLine ~= nil then
            line = line .. " " .. tostring(BridgeTask.bodyLine())
        end
        return line
    end

    if cmd == "quiet" then
        Bridge.quietLines = parts[3] ~= "off"
        return "quiet " .. tostring(Bridge.quietLines)
    end

    if cmd == "look" or cmd == "take" then
        if BridgeAround == nil then return cmd .. ": not loaded" end
        return BridgeAround.run(cmd, parts)
    end
    if cmd == "doors" then
        local red = BridgeData.owner()
        if red == nil then return "doors: no player" end
        local ok, res = pcall(function() return BridgeMove.doorsNear(red, math.min(60, tonumber(parts[3]) or 30), parts[4]) end)
        return ok and res or ("doors failed: " .. tostring(res))
    end
    if cmd == "trace" then
        BridgeMove.traceUntil = Bridge.tick + (tonumber(parts[3]) or 300)
        return "tracing " .. tostring(BridgeMove.traceUntil - Bridge.tick) .. " ticks"
    end






























    if cmd == "drive" then return Bridge.driveStart(parts[3], parts[4]) end
    if cmd == "status" then return "ok" end
    if cmd == "diag" then
        local mode = parts[3]
        if mode == "on" then Bridge.diagOn = true return "diag on" end
        if mode == "off" then Bridge.diagOn = false return "diag off" end
        if mode == "full" then Bridge.writeState(true) return "diag full written" end
        Bridge.writeState(false)
        return "diag written"
    end
    if cmd == "events" then
        local mode = parts[3]
        if mode == "on" then Bridge.eventsOn = true return "events on" end
        if mode == "off" then Bridge.eventsOn = false Bridge.eventBuf = {} return "events off" end
        return "events on|off"
    end
    if cmd == "logdump" then
        if BridgeLog == nil or type(BridgeLog.dump) ~= "function" then return "logdump: no logger" end
        return BridgeLog.dump()
    end

    if cmd == "mortal" then
        Bridge.mortal = parts[3] == "on"
        return "mortal " .. tostring(Bridge.mortal)
    end

    if cmd == "farmdebug" then
        if BridgeTask == nil then return "farmdebug off (task not loaded)" end
        local mode = parts[3]
        if mode == "on" or mode == "1" or mode == "true" then
            BridgeTask.FARM_DEBUG = true
            return "farmdebug on"
        end
        if mode == "off" or mode == "0" or mode == "false" then
            BridgeTask.FARM_DEBUG = false
            return "farmdebug off"
        end
        return "farmdebug on|off (currently " .. (BridgeTask.FARM_DEBUG == true and "on" or "off") .. ")"
    end

    if cmd == "sq" then
        local x, y = tonumber(parts[3]), tonumber(parts[4])
        local z = tonumber(parts[5]) or math.floor(BridgeData.owner():getZ())
        if x == nil or y == nil then return "sq X Y [Z]" end
        local cell = getCell()
        local s0 = cell:getGridSquare(math.floor(x), math.floor(y), z)
        if s0 == nil then return "no square" end
        local out = { string.format("sq %d,%d free=%s solid=%s", s0:getX(), s0:getY(), tostring(s0:isFree(false)), tostring(s0:isSolid())) }
        local objs = s0:getObjects()
        for i = 0, objs:size() - 1 do
            local o = objs:get(i)
            local name = "?"
            pcall(function() name = tostring(o:getSprite():getName()) end)
            out[#out + 1] = tostring(o:getObjectName()) .. ":" .. name
        end
        for _, d in ipairs({ { "N", 0, -1 }, { "S", 0, 1 }, { "W", -1, 0 }, { "E", 1, 0 } }) do
            local n = cell:getGridSquare(s0:getX() + d[2], s0:getY() + d[3], z)
            if n ~= nil then
                out[#out + 1] = string.format("%s blocked=%s wall=%s door=%s free=%s", d[1], tostring(s0:isBlockedTo(n)),
                    tostring(s0:isWallTo(n)), tostring(s0:isDoorTo(n)), tostring(n:isFree(false)))
            end
        end
        return table.concat(out, " | ")
    end






    if cmd == "mt" then
        local b = Bridge.body
        if b == nil then return "mt: no body" end
        local sv = SandboxVars ~= nil and SandboxVars.MoreTraits or nil
        if parts[3] == "chance" then
            if sv == nil then return "mt: no More Traits sandbox" end
            sv.ScroungerItemChance = tonumber(parts[4]) or 10
        elseif parts[3] == "flag" then
            b:getModData().bScroungerorIncomprehensiveRolled = (parts[4] == "on") or nil
        elseif parts[3] == "refresh" then
            local loot = getPlayerLoot(0)
            if loot ~= nil then pcall(function() loot:refreshBackpacks() end) end
        elseif parts[3] == "trait" then

            if type(ToadTraitsRegistries) ~= "table" then return "mt: More Traits not active" end
            local ok, err = pcall(function() BridgeData.owner():getCharacterTraits():add(ToadTraitsRegistries.scrounger) end)
            if not ok then return "mt trait failed: " .. tostring(err) end
        end
        local trait, parent = "no More Traits", "?"


        if type(ToadTraitsRegistries) == "table" then
            pcall(function() trait = tostring(BridgeData.owner():hasTrait(ToadTraitsRegistries.scrounger)) end)
        end
        pcall(function() parent = tostring(b:getInventory():getParent() == b) end)
        local counts, list = {}, {}
        local items = b:getInventory():getItems()
        for i = 0, items:size() - 1 do
            local t = items:get(i):getFullType()
            counts[t] = (counts[t] or 0) + 1
        end
        for t, n in pairs(counts) do list[#list + 1] = t .. "=" .. n end
        table.sort(list)
        return string.format("mt scrounger=%s chance=%s flag=%s parentIsBody=%s items=%d [%s]", trait,
            tostring(sv and sv.ScroungerItemChance), tostring(b:getModData().bScroungerorIncomprehensiveRolled), parent,
            items:size(), table.concat(list, " "))
    end


    if cmd == "items" then
        local b = Bridge.body
        if b == nil then return "items: no body" end
        local counts, list, total = {}, {}, 0
        local function walk(inv, prefix, depth)
            local items = inv:getItems()
            for i = 0, items:size() - 1 do
                local it = items:get(i)
                local t = prefix .. tostring(it:getFullType())
                counts[t] = (counts[t] or 0) + 1
                total = total + 1
                if depth < 3 and instanceof(it, "InventoryContainer") then
                    walk(it:getInventory(), tostring(it:getType()) .. "/", depth + 1)
                end
            end
        end
        local ok, err = pcall(function() walk(b:getInventory(), "", 0) end)
        if not ok then return "items failed: " .. tostring(err) end
        for t, n in pairs(counts) do list[#list + 1] = t .. "=" .. n end
        table.sort(list)
        return "items " .. total .. ": " .. table.concat(list, " ")
    end


    if cmd == "itemselftest" then return Bridge.itemselftest() end

    if cmd == "read" then
        if BridgeSkills == nil or type(BridgeSkills.readCommand) ~= "function" then return "read: not loaded" end
        return BridgeSkills.readCommand(parts)
    end

    if cmd == "readselftest" then
        if BridgeSkills == nil or type(BridgeSkills.readselftest) ~= "function" then return "readselftest: not loaded" end
        return BridgeSkills.readselftest()
    end

    if cmd == "eatreset" then
        if BridgeTask == nil or type(BridgeTask.clearEatCooldown) ~= "function" then return "eatreset: not loaded" end
        return BridgeTask.clearEatCooldown()
    end

    if cmd == "sizeselftest" then
        if BridgeSizeMatterCompat == nil or type(BridgeSizeMatterCompat.selftest) ~= "function" then
            return "sizeselftest SKIP (compat not loaded)"
        end
        return BridgeSizeMatterCompat.selftest()
    end

    if cmd == "bathselftest" then
        if BridgeBath == nil then return "bath not loaded" end
        return BridgeBath.selftest()
    end

    if cmd == "homeselftest" then
        if BridgeHome == nil then return "home not loaded" end
        return BridgeHome.selftest()
    end

    if cmd == "choresselftest" then
        if BridgeChores == nil then return "chores not loaded" end
        return BridgeChores.selftest()
    end

    if cmd == "chores" then
        if BridgeChores == nil then return "chores not loaded" end
        return BridgeChores.command(parts)
    end

    if cmd == "depositselftest" then
        if BridgeDeposit == nil then return "deposit not loaded" end
        return BridgeDeposit.selftest()
    end

    if cmd == "gunselftest" then return BridgeGunRules.selftest() end

    if cmd == "targetselftest" then
        if BridgeFight == nil or type(BridgeFight.selftest) ~= "function" then
            return "BridgeFight not loaded"
        end
        return BridgeFight.selftest()
    end

    if cmd == "banditselftest" then
        if BridgeBandits == nil then return "bandits not loaded" end
        return BridgeBandits.selftest()
    end

    if cmd == "loscombatselftest" then
        if BridgeLOSCombat == nil then return "BridgeLOSCombat not loaded" end
        return BridgeLOSCombat.selftest()
    end

    if cmd == "ffselftest" then
        if BridgeFastForward == nil then return "fastforward not loaded" end
        return BridgeFastForward.selftest()
    end

    if cmd == "sleepselftest" then
        if BridgeSleep == nil then return "sleep not loaded" end
        return BridgeSleep.selftest()
    end

    if cmd == "friendselftest" then
        if BridgeData == nil or type(BridgeData.selftest) ~= "function" then return "BridgeData not loaded" end
        return BridgeData.selftest()
    end

    if cmd == "knoxselftest" then
        if BridgeKnoxComp == nil or type(BridgeKnoxComp.selftest) ~= "function" then
            return "BridgeKnoxComp not loaded"
        end
        return BridgeKnoxComp.selftest()
    end

    if cmd == "knoxsurvivorsselftest" then
        if BridgeKnoxSurvivors == nil or type(BridgeKnoxSurvivors.selftest) ~= "function" then
            return "BridgeKnoxSurvivors not loaded"
        end
        return BridgeKnoxSurvivors.selftest()
    end

    if cmd == "questsurvivorsselftest" then
        if BridgeQuestSurvivors == nil or type(BridgeQuestSurvivors.selftest) ~= "function" then
            return "BridgeQuestSurvivors not loaded"
        end
        return BridgeQuestSurvivors.selftest()
    end

    if cmd == "questsurvivors" then
        if BridgeQuestSurvivors == nil or type(BridgeQuestSurvivors.status) ~= "function" then
            return "BridgeQuestSurvivors not loaded"
        end
        return BridgeQuestSurvivors.status()
    end

    if cmd == "livingworldselftest" then
        if BridgeLivingWorld == nil or type(BridgeLivingWorld.selftest) ~= "function" then
            return "livingworldselftest: not loaded"
        end
        return BridgeLivingWorld.selftest()
    end

    if cmd == "theodoreselftest" then
        if BridgeTheodoreCompat == nil or type(BridgeTheodoreCompat.selftest) ~= "function" then
            return "BridgeTheodoreCompat not loaded"
        end
        return BridgeTheodoreCompat.selftest()
    end

    if cmd == "thecompat" then
        if BridgeTHECompat ~= nil and parts[3] == "status"
                and type(BridgeTHECompat.status) == "function" then
            return BridgeTHECompat.status()
        end
        if BridgeTHECompat == nil or type(BridgeTHECompat.selftest) ~= "function" then
            return "BridgeTHECompat not loaded"
        end
        return BridgeTHECompat.selftest()
    end

    if cmd == "sleepfix" then
        if BridgeSleep == nil then return "sleep not loaded" end
        return BridgeSleep.set(parts[3], parts[4])
    end

    if cmd == "guntalk" then
        if BridgeGunTalk == nil then return "guntalk not loaded" end
        local sub = parts[3] or "status"
        if sub == "selftest" then return BridgeGunTalk.selftest() end
        if sub == "audit" then return BridgeGunTalk.audit() end
        if sub ~= "status" then return "guntalk [status | selftest | audit]" end
        return string.format("guntalk band=%s group=%s %s",
            tostring(BridgeGunTalk.band()), tostring(BridgeGunTalk.group()), BridgeGunTalk.audit())
    end

    if cmd == "zsselftest" then
        if BridgeZScan == nil then return "zscan not loaded" end
        return BridgeZScan.selftest()
    end

    if cmd == "gunstate" then
        if BridgeGunfight == nil or type(BridgeGunfight.dump) ~= "function" then return "gunfight not loaded" end
        return BridgeGunfight.dump()
    end

    if cmd == "perf" then
        if BridgePerf == nil then return "perf not loaded" end
        if parts[3] == nil then return BridgePerf.statusText() end
        return BridgePerf.set(parts[3])
    end

    if cmd == "zscan" then
        if BridgeZScan == nil then return "zscan not loaded" end
        local sub = parts[3]
        if sub == nil or sub == "status" then return BridgeZScan.statusText() end
        if sub == "tags" then return BridgeZScan.tagsText() end
        if sub == "why" then return BridgeZScan.whyText(parts[4]) end
        if sub == "near" then return BridgeZScan.debugNear(parts[4], parts[5], parts[6]) end
        if sub == "trace" then return BridgeZScan.trace(parts[4], parts[5]) end
        if sub == "debug" then return BridgeZScan.setDebug(parts[4]) end
        if sub == "on" then return BridgeZScan.setOn(true) end
        if sub == "off" then return BridgeZScan.setOn(false) end
        if sub == "reset" then return BridgeZScan.reset() end
        if sub == "selftest" then return BridgeZScan.selftest() end
        return "zscan status|tags|why|near|trace|debug|on|off|reset|selftest"
    end

    if cmd == "homecache" then
        if BridgeHomeCache == nil then return "homecache not loaded" end
        local sub = parts[3]
        if sub == nil or sub == "status" then return BridgeHomeCache.statusText() end
        if sub == "reset" then return BridgeHomeCache.reset() end
        if sub == "selftest" then return BridgeHomeCache.selftest() end
        return "homecache status|reset|selftest"
    end

    if cmd == "light" then
        if BridgeLight == nil then return "light not loaded" end
        local sub = parts[3]
        if sub == nil or sub == "status" then return BridgeLight.statusText() end
        if sub == "selftest" then return BridgeLight.selftest() end
        return "light status|selftest"
    end

    if cmd == "sight" then
        if BridgeSight == nil then return "sight not loaded" end
        local sub = parts[3]
        if sub == nil or sub == "status" then return BridgeSight.statusText() end
        if sub == "selftest" then return BridgeSight.selftest() end
        return "sight status|selftest"
    end

    if cmd == "menu" then
        getCore():exitToMenu()
        return "exit to menu"
    end

    return "unknown command: " .. tostring(cmd)
end













































































































































































































































































































































































function Bridge.noFire(body)
    if Bridge.mortal or body == nil then return end
    pcall(function()
        if not body:isOnFire() then return end
        body:StopBurning()
        body:setOnFire(false)
        Bridge.fireOut = (Bridge.fireOut or 0) + 1
    end)
end







local noShootAt = setmetatable({}, { __mode = "k" })

local function noShootTick()
    if Bridge == nil then return end
    if type(Bridge.companionUpdateDue) == "function" then
        local gap = 1
        if type(Bridge.companionUpdateGap) == "function" then
            gap = tonumber(Bridge.companionUpdateGap()) or 1
        end
        if gap < 1 then gap = 1 end
        if not Bridge.companionUpdateDue(Bridge, "noShootNext", gap) then return end
    end
    Bridge.preTicks = (Bridge.preTicks or 0) + 1
    local tick = Bridge.tick or 0

    for z, e in pairs(Bridge.seen) do
        if z ~= Bridge.body and Bridge.time - (e.tick or -9999) <= 120 and noShootAt[z] ~= tick then
            noShootAt[z] = tick
            pcall(function()
                if z:isShootable() then z:setShootable(false) end
                if z:getBallisticsTarget() ~= nil then z:releaseBallisticsTarget() end
            end)
        end
    end
    if Bridge.mortal or not (Bridge.alive() and Bridge.kind == "zombie") then return end
    if noShootAt[Bridge.body] == tick then return end
    noShootAt[Bridge.body] = tick
    pcall(function()
        if Bridge.body:isShootable() then
            Bridge.preWas = (Bridge.preWas or 0) + 1
            Bridge.body:setShootable(false)
        end
    end)




    pcall(function()
        if Bridge.body:getBallisticsTarget() ~= nil then
            Bridge.body:releaseBallisticsTarget()
            Bridge.btOff = (Bridge.btOff or 0) + 1
        end
    end)
end
Bridge.noShootTick = noShootTick
Events.OnTickEvenPaused.Add(noShootTick)

local function noFireTick()
    if not (Bridge.alive() and Bridge.kind == "zombie") then return end
    local body = Bridge.body
    Bridge.noFire(body)
end
Events.OnTick.Add(noFireTick)




















Events.OnTick.Add(function()
    if Bridge.kind ~= "zombie" or Bridge.body == nil then return end
    Bridge.keepHidden(Bridge.body, "tick")
end)


local function eachCommand(handler)
    local reader = getFileReader(CFG.IN_FILE, false)
    if reader == nil then return end
    while true do
        local line = reader:readLine()
        if line == nil then reader:close() return end
        line = string.gsub(line, "^%s+", "")
        if line ~= "" then
            local num = tonumber(string.match(line, "^(%d+)"))
            if num ~= nil then
                if handler(num, line) == false then reader:close() return end
            end
        end
    end
end



function Bridge.skipOldCommands()
    local skipped = 0
    local ok, err = pcall(function()
        eachCommand(function(num)
            if num > Bridge.ack then Bridge.ack = num end
            skipped = skipped + 1
        end)
    end)
    if not ok then
        Bridge.result = "skip failed, will retry: " .. tostring(err)
        return
    end
    Bridge.skipped = true
    Bridge.result = "loaded, skipped " .. tostring(skipped) .. " old commands, ack=" .. tostring(Bridge.ack)
    log(Bridge.result)
    Bridge.writeState(false)
end

function Bridge.readCommands()

    if not Bridge.skipped then Bridge.skipOldCommands() return end
    if BridgeAgent ~= nil then pcall(BridgeAgent.poll) end if Bridge.cmdWaitUntil ~= nil and (Bridge.tick or 0) < Bridge.cmdWaitUntil then return end
    local ran = false
    local ok, err = pcall(function()
        eachCommand(function(num, line)
            if num > Bridge.ack then
                ran = true
                Bridge.ack = num
                local okRun, res = pcall(function() return Bridge.run(line) end)
                if not okRun then res = "error: " .. tostring(res) end
                Bridge.result = tostring(num) .. ": " .. tostring(res) if BridgeAgent ~= nil then BridgeAgent.result(num, res) end
                log("cmd " .. tostring(num) .. " -> " .. tostring(res))
                if Bridge.cmdWaitUntil ~= nil and (Bridge.tick or 0) < Bridge.cmdWaitUntil then return false end
            end
        end)
    end)
    if not ok then
        Bridge.result = "read failed: " .. tostring(err)
        ran = true
    end
    if ran and Bridge.lastWriteTick ~= Bridge.tick then Bridge.writeState(false) end
end



function Bridge.diagLines()
    local lines = {}
    local function add(k, v) lines[#lines + 1] = tostring(k) .. "=" .. tostring(v) end
    pcall(function()

        add("tick", Bridge.tick)
        add("ack", Bridge.ack)
        add("result", Bridge.result)
        pcall(function() add("kills", BridgeKills ~= nil and BridgeKills.count() or 0) end)
        add("follow", tostring(Bridge.follow))
        add("mode", Bridge.mode)
        pcall(function()
            local r = BridgeData.relOf(Bridge.store)
            add("rel", string.format("f=%d r=%d days=%d hours=%.1f gain=%d/%d", r.f, r.r, r.days, r.hours, r.gainF, r.gainR))
            add("social", BridgeSocial.info)
            add("moments", BridgeMoments.info)
            add("callout", BridgeCallout.info)
            add("mood", BridgeMood.info)
        end)
        add("pose", Bridge.pose and Bridge.pose.anim or "none")
        pcall(function() add("zscan", BridgeZScan.diagLine()) end)
        add("target", Bridge.target and string.format("%.1f %.1f %.0f", Bridge.target.x, Bridge.target.y, Bridge.target.z) or "none")

        pcall(function() add("car", BridgeCar.describe() .. (Bridge.store and Bridge.store.left and " left=1" or "")) end)

        if BridgeSeatPuppet ~= nil and type(BridgeSeatPuppet.diagLine) == "function" then
            pcall(function() add("seat_puppet", BridgeSeatPuppet.diagLine()) end)
        end
        if BridgeSeatPuppet ~= nil and type(BridgeSeatPuppet.offsetLines) == "function" then
            pcall(function()
                local list = BridgeSeatPuppet.offsetLines()
                if type(list) == "table" then
                    for _, l in ipairs(list) do lines[#lines + 1] = tostring(l) end
                end
            end)
        end

        add("outfit_guard", string.format("redressed=%d dressed_worn=%s", Bridge.engineRedress or 0, tostring(Bridge.dressedWorn)))

        local red = BridgeData.owner()
        if red ~= nil then
            pcall(function() add("red_wounds", BridgeHeal.describe(BridgeHeal.scan(red))) end)
            add("red_x", string.format("%.2f", red:getX()))
            add("red_y", string.format("%.2f", red:getY()))
            add("red_z", string.format("%.0f", red:getZ()))
            pcall(function() add("red_health", string.format("%.1f", red:getBodyDamage():getOverallBodyHealth())) end)
            pcall(function()
                local s = red:getStats()
                add("red_mood", string.format("bored=%.1f unhappy=%.1f stress=%.3f anger=%.3f pain=%.1f panic=%.1f",
                    s:get(CharacterStat.BOREDOM), s:get(CharacterStat.UNHAPPINESS), s:get(CharacterStat.STRESS),
                    s:get(CharacterStat.ANGER), s:get(CharacterStat.PAIN), s:get(CharacterStat.PANIC)))
            end)
            pcall(function() add("red_running", tostring(red:isRunning() or red:isSprinting())) end)
        else
            add("red_x", "none")
        end

        if Bridge.alive() then
            add("body_alive", 1)
            add("body_kind", tostring(Bridge.kind))
            add("body_x", string.format("%.2f", Bridge.body:getX()))
            add("body_y", string.format("%.2f", Bridge.body:getY()))
            add("body_z", string.format("%.0f", Bridge.body:getZ()))
            pcall(function() add("body_state", tostring(Bridge.body:getActionStateName())) end)
            pcall(function() add("body_bump", tostring(Bridge.body:getBumpType())) end)
            pcall(function() add("body_has_path", tostring(Bridge.body:hasPath())) end)
            pcall(function() add("body_useless", tostring(Bridge.body:isUseless())) end)
            pcall(function() add("sound", BridgeVoice.info(Bridge.body)) end)
            pcall(function() add("voice", BridgeData.voiceText(Bridge.store)) end)
            pcall(function() add("body_health", string.format("%.2f", Bridge.body:getHealth())) end)
            pcall(function()
                if BridgeExercise ~= nil then
                    add("ex_stamina", string.format("%.2f fatigue=%.3f cd_h=%.1f", 1 - BridgeExercise.fatigue(),
                        BridgeExercise.fatigue(), BridgeExercise.cooldownLeft(nil) or 0))
                    local c = BridgeExercise.count(Bridge.store)
                    add("ex_conditioning", string.format("%s sessions=%d mult=%.2f drain=%.2f combat=%s",
                        tostring(BridgeExercise.tierLabel(c)), c, BridgeExercise.mult(Bridge.store),
                        BridgeExercise.drainMult(Bridge.store), tostring(BridgeExercise.combatRecent())))
                end
            end)
            pcall(function()
                if BridgeTask == nil then return end
                if BridgeTask.exercisePhase ~= nil then
                    add("task_ex", string.format("phase=%s mirror=%s reps=%s", tostring(BridgeTask.exercisePhase),
                        tostring(BridgeTask.exerciseMirror), tostring(BridgeTask.exerciseReps)))
                end
            end)
            pcall(function()
                if BridgeSkills ~= nil then
                    add("skills", string.format("Fitness=L%d Strength=L%d",
                        BridgeSkills.level("Fitness"), BridgeSkills.level("Strength")))
                end
            end)
            pcall(function() add("body_shootable", tostring(Bridge.body:isShootable())) end)
            pcall(function() add("body_hands", tostring(Bridge.body:getPrimaryHandItem() and Bridge.body:getPrimaryHandItem():getFullType() or "none")) end)
            pcall(function()
                local s2 = Bridge.body:getSecondaryHandItem()
                add("body_hand2", tostring(s2 and s2:getFullType() or "none"))
            end)
            pcall(function()
                local names = {}
                local at = Bridge.body:getAttachedItems()
                for i = 0, at:size() - 1 do
                    local it = at:getItemByIndex(i)
                    names[#names + 1] = tostring(it and at:getLocation(it)) .. "=" .. tostring(it and it:getFullType())
                end
                add("body_attached", #names > 0 and table.concat(names, ",") or "none")
            end)
            pcall(function() add("body_car", tostring(Bridge.body:getVehicle() ~= nil)) end)
            pcall(function() add("red_car", tostring(red ~= nil and red:getVehicle() ~= nil)) end)
            pcall(function() add("body_items", Bridge.body:getInventory():getItems():size()) end)
            pcall(function() add("body_worn", BridgeInventory.wornList(Bridge.body)) end)
            pcall(function() add("body_invisible", tostring(Bridge.body:isInvisible())) end)
            pcall(function() add("body_outfit", tostring(Bridge.body:getOutfitName())) end)
            pcall(function() add("body_square_ok", tostring(Bridge.body:getSquare() ~= nil)) end)
            pcall(function() add("body_visuals", tostring(Bridge.body:getItemVisuals():size()) .. "/" .. tostring(BridgeInventory.visualCount)) end)
            add("body_walk", BridgeMove.walkType .. " x" .. tostring(BridgeMove.speed) .. " red_moving=" .. tostring(BridgeMove.redMoving) .. " restarts=" .. tostring(BridgeMove.restarts))
            add("body_pathing", tostring(BridgeMove.pathing))
            add("body_moving", tostring(BridgeMove.moving))
            add("path_result", BridgeMove.pathResult)
            pcall(function() add("nav", BridgeRoute.navInfo()) end)
            add("obstacle", BridgeMove.obstacle)
            pcall(function() add("doors", BridgeMove.doorInfo()) end)
            add("fight", tostring(BridgeFight.enabled) .. " " .. BridgeFight.state .. " " .. BridgeFight.info)
            pcall(function() add("gun", tostring(BridgeGunfight.assignedId ~= nil) .. " " .. tostring(BridgeGunfight.info)) end)
            add("task", tostring(BridgeTask ~= nil and BridgeTask.active) .. " " .. tostring(BridgeTask ~= nil and BridgeTask.kind)
                .. " " .. tostring(BridgeTask ~= nil and BridgeTask.phase) .. " " .. tostring(BridgeTask ~= nil and BridgeTask.info or "none"))
            if BridgeChores ~= nil and type(BridgeChores.statusText) == "function" then
                pcall(function() add("chores", BridgeChores.statusText()) end)
            end
            add("fight_target", BridgeFight.targetInfo)
            add("fight_fatigue", string.format("%.2f miss=%.0f crowd=%d", BridgeFight.fatigue or 0, BridgeFight.lastMiss or 0, BridgeFight.crowd or 0))
            add("fight_combat", tostring(BridgeData.combatOf(Bridge.store)) .. " passive=" .. tostring(BridgeFight.mode().passive == true)
                .. " assist_left=" .. tostring(math.max(0, (BridgeFight.playerFightUntil or 0) - (Bridge.time or 0))))
            pcall(function() add("fight_red_attack", "attacking=" .. tostring(red:isAttacking() == true) .. " lastHit=" .. tostring(red:getLastHitCharacter() ~= nil)) end)
            pcall(function() add("fight_near", BridgeFight.nearestInfo(Bridge.body)) end)

            pcall(function() add("heal_wait", tostring(BridgeHeal.waitWhy)) end)
            pcall(function() add("opt_redKit", tostring(BridgeData.optionOf(Bridge.store, "redKit"))) end)
            pcall(function() add("transfer_pending", tostring(BridgeInventory.pendingLogged) .. " " .. tostring(BridgeInventory.pendingWhy)) end)
            add("heal", BridgeHeal.state .. " " .. BridgeHeal.info)
            add("fire_out", tostring(Bridge.fireOut or 0))
            pcall(function() add("body_shoot", tostring(Bridge.body:isShootable())) end)
            add("pre_ticks", tostring(Bridge.preTicks or 0) .. "/" .. tostring(Bridge.preWas or 0))
            add("others_seen", tostring(Bridge.othersNear))
            add("body_seen", tostring(Bridge.bodySeen))
            add("panic_muted", tostring(Bridge.panicSaved ~= nil))
            add("scare", "stopped=" .. tostring(Bridge.scareStopped) .. " played=" .. tostring(Bridge.scareCount) .. " vol=" .. tostring(scareVolume()))
            pcall(function() add("red_visible_z", tostring(red:getStats():getNumVisibleZombies())) end)
            add("zombie_ticks", Bridge.zombieTicks)
            add("walk_60", string.format("%.2f", Bridge.walk60))
            add("red_60", string.format("%.2f", Bridge.red60))
            add("stuck", Bridge.stuckCount)
            add("engine_walk", string.format("%.2f", Bridge.engineWalk))
            add("held", tostring(Bridge.holdPos ~= nil))
            add("seat", BridgeMove.seatInfo or BridgeMove.seatText())
            pcall(function()
                local md = Bridge.store
                if md == nil then add("saved_items", "no store")
                else add("saved_items", tostring(BridgeItems.get(md) or "")) end
                if md == nil then add("items_cut", "0")
                else add("items_cut", tostring(md.cut or 0)) end
            end)
            if red ~= nil then
                add("dist", string.format("%.2f", dist2d(Bridge.body, red)))
            end
        else
            add("body_alive", 0)
        end

        pcall(function()
            local list = getCell():getZombieList()
            local near, mine = 0, 0
            if red ~= nil then
                for i = 0, list:size() - 1 do
                    local z = list:get(i)
                    local dx, dy = z:getX() - red:getX(), z:getY() - red:getY()
                    if math.sqrt(dx * dx + dy * dy) < 15 then
                        near = near + 1
                        if z:getVariableBoolean(CFG.BODY.VAR) then mine = mine + 1 end
                    end
                end
            end
            add("zombies_near", near)
            add("zombies_mine", mine)
            add("zombies_total", list:size())
        end)
        pcall(function() add("world", getWorld():getWorld()) end)

        if Bridge.mp then
            pcall(function()
                local md = Bridge.store
                local info = "no id"
                if md ~= nil and md.bodyId ~= nil then
                    info = "id=" .. tostring(md.bodyId) .. " not in client list, respawn asks=" .. tostring(Bridge.lostTries or 0)
                    local list = getCell():getZombieList()
                    for i = 0, list:size() - 1 do
                        local z = list:get(i)
                        if z ~= nil and z:getPersistentOutfitID() == md.bodyId then
                            local d = red and dist2d(z, red) or -1
                            info = string.format("found d=%.1f remote=%s marked=%s alive=%s", d,
                                tostring(z:isRemoteZombie()), tostring(z:getVariableBoolean(CFG.BODY.VAR)), tostring(z:isAlive()))
                            break
                        end
                    end
                end
                add("mp_body", info)
            end)
        end
        pcall(function() add("game_time", getGameTime():getTimeOfDay()) end)
        pcall(function() add("chat_ready", tostring(BridgeChat ~= nil and BridgeChat.ready)) end)
        pcall(function() add("chat_seq", tostring(BridgeChat and BridgeChat.seq or 0)) end)
        pcall(function()
            local own = BridgeChat ~= nil and BridgeChat.own == true
            local vis = false
            if BridgeChat ~= nil and BridgeChat.visible ~= nil then pcall(function() vis = BridgeChat.visible() == true end) end
            add("speech", string.format("shown=%s where=%s chat_own=%s chat_vis=%s grace=%s",
                tostring(Bridge.lastSpokeShown == true), tostring(Bridge.lastSpokeWhere or "none"),
                tostring(own), tostring(vis),
                tostring(Bridge.speechGraced() == true)) .. " " .. Bridge.speechInfo())
        end)
        pcall(function()
            local hex = ""
            if BridgeChat ~= nil and BridgeChat.toHex ~= nil then
                hex = BridgeChat.toHex(tostring(Bridge.lastSpokeText or ""))
            end
            if #hex > 160 then hex = string.sub(hex, 1, 160) .. "..." end
            add("last_line", hex)
        end)
        pcall(function()
            local cap = BridgeData.VISITED_MAX or 200
            local v = Bridge.store and Bridge.store.visited
            if type(v) ~= "table" then
                add("visited", "0/" .. tostring(cap) .. " told=0")
                add("places", "none")
                return
            end
            local keys, n, told = {}, 0, 0
            for k, e in pairs(v) do
                n = n + 1
                if e ~= nil and e.t then told = told + 1 end
                keys[#keys + 1] = k
            end
            table.sort(keys)
            add("visited", string.format("%d/%d told=%d", n, cap, told))
            local out = {}
            for i = 1, #keys do
                local e = v[keys[i]] or {}
                out[#out + 1] = string.format("%s:%s:%s:%s", tostring(keys[i]),
                    tostring(math.floor(tonumber(e.s) or 0)), (e.t and "1" or "0"), tostring(e.n or "?"))
            end
            add("places", #out > 0 and table.concat(out, ",") or "none")
        end)
        pcall(function()
            if BridgeCallout ~= nil and type(BridgeCallout.homeStatus) == "function" then
                add("home", BridgeCallout.homeStatus())
            end
        end)
        pcall(function()
            if BridgeMeet ~= nil and type(BridgeMeet.diagLine) == "function" then
                add("meet", BridgeMeet.diagLine())
            end
        end)
    end)
    return lines
end


function Bridge.diagCore()
    local lines = {}
    local function add(k, v) lines[#lines + 1] = tostring(k) .. "=" .. tostring(v) end
    pcall(function()
        add("tick", Bridge.tick)
        add("ack", Bridge.ack)
        add("result", Bridge.result)
        add("follow", tostring(Bridge.follow))
        add("mode", Bridge.mode)
        add("pose", Bridge.pose and Bridge.pose.anim or "none")
        add("target", Bridge.target and string.format("%.1f %.1f %.0f", Bridge.target.x, Bridge.target.y, Bridge.target.z) or "none")
        pcall(function() add("car", BridgeCar.describe()) end)
        local red = BridgeData.owner()
        if red ~= nil then
            pcall(function()
                add("red_x", string.format("%.2f", red:getX()))
                add("red_y", string.format("%.2f", red:getY()))
                add("red_z", string.format("%.0f", red:getZ()))
                add("red_health", string.format("%.1f", red:getBodyDamage():getOverallBodyHealth()))
            end)
        else
            add("red_x", "none")
        end
        if Bridge.alive() then
            add("body_alive", 1)
            add("body_kind", tostring(Bridge.kind))
            pcall(function()
                add("body_x", string.format("%.2f", Bridge.body:getX()))
                add("body_y", string.format("%.2f", Bridge.body:getY()))
                add("body_z", string.format("%.0f", Bridge.body:getZ()))
                add("body_state", tostring(Bridge.body:getActionStateName()))
                add("body_bump", tostring(Bridge.body:getBumpType()))
                add("body_health", string.format("%.2f", Bridge.body:getHealth()))
            end)
            add("body_pathing", tostring(BridgeMove.pathing))
            add("body_moving", tostring(BridgeMove.moving))
            add("path_result", BridgeMove.pathResult)
            add("fight", tostring(BridgeFight.enabled) .. " " .. tostring(BridgeFight.state) .. " " .. tostring(BridgeFight.info))
            pcall(function() add("gun", tostring(BridgeGunfight.assignedId ~= nil) .. " " .. tostring(BridgeGunfight.info)) end)
            pcall(function()
                add("task", tostring(BridgeTask ~= nil and BridgeTask.active) .. " "
                    .. tostring(BridgeTask ~= nil and BridgeTask.kind) .. " "
                    .. tostring(BridgeTask ~= nil and BridgeTask.phase) .. " "
                    .. tostring(BridgeTask ~= nil and BridgeTask.info or "none"))
            end)
            add("fight_target", BridgeFight.targetInfo)
            if red ~= nil then pcall(function() add("dist", string.format("%.2f", dist2d(Bridge.body, red))) end) end
        else
            add("body_alive", 0)
        end
    end)
    return lines
end


function Bridge.writeState(full)
    if not Bridge.bridgeOn then return end
    Bridge.lastWriteTick = Bridge.tick
    pcall(function()
        local lines = full and Bridge.diagLines() or Bridge.diagCore()
        local writer = getFileWriter(CFG.OUT_FILE, true, false)
        for i = 1, #lines do writer:write(lines[i] .. "\r\n") end
        writer:close()
    end)
end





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

function Bridge.ensurePresent()
    local red = BridgeData.owner()
    if red == nil then return end
    local okDead, deadRed = pcall(function() return red:isDead() end)
    if not okDead or deadRed then return end


    local complete = nil
    pcall(function() complete = red:getModData().SpawnSelectorComplete end)
    if Bridge.spawnSelectorStaging(red) then
        Bridge.ssComplete = complete
        Bridge.startTick = Bridge.time
        if Bridge.every(120) then log("companion waits: Spawn Selector staging area, zombies are removed there") end
        return
    end

    if complete == true and Bridge.ssComplete == false then Bridge.arrivalHoldStart("spawn point confirmed") end
    Bridge.ssComplete = complete
    if Bridge.arrivalHold ~= nil then
        local left = Bridge.arrivalHold - Bridge.nowMs()
        if left > 0 then
            Bridge.startTick = Bridge.time
            if Bridge.every(120) then
                log(string.format("companion waits: Spawn Selector removes zombies around the arrival point, %.1f s left", left / 1000))
            end
            return
        end
        Bridge.arrivalHold = nil

        Bridge.startTick = Bridge.time - CFG.APPEAR_DELAY
        log("Spawn Selector arrival safety is over: companion appears now")
    end


    local sqNow, sx, sy, sz = nil, -1, -1, -1
    pcall(function() sqNow = red:getCurrentSquare() end)
    if sqNow ~= nil then
        pcall(function() sx, sy, sz = sqNow:getX(), sqNow:getY(), sqNow:getZ() end)
        local w = Bridge.squareWatch
        if w == nil or w.sq ~= sqNow then
            local same = w ~= nil and w.x == sx and w.y == sy and w.z == sz
            Bridge.squareWatch = { sq = sqNow, x = sx, y = sy, z = sz, since = Bridge.time }
            if same then
                Bridge.startTick = Bridge.time
                if Bridge.every(120) then log("companion waits: the world under the player is being rebuilt") end
                return
            end
        end
    end
    if Bridge.startTick == nil then Bridge.startTick = Bridge.time return end

    if (Bridge.time - Bridge.startTick) < CFG.APPEAR_DELAY + (Bridge.spawnBackoff or 0) then return end



    local sq = nil
    pcall(function() sq = red:getCurrentSquare() end)
    if sq == nil then
        Bridge.startTick = Bridge.time
        if Bridge.every(120) then log("companion waits: player has no square yet") end
        return
    end

    local paused = false
    pcall(function() paused = UIManager.getSpeedControls():getCurrentGameSpeed() == 0 end)
    if paused then
        Bridge.startTick = Bridge.time
        if Bridge.every(120) then log("companion waits: game is paused") end
        return
    end


    local st = Bridge.store
    if st == nil or BridgeData.me() == nil or not BridgeData.wants(st) then return end
    if Bridge.alive() or Bridge.parked or Bridge.sleepParked ~= nil or Bridge.claimParked ~= nil or Bridge.respawnAt ~= nil
        or Bridge.spawnAsked ~= nil or Bridge.leaveAt ~= nil or Bridge.stash ~= nil then return end

    if Bridge.mp and (not Bridge.gotData or st.bodyId ~= nil or Bridge.released ~= nil) then return end



    if BridgeData.modeOf(st) ~= "follow" then
        local wx, wy, wz = st.waitX, st.waitY, st.waitZ
        if st.lastBodyX ~= nil and st.lastBodyY ~= nil then
            wx, wy, wz = st.lastBodyX, st.lastBodyY, st.lastBodyZ
        end
        if wx ~= nil then
            local dx, dy = red:getX() - wx, red:getY() - wy
            if math.sqrt(dx * dx + dy * dy) > CFG.HOME.NEAR or math.abs(red:getZ() - (wz or 0)) > 3 then return end
            Bridge.homeParked = false
            pcall(Bridge.dropLostBody)
            local res = Bridge.spawnZombie(wx, wy, wz)
            log("companion back at last place: " .. tostring(res))
            return
        end
    end

    if red:getVehicle() ~= nil then
        if Bridge.mode == "follow" then pcall(function() BridgeCar.markInside(red, "appears in his car") end) end
        return
    end
    Bridge.greetOnReveal = true
    pcall(Bridge.dropLostBody)
    local res = Bridge.spawnZombie()
    log("companion appears: " .. tostring(res))
end








CFG.LOST = {}
CFG.LOST.AFTER = 180
CFG.LOST.EXISTED = 600
CFG.LOST.RETRY = { 180, 300, 600 }





local function staleNear(spots, z, radius)
    if spots == nil or z == nil then return false end
    local x, y, zz = nil, nil, nil
    pcall(function() x, y, zz = z:getX(), z:getY(), z:getZ() end)
    if x == nil or y == nil then return false end
    for _, s in ipairs(spots) do
        local e = s.e
        if e.x ~= nil and e.y ~= nil and math.abs(zz - (e.z or 0)) < 1.0 then
            local dx, dy = x - e.x, y - e.y
            if math.sqrt(dx * dx + dy * dy) <= radius then return true end
        end
    end
    return false
end

local function staleRemove(z)
    if z == nil then return false end
    pcall(function() Bridge.unhumanize(z, true) end)
    pcall(function() z:removeFromSquare() end)
    pcall(function() z:removeFromWorld() end)
    return true
end

function Bridge.sweepStaleBodies(reason)
    if Bridge.mp then return 0 end
    local prev, spots = {}, {}
    pcall(function()
        prev, spots = BridgeData.prevIndex(Bridge.world and Bridge.world.players, BridgeData.prevNow())
    end)
    local n = 0
    local toRemove = {}
    pcall(function()
        local cell = getCell()
        if cell == nil then return end
        local list = cell:getZombieList()
        if list == nil then return end
        for i = 0, list:size() - 1 do
            local z = list:get(i)
            if z ~= nil and z ~= Bridge.body then
                local pid = zombieOutfitId(z)
                if pid ~= nil then
                    local marked = BridgeRemnant ~= nil
                        and BridgeRemnant.hasMark(pid) == true
                        and type(BridgeRemnant.isIssued) == "function"
                        and BridgeRemnant.isIssued(pid) == true
                    local candidate = marked or (prev[pid] ~= nil and staleNear(spots, z, 10))
                    if not candidate then
                        local mdFlag = false
                        local varBody = zombieBodyVar(z) == true
                        if not varBody then
                            pcall(function()
                                local md = z:getModData()
                                mdFlag = md ~= nil and md.notAloneBody == true
                            end)
                        end
                        local varSurvivor = false
                        if not mdFlag and not varBody then
                            pcall(function() varSurvivor = z:getVariableBoolean("SurvivorNPC") == true end)
                        end
                        candidate = mdFlag or varBody or varSurvivor
                    end
                    if candidate then
                        local bx, by, bz = 0, 0, 0
                        pcall(function() bx, by, bz = z:getX(), z:getY(), z:getZ() end)
                        local dead, foreign, dragged, reanim = false, false, false, false
                        pcall(function() dead = z:isDead() == true end)
                        pcall(function() foreign = BridgeData.foreign(z) == true end)
                        pcall(function() dragged = BridgeData.dragged(z) == true end)
                        pcall(function() reanim = z:isReanimatedPlayer() == true end)
                        if not dead and not foreign and not dragged and not reanim then
                            toRemove[#toRemove + 1] = { body = z, pid = pid, x = bx, y = by, z = bz }
                        end
                    end
                end
            end
        end
    end)
    for _, e in ipairs(toRemove) do
        if staleRemove(e.body) then
            n = n + 1
            if n == 1 then
                log(string.format("stale sweep %s: first body id=%s at %.1f %.1f %.0f",
                    tostring(reason), tostring(e.pid), e.x, e.y, e.z))
            end
        end
    end
    return n
end

CFG.STALE.ID_CAP = 256

local function pruneStaleIds()
    local ids = Bridge.staleIds
    if ids == nil then return end
    local n = 0
    for _ in pairs(ids) do n = n + 1 end
    if n <= CFG.STALE.ID_CAP then return end
    local cutoff = (Bridge.time or 0) - 3600
    for id, at in pairs(ids) do
        if (tonumber(at) or 0) < cutoff then
            ids[id] = nil
            n = n - 1
        end
    end
    while n > CFG.STALE.ID_CAP do
        local oldestId, oldestAt = nil, nil
        for id, at in pairs(ids) do
            local t = tonumber(at) or 0
            if oldestAt == nil or t < oldestAt then
                oldestId, oldestAt = id, t
            end
        end
        if oldestId == nil then break end
        ids[oldestId] = nil
        n = n - 1
    end
end

function Bridge.restartPass()
    if Bridge.mp then return 0 end
    local prev, spots = {}, {}
    pcall(function()
        prev, spots = BridgeData.prevIndex(Bridge.world and Bridge.world.players, BridgeData.prevNow())
    end)
    local seenBefore = Bridge.restartSeen or {}
    local seenNow = {}
    local active = {}
    for _, s in ipairs(spots) do
        local e = s.e
        if e.s == true then
            local loaded = false
            if e.x ~= nil and e.y ~= nil then
                pcall(function()
                    local cell = getCell()
                    if cell ~= nil then
                        loaded = cell:getGridSquare(math.floor(e.x), math.floor(e.y), math.floor(e.z or 0)) ~= nil
                    end
                end)
            end
            if loaded then active[#active + 1] = e end
        end
    end
    local best, bestD = {}, {}
    if #active > 0 then
        pcall(function()
            local cell = getCell()
            if cell == nil then return end
            local list = cell:getZombieList()
            if list == nil then return end
            for i = 0, list:size() - 1 do
                local z = list:get(i)
                if z ~= nil and z ~= Bridge.body then
                    local zx, zy, zz = nil, nil, nil
                    pcall(function() zx, zy, zz = z:getX(), z:getY(), z:getZ() end)
                    if zx ~= nil then
                        for k, e in ipairs(active) do
                            if math.abs(zz - (e.z or 0)) < 1.0 then
                                local dx, dy = zx - e.x, zy - e.y
                                local d = math.sqrt(dx * dx + dy * dy)
                                if d <= 1.5 and (bestD[k] == nil or d < bestD[k]) then
                                    best[k], bestD[k] = z, d
                                end
                            end
                        end
                    end
                end
            end
        end)
    end
    local n = 0
    local used = {}
    for k, e in ipairs(active) do
        local found = best[k]
        if found ~= nil and used[found] then found = nil end
        if found ~= nil then
            local dead, foreign, dragged, reanim = false, false, false, false
            pcall(function() dead = found:isDead() == true end)
            pcall(function() foreign = BridgeData.foreign(found) == true end)
            pcall(function() dragged = BridgeData.dragged(found) == true end)
            pcall(function() reanim = found:isReanimatedPlayer() == true end)
            if not dead and not foreign and not dragged and not reanim then
                local bx, by, bz = 0, 0, 0
                pcall(function() bx, by, bz = found:getX(), found:getY(), found:getZ() end)
                if staleRemove(found) then
                    n = n + 1
                    used[found] = true
                    e.s = nil
                    log(string.format("restart pass: removed body id=%s at %.1f %.1f %.0f",
                        tostring(e.pid), bx, by, bz))
                end
            end
        end
        if e.s == true then
            local seen = seenBefore[e] or Bridge.time
            if Bridge.time - seen >= 300 then
                e.s = nil
                log("restart note id=" .. tostring(e.pid) .. " expired without a body")
            else
                seenNow[e] = seen
            end
        end
    end
    Bridge.restartSeen = seenNow
    return n
end

function Bridge.dropStale(id, oid, x, y, z)
    local n = 0
    if id == nil and oid == nil and x == nil then return 0 end
    pcall(function()
        local list = getCell():getZombieList()
        if list == nil then return end
        local byId, byOid = {}, {}
        local best, bestD = nil, nil
        for i = 0, list:size() - 1 do
            local b = list:get(i)
            if b ~= nil and b ~= Bridge.body then
                local bid = nil
                pcall(function() bid = b:getPersistentOutfitID() end)
                if id ~= nil and bid == id then
                    byId[#byId + 1] = b
                else
                    local oidMatch = false
                    if oid ~= nil then
                        local boid = nil
                        pcall(function() boid = b:getOnlineID() end)
                        oidMatch = boid ~= nil and boid == oid
                        if oidMatch then byOid[#byOid + 1] = b end
                    end
                    if not oidMatch and x ~= nil and y ~= nil and z ~= nil then
                        local bx, by, bz = b:getX(), b:getY(), b:getZ()
                        if math.abs(bz - z) < 1.0 then
                            local dx, dy = bx - x, by - y
                            local d = math.sqrt(dx * dx + dy * dy)
                            if d <= 2 and (bestD == nil or d < bestD) then best, bestD = b, d end
                        end
                    end
                end
            end
        end
        local found = byId
        local how = "id"
        if #found == 0 then found = byOid; how = "oid" end
        if #found == 0 and best ~= nil then found = { best }; how = "position" end
        Bridge.companionCensus("stale sweep id=" .. tostring(id))
        for _, b in ipairs(found) do
            local bid, boid, alpha, remote, marked, bx, by, bz = -1, -1, -1, false, false, 0, 0, 0
            pcall(function() bid = b:getPersistentOutfitID() end)
            pcall(function() boid = b:getOnlineID() end)
            pcall(function() alpha = b:getAlpha(0) end)
            pcall(function() remote = b:isRemoteZombie() == true end)
            pcall(function() marked = b:getVariableBoolean(CFG.BODY.VAR) == true end)
            pcall(function() bx, by, bz = b:getX(), b:getY(), b:getZ() end)
            log(string.format("stale remove match=%s want id=%s oid=%s at=%s,%s,%s got id=%s oid=%s at %d,%d,%d alpha=%.2f remote=%s current=%s marked=%s",
                how, tostring(id), tostring(oid), tostring(x), tostring(y), tostring(z),
                tostring(bid), tostring(boid), math.floor(bx), math.floor(by), math.floor(bz),
                alpha, tostring(remote), tostring(b == Bridge.body), tostring(marked)))
            pcall(function() b:setUseless(true) end)
            pcall(function() b:setNoTeeth(true) end)
            pcall(function() b:setTarget(nil) end)
            pcall(function() b:clearAggroList() end)
            pcall(function() Bridge.unhumanize(b, true) end)
            pcall(function() b:removeFromSquare() end)
            pcall(function() b:removeFromWorld() end)
            pcall(function() if Bridge.seen ~= nil then Bridge.seen[b] = nil end end)
            pcall(function()
                if BridgeFight ~= nil then
                    if BridgeFight.target == b then
                        BridgeFight.target = nil
                        BridgeFight.state = "idle"
                    end
                    if BridgeFight.blacklist ~= nil then BridgeFight.blacklist[b] = nil end
                end
            end)
            n = n + 1
        end
        pcall(function()
            if BridgeZS ~= nil then BridgeZS.invalidate("cell") end
        end)
    end)
    return n
end

function Bridge.bodyInClientList(id)
    if id == nil then return false end
    local found = false
    pcall(function()
        local list = getCell():getZombieList()
        for i = 0, list:size() - 1 do
            local z = list:get(i)
            if z ~= nil and z:getPersistentOutfitID() == id then found = true break end
        end
    end)
    return found
end


function Bridge.companionBodies()
    local out = {}
    pcall(function()
        local list = getCell():getZombieList()
        if list == nil then return end
        for i = 0, list:size() - 1 do
            local z = list:get(i)
            if z ~= nil then
                local mine = false
                pcall(function() mine = z:getVariableBoolean(CFG.BODY.VAR) == true end)
                if mine then
                    local rec = { z = z, id = -1, oid = -1, alpha = -1, x = 0, y = 0, zz = 0,
                        remote = false, current = z == Bridge.body }
                    pcall(function() rec.id = z:getPersistentOutfitID() end)
                    pcall(function() rec.oid = z:getOnlineID() end)
                    pcall(function() rec.alpha = z:getAlpha(0) end)
                    pcall(function() rec.x, rec.y, rec.zz = z:getX(), z:getY(), z:getZ() end)
                    pcall(function() rec.remote = z:isRemoteZombie() == true end)
                    out[#out + 1] = rec
                end
            end
        end
    end)
    return out
end


function Bridge.companionCensus(tag)
    local list = Bridge.companionBodies()
    local parts = {}
    for i = 1, #list do
        local b = list[i]
        parts[#parts + 1] = string.format("%s%d id=%s oid=%s at %d,%d,%d a=%.2f%s",
            b.current and "*" or "", i, tostring(b.id), tostring(b.oid),
            math.floor(b.x), math.floor(b.y), math.floor(b.zz), b.alpha,
            b.remote and " remote" or "")
    end
    log(string.format("companion bodies %s: %d%s", tostring(tag), #list,
        #parts > 0 and (" | " .. table.concat(parts, " | ")) or ""))
    return list
end

local function lostReset()
    Bridge.lostId, Bridge.lostSince, Bridge.lostCall = nil, nil, nil
end

function Bridge.lostBodyCheck()
    local st = Bridge.store
    if not Bridge.mp or not Bridge.gotData or st == nil or st.bodyId == nil or not BridgeData.wants(st) then lostReset() return end

    if Bridge.alive() or Bridge.parked or Bridge.sleepParked ~= nil or Bridge.claimParked ~= nil or Bridge.leaveAt ~= nil
        or Bridge.released ~= nil or Bridge.respawnAt ~= nil or Bridge.stash ~= nil then lostReset() return end
    local red = BridgeData.owner()
    if red == nil then lostReset() return end
    local away = true
    pcall(function() away = red:isDead() or red:getVehicle() ~= nil or red:isAsleep() end)
    if away then lostReset() return end
    local waiting = BridgeData.modeOf(st) ~= "follow" and st.waitX ~= nil
    if waiting then

        local dx, dy = red:getX() - st.waitX, red:getY() - st.waitY
        if math.sqrt(dx * dx + dy * dy) > CFG.HOME.NEAR or math.abs(red:getZ() - (st.waitZ or 0)) > 3 then lostReset() return end
    end
    if Bridge.bodyInClientList(st.bodyId) then
        local marked = false
        local haveBody = Bridge.body ~= nil
        if haveBody then
            pcall(function() marked = Bridge.body:getVariableBoolean(CFG.BODY.VAR) == true end)
        end
        if marked or not haveBody then lostReset() return end
    end
    if Bridge.lostId ~= st.bodyId then
        Bridge.lostId = st.bodyId
        Bridge.lostSince = Bridge.time

        if Bridge.askedNext then Bridge.askedId, Bridge.askedNext = st.bodyId, nil end



        local asked = Bridge.askedId ~= nil and Bridge.askedId == st.bodyId
        local after = (asked or Bridge.newLifePending == true) and CFG.LOST.AFTER or CFG.LOST.EXISTED
        Bridge.lostNext = math.max(Bridge.lostNext or 0, Bridge.time + after)
    end



    if Bridge.lostCall then
        Bridge.lostCall = nil
        Bridge.lostNext = math.max(Bridge.time, (Bridge.lostSince or Bridge.time) + CFG.LOST.AFTER)
    end
    if Bridge.time < Bridge.lostNext then return end
    pcall(function()
        local marked = false
        if Bridge.body ~= nil then marked = Bridge.body:getVariableBoolean(CFG.BODY.VAR) == true end
        log(string.format("lostBodyCheck: id=%s alive=%s inList=%s marked=%s lostSince=%s lostTries=%s",
            tostring(st.bodyId), tostring(Bridge.alive()), tostring(Bridge.bodyInClientList(st.bodyId)),
            tostring(marked), tostring(Bridge.lostSince), tostring(Bridge.lostTries)))
    end)
    Bridge.lostTries = (Bridge.lostTries or 0) + 1
    Bridge.lostNext = Bridge.time + CFG.LOST.RETRY[math.min(Bridge.lostTries, #CFG.LOST.RETRY)]
    local x, y, z
    if waiting then
        x, y, z = math.floor(st.waitX), math.floor(st.waitY), math.floor(st.waitZ or 0)
    else
        local rx, ry, rz = math.floor(red:getX()), math.floor(red:getY()), math.floor(red:getZ())
        x, y, z = Bridge.spawnSpot(rx, ry, rz, true)
        if x == nil then x, y, z = rx + 1, ry + 1, rz end
    end
    local loaded = false
    pcall(function() loaded = getCell():getGridSquare(x, y, z) ~= nil end)
    log(string.format("body id=%s not driven for %.1f s, respawn ask %d at %d %d %d (square loaded=%s)",
        tostring(st.bodyId), (Bridge.time - Bridge.lostSince) / 60, Bridge.lostTries, x, y, z, tostring(loaded)))
    Bridge.companionCensus("lost " .. tostring(st.bodyId) .. " ask " .. tostring(Bridge.lostTries))
    Bridge.spawnAsked = Bridge.time
    Bridge.askedNext = true

    Bridge.staleIds = Bridge.staleIds or {}
    Bridge.staleIds[st.bodyId] = Bridge.time
    pruneStaleIds()

    pcall(function() sendClientCommand(red, "Bridge", "respawn", { id = st.bodyId, x = x, y = y, z = z, n = Bridge.lostTries,
        newLife = Bridge.newLifePending == true or nil }) end)
end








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

function Bridge.pullOnTeleport(red)
    red = red or BridgeData.owner()
    if red == nil then
        Bridge.redAt = nil
        return
    end
    local x, y = red:getX(), red:getY()
    local at = Bridge.redAt
    local px, py = nil, nil
    if at ~= nil then
        px, py = at.x, at.y
    else
        at = {}
        Bridge.redAt = at
    end
    at.x, at.y = x, y
    if px == nil then return end
    local dx, dy = x - px, y - py
    local d2 = dx * dx + dy * dy

    if d2 >= CFG.TELEPORT.JUMP * CFG.TELEPORT.JUMP and Bridge.spawnSelectorStagingAt(px, py) then
        Bridge.arrivalHoldStart("teleport from the Spawn Selector staging area")
    end
    if BridgeHorse ~= nil and type(BridgeHorse.blocksFollow) == "function" and BridgeHorse.blocksFollow() then return end
    if not Bridge.alive() or Bridge.kind ~= "zombie" then return end


    local far = false
    pcall(function()
        local bx, by = Bridge.body:getX() - x, Bridge.body:getY() - y
        far = bx * bx + by * by > CFG.TELEPORT.FAR * CFG.TELEPORT.FAR
    end)
    if d2 < CFG.TELEPORT.JUMP * CFG.TELEPORT.JUMP and not far then return end


    if Bridge.mode ~= "follow" then
        Bridge.parkAtHome()
        return
    end
    pcall(function() Bridge.saveOutfit() end)
    Bridge.despawn()
    Bridge.startTick = Bridge.time
    Bridge.result = "player jumped, body pulled"
    log(string.format("teleport: player jumped %.0f tiles (far=%s), body pulled", math.sqrt(d2), tostring(far)))
end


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

-- True while the player is climbing through a window or over a fence. Unlike
-- Bridge.climbSignal (rope/ladder only) this covers the barrier climbs that
-- leave her standing on the far tile.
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

function Bridge.floorPullTick(red)
    red = red or BridgeData.owner()
    if red == nil then
        Bridge.floorPull, Bridge.floorMismatchSince = nil, nil
        Bridge.zPrev, Bridge.xyPrev = nil, nil
        return
    end

    local z, x, y = red:getZ(), red:getX(), red:getY()
    local prevZ = Bridge.zPrev
    local prevX = Bridge.xyPrev and Bridge.xyPrev.x or nil
    local prevY = Bridge.xyPrev and Bridge.xyPrev.y or nil
    local now = Bridge.tick
    local sig = Bridge.climbSignal(red)
    local pull = Bridge.floorPull

    if sig ~= nil then
        if pull == nil then
            local due = Bridge.ladderNearAt == nil or now >= Bridge.ladderNearAt
            if due then
                Bridge.ladderNearAt = now + CFG.LADDER.RETRY
                local hasLadder = false
                pcall(function()
                    hasLadder = BridgeLadder.near(prevX or x, prevY or y, prevZ or z, z)
                end)
                if sig == "rope" or hasLadder then
                    pull = {
                        fromZ = prevZ or z,
                        fromX = prevX or x,
                        fromY = prevY or y,
                        kind = hasLadder and "ladder" or "sheet rope",
                        seenAt = now,
                        endedAt = nil,
                        lastTryAt = nil,
                        failedLogged = nil,
                    }
                    Bridge.floorPull = pull
                    Bridge.ladderNearAt = nil
                    log(string.format("vertical: %s climb, z%.2f -> z%.2f (ladder evidence %s)",
                        pull.kind, pull.fromZ, z, tostring(hasLadder)))
                end
            end
        else
            pull.seenAt = now
            pull.endedAt = nil
        end
        Bridge.zPrev = z
        local prev = Bridge.xyPrev
        if prev == nil then prev = {} Bridge.xyPrev = prev end
        prev.x, prev.y = x, y
        return
    end

    Bridge.ladderNearAt = nil
    pull = Bridge.floorPull
    if pull == nil and prevZ ~= nil and math.abs(z - prevZ) >= 0.9 then
        local hasLadder = false
        pcall(function()
            hasLadder = BridgeLadder.near(prevX or x, prevY or y, prevZ, z)
        end)
        if hasLadder then
            pull = {
                fromZ = prevZ,
                fromX = prevX or x,
                fromY = prevY or y,
                kind = "ladder",
                seenAt = now,
                endedAt = now,
                lastTryAt = nil,
                failedLogged = nil,
            }
            Bridge.floorPull = pull
            log(string.format("vertical: ladder floor jump, z%.2f -> z%.2f", prevZ, z))
        end
    end

    if Bridge.floorPull == nil then
        local body = Bridge.body
        local mismatch = false
        local bodyZ = nil
        if body ~= nil and Bridge.mode == "follow" and Bridge.drivable() then
            pcall(function() bodyZ = body:getZ() end)
            mismatch = bodyZ ~= nil and math.abs(z - bodyZ) >= 0.9
        end
        local stairs = false
        if mismatch then
            pcall(function()
                stairs = Bridge.onStairs(red:getCurrentSquare())
                    or Bridge.onStairs(body:getCurrentSquare())
            end)
        end
        if mismatch and not stairs and (Bridge.walk60 or 0) < CFG.MISMATCH.STILL then
            if Bridge.floorMismatchSince == nil then
                Bridge.floorMismatchSince = now
                if Bridge.verbose then
                    log(string.format("vertical: mismatch start z=%.2f bodyZ=%.2f stairs=%s walk60=%.2f",
                        z, bodyZ or -1, tostring(stairs), Bridge.walk60 or 0))
                end
            end
            if now - Bridge.floorMismatchSince >= CFG.MISMATCH.TICKS then
                local route, down, ladder = nil, nil, nil
                pcall(function()
                    if BridgeLadder ~= nil and type(BridgeLadder.findRoute) == "function" then
                        route, down, ladder = BridgeLadder.findRoute(body, math.floor(z))
                    end
                end)
                if route ~= nil then
                    Bridge.floorPull = {
                        fromZ = body:getZ(),
                        fromX = body:getX(),
                        fromY = body:getY(),
                        kind = "ladder",
                        down = down,
                        route = route,
                        ladder = ladder,
                        seenAt = now,
                        endedAt = now,
                        lastTryAt = nil,
                        failedLogged = nil,
                    }
                    log(string.format("vertical: floor mismatch for %d ticks, ladder route down=%s (z=%.2f bodyZ=%.2f)",
                        CFG.MISMATCH.TICKS, tostring(down), z, bodyZ or -1))
                else
                    Bridge.floorPull = {
                        fromZ = body:getZ(),
                        fromX = body:getX(),
                        fromY = body:getY(),
                        kind = "floor",
                        seenAt = now,
                        endedAt = now,
                        lastTryAt = nil,
                        failedLogged = nil,
                    }
                    log(string.format("vertical: floor mismatch for %d ticks, pulling her (z=%.2f bodyZ=%.2f stairs=%s walk60=%.2f)",
                        CFG.MISMATCH.TICKS, z, bodyZ or -1, tostring(stairs), Bridge.walk60 or 0))
                end
                Bridge.floorMismatchSince = nil
            end
        else
            Bridge.floorMismatchSince = nil
        end
    else
        Bridge.floorMismatchSince = nil
    end

    pull = Bridge.floorPull
    if pull ~= nil then
        if pull.endedAt == nil then pull.endedAt = now end
        if now - pull.endedAt >= CFG.CLIMB.GRACE then
            if math.abs(z - pull.fromZ) < 0.9 then
                Bridge.floorPull = nil
            elseif now - pull.seenAt > CFG.MAX_PENDING then
                Bridge.floorPull = nil
                log("vertical: pull timed out")
            elseif Bridge.mode ~= "follow" and Bridge.mode ~= "wait" then
                Bridge.floorPull = nil
            elseif Bridge.mode == "wait" then
            elseif BridgeTask ~= nil and BridgeTask.active == true then
                Bridge.floorPull = nil
            elseif BridgeCar ~= nil and BridgeCar.busy() then
                Bridge.floorPull = nil
            else
                local playerReady = false
                pcall(function()
                    local moving = red:isPlayerMoving() == true
                    local inCar = red:getVehicle() ~= nil
                    local onStairs = Bridge.onStairs(red:getCurrentSquare())
                    playerReady = prevZ ~= nil and math.abs(z - prevZ) < 0.05
                        and not inCar and not onStairs
                        and (pull.kind == "ladder" or not moving)
                end)
                if not playerReady and not pull.settleLogged then
                    pull.settleLogged = true
                    log("vertical: waiting for player to finish the climb")
                elseif playerReady then
                    pull.settleLogged = nil
                end
                if playerReady and Bridge.autoTeleportAllowed() and Bridge.drivable()
                    and BridgeMove.cross == nil and BridgeMove.pendingClimb == nil then
                    if pull.lastTryAt == nil or now - pull.lastTryAt >= CFG.PULL_RETRY then
                        pull.lastTryAt = now
                        local handled = false
                        if pull.kind == "ladder" then
                            pcall(function() handled = BridgeLadder.tryFollowClimb(red, z, pull) == true end)
                        end
                        if not handled then
                            local result = Bridge.teleportToRed()
                            if result == "teleported" then
                                if pull.kind ~= "floor"
                                    and BridgeCallout ~= nil and type(BridgeCallout.climb) == "function" then
                                    pcall(function()
                                        BridgeCallout.climb(z >= pull.fromZ and "up" or "down")
                                    end)
                                end
                                Bridge.floorPull = nil
                                Bridge.floorMismatchSince = nil
                                if BridgeRoute ~= nil then BridgeRoute.reset() end
                            elseif not pull.failedLogged then
                                pull.failedLogged = true
                                log("vertical: pull failed: " .. tostring(result))
                            end
                        end
                    end
                end
            end
        end
    end

    Bridge.zPrev = z
    local prev = Bridge.xyPrev
    if prev == nil then prev = {} Bridge.xyPrev = prev end
    prev.x, prev.y = x, y
end


function Bridge.parkAtHome()
    if BridgeHorse ~= nil and type(BridgeHorse.blocksFollow) == "function" and BridgeHorse.blocksFollow() then return end
    if not Bridge.alive() or Bridge.kind ~= "zombie" or Bridge.mode == "follow" then return end
    local red = BridgeData.owner()
    if red == nil or dist2d(Bridge.body, red) <= CFG.HOME.FAR then return end
    local st = Bridge.store
    if st ~= nil and st.waitX == nil then
        st.waitX, st.waitY, st.waitZ = Bridge.body:getX(), Bridge.body:getY(), Bridge.body:getZ()
    end
    Bridge.saveOutfit()
    Bridge.homeParked = true
    Bridge.despawn()
    Bridge.result = "companion waits, player far"
    log(Bridge.result)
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

function Bridge.driveStart(route, gait)
    local red = BridgeData.owner()
    if red == nil then return "no player" end
    if route == "stop" then
        Bridge.drive = nil
        pcall(function() ISTimedActionQueue.clear(red) end)
        pcall(function() red:setRunning(false) red:setSneaking(false) end)
        return "drive stopped"
    end
    local items = CFG.DRIVE_ROUTES[route or ""]
    if route == "room" then


        local sq = red:getCurrentSquare()
        local building = sq and sq:getBuilding()
        if building == nil then return "drive room: stand inside a building" end
        local cell, z = getCell(), math.floor(red:getZ())
        local free = {}
        for dx = -8, 8 do
            for dy = -8, 8 do
                local s2 = cell:getGridSquare(math.floor(red:getX()) + dx, math.floor(red:getY()) + dy, z)
                if s2 ~= nil and s2:getBuilding() == building and s2:isFree(false) then
                    free[#free + 1] = { s2:getX() + 0.5 - red:getX(), s2:getY() + 0.5 - red:getY() }
                end
            end
        end
        if #free < 6 then return "drive room: too few free squares " .. #free end
        items = {}
        local px, py = 0, 0
        for i = 1, 10 do
            local pick = nil
            for try = 1, 40 do
                local c = free[ZombRand(#free) + 1]
                if (c[1] - px) ^ 2 + (c[2] - py) ^ 2 >= 9 then pick = c break end
            end
            if pick == nil then break end
            items[#items + 1] = { pick[1], pick[2] }
            px, py = pick[1], pick[2]
        end
        items[#items + 1] = { pause = 90 }
    end
    if items == nil then return "drive line|startstop|zigzag|circle|uturn|room walk|run|sneak | drive stop" end
    gait = gait or "walk"
    Bridge.drive = { items = items, idx = 1, gait = gait, ox = red:getX(), oy = red:getY(), oz = red:getZ(),
                     started = false, wait = 0, startTick = Bridge.tick }
    log("drive " .. route .. " " .. gait .. " from " .. string.format("%.1f %.1f", red:getX(), red:getY()))
    return "drive " .. route .. " " .. gait
end

function Bridge.driveStep()
    local dr = Bridge.drive
    if dr == nil then return end
    local red = BridgeData.owner()
    if red == nil then Bridge.drive = nil return end
    local item = dr.items[dr.idx]
    if item == nil then
        pcall(function() red:setRunning(false) red:setSneaking(false) end)
        log("drive done in " .. tostring(Bridge.tick - dr.startTick) .. " ticks")
        Bridge.drive = nil
        return
    end
    pcall(function()
        red:setSneaking(dr.gait == "sneak")
        red:setRunning(dr.gait == "run" and item.pause == nil)
    end)
    if item.pause ~= nil then
        dr.wait = dr.wait + 1
        if dr.wait >= item.pause then dr.idx, dr.wait, dr.started = dr.idx + 1, 0, false end
        return
    end
    if not dr.started then
        local ok, err = pcall(function()
            ISTimedActionQueue.add(ISPathFindAction:pathToLocationF(red, dr.ox + item[1], dr.oy + item[2], dr.oz))
        end)
        if not ok then
        if Bridge.warnReady("drive", 10) then warn("drive failed: " .. tostring(err)) end
        Bridge.drive = nil
        return
    end
        dr.started, dr.wait = true, 0
        return
    end
    dr.wait = dr.wait + 1
    local busy = true
    pcall(function() busy = ISTimedActionQueue.isPlayerDoingAction(red) end)

    if (not busy and dr.wait > 5) or dr.wait > 1200 then
        dr.idx, dr.wait, dr.started = dr.idx + 1, 0, false
    end
end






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

function Bridge.stuckDiagnostics()
    local parts = {}
    local function add(k, v) parts[#parts + 1] = tostring(k) .. "=" .. tostring(v) end
    local body = Bridge.body
    local red = nil
    pcall(function() red = BridgeData ~= nil and BridgeData.owner() or nil end)
    local bx, by, bz = nil, nil, nil
    pcall(function() if body ~= nil then bx, by, bz = body:getX(), body:getY(), body:getZ() end end)
    if bx ~= nil then add("pos", string.format("%.2f,%.2f,%.2f", bx, by, bz or 0)) end
    if red ~= nil then
        local rx, ry, rz = nil, nil, nil
        pcall(function() rx, ry, rz = red:getX(), red:getY(), red:getZ() end)
        if rx ~= nil then
            add("red", string.format("%.2f,%.2f,%.2f", rx, ry, rz or 0))
            if bx ~= nil then
                add("d", string.format("%.2f", math.sqrt((bx - rx) ^ 2 + (by - ry) ^ 2)))
            end
        end
    end
    local st, bump = "", ""
    pcall(function() if body ~= nil then st = tostring(body:getActionStateName()) end end)
    pcall(function() if body ~= nil then bump = tostring(body:getBumpType()) end end)
    add("st", st)
    add("bump", bump)
    if BridgeMove ~= nil then
        add("pathResult", BridgeMove.pathResult)
        add("obstacle", BridgeMove.obstacle)
        add("pathing", BridgeMove.pathing)
        add("moving", BridgeMove.moving)
        add("steering", BridgeMove.steering)
        local g = BridgeMove.goal
        if g ~= nil then
            add("goal", string.format("%.2f,%.2f", tonumber(g.x) or 0, tonumber(g.y) or 0))
            if bx ~= nil then
                add("goalD", string.format("%.2f",
                    math.sqrt(((tonumber(g.x) or bx) - bx) ^ 2 + ((tonumber(g.y) or by) - by) ^ 2)))
            end
            if body ~= nil and type(BridgeMove.aheadText) == "function" then
                local ahead = nil
                pcall(function() ahead = BridgeMove.aheadText(body, g.x, g.y) end)
                if ahead ~= nil then add("ahead", ahead) end
            end
        else
            add("goal", "nil")
        end
        local F = BridgeMove.follow
        if F ~= nil then
            add("fkind", F.kind)
            add("fstuck", F.stuck)
            add("fpathUntil", F.pathUntil)
            add("fnavHold", F.navHoldUntil)
            add("fnavStatus", F.navStatus)
            add("fnavReason", F.navReason)
            if F.nav ~= nil then add("fpathFails", F.nav.pathFails) end
            local at = F.stuckAt
            if at ~= nil then
                add("fstuckAt", string.format("%.2f,%.2f,t%.1f,leave%.1f",
                    at.x or 0, at.y or 0, at.tick or 0, at.leave or 0))
            end
        end
    end
    add("walk60", Bridge.walk60)
    add("red60", Bridge.red60)
    add("engineWalk", Bridge.engineWalk)
    add("stuckCount", Bridge.stuckCount)
    if BridgeFight ~= nil then
        add("fight", BridgeFight.state)
        add("fightTarget", BridgeFight.target ~= nil)
    end
    if BridgeGunfight ~= nil then
        add("gun", BridgeGunfight.state)
        add("gunTarget", BridgeGunfight.target ~= nil)
        add("drawn", BridgeGunfight.drawn)
    end
    if BridgeTask ~= nil then add("task", BridgeTask.active) end
    if BridgeCar ~= nil and type(BridgeCar.busy) == "function" then
        local b = false
        pcall(function() b = BridgeCar.busy() end)
        add("car", b)
    end
    add("t", Bridge.time)
    add("tick", Bridge.tick)
    return table.concat(parts, " ")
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
            local reader = getFileReader(CFG.VERBOSE_FILE, false)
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
            local reader = getFileReader(CFG.IN_FILE, false)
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

Bridge.skipOldCommands()











CFG.CLAIM_WAIT = 180



local function claimRect(square)
    local def = nil
    pcall(function() def = square:getBuilding():getDef() end)
    if def == nil then return nil end
    return def:getX() - 2, def:getY() - 2, def:getX2() + 2, def:getY2() + 2
end





function Bridge.claimBlockers(square, playerObj)
    local x1, y1, x2, y2 = claimRect(square)
    if x1 == nil then return nil, 0, 0, {} end
    local function inside(o)
        local x, y = o:getX(), o:getY()
        return x >= x1 and x < x2 and y >= y1 and y < y2
    end
    local mine, others, companions, strays = false, 0, 0, {}
    local cx, cy = (x1 + x2) / 2, (y1 + y2) / 2
    local halfDiag = math.sqrt(((x2 - x1) / 2) ^ 2 + ((y2 - y1) / 2) ^ 2)
    pcall(function()
        local list = nil
        if BridgeZScan ~= nil and type(BridgeZScan.near) == "function" then
            list = BridgeZScan.near(cx, cy, halfDiag + 0.5, { tag = "claim.blockers" })
        end
        if list == nil then list = getCell():getZombieList() end
        if list == nil then return end
        for i = 0, list:size() - 1 do
            local z = list:get(i)
            if z ~= nil and inside(z) and not (BridgeSeatPuppet ~= nil and type(BridgeSeatPuppet.is) == "function"
                    and BridgeSeatPuppet.is(z)) then
                local own = z == Bridge.body
                if not own and Bridge.store ~= nil and Bridge.store.bodyId ~= nil then
                    pcall(function() own = z:getPersistentOutfitID() == Bridge.store.bodyId end)
                end
                if own then mine = true
                elseif Bridge.isCompanion(z) then
                    companions = companions + 1
                    local s = Bridge.strays[z]
                    if s ~= nil and #strays < 20 then strays[#strays + 1] = s.pid end
                else others = others + 1 end
            end
        end
    end)
    pcall(function()
        local list = getOnlinePlayers()
        for i = 0, list:size() - 1 do
            local p = list:get(i)
            if p ~= nil and p ~= playerObj and inside(p) then others = others + 1 end
        end
    end)
    return mine, others, companions, strays
end

local function trim(s) return (tostring(s):gsub("^%s+", ""):gsub("%s+$", "")) end


function Bridge.claimMenuFix(playerNum, context, worldobjects, test)
    if test or not Bridge.mp or Bridge.claimParked ~= nil then return end
    local opt = context:getOptionFromName(getText("ContextMenu_SafehouseClaim"))
    if opt == nil or not opt.notAvailable or opt.toolTip == nil then return end

    if trim(opt.toolTip.description) ~= trim(getText("IGUI_Safehouse_SomeoneInside")) then return end
    local mine, others, companions = Bridge.claimBlockers(opt.param1, getSpecificPlayer(opt.param2))
    mine = mine == true and Bridge.alive()
    if others > 0 or not (mine or (companions or 0) > 0) then
        log(string.format("claim: building busy, her=%s others=%d companions=%d, left to the game", tostring(mine), others,
            companions or 0))
        return
    end
    opt.notAvailable = false
    opt.toolTip = nil
    opt.onSelect = Bridge.claimSafehouse
    log(string.format("claim: only companions in the building (hers=%s, others' %d), claim option enabled", tostring(mine),
        companions or 0))
end


function Bridge.claimSafehouse(worldobjects, square, player)
    local body = Bridge.body
    if not Bridge.mp or Bridge.claimParked ~= nil then
        return ISWorldObjectContextMenu.onTakeSafeHouse(worldobjects, square, player)
    end


    local x1, y1, x2, y2 = claimRect(square)
    local mine, _, companions, strays = Bridge.claimBlockers(square, getSpecificPlayer(player))

    local own = mine == true and Bridge.alive() and body ~= nil
    if not own and (companions or 0) == 0 then
        return ISWorldObjectContextMenu.onTakeSafeHouse(worldobjects, square, player)
    end
    Bridge.claimParked = { square = square, player = player, since = Bridge.time, own = own,
        wait = (own and 1 or 0) + ((companions or 0) > 0 and 1 or 0) }
    if (companions or 0) > 0 and x1 ~= nil then
        pcall(function() sendClientCommand(BridgeData.owner(), "Bridge", "claimClear", { x1 = x1, y1 = y1, x2 = x2, y2 = y2, strays = strays }) end)
        log(string.format("claim: asked the server to take away %d other companions for the claim", companions))
    end
    if own then
        Bridge.saveOutfit()
        local c = Bridge.claimParked
        c.x, c.y, c.z, c.mode = body:getX(), body:getY(), body:getZ(), Bridge.mode
        log(string.format("claim: hiding her at %.2f %.2f for the claim", body:getX(), body:getY()))
        Bridge.despawn()
    end
    Bridge.result = "claim: companions hidden, waiting for the server"
end



function Bridge.claimAnswer()
    local c = Bridge.claimParked
    if c == nil then return end
    c.wait = (c.wait or 1) - 1
    if c.wait <= 0 then Bridge.claimSend() end
end


function Bridge.claimSend()
    local c = Bridge.claimParked
    if c == nil or c.sent ~= nil then return end
    c.sent = Bridge.time
    local playerObj = getSpecificPlayer(c.player)
    local ok, err = pcall(function() sendSafehouseClaim(c.square, playerObj, playerObj:getUsername()) end)
    log("claim: sent " .. (ok and "" or ("failed: " .. tostring(err))))
end



function Bridge.claimReturn(why)
    local at = Bridge.claimParked
    if at == nil then return end
    local res = "already here"
    if at.own == false then
        res = "no own body"
    elseif not Bridge.alive() then
        if at.mode == "follow" then res = Bridge.spawnZombie() else res = Bridge.spawnZombie(at.x, at.y, at.z) end
    end
    Bridge.claimParked = nil
    log("claim: " .. tostring(why) .. ", body back: " .. tostring(res))
    Bridge.result = "claim: " .. tostring(why)
end



function Bridge.claimTick()
    local c = Bridge.claimParked
    if c == nil then return end
    if c.sent == nil then
        if Bridge.time - c.since > CFG.CLAIM_WAIT then Bridge.claimReturn("no reply from the server, claim not sent") end
        return
    end
    local done = false
    pcall(function() done = SafeHouse.getSafeHouse(c.square) ~= nil end)
    if done then
        Bridge.claimReturn("building claimed")
    elseif Bridge.time - c.sent > CFG.CLAIM_WAIT then
        Bridge.claimReturn("claim not confirmed in 3 s")
    end
end

function Bridge.onServerCommand(module, command, args)
    if module ~= "Bridge" then return end
    args = args or {}
    if command == "spawned" then

        if type(args.iseq) == "number" then Bridge.iseq = args.iseq end

        if args.newLife then Bridge.newLifePending = nil end
        Bridge.result = "server spawned body id=" .. tostring(args.id) .. (args.existed and " (existed)" or "")
        log(Bridge.result)

        if args.existed and not Bridge.alive() and not Bridge.bodyInClientList(args.id) then Bridge.lostCall = true end


        if not args.existed and args.id ~= nil then Bridge.askedId, Bridge.askedNext = args.id, nil end
        if args.existed then Bridge.askedNext = nil end
    elseif command == "stale" then

        if type(args) == "table" then
            local parts = {}
            if type(args.items) == "table" then
                for i = 1, #args.items do
                    local it = args.items[i]
                    if type(it) == "table" then
                        parts[#parts + 1] = string.format("id=%s oid=%s at=%s,%s,%s",
                            tostring(it.id), tostring(it.oid), tostring(it.x), tostring(it.y), tostring(it.z))
                    end
                end
            else
                parts[1] = string.format("id=%s oid=%s at=%s,%s,%s",
                    tostring(args.id), tostring(args.oid), tostring(args.x), tostring(args.y), tostring(args.z))
            end
            log("stale from server: " .. tostring(#parts) .. " " .. table.concat(parts, " | "))
        end

        if type(args.items) == "table" then
            local n = 0
            for _, it in ipairs(args.items) do
                if type(it) == "table" then
                    if it.id ~= nil then
                        Bridge.staleIds = Bridge.staleIds or {}
                        Bridge.staleIds[it.id] = Bridge.time
                        pruneStaleIds()
                    end
                    n = n + Bridge.dropStale(it.id, it.oid, it.x, it.y, it.z)
                end
            end
            Bridge.result = "server dropped bodies, removed here: " .. tostring(n)
            log(Bridge.result)
        elseif args.id ~= nil or args.oid ~= nil or args.x ~= nil then
            if args.id ~= nil then
                Bridge.staleIds = Bridge.staleIds or {}
                Bridge.staleIds[args.id] = Bridge.time
                pruneStaleIds()
            end
            local n = Bridge.dropStale(args.id, args.oid, args.x, args.y, args.z)
            Bridge.result = "server dropped body id=" .. tostring(args.id) .. ", removed here: " .. tostring(n)
            log(Bridge.result)
        end
    elseif command == "despawned" then
        Bridge.result = "server despawned body, found=" .. tostring(args.found)
        log(Bridge.result)
        if Bridge.claimParked ~= nil then Bridge.claimAnswer() end
    elseif command == "claimCleared" then
        Bridge.result = "server took away " .. tostring(args.n) .. " companions for the claim"
        log(Bridge.result)
        if Bridge.claimParked ~= nil then Bridge.claimAnswer() end
    elseif command == "error" then
        Bridge.result = "server: " .. tostring(args.text)
        log(Bridge.result)
    elseif command == "genderDenied" then
        local wait = math.max(0, math.floor(tonumber(args.wait) or 0))
        Bridge.genderCooldownUntil = os.time() + wait
        if args.gender ~= nil and Bridge.store ~= nil then
            pcall(function() Bridge.store.gender = BridgeData.cleanGender(args.gender) end)
        end
        Bridge.genderNotice(Bridge.genderGateMessage("block", "cooldown", wait), 600)
        Bridge.result = "gender change denied: " .. tostring(wait) .. "s"
        log(Bridge.result)
    elseif command == "gave" then
        local ok, res = pcall(function() return BridgeInventory.receive(args) end)
        Bridge.result = "gave: " .. tostring(ok and res or ("error " .. tostring(res)))
        log(Bridge.result)
    elseif command == "took" then
        pcall(function() BridgeInventory.took(args) end)
        Bridge.result = "took: " .. tostring(args.ok) .. " " .. tostring(args.why or "")
    elseif command == "look" then
        pcall(function() Bridge.lookSwing(args) end)
    elseif command == "gunResult" then
        pcall(function() BridgeGunfight.onResult(args) end)
    elseif command == "gunReloadResult" then
        pcall(function() BridgeGunfight.onReloadResult(args) end)
    elseif command == "gunFx" then
        pcall(function() BridgeGunfight.onFx(args) end)
    elseif command == "torch" then
        if BridgeTorch ~= nil then pcall(function() BridgeTorch.onServerState(args) end) end
    elseif command == "carSeat" then
        pcall(function() BridgeCar.onSeat(args) end)
    elseif command == "horse" then
        if BridgeHorse ~= nil and type(BridgeHorse.onServerState) == "function" then
            pcall(BridgeHorse.onServerState, args)
        end
    elseif command == "gifted" then
        pcall(function() BridgeSocial.onGifted(args) end)
    elseif command == "mood" then
        pcall(function() BridgeMood.onApplied(args) end)
    elseif command == "giveFailed" then
        pcall(function() BridgeInventory.giveFailed(args) end)
        Bridge.result = "give failed: " .. tostring(args.why)
    elseif command == "harvestCropsResult" then
        if BridgeGardening ~= nil then pcall(function() BridgeGardening.onResult(args) end) end
        Bridge.result = "harvest: " .. tostring(args.ok) .. " " .. tostring(args.why or "")
    elseif command == "ripenResult" then
        Bridge.result = "ripen: " .. tostring(args.ok) .. " stages=" .. tostring(args.stages)
        log(Bridge.result)
    elseif command == "digFurrowResult" then
        Bridge.result = "dig: " .. tostring(args.ok) .. " " .. tostring(args.why or "")
        log(Bridge.result)
    elseif command == "sowSeedsResult" then
        if BridgeGardening ~= nil then pcall(function() BridgeGardening.onSowResult(args) end) end
        Bridge.result = "sow: " .. tostring(args.ok) .. " " .. tostring(args.why or "")
        log(Bridge.result)
    elseif command == "sowPacketResult" then
        if BridgeGardening ~= nil then pcall(function() BridgeGardening.onSowPacketResult(args) end) end
        Bridge.result = "seed packet: " .. tostring(args.ok) .. " " .. tostring(args.why or "")
        log(Bridge.result)
    elseif command == "waterPlantResult" then
        if BridgeGardening ~= nil then pcall(function() BridgeGardening.onWaterResult(args) end) end
        Bridge.result = "water: " .. tostring(args.ok) .. " " .. tostring(args.why or "")
        log(Bridge.result)
    elseif command == "fertilizePlantResult" then
        if BridgeGardening ~= nil then pcall(function() BridgeGardening.onFertilizeResult(args) end) end
        Bridge.result = "feed: " .. tostring(args.ok) .. " " .. tostring(args.why or "")
        log(Bridge.result)
    elseif command == "curePlantResult" then
        if BridgeGardening ~= nil then pcall(function() BridgeGardening.onCureResult(args) end) end
        Bridge.result = "cure: " .. tostring(args.ok) .. " " .. tostring(args.why or "")
        log(Bridge.result)
    elseif command == "petAnimalsResult" then
        if BridgeAnimalCare ~= nil then pcall(function() BridgeAnimalCare.onPetResult(args) end) end
        Bridge.result = "pet: " .. tostring(args.ok) .. " " .. tostring(args.why or "")
        log(Bridge.result)
    elseif command == "troughWaterResult" then
        if BridgeTask ~= nil and type(BridgeTask.troughWaterResult) == "function" then
            pcall(function() BridgeTask.troughWaterResult(args) end)
        end
        Bridge.result = "trough water: " .. tostring(args.ok) .. " " .. tostring(args.added) .. " " .. tostring(args.why or "")
        log(Bridge.result)
    elseif command == "hutchCareResult" then
        if BridgeTask ~= nil and type(BridgeTask.hutchCareResult) == "function" then
            pcall(function() BridgeTask.hutchCareResult(args) end)
        end
        Bridge.result = "hutch: " .. tostring(args.op) .. " " .. tostring(args.ok) .. " " .. tostring(args.why or "")
        log(Bridge.result)
    elseif command == "say" and args.text ~= nil then
        local name = args.name or BridgeData.DEFAULT_NAME
        if args.chat ~= false then
            pcall(function()
                local cr, cg, cb = Bridge.speechColor()
                BridgeChat.addLine(name, args.text, cr, cg, cb)
            end)
        elseif args.owner ~= BridgeData.me() then

            local shown = false
            for z, info in pairs(Bridge.bodiesSeen()) do
                local hidden = false
                pcall(function() hidden = z:isInvisible() end)
                if info.who == args.owner and not hidden then
                    local ok = Bridge.speechLineFor(z, args.text, args.id)
                    if ok then
                        local untilMs = getTimestampMs() + Bridge.speechHoldMs()
                        if BridgeName ~= nil then BridgeName.spoke(z, untilMs) end
                        if z == Bridge.body then Bridge.noteSpoken(untilMs) end
                        shown = true
                    end
                end
            end

            if not shown and args.car then
                local line = tostring(name) .. ": " .. tostring(args.text)
                local p = nil
                pcall(function() p = getPlayerFromUsername(args.owner) end)
                if p ~= nil then
                    Bridge.speechLineFor(p, line)
                end
            end
        end
    end
end

Events.OnServerCommand.Add(Bridge.onServerCommand)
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





















Bridge.MOURN_SEE = 20
Bridge.MOURN_REACT = 90
Bridge.MOURN_NEAR = 1.6
Bridge.MOURN_WALK_MAX = 480

Bridge.MOURN_LEAVE_MAX = 120
Bridge.MOURN_HIDE = 15
Bridge.MOURN_STALL = 45
Bridge.MOURN_THREAT = 6
Bridge.MOURN_THREAT_CLOSE = 2.5
Bridge.MOURN_MP_DRIVE = 30

Bridge.MOURN_TIERS = {
    Far = { react = 30, approach = false, gesture = false, stand = 0, line1 = 20, line2 = nil },
    Near = { react = 90, approach = true, gesture = false, stand = 60, line1 = 20, line2 = nil },
    Close = { react = 90, approach = true, gesture = true, stand = 240, line1 = 20, line2 = nil },
    Love = { react = 90, approach = true, gesture = true, stand = 480, line1 = 20, line2 = 180 },
}

function Bridge.redDead(red)
    if red == nil then return false end
    local dead = false
    pcall(function() dead = red:isDead() end)
    return dead == true
end


function Bridge.mournTierOf(rel, romanceOn)
    if rel == nil then return "Far" end
    local f, r = tonumber(rel.f) or 0, tonumber(rel.r) or 0
    if f < 0 then return "Far" end
    if romanceOn == true and r >= 40 then return "Love" end
    if f >= 75 then return "Close" end
    if f >= 20 then return "Near" end
    return "Far"
end


function Bridge.mournTier()
    local rel = Bridge.localRel
    if rel == nil then rel = BridgeData.relOf(Bridge.store) end
    local romance = false
    pcall(function() romance = BridgeSocial ~= nil and BridgeSocial.romanceOn() == true end)
    return Bridge.mournTierOf(rel, romance)
end


function Bridge.mournAware(body, red)
    if red == nil or body == nil then return false end
    if Bridge.follow or Bridge.mode == "follow" then return true end
    local near = false
    pcall(function()
        local dx, dy = body:getX() - red:getX(), body:getY() - red:getY()
        near = dx * dx + dy * dy <= Bridge.MOURN_SEE * Bridge.MOURN_SEE and math.abs(body:getZ() - red:getZ()) < 1
    end)
    return near
end


function Bridge.ownerZombie(red)
    local m = Bridge.mourning
    if m == nil then return nil end
    if m.risen ~= nil then
        local alive = false
        pcall(function() alive = m.risen:isAlive() end)
        if alive then return m.risen end
        m.risen = nil
    end
    if not Bridge.every(30) then return nil end
    local refs = nil
    if BridgeZScan ~= nil and type(BridgeZScan.find) == "function" then
        refs = BridgeZScan.find(function(z) return z ~= nil and z:isAlive() and BridgeFight.ownerRisen(z, red) end, 1, { tag = "owner.risen" })
    end
    if refs ~= nil and refs[1] ~= nil then
        m.risen = refs[1]
    elseif refs == nil then
        pcall(function()
            local list = getCell():getZombieList()
            for i = 0, list:size() - 1 do
                local z = list:get(i)
                if z ~= nil and z:isAlive() and BridgeFight.ownerRisen(z, red) then m.risen = z break end
            end
        end)
    end
    if m.risen ~= nil and not m.risenLogged then
        m.risenLogged = true
        log("player rose as a zombie: she runs, does not fight him")
    end
    return m.risen
end




function Bridge.mournThreat(body, red)
    local m = Bridge.mourning
    if m == nil then return nil end
    if not Bridge.every(15) then return m.threat end
    local pn = 0
    pcall(function() pn = red:getPlayerNum() end)
    local found = nil
    pcall(function()
        local bx, by, bz = body:getX(), body:getY(), body:getZ()
        local rx, ry = red:getX(), red:getY()
        local radius = math.max(Bridge.MOURN_THREAT, Bridge.MOURN_THREAT_CLOSE) + 0.01
        local list = nil
        if BridgeZScan ~= nil and type(BridgeZScan.near) == "function" then
            list = BridgeZScan.near(bx, by, radius, { z = bz, zTol = 1, tag = "mourn.threat" })
        end
        if list == nil then list = getCell():getZombieList() end
        if list == nil then return end
        for i = 0, list:size() - 1 do
            local z = list:get(i)
            if z ~= nil and z ~= body and z:isAlive() and not z:getVariableBoolean(CFG.BODY.VAR)
                and not BridgeData.harmless(z) and math.abs(z:getZ() - bz) < 1 then
                local zx, zy = z:getX(), z:getY()
                local dHer = math.sqrt((zx - bx) ^ 2 + (zy - by) ^ 2)
                local dHim = math.sqrt((zx - rx) ^ 2 + (zy - ry) ^ 2)
                if dHer < Bridge.MOURN_THREAT_CLOSE then found = z break end
                if dHer < Bridge.MOURN_THREAT or dHim < Bridge.MOURN_THREAT then
                    local seen = true
                    local sq = z:getCurrentSquare()
                    if sq ~= nil then seen = sq:isCanSee(pn) end
                    if seen then found = z break end
                end
            end
        end
    end)
    m.threat = found
    return found
end





function Bridge.mournHidden(body, red)
    local pn = 0
    pcall(function() pn = red:getPlayerNum() end)
    local sq = nil
    pcall(function() sq = body:getCurrentSquare() end)
    if sq == nil then return false end
    local seen = true
    pcall(function() seen = sq:isCanSee(pn) end)
    if not seen then return true end
    if isoToScreenX == nil or getPlayerScreenLeft == nil then return false end
    local off = false
    pcall(function()
        local x, y, z = body:getX(), body:getY(), body:getZ()
        local sx, sy = isoToScreenX(pn, x, y, z), isoToScreenY(pn, x, y, z)
        local l, t = getPlayerScreenLeft(pn), getPlayerScreenTop(pn)
        local w, h = getPlayerScreenWidth(pn), getPlayerScreenHeight(pn)

        off = sx < l - 60 or sx > l + w + 60 or sy < t - 10 or sy > t + h + 200
    end)
    return off
end










CFG.LEAVE = {}
CFG.LEAVE.DIST = { 1.5, 2, 2.5, 3, 4, 5, 6, 8 }
CFG.LEAVE.RING = { 2, 3, 4, 5, 6, 8 }
local function leavePoint(body, red, m, fx, fy, bad)
    local bx, by, bz = body:getX(), body:getY(), body:getZ()
    local ax, ay = bx - fx, by - fy
    local al = math.sqrt(ax * ax + ay * ay)
    if al < 0.05 then ax, ay, al = 1, 0, 1 end
    ax, ay = ax / al, ay / al
    local pn = 0
    pcall(function() pn = red:getPlayerNum() end)
    local cell = getCell()
    local function pick(dists, straight)
        local best, bestScore = nil, nil
        for k = 0, 15 do
            local a = k * math.pi / 8
            local ux, uy = math.cos(a), math.sin(a)
            local away = ux * ax + uy * ay

            if away > -0.2 then
                for _, dist in ipairs(dists) do
                    local tx, ty = bx + ux * dist, by + uy * dist
                    local skip = false
                    for _, b in ipairs(bad or {}) do
                        if (tx - b.x) ^ 2 + (ty - b.y) ^ 2 < 2.25 then skip = true break end
                    end
                    local sq = nil
                    if not skip then pcall(function() sq = cell:getGridSquare(math.floor(tx), math.floor(ty), math.floor(bz)) end) end
                    local free = false
                    if sq ~= nil then pcall(function() free = sq:isFree(false) end) end
                    local ok = free
                    if ok and straight then
                        ok = BridgeMove.lineClear(body, tx, ty, bz)
                        if ok and m.spot ~= nil then
                            local crosses = false
                            pcall(function() crosses = BridgeMove.mournCrosses(m.spot, bx, by, tx, ty) end)
                            ok = not crosses
                        end
                    end
                    if ok then
                        local hidden = false
                        pcall(function() hidden = not sq:isCanSee(pn) end)
                        local fromHim = math.sqrt((tx - red:getX()) ^ 2 + (ty - red:getY()) ^ 2)
                        local score = (hidden and 100 or 0) + 10 * away + fromHim + 0.5 * dist
                        if bestScore == nil or score > bestScore then
                            best, bestScore = { x = tx, y = ty, z = bz, hidden = hidden, path = not straight }, score
                        end
                    end
                end
            end
        end
        return best
    end
    return pick(CFG.LEAVE.DIST, true) or pick(CFG.LEAVE.RING, false)
end

function Bridge.mournStart(body, red, opts)
    opts = opts or {}
    if BridgeHorse ~= nil and type(BridgeHorse.release) == "function" then pcall(BridgeHorse.release, "mourning", false) end
    local m = { since = Bridge.time, phase = "react", follow = Bridge.follow }
    m.tier = opts.tier or Bridge.mournTier()
    m.def = Bridge.MOURN_TIERS[m.tier] or Bridge.MOURN_TIERS.Near
    m.preview = opts.preview == true
    m.vanish = opts.vanish == true
    Bridge.mourning = m
    Bridge.mournKeepLogged = nil
    pcall(function() BridgeHeal.stop("player died") end)
    pcall(function() BridgeWash.stop("player died") end)
    pcall(function() BridgeMove.stopPath(body) end)

    Bridge.pose = nil
    pcall(function() BridgeMove.seatGuard(body) end)

    Bridge.follow = false
    Bridge.target = nil
    Bridge.result = m.preview and "mourn preview" or "player died: mourning"
    local d = -1
    pcall(function() d = math.sqrt((body:getX() - red:getX()) ^ 2 + (body:getY() - red:getY()) ^ 2) end)
    if m.preview then
        log(string.format("mourn preview: tier=%s, vanish=%s, %.1f from him", tostring(m.tier), tostring(m.vanish), d))
    else
        log(string.format("player died: mourning, tier=%s, %.1f from him, mode %s", tostring(m.tier), d, tostring(Bridge.mode)))
    end
end



function Bridge.mournGo(body, red, m, how, fx, fy, why)
    pcall(function() BridgeMove.stopPath(body) end)
    Bridge.pose = nil
    m.phase = how
    m.leaveSince = m.leaveSince or Bridge.time
    m.fromX, m.fromY = fx, fy
    m.hiddenSince = nil
    Bridge.holdPos = nil
    BridgeMove.forcedWalk = (how == "run") and "Run" or "Walk"
    m.bad = m.bad or {}
    Bridge.target = leavePoint(body, red, m, fx, fy, m.bad)
    m.progX, m.progY, m.progAt = body:getX(), body:getY(), Bridge.time
    local t = Bridge.target
    log(string.format("mourning: %s (%s), to %s", how, tostring(why),
        t and string.format("%.1f,%.1f %.1f away%s%s", t.x, t.y, math.sqrt((t.x - body:getX()) ^ 2 + (t.y - body:getY()) ^ 2),
            t.hidden and ", out of his sight" or "", t.path and ", engine path" or ", straight") or "nowhere, vanishes"))
end



function Bridge.mournLeave(body, red, m)

    if m.phase == "leave" then
        local t = Bridge.ownerZombie(red) or Bridge.mournThreat(body, red)
        if t ~= nil then
            local tx, ty = red:getX(), red:getY()
            pcall(function() tx, ty = t:getX(), t:getY() end)
            Bridge.mournGo(body, red, m, "run", tx, ty, "zombie while leaving")
        end
    end
    if Bridge.time - m.leaveSince >= Bridge.MOURN_LEAVE_MAX then
        Bridge.mournVanish(string.format("left for %.0f s", Bridge.MOURN_LEAVE_MAX / 60))
        return true
    end
    if Bridge.every(5) then
        if Bridge.mournHidden(body, red) then
            m.hiddenSince = m.hiddenSince or Bridge.time
            if Bridge.time - m.hiddenSince >= Bridge.MOURN_HIDE then
                Bridge.mournVanish(string.format("out of sight after %.1f s", (Bridge.time - m.leaveSince) / 60))
                return true
            end
        else
            m.hiddenSince = nil
        end
    end


    if Bridge.target ~= nil and Bridge.time - (m.progAt or Bridge.time) >= Bridge.MOURN_STALL then
        local moved = math.sqrt((body:getX() - m.progX) ^ 2 + (body:getY() - m.progY) ^ 2)
        if moved < 0.3 then


            log(string.format("mourning: stuck on the way out at %.1f,%.1f", body:getX(), body:getY()))
            Bridge.mournVanish("stuck on the way out")
            return true
        end
        m.progX, m.progY, m.progAt = body:getX(), body:getY(), Bridge.time
    end
    if Bridge.target == nil then

        Bridge.target = leavePoint(body, red, m, m.fromX, m.fromY, m.bad)
        m.progX, m.progY, m.progAt = body:getX(), body:getY(), Bridge.time
        if Bridge.target == nil then
            Bridge.mournVanish("nowhere to go")
            return true
        end
    end
    return false
end




local function mournClear()
    Bridge.mourning = nil
    Bridge.mournKeepLogged = nil
    BridgeMove.forcedWalk = nil
    Bridge.target = nil
    Bridge.pose = nil
    Bridge.follow = (Bridge.mode == "follow")
end


function Bridge.mournPreviewEnd(why)
    mournClear()
    Bridge.holdPos = nil
    pcall(function() BridgeMove.stopPath(Bridge.body) end)
    log("mourn preview ended: " .. tostring(why))
end


function Bridge.mournVanish(why)
    local m = Bridge.mourning
    if m ~= nil and m.preview and not m.vanish then
        Bridge.mournPreviewEnd(why)
        return
    end
    mournClear()
    if Bridge.alive() and Bridge.kind == "zombie" then
        Bridge.saveOutfit()
        Bridge.despawn()
        Bridge.result = "body hidden: player died"
        log("body hidden: player died (" .. tostring(why) .. ")")
    end
end



function Bridge.mournFrame(body, red)
    if Bridge.mourning == nil then Bridge.mournStart(body, red) end
    local m = Bridge.mourning
    local def = m.def or Bridge.MOURN_TIERS.Near

    local function sayLine(doneKey, at)
        if m[doneKey] or Bridge.time - m.since < (at or 20) then return end
        m[doneKey] = true
        local text = nil
        pcall(function()
            text = BridgeMoments.lineIn("EvRedDied", m.tier, nil, nil,
                (m.tier == "Love") and "Close" or "Near")
        end)
        if text ~= nil and text ~= "" then
            if Bridge.mp then
                pcall(function() Bridge.say(text) end)
            else
                pcall(function() Bridge.speakText(text) end)
            end
        end
    end

    sayLine("line1Done", def.line1)
    if def.line2 ~= nil then sayLine("line2Done", def.line2) end
    if m.phase == "leave" or m.phase == "run" then return Bridge.mournLeave(body, red, m) end

    local oz = Bridge.ownerZombie(red)
    local threat = oz or Bridge.mournThreat(body, red)
    if threat ~= nil then
        local tx, ty = red:getX(), red:getY()
        pcall(function() tx, ty = threat:getX(), threat:getY() end)
        Bridge.mournGo(body, red, m, "run", tx, ty, oz and "his zombie" or "zombies")
        return Bridge.mournLeave(body, red, m)
    end







    if m.phase == "react" and Bridge.time - m.since < (def.react or Bridge.MOURN_REACT) then
        if BridgeMove.onPath() then pcall(function() BridgeMove.stopPath(body) end) end
        BridgeMove.moving = false
        BridgeMove.pivotToward(body, red:getX(), red:getY(), BridgeMove.MOURN_PIVOT_DEG)
        return true
    end

    if def.approach ~= true then
        Bridge.mournGo(body, red, m, "leave", red:getX(), red:getY(), "done mourning")
        return Bridge.mournLeave(body, red, m)
    end


    if m.phase ~= "walk" and m.phase ~= "turn" and m.phase ~= "stand" then
        m.phase = "walk"
        m.walkSince = Bridge.time
        m.spot = nil
        pcall(function() m.spot = BridgeMove.corpseLine(red) end)
        Bridge.target = nil
        local d = math.sqrt((body:getX() - red:getX()) ^ 2 + (body:getY() - red:getY()) ^ 2)
        local onD = -1
        if m.spot ~= nil then onD = BridgeMove.mournBodyDist(m.spot, body:getX(), body:getY()) end
        log(string.format("mourning: %.2f from his point, %.2f from his body, %s", d, onD,
            m.spot and (m.spot.front and "face down" or "on his back") or "no corpse line"))
    end
    if m.phase == "walk" then
        local how = Bridge.mournApproach(body, red, m)
        if how == "engine" then return false end
        if how == "own" then return true end

        Bridge.target = nil
        pcall(function() BridgeMove.stopPath(body) end)
        BridgeMove.moving = false
        m.phase = "turn"
        m.turnSince = Bridge.time
    end

    local fx, fy = red:getX(), red:getY()
    if m.spot ~= nil then fx, fy = m.spot.cx, m.spot.cy end
    if m.phase == "turn" then
        local left = BridgeMove.pivotToward(body, fx, fy, BridgeMove.MOURN_PIVOT_DEG)
        if left ~= nil and left > math.rad(4) and Bridge.time - m.turnSince < 45 then return true end
        m.phase = "stand"
        m.standSince = Bridge.time
        m.standUntil = Bridge.time + (def.stand or 0)

        if def.gesture == true and not m.gestured then
            m.gestured = true
            pcall(function() body:setBumpType("PainHead") end)
        end
        local d = 0
        pcall(function() d = math.sqrt((body:getX() - red:getX()) ^ 2 + (body:getY() - red:getY()) ^ 2) end)
        local onD = -1
        if m.spot ~= nil then onD = BridgeMove.mournBodyDist(m.spot, body:getX(), body:getY()) end
        log(string.format("mourning: stands by him, %.2f from his point, %.2f from his body, moved %.2f, turn %s deg left%s, %.1f s after his death",
            d, onD, m.moved or 0, tostring(BridgeMove.facingOff(body, fx, fy)),
            def.gesture == true and ", hand to her head" or "", (Bridge.time - m.since) / 60))
        Bridge.mournCorpseLog(red)
    end
    if BridgeMove.onPath() then pcall(function() BridgeMove.stopPath(body) end) end
    BridgeMove.moving = false
    if m.phase == "stand" and Bridge.time >= (m.standUntil or Bridge.time) then
        Bridge.mournGo(body, red, m, "leave", red:getX(), red:getY(), "done mourning")
        return Bridge.mournLeave(body, red, m)
    end
    return true
end



function Bridge.mournCorpseLog(red)
    local found = false
    pcall(function()
        local cell = getCell()
        local cx, cy, z = math.floor(red:getX()), math.floor(red:getY()), math.floor(red:getZ())
        for dx = -1, 1 do
            for dy = -1, 1 do
                local sq = cell:getGridSquare(cx + dx, cy + dy, z)
                local list = sq and sq:getDeadBodys() or nil
                if list ~= nil then
                    for i = 0, list:size() - 1 do
                        local b = list:get(i)
                        if b ~= nil and b:isPlayer() then
                            found = true
                            log(string.format("his corpse at %.2f,%.2f angle %.2f front %s; his point %.2f,%.2f angle %.2f front %s",
                                b:getX(), b:getY(), b:getAngle(), tostring(b:isFallOnFront()), red:getX(), red:getY(),
                                red:getAnimAngleRadians(), tostring(red:isFallOnFront())))
                        end
                    end
                end
            end
        end
    end)
    if not found then log("his corpse: not found near his point") end
end








function Bridge.mournApproach(body, red, m)
    local bx, by = body:getX(), body:getY()
    m.startX = m.startX or bx
    m.startY = m.startY or by
    m.moved = math.sqrt((bx - m.startX) ^ 2 + (by - m.startY) ^ 2)
    if Bridge.time - m.walkSince >= Bridge.MOURN_WALK_MAX then
        log(string.format("mourning: could not reach him in %.0f s, stands where she is", Bridge.MOURN_WALK_MAX / 60))
        return "arrived"
    end
    if m.spot ~= nil then
        local okS, res = pcall(function() return BridgeMove.mournStepOff(body, m.spot) end)
        if okS and res == "step" then
            if m.walking then m.walking = false Bridge.target = nil end
            m.steppedOff = true
            return "own"
        end
        if okS and res == "stuck" then
            log("mourning: on him, no room to step off, stands")
            return "arrived"
        end
    end
    local rx, ry, rz = red:getX(), red:getY(), red:getZ()
    local d = math.sqrt((bx - rx) ^ 2 + (by - ry) ^ 2)



    local sameFloor = math.abs(body:getZ() - rz) < 0.5
    if sameFloor and (d <= 1.0 or (m.steppedOff and d <= Bridge.MOURN_NEAR)
        or (d <= Bridge.MOURN_NEAR and BridgeMove.lineClear(body, rx, ry, rz))) then
        if m.walking then log(string.format("mourning: came to him, %.2f from his point", d)) end
        return "arrived"
    end
    if not m.walking then
        m.walking = true
        log(string.format("mourning: %.2f from him%s, goes to him", d,
            d <= Bridge.MOURN_NEAR and " behind a wall" or ""))
    end
    Bridge.target = { x = rx, y = ry, z = rz }
    return "engine"
end



function Bridge.mournEnd(why)
    Bridge.mournVanish(why)
end



function Bridge.mournTick()
    if Bridge.mourning == nil or not Bridge.mp then return end
    if Bridge.mourning.preview then return end
    if not Bridge.redDead(BridgeData.owner()) then Bridge.mournEnd("owner alive") end
end


function Bridge.mournDrivable(body, red)
    if Bridge.mourning == nil or body == nil or red == nil then return false end
    if Bridge.body ~= body then return false end
    local dead = false
    pcall(function() dead = body:isDead() end)
    if dead then return false end
    local ok = false
    pcall(function()
        ok = math.abs(body:getZ() - red:getZ()) < 1
            and math.sqrt((body:getX() - red:getX()) ^ 2 + (body:getY() - red:getY()) ^ 2) <= 30
    end)
    return ok
end


function Bridge.mournCommand(parts)
    local arg = parts[3]
    if arg == "stop" then
        if Bridge.mourning == nil then return "not mourning" end
        Bridge.mournEnd("command")
        return "mourn stopped"
    end
    local tier = nil
    local vanish = false
    for i = 3, #parts do
        local token = string.lower(tostring(parts[i] or ""))
        if token == "far" or token == "near" or token == "close" or token == "love" then
            tier = string.upper(string.sub(token, 1, 1)) .. string.sub(token, 2)
        elseif token == "vanish" then
            vanish = true
        elseif token ~= "" then
            return "mourn: usage mourn [far|near|close|love] [vanish] | mourn stop"
        end
    end
    if not Bridge.alive() or Bridge.kind ~= "zombie" then return "mourn: no body" end
    if Bridge.mourning ~= nil then return "mourn: already mourning" end
    local red = BridgeData.owner()
    local riding = false
    if red ~= nil then pcall(function() riding = red:getVehicle() ~= nil end) end
    if red == nil or riding or (Bridge.store ~= nil and Bridge.store.horse ~= nil) then
        return "mourn: not while riding or driving"
    end
    local body = Bridge.body
    local near = false
    pcall(function()
        near = math.abs(body:getZ() - red:getZ()) < 1
            and math.sqrt((body:getX() - red:getX()) ^ 2 + (body:getY() - red:getY()) ^ 2) <= 30
    end)
    if not near then return "mourn: too far, use come first" end
    if tier == nil then tier = Bridge.mournTier() end
    local ok = pcall(function() Bridge.mournStart(body, red, { tier = tier, preview = true, vanish = vanish }) end)
    if not ok then return "mourn: start failed" end
    return string.format("mourn: preview, tier=%s, vanish=%s", tostring(string.lower(tier)), tostring(vanish))
end







function Bridge.markDeath()
    Bridge.redDied = true
    if not Bridge.mp and Bridge.store ~= nil then Bridge.store.redDied = true end
end







function Bridge.newLifeTick()
    local st = Bridge.store
    if Bridge.newLifePending and Bridge.mp and st ~= nil
        and (BridgeData.modeOf(st) ~= "follow" or st.waitX ~= nil) then

        st.mode, st.waitX, st.waitY, st.waitZ = "follow", nil, nil, nil
        Bridge.applyStoredMode()
    end
    if not Bridge.redDied and not (st ~= nil and st.redDied) then return end
    local red = BridgeData.owner()
    if red == nil or Bridge.redDead(red) then return end
    Bridge.redDied = nil
    if st ~= nil then st.redDied = nil end
    local was = BridgeData.modeOf(st)
    local meetState = st ~= nil and st.meetState or nil
    local meetHold = meetState == "pending" or meetState == "placed" or meetState == "left"

    Bridge.sleepParked, Bridge.claimParked, Bridge.homeParked = nil, nil, false
    if not meetHold then Bridge.setMode("follow") end
    if Bridge.mp then Bridge.newLifePending = true end
    log("new character after death: " .. (meetHold and "meet spot kept" or "she comes to him") .. " (was " .. tostring(was) .. ")")
end





function Bridge.onPlayerDeath(player)
    if player ~= nil and player ~= BridgeData.owner() then return end
    Bridge.markDeath()
    if BridgeMove ~= nil then BridgeMove.traceUntil = 0 end
    if BridgeHorse ~= nil and type(BridgeHorse.release) == "function" then pcall(BridgeHorse.release, "player death", false) end
    if not Bridge.alive() or Bridge.kind ~= "zombie" then return end
    local red = player or BridgeData.owner()
    local aware = Bridge.mournAware(Bridge.body, red)
    if Bridge.mp then
        if not aware then
            log("player died: mp, no ritual (not aware)")
            return
        end
        local body = Bridge.body
        local reach = false
        pcall(function()
            reach = body ~= nil and math.abs(body:getZ() - red:getZ()) < 1
                and math.sqrt((body:getX() - red:getX()) ^ 2 + (body:getY() - red:getY()) ^ 2) <= Bridge.MOURN_MP_DRIVE
        end)
        if not reach then
            log("player died: mp, no ritual (out of range)")
            return
        end
        if Bridge.mourning == nil then
            local ok = pcall(function() Bridge.mournStart(body, red) end)
            if not ok then Bridge.mournEnd("start failed") end
        end
        local d = -1
        pcall(function() d = math.sqrt((body:getX() - red:getX()) ^ 2 + (body:getY() - red:getY()) ^ 2) end)
        local remote = false
        pcall(function() remote = body:isRemoteZombie() end)
        log(string.format("player died: mp ritual start tier=%s bodyRemote=%s dist=%.1f ownerDead=%s",
            tostring(Bridge.mourning and Bridge.mourning.tier or Bridge.mournTier()), tostring(remote), d,
            tostring(Bridge.redDead(red))))
        return
    end
    Bridge.saveOutfit()
    if Bridge.mourning == nil and not aware then
        Bridge.despawn()
        Bridge.result = "body hidden: player died far away"
        log("body hidden: player died far away")
        return
    end
    if Bridge.mourning == nil then
        local ok = pcall(function() Bridge.mournStart(Bridge.body, red) end)
        if not ok then Bridge.mournEnd("start failed") end
    end
end

Events.OnPlayerDeath.Add(Bridge.onPlayerDeath)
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

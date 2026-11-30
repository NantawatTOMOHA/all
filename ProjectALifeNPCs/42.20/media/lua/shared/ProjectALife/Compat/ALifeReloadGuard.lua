require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

-- Player reload guard. Vanilla setReloadSpeed indexes a nil ammo strap when a fast-reload item is worn
-- without a bandolier and the gun is a shotgun or has no magazine; start then throws before ammoCount
-- is set and the engine calls update every frame on the half-started action.
local Guard = ProjectALife.ReloadGuard or {}
ProjectALife.ReloadGuard = Guard

Guard.row = "reload_nil_guard"
Guard.strapRow = "reload_strap_guard"
Guard.logEveryMs = 30000
Guard.metrics = Guard.metrics or { stopped = 0, cleared = 0, repeats = 0, strapFixed = 0, installs = 0, why = {} }
Guard.marks = Guard.marks or {}
Guard.loads = (tonumber(Guard.loads) or 0) + 1

function Guard.rowOn(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function Guard.nowMs()
    if type(getTimestampMs) == "function" then return tonumber(getTimestampMs()) or 0 end
    return 0
end

-- one line per logEveryMs per kind
function Guard.say(kind, text)
    local now = Guard.nowMs()
    Guard.lastLog = Guard.lastLog or {}
    local last = Guard.lastLog[kind]
    if last ~= nil and now - last < Guard.logEveryMs then return false end
    Guard.lastLog[kind] = now
    print("[ALIFE-RELOAD] " .. text)
    return true
end

-- why the vanilla update cannot run on this action, nil when it can
function Guard.broken(action)
    if type(action) ~= "table" then return nil end
    if action.gun == nil then return "no_gun" end
    if action.alifeStartBegun == true and action.alifeStartDone ~= true then return "start_failed" end
    if action.ammoCountStart ~= nil and action.ammoCount == nil then return "no_ammo_count" end
    if action.ammoCountStart == nil and action.alifeStartDone ~= true then return "no_start_count" end
    return nil
end

function Guard.clearLoading(character)
    if character == nil or type(character.clearVariable) ~= "function" then return end
    character:clearVariable("isLoading")
    character:clearVariable("WeaponReloadType")
end

function Guard.clearQueue(character)
    if character == nil or type(ISTimedActionQueue) ~= "table" or type(ISTimedActionQueue.clear) ~= "function" then return false end
    ISTimedActionQueue.clear(character)
    Guard.metrics.cleared = Guard.metrics.cleared + 1
    return true
end

-- the engine checks forceStop right after update and stops the action in the same frame;
-- an action seen again goes through the queue clear
function Guard.stopStuck(action, why)
    local hits = (tonumber(action.alifeGuardHits) or 0) + 1
    action.alifeGuardHits = hits
    local m = Guard.metrics
    if hits == 1 then
        m.stopped = m.stopped + 1
        m.why[why] = (tonumber(m.why[why]) or 0) + 1
        Guard.say("stop", "reload_nil_guard stopped a stuck reload why=" .. tostring(why) .. " stops=" .. tostring(m.stopped))
    else
        m.repeats = m.repeats + 1
    end
    Guard.clearLoading(action.character)
    if hits == 1 and action.action ~= nil and type(action.forceStop) == "function" then
        -- vanilla stop indexes self.gun, so with no gun the Lua queue is reset here
        if why == "no_gun" then Guard.resetQueue(action.character) end
        action:forceStop()
        return nil
    end
    Guard.clearQueue(action.character)
    return nil
end

function Guard.resetQueue(character)
    if character == nil or type(ISTimedActionQueue) ~= "table" or type(ISTimedActionQueue.getTimedActionQueue) ~= "function" then return false end
    local queue = ISTimedActionQueue.getTimedActionQueue(character)
    if queue == nil or type(queue.resetQueue) ~= "function" then return false end
    queue:resetQueue()
    return true
end

function Guard.makeUpdate(original)
    return function(self, ...)
        if Guard.rowOn(Guard.row) then
            local why = Guard.broken(self)
            if why ~= nil then return Guard.stopStuck(self, why) end
        end
        return original(self, ...)
    end
end

-- marks begin/done so update can tell a start that threw
function Guard.makeStart(original)
    return function(self, ...)
        local mine = type(self) == "table"
        if mine then
            self.alifeStartBegun = true
            self.alifeStartDone = nil
        end
        local a, b, c = original(self, ...)
        if mine then self.alifeStartDone = true end
        return a, b, c
    end
end

function Guard.tagged(character, method, tag)
    if tag == nil or type(character[method]) ~= "function" then return false end
    return character[method](character, tag) == true
end

-- true when vanilla setReloadSpeed would index the nil ammo strap (same branch order as vanilla)
function Guard.strapCrash(character)
    if character == nil or type(character.getPrimaryHandItem) ~= "function" or type(character.getWornItem) ~= "function" then return false end
    if ItemTag == nil or ItemBodyLocation == nil or AmmoType == nil then return false end
    local gun = character:getPrimaryHandItem()
    if gun == nil or type(gun.getAmmoType) ~= "function" or type(gun.getMagazineType) ~= "function" then return false end
    if character:getWornItem(ItemBodyLocation.AMMO_STRAP) ~= nil then return false end
    local shellsE = Guard.tagged(character, "hasEquippedTag", ItemTag.RELOAD_FAST_SHELLS)
    local bulletsE = Guard.tagged(character, "hasEquippedTag", ItemTag.RELOAD_FAST_BULLETS)
    local magsE = Guard.tagged(character, "hasEquippedTag", ItemTag.RELOAD_FAST_MAGAZINES)
    local magsW = Guard.tagged(character, "hasWornTag", ItemTag.RELOAD_FAST_MAGAZINES)
    if not (shellsE or bulletsE or magsE or magsW) then return false end
    if gun:getAmmoType() == AmmoType.SHOTGUN_SHELLS then
        return not (shellsE or Guard.tagged(character, "hasWornTag", ItemTag.RELOAD_FAST_SHELLS))
    end
    if gun:getMagazineType() then return false end
    return not (bulletsE or Guard.tagged(character, "hasWornTag", ItemTag.RELOAD_FAST_BULLETS))
end

-- vanilla numbers for this case: no strap means no strap bonus
function Guard.safeSpeed(character, rack)
    local level = 0
    if Perks ~= nil and type(character.getPerkLevel) == "function" then level = tonumber(character:getPerkLevel(Perks.Reloading)) or 0 end
    local speed = 0.8
    if rack then
        speed = speed + level * 0.04
    else
        speed = speed + level * 0.10
        local moodles = type(character.getMoodles) == "function" and character:getMoodles() or nil
        if moodles ~= nil and MoodleType ~= nil then
            speed = speed - (tonumber(moodles:getMoodleLevel(MoodleType.PANIC)) or 0) * 0.05
        end
    end
    local vehicle = type(character.getVehicle) == "function" and character:getVehicle() or nil
    if vehicle ~= nil and vehicle:getDriver() == character then speed = speed * 0.8 end
    character:setVariable("ReloadSpeed", speed)
    return nil
end

function Guard.makeSpeed(original)
    return function(character, rack, ...)
        if Guard.rowOn(Guard.strapRow) and Guard.strapCrash(character) then
            Guard.metrics.strapFixed = Guard.metrics.strapFixed + 1
            Guard.say("strap", "reload_strap_guard: fast-reload rig without an ammo strap, reload speed set without the strap read fixes="
                .. tostring(Guard.metrics.strapFixed))
            return Guard.safeSpeed(character, rack)
        end
        return original(character, rack, ...)
    end
end

-- wraps owner[field] once; our own older wrapper (file reload) is unwrapped before re-wrapping
function Guard.wrapField(owner, field, maker)
    local current = owner[field]
    if type(current) ~= "function" then return false end
    local mark = Guard.marks[field]
    if mark ~= nil and mark.owner == owner and mark.wrapper == current then
        if mark.load == Guard.loads then return false end
        current = mark.original
    end
    local wrapper = maker(current)
    Guard.marks[field] = { owner = owner, wrapper = wrapper, original = current, load = Guard.loads }
    owner[field] = wrapper
    Guard.metrics.installs = Guard.metrics.installs + 1
    return true
end

function Guard.install()
    local cls = ISReloadWeaponAction
    if type(cls) ~= "table" then return 0 end
    local n = 0
    if Guard.rowOn(Guard.row) then
        if Guard.wrapField(cls, "update", Guard.makeUpdate) then n = n + 1 end
        if Guard.wrapField(cls, "start", Guard.makeStart) then n = n + 1 end
    end
    if Guard.rowOn(Guard.strapRow) then
        if Guard.wrapField(cls, "setReloadSpeed", Guard.makeSpeed) then n = n + 1 end
    end
    return n
end

function Guard.qaText()
    local m = Guard.metrics
    local parts = {}
    for why, count in pairs(m.why) do parts[#parts + 1] = tostring(why) .. ":" .. tostring(count) end
    table.sort(parts)
    local rows = (Guard.rowOn(Guard.row) and "on" or "off") .. "/" .. (Guard.rowOn(Guard.strapRow) and "on" or "off")
    return "stops=" .. tostring(m.stopped) .. " why={" .. table.concat(parts, ";") .. "} repeats=" .. tostring(m.repeats)
        .. " queueClears=" .. tostring(m.cleared) .. " strapFixes=" .. tostring(m.strapFixed)
        .. " installs=" .. tostring(m.installs) .. " rows=" .. rows
end

-- registered once per Lua state; they read Guard.install at call time, so a file reload needs no new hooks
function Guard.hook()
    if type(Events) ~= "table" or Guard.hooked == true then return false end
    Guard.hooked = true
    Guard.bootFn = function() Guard.install() end
    Guard.tickFn = function()
        Guard.install()
        if Events.OnTick ~= nil and type(Events.OnTick.Remove) == "function" then Events.OnTick.Remove(Guard.tickFn) end
    end
    for _, name in ipairs({ "OnGameBoot", "OnGameStart", "OnServerStarted" }) do
        if Events[name] ~= nil and type(Events[name].Add) == "function" then Events[name].Add(Guard.bootFn) end
    end
    if Events.OnTick ~= nil and type(Events.OnTick.Add) == "function" then Events.OnTick.Add(Guard.tickFn) end
    return true
end

Guard.install()
Guard.hook()

return Guard

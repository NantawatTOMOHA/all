require "ProjectALife/Decisions/ALifeReputation"

ProjectALife = ProjectALife or {}

local Reputation = ProjectALife.Reputation
local Attribution = { adapters = {}, recent = {} }
ProjectALife.KillAttribution = Attribution

local function modData(character)
    local data
    pcall(function() data = character:getModData() end)
    return type(data) == "table" and data or nil
end

function Attribution.playerKey(character)
    return Reputation.playerKey(character)
end

local function position(character)
    local x, y
    pcall(function() x, y = character:getX(), character:getY() end)
    return x, y
end

function Attribution.classify(attacker)
    if attacker == nil then return nil end
    local data = modData(attacker)
    local x, y = position(attacker)
    if data ~= nil and (data.ProjectALifeOwned == true
            or data.ProjectALifeActor == true) then
        return "actor", data.ProjectALifeUID, x, y, attacker
    end
    local key = Attribution.playerKey(attacker)
    if key ~= nil then return "player", key, x, y, attacker end
    return "zombie", nil, x, y, attacker
end

Attribution.recentMs = 1000

function Attribution.clock()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

function Attribution.remember(shell, kind, key, x, y, killer)
    local recent = Attribution.recent
    recent.shell, recent.kind, recent.key, recent.x, recent.y, recent.killer = shell, kind, key, x, y, killer
    recent.atMs = Attribution.clock()
    return kind, key, x, y, killer
end

function Attribution.resolve(shell)
    if type(Attribution.adapters.resolve) == "function" then
        return Attribution.adapters.resolve(shell)
    end
    local health = ProjectALife.Health
    local executor = ProjectALife.Executor
    if executor ~= nil and type(executor.reportedKiller) == "function" then
        local ok, kind, key, x, y, killer = pcall(executor.reportedKiller, shell)
        if ok and kind ~= nil then
            if health ~= nil and type(health.lastAttacker) == "table" then
                health.lastAttacker[shell] = nil
            end
            return Attribution.remember(shell, kind, key, x, y, killer)
        end
    end
    local attacker
    pcall(function() attacker = shell:getAttackedBy() end)
    if attacker == nil and health ~= nil and type(health.lastAttacker) == "table" then
        attacker = health.lastAttacker[shell]
    end
    if health ~= nil and type(health.lastAttacker) == "table" then
        health.lastAttacker[shell] = nil
    end
    return Attribution.remember(shell, Attribution.classify(attacker))
end

function Attribution.peek(shell)
    if shell == nil then return nil end
    local recent = Attribution.recent
    local age = recent.atMs ~= nil and Attribution.clock() - recent.atMs or nil
    if recent.shell == shell and age ~= nil and age >= 0 and age < Attribution.recentMs then
        return recent.kind, recent.key, recent.x, recent.y, recent.killer
    end
    local attacker
    if shell.getAttackedBy ~= nil then
        local ok, value = pcall(shell.getAttackedBy, shell)
        if ok then attacker = value end
    end
    local health = ProjectALife.Health
    local ledger
    if health ~= nil and type(health.lastAttacker) == "table" then ledger = health.lastAttacker[shell] end
    if attacker ~= nil and attacker ~= ledger and Attribution.youngStale(shell, attacker) then attacker = nil end
    if attacker == nil then attacker = ledger end
    return Attribution.classify(attacker)
end

function Attribution.corpseKillerKind(shell)
    if shell == nil then return nil end
    if not Attribution.rowOn("corpse_kind_peek") then
        local ok, kind = pcall(Attribution.resolve, shell)
        if ok and type(kind) == "string" then return kind end
        return nil
    end
    local executor = ProjectALife.Executor
    if executor ~= nil and type(executor.reportedKiller) == "function" then
        local ok, kind = pcall(executor.reportedKiller, shell)
        if ok and type(kind) == "string" then return kind end
    end
    local ok, kind = pcall(Attribution.peek, shell)
    if ok and type(kind) == "string" then return kind end
    return nil
end

Attribution.youngMs = 10000
Attribution.youngLogMs = 5000
Attribution.metrics = { youngRefused = 0, youngRefusedBy = {} }

function Attribution.rowOn(name)
    local rows = ProjectALife.Experiments
    return rows == nil or rows.enabled(name) == true
end

function Attribution.hitBy(shell, uid, key)
    if key == nil then return false end
    local health = ProjectALife.Health
    if shell ~= nil and health ~= nil and type(health.lastAttacker) == "table" then
        local last = health.lastAttacker[shell]
        if last ~= nil and Attribution.playerKey(last) == key then return true end
    end
    local perception = ProjectALife.Perception
    if uid ~= nil and perception ~= nil and type(perception.attackers) == "table" then
        local held = perception.attackers[uid]
        if type(held) == "table" and held.attacker ~= nil and Attribution.playerKey(held.attacker) == key then
            return true
        end
    end
    return false
end

function Attribution.refuseYoung(where, uid, key, reason)
    local metrics = Attribution.metrics
    if Attribution.youngLastUid ~= uid then
        Attribution.youngLastUid = uid
        metrics.youngRefused = metrics.youngRefused + 1
        metrics.youngRefusedBy[reason] = (metrics.youngRefusedBy[reason] or 0) + 1
    end
    local now = Attribution.clock()
    if Attribution.youngLoggedAtMs == nil or now - Attribution.youngLoggedAtMs >= Attribution.youngLogMs then
        Attribution.youngLoggedAtMs = now
        print("[ALIFE-KILL] young_kill_refused where=" .. tostring(where) .. " uid=" .. tostring(uid)
            .. " player=" .. tostring(key) .. " reason=" .. tostring(reason) .. " count=" .. tostring(metrics.youngRefused))
    end
    return true
end

function Attribution.ownerAgeMs(shell)
    local executor = ProjectALife.Executor
    if executor == nil or type(executor.byShell) ~= "table" or type(executor.executed) ~= "table" then return nil end
    local uid = executor.byShell[shell]
    if uid == nil then return nil end
    local entry = executor.executed[uid]
    local born = type(entry) == "table" and tonumber(entry.adoptedAtMs) or nil
    if born == nil then return nil end
    local now
    if type(executor.adapters) == "table" and type(executor.adapters.nowMs) == "function" then
        now = executor.adapters.nowMs()
    else
        now = Attribution.clock()
    end
    return now - born, uid
end

function Attribution.youngStale(shell, attacker)
    if attacker == nil or not Attribution.rowOn("fix258_young_kill_guard") then return false end
    local kind, key = Attribution.classify(attacker)
    if kind ~= "player" then return false end
    local age, uid = Attribution.ownerAgeMs(shell)
    if age == nil or age < 0 or age >= Attribution.youngMs then return false end
    if Attribution.hitBy(shell, uid, key) then return false end
    return Attribution.refuseYoung("owner", uid, key, "young_unhit")
end

function Attribution.serverYoungRefused(message)
    if type(message) ~= "table" or message.killerKind ~= "player" or message.killerHit == true then return false end
    if not Attribution.rowOn("fix258_young_kill_guard") then return false end
    local watchdog = ProjectALife.Watchdog
    if watchdog == nil or type(watchdog.bindings) ~= "table" then return false end
    local binding = watchdog.bindings[message.uid]
    local shell = type(binding) == "table" and binding.shell or nil
    if shell == nil or shell.getModData == nil then return false end
    local born
    pcall(function() born = tonumber(shell:getModData().ProjectALifeSpawnedAtMs) end)
    if born == nil then return false end
    local age = Attribution.clock() - born
    if age < 0 or age >= Attribution.youngMs then return false end
    if Attribution.hitBy(shell, message.uid, message.killerKey) then return false end
    return Attribution.refuseYoung("server", message.uid, message.killerKey, "young_unvouched")
end

function Attribution.configure(adapters)
    Attribution.adapters = adapters or {}
end

return Attribution

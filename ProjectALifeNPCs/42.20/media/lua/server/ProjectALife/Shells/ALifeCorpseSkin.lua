require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeLeakSweep"

ProjectALife = ProjectALife or {}

local Skin = {
    settings = { zombieTickMs = 2000, zombiePerTick = 300, skeletonTickMs = 30000, skeletonPerTick = 24,
        keep = 512, misses = 3 },
    seen = setmetatable({}, { __mode = "k" }),
    nextZombieMs = 0, nextSkeletonMs = 0, zombieCursor = 0, skeletonCursor = 1,
    storeKey = "ProjectALifeCorpseSkins",
    metrics = { turnSkins = 0, zombieSkins = 0, skeletonSkins = 0, noted = 0, dropped = 0 },
}
ProjectALife.CorpseSkin = Skin
if ProjectALife.LeakSweep ~= nil then ProjectALife.LeakSweep.add(Skin, "seen") end

function Skin.on()
    local experiments = ProjectALife.Experiments
    return experiments ~= nil and type(experiments.enabled) == "function"
        and experiments.enabled("corpseanimal_skin") == true
end

function Skin.nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return math.floor(os.time() * 1000)
end

function Skin.authority()
    return not (type(isClient) == "function" and isClient())
end

function Skin.call(object, method, ...)
    if object == nil then return nil end
    local fn = object[method]
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, object, ...)
    if ok then return value end
    return nil
end

function Skin.humanName(name)
    if type(name) ~= "string" then return false end
    return string.sub(name, 1, 8) == "MaleBody" or string.sub(name, 1, 10) == "FemaleBody"
end

function Skin.clear(object, corpse)
    local visual = Skin.call(object, "getHumanVisual")
    if visual == nil or type(visual.getSkinTexture) ~= "function" or type(visual.setSkinTextureName) ~= "function" then
        return false
    end
    local ok, name = pcall(visual.getSkinTexture, visual)
    if not ok or not Skin.humanName(name) then return false end
    visual:setSkinTextureName(nil)
    if corpse then
        Skin.call(object, "invalidateCorpse")
    elseif type(object.resetModelNextFrame) == "function" then
        object:resetModelNextFrame()
    else
        Skin.call(object, "resetModel")
    end
    return true
end

function Skin.beforeTurn(body)
    if body == nil or not Skin.on() then return false end
    if not Skin.clear(body, true) then return false end
    Skin.metrics.turnSkins = Skin.metrics.turnSkins + 1
    return true
end

function Skin.owned(zombie)
    if Skin.call(zombie, "hasModData") == true then
        local data = Skin.call(zombie, "getModData")
        if type(data) == "table" and (data.ProjectALifeOwned == true or data.ProjectALifeActor == true) then return true end
    end
    if tostring(Skin.call(zombie, "GetVariable", "ALifeActor")) == "true" then return true end
    local foreign = ProjectALife.ForeignNpc
    if foreign ~= nil and type(foreign.is) == "function" then
        local ok, yes = pcall(foreign.is, zombie)
        if ok and yes == true then return true end
    end
    return false
end

function Skin.checkZombie(zombie)
    if zombie == nil or Skin.seen[zombie] == true then return false end
    if Skin.call(zombie, "isDead") == true or Skin.call(zombie, "isReanimatedForGrappleOnly") == true then return false end
    if Skin.owned(zombie) then return false end
    Skin.seen[zombie] = true
    if not Skin.clear(zombie, false) then return false end
    Skin.metrics.zombieSkins = Skin.metrics.zombieSkins + 1
    return true
end

function Skin.zombieTick(now)
    if now < Skin.nextZombieMs then return 0 end
    Skin.nextZombieMs = now + Skin.settings.zombieTickMs
    local cell = type(getCell) == "function" and getCell() or nil
    local list = cell ~= nil and Skin.call(cell, "getZombieList") or nil
    if list == nil then return 0 end
    local size = tonumber(Skin.call(list, "size")) or 0
    if size <= 0 then return 0 end
    local budget = math.min(size, Skin.settings.zombiePerTick)
    local fixed = 0
    for _ = 1, budget do
        if Skin.zombieCursor >= size then Skin.zombieCursor = 0 end
        local zombie = list:get(Skin.zombieCursor)
        Skin.zombieCursor = Skin.zombieCursor + 1
        if Skin.checkZombie(zombie) then fixed = fixed + 1 end
    end
    return fixed
end

function Skin.store()
    if type(ModData) ~= "table" or type(ModData.getOrCreate) ~= "function" then
        Skin.memoryStore = Skin.memoryStore or {}
        return Skin.memoryStore
    end
    local store = ModData.getOrCreate(Skin.storeKey)
    if type(store.list) ~= "table" then store.list = {} end
    return store.list
end

function Skin.noteCorpse(shell)
    if shell == nil or not Skin.on() or not Skin.authority() then return false end
    local data = Skin.call(shell, "getModData")
    local uid = type(data) == "table" and (data.ProjectALifeCorpseOf or data.ProjectALifeUID) or nil
    local x, y, z = tonumber(Skin.call(shell, "getX")), tonumber(Skin.call(shell, "getY")), tonumber(Skin.call(shell, "getZ"))
    if type(uid) ~= "string" or x == nil or y == nil then return false end
    local list = Skin.store()
    while #list >= Skin.settings.keep do table.remove(list, 1) end
    list[#list + 1] = { uid = uid, x = math.floor(x), y = math.floor(y), z = math.floor(z or 0), misses = 0 }
    Skin.metrics.noted = Skin.metrics.noted + 1
    return true
end

function Skin.bodyOn(square, uid)
    local bodies = Skin.call(square, "getDeadBodys")
    local count = tonumber(Skin.call(bodies, "size")) or 0
    for index = 0, count - 1 do
        local body = bodies:get(index)
        if body ~= nil and Skin.call(body, "hasModData") == true then
            local data = Skin.call(body, "getModData")
            if type(data) == "table" and data.ProjectALifeCorpseOf == uid then return body end
        end
    end
    return nil
end

function Skin.findCorpse(cell, entry)
    local loaded = false
    for dx = -1, 1 do
        for dy = -1, 1 do
            local square = cell:getGridSquare(entry.x + dx, entry.y + dy, entry.z)
            if square ~= nil then
                loaded = true
                local body = Skin.bodyOn(square, entry.uid)
                if body ~= nil then return body, true end
            end
        end
    end
    return nil, loaded
end

function Skin.checkEntry(cell, entry)
    local body, loaded = Skin.findCorpse(cell, entry)
    if body == nil then
        if not loaded then return "keep" end
        entry.misses = (tonumber(entry.misses) or 0) + 1
        if entry.misses >= Skin.settings.misses then return "drop" end
        return "keep"
    end
    entry.misses = 0
    if Skin.call(body, "isSkeleton") ~= true then return "keep" end
    if Skin.clear(body, true) then Skin.metrics.skeletonSkins = Skin.metrics.skeletonSkins + 1 end
    return "drop"
end

function Skin.skeletonTick(now)
    if now < Skin.nextSkeletonMs then return 0 end
    Skin.nextSkeletonMs = now + Skin.settings.skeletonTickMs
    local cell = type(getCell) == "function" and getCell() or nil
    if cell == nil or type(cell.getGridSquare) ~= "function" then return 0 end
    local list = Skin.store()
    local checked, dropped = 0, 0
    local index = Skin.skeletonCursor
    while checked < Skin.settings.skeletonPerTick and #list > 0 do
        if index > #list then index = 1 end
        checked = checked + 1
        if Skin.checkEntry(cell, list[index]) == "drop" then
            table.remove(list, index)
            dropped = dropped + 1
            Skin.metrics.dropped = Skin.metrics.dropped + 1
        else
            index = index + 1
        end
        if checked >= #list + dropped then break end
    end
    Skin.skeletonCursor = index
    return dropped
end

function Skin.tick(now)
    if not Skin.on() or not Skin.authority() then return end
    now = tonumber(now) or Skin.nowMs()
    Skin.zombieTick(now)
    Skin.skeletonTick(now)
end

function Skin.onTick()
    pcall(Skin.tick, Skin.nowMs())
end

function Skin.qaLine()
    local m = Skin.metrics
    return "[ALIFE-QA] CorpseSkin: turn=" .. m.turnSkins .. " zombies=" .. m.zombieSkins .. " skeletons="
        .. m.skeletonSkins .. " noted=" .. m.noted .. " dropped=" .. m.dropped
end

if type(Events) == "table" and Events.OnTick ~= nil and type(Events.OnTick.Add) == "function" then
    Events.OnTick.Add(Skin.onTick)
end

return Skin

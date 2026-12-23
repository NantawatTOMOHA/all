-- Publish a small local set to Java; collision callbacks never call into Lua.
local age, previous, reported = 0, nil, false
local announcedPeer = false
local api
local function report(message)
    local out = TDDUP and TDDUP.Console and TDDUP.Console.originalPrint or print
    out("[CompatSuite 42.23 Contact] "..tostring(message))
end
local function clearSafely()
    if not api then return false, "contact API unavailable" end
    local ok, err = pcall(api.clear)
    if not ok then report("clear failed: "..tostring(err)) end
    return ok, err
end
local function bind()
    if type(TDDUPContactBegin) == "function" and type(TDDUPContactInclude) == "function"
        and type(TDDUPContactCommit) == "function" and type(TDDUPContactClear) == "function" then
        return {begin=TDDUPContactBegin, include=TDDUPContactInclude,
            commit=TDDUPContactCommit, clear=TDDUPContactClear}
    end
    local a = TDDUPContactPairs
    if a and a.begin and a.include and a.commit and a.clear then return a end
end

local function update()
    if not api then return end
    local c = TDDUPCompat
    local guard = c and c.NPCProtection
    local state = TDDUPCompanionCore and TDDUPCompanionCore.state
    local npc = state and state.npc
    if not guard or not npc or state.directControlActive or npc == c.getControl()
        or npc:isDead() or not npc:getCurrentSquare()
        or not guard.active() then
        if previous then api.clear() end
        previous, age = nil, 0
        return
    end
    if npc == previous and age > 0 then age = age - 1; return end
    if npc ~= previous then api.clear() end
    previous, age = npc, 3
    local cell = getCell()
    if not cell then api.clear(); return end
    local x, y, z = math.floor(npc:getX()), math.floor(npc:getY()), math.floor(npc:getZ())
    api.begin(npc)
    -- His authoritative body may have just been rebound after save restoration.
    local boy = Theodore and Theodore.getBody and Theodore.getBody()
    if boy and not boy:isDead() and math.floor(boy:getZ()) == z
        and math.abs(boy:getX()-npc:getX()) <= 4 and math.abs(boy:getY()-npc:getY()) <= 4 then
        api.include(boy)
        if not announcedPeer then
            print("[TDDUP Contact P16.11] registered Theodore beside autonomous spouse")
            announcedPeer = true
        end
    end
    for dx=-2,2 do
        for dy=-2,2 do
            local square = cell:getGridSquare(x+dx,y+dy,z)
            local objects = square and square:getMovingObjects()
            if objects then
                for i=0,objects:size()-1 do
                    local peer = objects:get(i)
                    if peer and instanceof(peer,"IsoZombie") and not peer:isDead() and guard.protected(peer) then
                        api.include(peer)
                        if not announcedPeer then
                            print("[TDDUP Contact P16.11] registered a nearby protected NPC")
                            announcedPeer = true
                        end
                    end
                end
            end
        end
    end
    api.commit()
end

Events.OnGameStart.Add(function()
    api = nil
    previous, age, reported, announcedPeer = nil, 0, false, false
    if TDDUPCompat then TDDUPCompat.RC4ContactReady = false end
    if isClient() or isServer() then return end
    api = bind()
    if api and not clearSafely() then api = nil end
    TDDUPCompat = TDDUPCompat or {}
    TDDUPCompat.RC4ContactReady = api ~= nil
    report("collision bridge ready="..tostring(api ~= nil))
end)
Events.OnTick.Add(function()
    if not api then return end
    local ok, err = pcall(update)
    if not ok then
        local cleared = clearSafely()
        if not reported then report("refresh failed: "..tostring(err)); reported=true end
        if not cleared then
            api = nil
            if TDDUPCompat then TDDUPCompat.RC4ContactReady = false end
            report("contact refresh disabled until next game start; Lua NPC protection remains independent")
        end
    end
end)

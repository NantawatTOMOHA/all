RealLimbsSandbox = RealLimbsSandbox or {}
local R = RealLimbsSandbox

R.id = "RealLimbsSandbox"
R.gameMode = "Real Limbs Sandbox"
R.world = "Muldraugh, KY"

R.x, R.y, R.z = 12958, 1957, 0

R.image = "media/lua/client/Challenge/winter_is_coming.png"
if not getTexture(R.image) then R.image = R.image:gsub("Challenge", "LastStand") end
R.zombiesMinPerChunk, R.zombiesMaxPerChunk = 0, 0
R.hourOfDay = 12

R.infiniteAmmo = true
R.godMode = true

local KIT = { "Base.Shotgun", "Base.Pistol", "Base.AssaultRifle", "Base.HuntingRifle", "Base.Sledgehammer", "Base.BaseballBat", "Base.Axe" }
local AMMO = { { "Base.ShotgunShells", 60 }, { "Base.Bullets9mm", 90 }, { "Base.556Bullets", 90 }, { "Base.308Bullets", 60 } }
local CLIPS = { { "Base.9mmClip", 15 }, { "Base.556Clip", 30 } }

local function say(text)
    local p = getPlayer()
    if p then p:Say(text) end
    print("[RealLimbsSandbox] " .. text)
end

function R.isActive()

    if isClient() then return false end

    local core = getCore()
    local ok, id = pcall(function() return core:isChallenge() and core:getChallengeID() or nil end)
    if ok and id ~= nil and id == R.id then return true end
    local marked = false
    pcall(function() marked = getGameTime():getModData().RealLimbsSandbox == true end)
    if marked then return true end
    local mode = core:getGameMode()
    if mode == R.gameMode or tostring(mode) == R.gameMode then return true end

    return debugScenarios ~= nil and debugScenarios.RealLimbsSandbox ~= nil and selectedDebugScenario == debugScenarios.RealLimbsSandbox
end

function R.giveKit(p)
    local inv = p:getInventory()
    local first
    for _, name in ipairs(KIT) do
        local w = inv:AddItem(name)
        if w and instanceof(w, "HandWeapon") and w:isRanged() then
            pcall(function() w:setCurrentAmmoCount(w:getMaxAmmo()) end)
            pcall(function() w:setRoundChambered(true) end)
            pcall(function() if w:getMagazineType() then w:setContainsClip(true) end end)
        end
        first = first or w
    end
    for _, a in ipairs(AMMO) do
        for _ = 1, a[2] do inv:AddItem(a[1]) end
    end
    for _, c in ipairs(CLIPS) do
        for _ = 1, 3 do
            local clip = inv:AddItem(c[1])
            if clip then pcall(function() clip:setCurrentAmmoCount(c[2]) end) end
        end
    end
    if first then
        p:setPrimaryHandItem(first)
        if first:isTwoHandWeapon() then p:setSecondaryHandItem(first) end
    end
end

local GUNS = {
    "Base.HuntingRifle", "Base.MSR7T_Rifle", "Base.VarmintRifle", "Base.AssaultRifle", "Base.AssaultRifle2", "Base.JS14_Rifle",
    "Base.L94_Rifle", "Base.L92_Carbine", "Base.TrapperCarbine", "Base.Shotgun", "Base.JS3T_Shotgun", "Base.DoubleBarrelShotgun",
    "Base.ShotgunSawnoff", "Base.DoubleBarrelShotgunSawnoff", "Base.Pistol", "Base.Pistol2", "Base.Pistol3", "Base.Revolver",
    "Base.Revolver_Long", "Base.Revolver_Short",
    "Base.AssaultRifleM4", "Base.AssaultRifleAK47", "Base.AssaultRifleA3", "Base.SR25_Rifle", "Base.AC556", "Base.MP5_SMG",
    "Base.MP5SD_SMG", "Base.JS5_smg", "Base.PistolGlock", "Base.Pistolm93r", "Base.Side_By_Side",
}
local BUILT = {
    { "Base.HuntingRifle", "Base.x8Scope", "Base.RecoilPad" },
    { "Base.MSR7T_Rifle", "Base.x8Scope", "Base.Laser", "Base.RecoilPad" },
    { "Base.VarmintRifle", "Base.x4Scope" },
    { "Base.AssaultRifle", "Base.RedDot", "Base.Laser" },
    { "Base.AssaultRifle2", "Base.x4Scope", "Base.RecoilPad" },
    { "Base.AssaultRifleM4", "Base.AR_Silencer", "Base.RedDot" },
    { "Base.SR25_Rifle", "Base.AR_Silencer", "Base.x8Scope" },
    { "Base.Pistol", "Base.Pistol_Silencer", "Base.Laser" },
    { "Base.Pistol3", "Base.Heavy_Pistol_Silencer", "Base.GunLight" },
    { "Base.JS3T_Shotgun", "Base.ChokeTubeFull", "Base.RedDot" },
}
local PARTS = {
    "Base.x2Scope", "Base.x4Scope", "Base.x8Scope", "Base.RedDot", "Base.TritiumSights", "Base.Laser", "Base.GunLight",
    "Base.RecoilPad", "Base.AmmoStraps", "Base.ChokeTubeFull", "Base.ChokeTubeImproved",
    "Base.Pistol_Silencer", "Base.Heavy_Pistol_Silencer", "Base.AR_Silencer", "Base.556Muzzle", "Base.762Muzzle", "Base.M9_Bayonet_Attachment",
}

local function exists(name) return getScriptManager():FindItem(name) ~= nil end

local function loaded(w)
    if instanceof(w, "HandWeapon") and w:isRanged() then
        pcall(function() w:setCurrentAmmoCount(w:getMaxAmmo()) end)
        pcall(function() w:setRoundChambered(true) end)
        pcall(function() if w:getMagazineType() then w:setContainsClip(true) end end)
    end
    return w
end

local function lay(p, items, ahead, gap)
    local f = p:getForwardDirection()
    local fx, fy = f:getX(), f:getY()
    local rx, ry = -fy, fx
    for i, item in ipairs(items) do
        local side = (i - (#items + 1) / 2) * gap
        local x, y = p:getX() + fx * ahead + rx * side, p:getY() + fy * ahead + ry * side
        local sq = getCell():getGridSquare(math.floor(x), math.floor(y), p:getZ())
        if sq then sq:AddWorldInventoryItem(item, x - math.floor(x), y - math.floor(y), 0) end
    end
end

function R.gunRack(p)
    local plain, built, parts = {}, {}, {}
    for _, name in ipairs(GUNS) do
        if exists(name) then table.insert(plain, loaded(instanceItem(name))) end
    end
    for _, b in ipairs(BUILT) do
        if exists(b[1]) then
            local w = loaded(instanceItem(b[1]))
            for k = 2, #b do
                if exists(b[k]) then
                    local part = instanceItem(b[k])
                    if not pcall(function() w:attachWeaponPart(part) end) then pcall(function() w:attachWeaponPart(p, part) end) end
                end
            end
            table.insert(built, w)
        end
    end
    for _, name in ipairs(PARTS) do
        if exists(name) then table.insert(parts, instanceItem(name)) end
    end
    lay(p, plain, 1.6, 0.45)
    lay(p, built, 2.6, 0.6)
    lay(p, parts, 3.4, 0.35)
    if not p:getInventory():containsTypeRecurse("Screwdriver") then p:getInventory():AddItem("Base.Screwdriver") end
    say(string.format("gun rack: %d guns, %d built, %d parts", #plain, #built, #parts))
end

local NPC_PROFILES = { "test_handgun", "test_long_gun", "test_m16", "test_revolver", "test_two_handed", "test_spear" }

local function alife()
    return ProjectALife and ProjectALife.DebugService and ProjectALife.DebugService.rawSpawn and ProjectALife.DebugService
end

function R.spawnNpcs(p, n, atX, atY)
    local svc = alife()
    if not svc then say("Project A-Life is not on"); return end
    local f = p:getForwardDirection()
    local gx, gy = math.floor(p:getX() + f:getX() * 10), math.floor(p:getY() + f:getY() * 10)
    if atX then gx, gy = math.floor(atX), math.floor(atY) end
    local profiles = {}
    for i = 1, n do profiles[i] = NPC_PROFILES[ZombRand(#NPC_PROFILES) + 1] end

    local ok, res = pcall(svc.rawSpawn, p, { requestId = "RealLimbs:" .. tostring(getTimestampMs()), profileIds = profiles, count = n,
        mode = "guard", x = gx, y = gy, z = p:getZ(),
        distance = 0, radius = atX and 1 or 4, separation = 2, playerKeepOut = 0 }, true)
    if not ok then say("A-Life spawn failed: " .. tostring(res)) return end
    say(res and res.ok and string.format("%s, %s%s", n == 1 and "a human (A-Life NPC)" or n .. " A-Life NPCs", atX and "there" or "10 m ahead", R.npcsIgnore and " (they ignore you)" or "") or ("A-Life said no: " .. tostring(res and res.reason)))
end

local hostileWas
function R.setIgnore(on)
    local sv = SandboxVars and SandboxVars.ALife
    if not sv then say("Project A-Life is not on"); return end
    if on and not R.npcsIgnore then hostileWas = sv.World_HostileEnabled end
    R.npcsIgnore = on
    if on then sv.World_HostileEnabled = false else sv.World_HostileEnabled = hostileWas ~= false end
    pcall(function() ProjectALife.Fairness.cached = nil end)
    pcall(function() if ProjectALife.Standoff then ProjectALife.Standoff.cached = nil end end)
end

Events.OnWeaponSwing.Add(function(character, weapon)
    if R.npcsIgnore and character == getPlayer() and weapon and weapon:isAimedFirearm() then
        R.setIgnore(false)
        say("they heard that")
    end
end)

local function alifeUid(z)
    local uid
    pcall(function() uid = z:getModData().ProjectALifeUID or z:GetVariable("ALifeUID") end)
    return uid ~= nil and tostring(uid) ~= "" and tostring(uid) or nil
end

function R.aggro(p)
    local A = ProjectALife
    if not (A and A.ActorRegistry and A.HostileAct and A.Reputation) then say("Project A-Life is not on"); return end
    local zs, body, uid, best = getCell():getZombieList(), nil, nil, 60 * 60
    for i = 0, zs:size() - 1 do
        local z = zs:get(i)
        local u = not z:isDead() and alifeUid(z)
        local d = u and z:DistToSquared(p)
        if d and d < best then body, uid, best = z, u, d end
    end
    if not body then say("no human within 60 m (F7 spawns one)"); return end
    local rec = A.ActorRegistry.read(uid)
    if not rec or rec.lifecycle ~= "active" then say("that human is not ready yet, try again"); return end
    local key, now = A.Reputation.playerKey(p), getTimestampMs()
    rec = A.ActorRegistry.update(uid, rec.revision, function(r)
        r.memory = type(r.memory) == "table" and r.memory or {}
        local m = r.memory
        m.hostileToPlayerKeys = m.hostileToPlayerKeys or {}
        m.hostileToPlayerKeys[key] = true
        m.carefulTurnedAtMs = now
        m.behaviorProfile, m.adminMode, m.behavior, m.targetUsername = "manhunt", "manhunt", "manhunt", key
    end)
    if not rec then say("A-Life said no"); return end
    A.HostileAct.turn(rec, body, p, "hit", now)
    R.hunter = { uid = uid, at = now }
    say("the human is coming for you")
end

Events.OnTick.Add(function()
    local h = R.hunter
    if not h then return end
    local now = getTimestampMs()
    if now - h.at < 20000 then return end
    h.at = now
    local A, p = ProjectALife, getPlayer()
    local rec = A and A.ActorRegistry and A.ActorRegistry.read(h.uid)
    if not p or not rec or rec.lifecycle ~= "active" then R.hunter = nil; return end
    if A.SquadTactics then pcall(A.SquadTactics.reportThreat, rec, p, "player", now) end
end)

local THROWABLES = { { "Base.PipeBomb", 5 }, { "Base.PipeBombTriggered", 2 }, { "Base.Molotov", 5 }, { "Base.Aerosolbomb", 3 },
    { "Base.SmokeBomb", 3 }, { "Base.NoiseTrap", 2 } }

function R.giveThrowables(p)
    local inv = p:getInventory()
    for _, t in ipairs(THROWABLES) do
        for _ = 1, t[2] do inv:AddItem(t[1]) end
    end
    if not inv:containsTypeRecurse("Lighter") then inv:AddItem("Base.Lighter") end
    say("throwables: pipe bombs, timed pipe bombs, Molotovs, aerosol bombs, smoke bombs, noise makers")
end

function R.setGod(p, on)

    pcall(function() p:setGodMod(on, true) end)
    pcall(function() p:setInvulnerable(on) end)
    pcall(function() p:setInvincible(on) end)
end

Events.OnGameStart.Add(function()
    if isClient() or R.isActive() then return end
    local p = getPlayer()
    if not p then return end
    local md = p:getModData()
    if md.RealLimbsGodCleared then return end
    md.RealLimbsGodCleared = true
    if isDebugEnabled() then return end
    local god = false
    pcall(function() god = p:isGodMod() end)
    if god then R.setGod(p, false) end
end)

Events.OnPlayerUpdate.Add(function(p)
    if R.godMode and R.isActive() and not p:isGodMod() then R.setGod(p, true) end
end)

local function topUp(p)
    if not R.infiniteAmmo or not R.isActive() then return end
    local w = p:getPrimaryHandItem()
    if not w or not instanceof(w, "HandWeapon") or not w:isRanged() then return end
    pcall(function()
        if w:getCurrentAmmoCount() < w:getMaxAmmo() then w:setCurrentAmmoCount(w:getMaxAmmo()) end
        if w:getMagazineType() and not w:isContainsClip() then w:setContainsClip(true) end
        if not w:isRoundChambered() then w:setRoundChambered(true) end
        if w:isJammed() then w:setJammed(false) end
    end)
end
Events.OnPlayerUpdate.Add(topUp)

function R.spawn(n, statue, behind, atX, atY)
    local p = getPlayer()
    local f = p:getForwardDirection()
    local dist = behind and -6 or 7
    local cx, cy = p:getX() + f:getX() * dist, p:getY() + f:getY() * dist
    if atX then cx, cy = atX, atY end
    local made = {}
    for i = 1, n do
        local ox, oy = 0, 0
        if n > 1 then ox, oy = (ZombRand(7) - 3) * 0.6, (ZombRand(7) - 3) * 0.6 end
        local list = addZombiesInOutfit(math.floor(cx + ox), math.floor(cy + oy), p:getZ(), 1, nil, 50)
        if list and list:size() > 0 then
            local z = list:get(0)
            if statue then
                z:setUseless(true)
            else
                z:pathToCharacter(p)
            end
            table.insert(made, z)
        end
    end
    return made
end

function R.spawnSprinter(atX, atY)
    local p = getPlayer()
    local f = p:getForwardDirection()
    local made = R.spawn(1, false, false, atX or p:getX() + f:getX() * 12, atY or p:getY() + f:getY() * 12)
    for _, z in ipairs(made) do z:doSprinter() end
    return made
end

local MELEE
local function meleeWeapons()
    if MELEE then return MELEE end
    MELEE = {}
    local all = getScriptManager():getAllItems()
    for i = 0, all:size() - 1 do
        local s = all:get(i)
        local ok, cat = pcall(function()
            if s:isRanged() or s:isHidden() or s:getObsolete() then return nil end
            local cats = s:getWeaponCategories()
            local weapon = string.find(string.lower(tostring(s:getItemType())), "weapon") ~= nil
            if not weapon and (cats == nil or cats:isEmpty()) then return nil end
            local first, improvised, it = nil, false, cats and cats:iterator()
            while it and it:hasNext() do
                local c = tostring(it:next())
                if c == "Improvised" then improvised = true elseif not first then first = c end
            end
            return first or (improvised and "Improvised") or "Other"
        end)
        if ok and cat then
            MELEE[cat] = MELEE[cat] or {}
            table.insert(MELEE[cat], { name = s:getDisplayName() or s:getFullName(), id = s:getFullName() })
        end
    end
    for _, list in pairs(MELEE) do table.sort(list, function(a, b) return a.name < b.name end) end
    return MELEE
end

local function meleeMenu(context, parent, sq)
    local top = parent:addOption("Spawn a melee weapon here", nil)
    local bycat = context:getNew(context)
    context:addSubMenu(top, bycat)
    local cats = {}
    for c in pairs(meleeWeapons()) do table.insert(cats, c) end
    table.sort(cats)
    local PAGE = 25
    for _, c in ipairs(cats) do
        local list = MELEE[c]
        for from = 1, #list, PAGE do
            local label = #list > PAGE and string.format("%s %d-%d", c, from, math.min(from + PAGE - 1, #list)) or c
            local opt = bycat:addOption(label, nil)
            local items = context:getNew(context)
            context:addSubMenu(opt, items)
            for k = from, math.min(from + PAGE - 1, #list) do
                local w = list[k]
                items:addOption(w.name, nil, function() sq:AddWorldInventoryItem(w.id, 0.5, 0.5, 0); say(w.name) end)
            end
        end
    end
end

function R.clear(radius)
    local p = getPlayer()
    local list = getCell():getZombieList()
    for i = list:size() - 1, 0, -1 do
        local z = list:get(i)
        if z and z:DistTo(p) < radius then
            z:removeFromWorld()
            z:removeFromSquare()
        end
    end
    local px, py, pz = math.floor(p:getX()), math.floor(p:getY()), math.floor(p:getZ())
    for x = px - radius, px + radius do
        for y = py - radius, py + radius do
            local sq = getCell():getGridSquare(x, y, pz)
            if sq then
                local bodies = {}
                local objs = sq:getStaticMovingObjects()
                for i = 0, objs:size() - 1 do
                    if instanceof(objs:get(i), "IsoDeadBody") then table.insert(bodies, objs:get(i)) end
                end
                for _, b in ipairs(bodies) do sq:removeCorpse(b, false) end
            end
        end
    end
end

local function nearest()
    local p = getPlayer()
    local best, bestD
    local list = getCell():getZombieList()
    for i = 0, list:size() - 1 do
        local z = list:get(i)
        local d = z:DistTo(p)
        if not bestD or d < bestD then best, bestD = z, d end
    end
    return best
end

local function inFront(p, reach)
    local f = p:getForwardDirection()
    local best, bestD
    local list = getCell():getZombieList()
    for i = 0, list:size() - 1 do
        local z = list:get(i)
        local dx, dy = z:getX() - p:getX(), z:getY() - p:getY()
        local d = math.sqrt(dx * dx + dy * dy)
        if d > 0.01 and d < reach and math.abs(z:getZ() - p:getZ()) < 0.5 and (dx * f:getX() + dy * f:getY()) / d > 0.64 and (not bestD or d < bestD) then
            best, bestD = z, d
        end
    end
    return best
end

function R.kick(p)
    if not RealLimbs_kick then say("the Java part of Real Limbs is not loaded") return end
    if RealLimbsKick then RealLimbsKick.kick(p) end
end

local MARKETS = { gigamart = 4, grocery = 3, zippeestore = 1.5, conveniencestore = 1, generalstore = 1 }
local HOMES = { livingroom = true, bedroom = true, kitchen = true }

local function roomName(sq)
    local room = sq and sq:getRoom()
    local def = room and room:getRoomDef()
    return def and def:getName()
end

local function findNear(z, radius, test)
    local p = getPlayer()
    local px, py = math.floor(p:getX()), math.floor(p:getY())
    local cell = getCell()
    local function at(x, y)
        local sq = cell:getGridSquare(x, y, z)
        if sq and test(sq, x, y) then return sq end
    end
    for r = 2, radius, 2 do
        for d = -r, r, 2 do
            local sq = at(px + d, py - r) or at(px + d, py + r) or at(px - r, py + d) or at(px + r, py + d)
            if sq then return sq end
        end
    end
end

local function go(p, sq, what)
    if not sq then say("no " .. what .. " near here (the map around you is searched, about 120 tiles)") return end
    p:teleportTo(sq:getX() + 0.5, sq:getY() + 0.5, sq:getZ())
    say(what .. " (" .. sq:getX() .. ", " .. sq:getY() .. ", " .. sq:getZ() .. ")")
end

local function findMarket(p)
    local mg = getWorld():getMetaGrid()
    local px, py = p:getX(), p:getY()
    local list = ArrayList.new()
    local reach = 1200
    for cx = math.floor((px - reach) / 256), math.floor((px + reach) / 256) do
        for cy = math.floor((py - reach) / 256), math.floor((py + reach) / 256) do
            pcall(function() mg:getRoomsIntersecting(cx * 256, cy * 256, 256, 256, list) end)
        end
    end
    local best, bestScore
    for i = 0, list:size() - 1 do
        local r = list:get(i)
        local w = MARKETS[r:getName()]
        if w and r:getZ() == 0 then
            local dx, dy = r:getX() + r:getW() / 2 - px, r:getY() + r:getH() / 2 - py
            local score = r:getArea() * w / (1 + math.sqrt(dx * dx + dy * dy) / 400)
            if not bestScore or score > bestScore then best, bestScore = r, score end
        end
    end
    return best
end

local pending

local function landThen(p, x, y, z, find, done, fail)
    p:teleportTo(x + 0.5, y + 0.5, z)
    pending = { find = find, done = done, fail = fail, untilMs = getTimestampMs() + 6000 }
end

Events.OnTick.Add(function()
    if not pending then return end
    local p = getPlayer()
    if not p then return end
    local ok, sq = pcall(pending.find)
    if ok and sq then
        local job = pending
        pending = nil
        p:teleportTo(sq:getX() + 0.5, sq:getY() + 0.5, sq:getZ())
        say(job.done .. " (" .. sq:getX() .. ", " .. sq:getY() .. ", " .. sq:getZ() .. ")")
    elseif getTimestampMs() > pending.untilMs then
        say(pending.fail)
        pending = nil
    end
end)

local function freeIn(x0, y0, w, h, z, test)
    local cell = getCell()
    local best, bestD
    local mx, my = x0 + w / 2, y0 + h / 2
    for x = x0, x0 + w - 1 do
        for y = y0, y0 + h - 1 do
            local sq = cell:getGridSquare(x, y, z)
            if sq and test(sq, x, y) then
                local d = (x - mx) * (x - mx) + (y - my) * (y - my)
                if not bestD or d < bestD then best, bestD = sq, d end
            end
        end
    end
    return best
end

function R.toShop(p)
    local r = findMarket(p)
    if not r then say("no supermarket within a kilometer of here") return end
    R.market = r
    local name = r:getName()
    landThen(p, math.floor(r:getX() + r:getW() / 2), math.floor(r:getY() + r:getH() / 2), 0,
        function() return freeIn(r:getX(), r:getY(), r:getW(), r:getH(), 0, function(sq) return roomName(sq) == name and sq:isFree(false) end) end,
        "inside the " .. name .. ", " .. r:getArea() .. " tiles", "the " .. name .. " did not load: press * again")
end

local function roofAt(sq, x, y)
    local cell = getCell()
    local z = sq:getZ()
    if sq:getRoom() or not sq:TreatAsSolidFloor() or not sq:isFree(false) then return false end
    local below = cell:getGridSquare(x, y, z - 1)
    if not below or not below:getRoom() then return false end
    for dx = -1, 1 do
        for dy = -1, 1 do
            local n = cell:getGridSquare(x + dx, y + dy, z)
            if not n or n:getRoom() or not n:TreatAsSolidFloor() then return false end
        end
    end
    return true
end

function R.toRoof(p)
    local r = R.market or findMarket(p)
    local b = r and r:getBuilding()
    if b then
        R.market = r
        local bx, by, bw, bh = b:getX(), b:getY(), b:getW(), b:getH()
        local function onIt()
            for z = 1, 2 do
                local sq = freeIn(bx, by, bw, bh, z, roofAt)
                if sq then return sq end
            end
        end
        local now = onIt()
        if now then return go(p, now, "on the roof of the " .. r:getName()) end
        if math.abs(p:getX() - (bx + bw / 2)) + math.abs(p:getY() - (by + bh / 2)) > 60 then
            return landThen(p, math.floor(bx + bw / 2), math.floor(by + bh / 2), 0, onIt, "on the roof of the " .. r:getName(),
                "the " .. r:getName() .. " has no flat roof to stand on")
        end
        say("the " .. r:getName() .. " has no flat roof to stand on: the nearest flat roof instead")
    end
    for z = 1, 3 do
        local sq = findNear(z, 120, roofAt)
        if sq then return go(p, sq, "a flat roof") end
    end
    go(p, nil, "flat roof")
end

function R.toHouse(p)
    local sq = findNear(0, 120, function(s) return roomName(s) == "livingroom" and s:isFree(false) end)
        or findNear(0, 120, function(s) return HOMES[roomName(s)] and s:isFree(false) end)
    go(p, sq, "a house")
end

function R.toWall(p)
    local cell = getCell()
    local into
    local sq = findNear(0, 120, function(s, x, y)
        if s:getRoom() or not s:isFree(false) then return false end
        for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
            local n = cell:getGridSquare(x + d[1], y + d[2], 0)
            local back = cell:getGridSquare(x - 3 * d[1], y - 3 * d[2], 0)
            if n and n:getRoom() and back and not back:getRoom() and back:isFree(false) then into = d return true end
        end
        return false
    end)
    if not sq then return go(p, nil, "wall") end
    local x, y = sq:getX(), sq:getY()
    p:teleportTo(x - 3 * into[1] + 0.5, y - 3 * into[2] + 0.5, 0)
    local list = addZombiesInOutfit(x, y, 0, 1, nil, 50)
    if list and list:size() > 0 then
        local z = list:get(0)
        z:setUseless(true)
        pcall(function() z:faceThisObject(p) end)
    end
    pcall(function() p:faceLocation(x, y) end)
    say("a wall behind that one (" .. x .. ", " .. y .. "): knock it into it")
end

function R.car(p)
    local f = p:getForwardDirection()
    local sq = getCell():getGridSquare(math.floor(p:getX() + f:getX() * 5), math.floor(p:getY() + f:getY() * 5), p:getZ())
    if not sq then say("no room for a car there") return end
    local ok, v = pcall(function() return addVehicleDebug("Base.CarNormal", p:getDir(), nil, sq) end)
    if not ok or not v then say("the car would not spawn here") return end

    pcall(function() v:repair() end)
    pcall(function() local t = v:getPartById("GasTank"); t:setContainerContentAmount(t:getContainerCapacity()) end)
    pcall(function() local b = v:getPartById("Battery"):getInventoryItem(); b:setCurrentUses(b:getMaxUses()) end)
    pcall(function() p:getInventory():AddItem(v:createVehicleKey()) end)
    pcall(function() v:setHotwired(true) end)
    say("a car, full tank, key in your pocket: get in (E), start it (N), drive it through them")
    return v
end

local WAVES = {
    { type = "Base.Pistol" },
    { type = "Base.HuntingRifle" },
    { type = "Base.Shotgun", pellets = 3 },
    { type = "Base.AssaultRifle", burst = 3 },
    { type = "Base.Pistol", legs = true },
    { kick = true },
}
local WAVE_COUNT = 12
local auto

local function waveName(k) return k.kick and "kick" or (string.lower(string.sub(k.type, 6)) .. (k.legs and ", legs" or "")) end

local function onFeet(z)
    return not z:isDead() and not z:isOnFloor() and not z:isRagdoll() and not z:getVariableBoolean("rlFall") and not z:getVariableBoolean("rlLie")
end

local function fire(p, z, kill)
    local k, w = auto.kind, auto.weapon
    z:setHitReaction(k.legs and (ZombRand(2) == 0 and "ShotLegL" or "ShotLegR") or "ShotChest")
    pcall(function() p:setCriticalHit(ZombRand(100) < p:calculateCritChance(z)) end)
    local ok, err = pcall(function()
        for _ = 1, k.pellets or 1 do z:Hit(w, p, kill and 100 or w:getMaxDamage(), not kill, 1.0, false) end
    end)
    if not ok then say("the shot failed: " .. tostring(err)) end
end

local function startWave(p, now)
    auto.n = auto.n + 1
    auto.kind = WAVES[(auto.n - 1) % #WAVES + 1]
    auto.zs = R.spawn(5, false)
    auto.hits, auto.down, auto.shots, auto.fell = {}, {}, 0, 0
    auto.weapon = auto.kind.type and instanceItem(auto.kind.type)
    auto.started, auto.due, auto.phase = now, now + 2500, "wave"
    say("wave " .. auto.n .. " of " .. WAVE_COUNT .. ": " .. waveName(auto.kind))
end

local function waveStep(p, now)
    local k = auto.kind
    local live, near, nearD = 0, nil, nil
    for _, z in ipairs(auto.zs) do
        local id = z:getID()
        if not z:getCurrentSquare() then
        elseif not onFeet(z) then
            if not auto.down[id] then auto.down[id] = true; auto.fell = auto.fell + 1 end
        elseif (auto.hits[id] or 0) < 3 then
            live = live + 1
            local d = z:DistTo(p)
            if d < (k.kick and 1.7 or 12) and (not nearD or d < nearD) then near, nearD = z, d end
        end
    end
    if live == 0 or now - auto.started > 120000 then
        say(string.format("wave %d: %s, %d %s, %d of %d fell, %d s", auto.n, waveName(k), auto.shots, k.kick and "kicks" or "shots",
            auto.fell, #auto.zs, math.floor((now - auto.started) / 1000)))
        auto.phase, auto.due = "rest", now + 6000
        return
    end
    auto.due = now + 1000 + ZombRand(1001)
    if not near then return end
    pcall(function() p:faceThisObject(near) end)
    local id = near:getID()
    auto.hits[id] = (auto.hits[id] or 0) + 1
    auto.shots = auto.shots + 1
    if k.kick then R.kick(p) return end
    local kill, n = auto.hits[id] == 3, k.burst or 1
    fire(p, near, kill and n == 1)
    if n > 1 then auto.burst = { z = near, left = n - 1, at = now + 100, kill = kill } end
end

function R.autoToggle()
    if auto then auto = nil; say("auto range off") return end
    auto = { n = 0, phase = "next", due = 0 }
    say("auto range on: " .. WAVE_COUNT .. " waves, Ctrl + numpad 2 stops it")
end

Events.OnTick.Add(function()
    local p = auto and getPlayer()
    if not p then return end
    local now = getTimestampMs()
    local b = auto.burst
    if b then
        if now < b.at then return end
        b.left, b.at = b.left - 1, now + 100
        fire(p, b.z, b.kill and b.left == 0)
        if b.left == 0 then auto.burst = nil end
        return
    end
    if now < auto.due then return end
    if auto.phase == "wave" then waveStep(p, now)
    elseif auto.phase == "rest" then R.clear(25); auto.phase, auto.due = "next", now + 2000
    elseif auto.n >= WAVE_COUNT then auto = nil; say("auto range done: " .. WAVE_COUNT .. " waves")
    else startWave(p, now) end
end)

R.KEYS = { humans = Keyboard.KEY_F7, ignore = Keyboard.KEY_F8, camera = Keyboard.KEY_F9, hud = Keyboard.KEY_K }

local function mouseSpot(p)
    local ok, x, y = pcall(function() return ISCoordConversion.ToWorld(getMouseXScaled(), getMouseYScaled(), p:getZ()) end)
    if ok and x and y then return x, y end
    return nil, nil
end

local function onKey(key)
    if not R.isActive() or not getPlayer() then return end
    if ISChat and ISChat.focused then return end
    local p = getPlayer()
    if key == R.KEYS.hud then
        if ISUIHandler and ISUIHandler.toggleUI then ISUIHandler.toggleUI() end
        return
    elseif key == R.KEYS.humans then if isShiftKeyDown() then R.aggro(p) else R.spawnNpcs(p, 1) end; return
    elseif key == R.KEYS.ignore then R.setIgnore(not R.npcsIgnore); say(R.npcsIgnore and "NPCs ignore you until you shoot" or "NPCs see you again"); return
    elseif key == R.KEYS.camera then say(RealLimbs_camera and RealLimbs_camera() or "the Java part of Real Limbs is not loaded"); return
    end

    if isAltKeyDown() and (key == Keyboard.KEY_NUMPAD1 or key == Keyboard.KEY_NUMPAD2 or key == Keyboard.KEY_NUMPAD3 or key == Keyboard.KEY_NUMPAD7 or key == R.KEYS.humans) then
        local mx, my = mouseSpot(p)
        if not mx then say("no spot under the mouse"); return end
        if key == R.KEYS.humans then R.spawnNpcs(p, 1, mx, my)
        elseif key == Keyboard.KEY_NUMPAD7 then R.spawnSprinter(mx, my); say("a sprinter there")
        else R.spawn(key == Keyboard.KEY_NUMPAD2 and 5 or 1, key == Keyboard.KEY_NUMPAD3, false, mx, my); say(key == Keyboard.KEY_NUMPAD3 and "a statue there" or "there") end
        return
    end
    if key == Keyboard.KEY_NUMPAD1 and isCtrlKeyDown() then R.spawnNpcs(p, 1)
    elseif key == Keyboard.KEY_NUMPAD3 and isCtrlKeyDown() then R.setIgnore(not R.npcsIgnore); say(R.npcsIgnore and "NPCs ignore you until you shoot" or "NPCs see you again")
    elseif key == Keyboard.KEY_NUMPAD1 then R.spawn(1, false)
    elseif key == Keyboard.KEY_NUMPAD2 and isCtrlKeyDown() then R.autoToggle()
    elseif key == Keyboard.KEY_NUMPAD2 then R.spawn(5, false)
    elseif key == Keyboard.KEY_NUMPAD3 then R.spawn(1, true); say("statue")
    elseif key == Keyboard.KEY_NUMPAD4 and isCtrlKeyDown() then R.gunRack(p)
    elseif key == Keyboard.KEY_NUMPAD5 and isCtrlKeyDown() then R.giveThrowables(p)
    elseif key == Keyboard.KEY_NUMPAD4 then R.giveKit(p); say("kit")
    elseif key == Keyboard.KEY_NUMPAD5 then R.toWall(p)
    elseif key == Keyboard.KEY_MULTIPLY then R.toShop(p)
    elseif key == Keyboard.KEY_DIVIDE then R.toRoof(p)
    elseif key == Keyboard.KEY_SUBTRACT then R.toHouse(p)
    elseif key == Keyboard.KEY_NUMPADENTER then R.car(p)
    elseif key == Keyboard.KEY_NUMPAD6 then R.godMode = not R.godMode; R.setGod(p, R.godMode); say("god mode " .. (R.godMode and "on" or "off"))
    elseif key == Keyboard.KEY_NUMPAD7 and isCtrlKeyDown() then R.spawn(1, false, true)
    elseif key == Keyboard.KEY_NUMPAD7 then R.spawnSprinter(); say("sprinter")
    elseif key == Keyboard.KEY_NUMPAD8 then
        R.overlay = not R.overlay
        if RealLimbs_debug then RealLimbs_debug(R.overlay) end
        say("body overlay " .. (R.overlay and "on" or "off"))
    elseif key == Keyboard.KEY_NUMPAD0 then R.clear(25); say("cleared")
    elseif key == Keyboard.KEY_DECIMAL and isCtrlKeyDown() then say(RealLimbs_reload and RealLimbs_reload() or "the Java part of Real Limbs is not loaded")
    elseif key == Keyboard.KEY_DECIMAL then say(RealLimbs_camera and RealLimbs_camera() or "the Java part of Real Limbs is not loaded")
    elseif key == Keyboard.KEY_NUMPAD9 then
        local z = nearest()
        say(z and (RealLimbs_info and RealLimbs_info(z) or "Java part not loaded") or "no zombies")
    end
end
Events.OnKeyPressed.Add(onKey)

Events.OnFillWorldObjectContextMenu.Add(function(playerNum, context, worldobjects, test)
    if test or not R.isActive() then return end
    local p = getSpecificPlayer(playerNum)
    if not p then return end
    local top = context:addOption("Real Limbs Sandbox", nil)
    local sub = context:getNew(context)
    context:addSubMenu(top, sub)

    local sq = worldobjects and worldobjects[1] and worldobjects[1].getSquare and worldobjects[1]:getSquare()
    if sq then
        local hx, hy = sq:getX() + 0.5, sq:getY() + 0.5
        sub:addOption("Spawn a zombie here  [Alt + numpad 1 at the mouse]", nil, function() R.spawn(1, false, false, hx, hy) end)
        sub:addOption("Spawn five zombies here  [Alt + numpad 2]", nil, function() R.spawn(5, false, false, hx, hy) end)
        sub:addOption("Spawn a statue zombie here  [Alt + numpad 3]", nil, function() R.spawn(1, true, false, hx, hy); say("statue") end)
        sub:addOption("Spawn a sprinter here  [Alt + numpad 7]", nil, function() R.spawnSprinter(hx, hy); say("sprinter") end)
        meleeMenu(context, sub, sq)
        sub:addOption("Spawn a human here  [Alt + F7]", p, function(pl) R.spawnNpcs(pl, 1, hx, hy) end)
        sub:addOption("Spawn 4 humans here", p, function(pl) R.spawnNpcs(pl, 4, hx, hy) end)
    end
    sub:addOption("Spawn a human (A-Life NPC)  [F7]", p, R.spawnNpcs, 1)
    sub:addOption("Spawn 4 humans", p, R.spawnNpcs, 4)
    sub:addOption("The nearest human comes for you  [Shift + F7]", p, R.aggro)
    sub:addOption((R.npcsIgnore and "Humans see you again" or "Humans ignore you until you shoot") .. "  [F8]", nil, function()
        R.setIgnore(not R.npcsIgnore)
        say(R.npcsIgnore and "NPCs ignore you until you shoot" or "NPCs see you again")
    end)
    sub:addOption("Spawn a zombie  [numpad 1]", nil, function() R.spawn(1, false) end)
    sub:addOption("Spawn five zombies  [numpad 2]", nil, function() R.spawn(5, false) end)
    sub:addOption("Spawn a statue zombie  [numpad 3]", nil, function() R.spawn(1, true); say("statue") end)
    sub:addOption("Spawn a sprinter  [numpad 7]", nil, function() R.spawnSprinter(); say("sprinter") end)
    sub:addOption("Spawn a zombie behind you  [Ctrl + numpad 7]", nil, function() R.spawn(1, false, true) end)
    sub:addOption("Gun rack on the floor  [Ctrl + numpad 4]", p, R.gunRack)
    sub:addOption("Throwables: pipe bombs, Molotovs...  [Ctrl + numpad 5]", p, R.giveThrowables)
    sub:addOption("The weapon kit  [numpad 4]", p, function(pl) R.giveKit(pl); say("kit") end)
    sub:addOption("Next camera view  [F9]", nil, function() say(RealLimbs_camera and RealLimbs_camera() or "the Java part of Real Limbs is not loaded") end)
    sub:addOption("Hide / show the HUD  [K]", nil, function() if ISUIHandler and ISUIHandler.toggleUI then ISUIHandler.toggleUI() end end)
    sub:addOption("Clear zombies and bodies  [numpad 0]", nil, function() R.clear(25); say("cleared") end)
end)

function R.quietTalk()
    local A = ProjectALife
    if type(A) ~= "table" then return end
    if type(A.Talk) == "table" and type(A.Talk.configure) == "function" then pcall(A.Talk.configure, { enabled = false }) end
    if type(A.ModuleTalkPresence) == "table" and type(A.ModuleTalkPresence.settings) == "table" then A.ModuleTalkPresence.settings.enabled = false end
end

function R.begin()
    Events.OnGameStart.Remove(R.begin)
    local p = getPlayer()
    if not p then return end
    getGameTime():setTimeOfDay(R.hourOfDay)
    getGameTime():getModData().RealLimbsSandbox = true
    R.setGod(p, R.godMode)
    R.giveKit(p)

    pcall(function()
        for _, perk in ipairs({ Perks.Aiming, Perks.Reloading }) do
            for _ = 1, 10 do
                if p:getPerkLevel(perk) >= 10 then break end
                p:LevelPerk(perk)
            end
            p:getXp():setXPToLevel(perk, 10)
        end
    end)

    pcall(function() if SandboxVars.ALife then SandboxVars.ALife.Talk_StartButton = false end end)

    pcall(function() if SandboxVars.ALife then SandboxVars.ALife.Talk_Presence = false; SandboxVars.ALife.Talk_Enabled = false end end)

    R.quietTalk()

    local ticks = 0
    local function later()
        ticks = ticks + 1
        if ticks < 300 then return end
        Events.OnTick.Remove(later)
        R.quietTalk()
    end
    Events.OnTick.Add(later)
    say("Real Limbs Sandbox. Right-click the ground for every action. F7 humans, F8 humans ignore you, F9 camera view, K hide the HUD. Numpad: 1 zombie, 2 five, 3 statue, 0 clear. Ctrl + numpad: 4 gun rack, 5 throwables")
    if RealLimbs_status then print("[RealLimbsSandbox] " .. RealLimbs_status()) else print("[RealLimbsSandbox] WARNING: the Java part of Real Limbs is not loaded (is ZombieBuddy installed?)") end
end

function R.Add()
    addChallenge(R)
    R.name = "Real Limbs Sandbox"
    R.description = "Louisville, in front of the general hospital, a pile of guns and infinite ammo. Spawn zombies with the numpad and shoot, swing, kick and shove them to see how they react. <LINE> Numpad 1: zombie, 2: five, Ctrl + 2: the range plays itself (waves, a weapon each), 3: statue, 7: from behind, + : kick the one in front, Enter: a car (full tank, key in your pocket), * : the biggest supermarket near you, / : onto its roof, - : into a house, 5: by a wall, 4: guns again, Ctrl + 4: the gun rack (every gun, scopes, silencers, on the floor), Ctrl + 1 or F7: an A-Life NPC ahead, Ctrl + 3: A-Life NPCs ignore you until you shoot, Ctrl + 5: pipe bombs, Molotovs and more, 6: god mode, 8: body overlay, 0: clear, . : the view (isometric, first person, third person), Ctrl + . : reload your settings, 9: info. Shove: Space."
end

function R.OnInitWorld()
    SandboxVars.Zombies = 5
    pcall(function()
        SandboxVars.ZombieConfig.PopulationMultiplier = 0.0
        SandboxVars.ZombieConfig.PopulationStartMultiplier = 0.0
    end)
    SandboxVars.StartTime = 2
    Events.OnGameStart.Add(R.begin)
end

function R.Render() end
function R.AddPlayer(playerNum, playerObj) end
function R.RemovePlayer(playerObj) end

Events.OnChallengeQuery.Add(R.Add)



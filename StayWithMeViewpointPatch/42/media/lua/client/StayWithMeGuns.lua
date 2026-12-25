--[[
    Stay With Me: Sim Life - her guns, from the wheel.
    Stay With Me 0.5 gave her guns. These are quick switches for them (her radial menu > Fight):
      * Gun or melee: "Use your gun" / "Use your melee weapon" (the slice shows the other one).
      * Fire rate: Careful (single shots, slow and steady) / Normal / Full auto (only guns that can).
      * Ammo: Use it freely / Save it (gun only when a few are on us) / Emergencies only (a real horde).
    Their own settings stay the same ones (Fight > Gun menu in the long list); this only flips them faster.
]]
SWMGuns = SWMGuns or {}
local G = SWMGuns
local function log(m) print("[SWMGuns] " .. tostring(m)) end
local function md() local p = getPlayer() return p and p:getModData() or nil end

-- ------------------------------------------------------------- gun or melee
-- she has a gun given to her (out of ammo, saving ammo or put away for melee still counts)
function G.hasGun()
    local yes = false
    pcall(function()
        local g = BridgeGunfight
        if not g then return end
        yes = g.assignedId ~= nil
        if not yes and Bridge.body then yes = g.isAssigned(Bridge.body) == true end
    end)
    if not yes then
        -- not given one, but there's a gun in her bag we used before: still offer it
        yes = G.findOldGun() ~= nil
    end
    return yes
end
-- the gun she had last time (remembered when you switch to melee)
function G.findOldGun()
    local item = nil
    pcall(function()
        local m = md()
        local id = m and m.SWMLastGunId
        local b = Bridge.body
        if not (id and b) then return end
        item = BridgeGunRules.findGunItem(b, id, m.SWMLastGunType)
    end)
    return item
end
local function itemName(item)
    local n = nil pcall(function() n = item:getDisplayName() end)
    return n
end
-- names for the wheel: the gun and the melee weapon she has
function G.gunName()
    local n = nil
    pcall(function()
        local g = BridgeGunfight
        local item = (Bridge.body and g.assignedItem(Bridge.body)) or g.gunItem or G.findOldGun()
        n = itemName(item)
    end)
    return n or "gun"
end
function G.meleeName()
    local n = nil
    pcall(function() n = itemName(BridgeWeapon.assigned(Bridge.body)) end)
    return n or "melee weapon"
end
function G.usingGun()
    local use = "always"
    pcall(function() use = BridgeData.gunUseOf(Bridge.store) end)
    return use ~= "off"
end
local function say(list)
    pcall(function()
        local c = SWMChill
        if c and c.say then c.say(list[1 + ZombRand(#list)]) end
    end)
end
function G.setGun(on)
    local m = md()
    if not on then
        -- remember her gun, so switching back finds the same one
        pcall(function()
            local g = BridgeGunfight
            if g.assignedId ~= nil and m then
                m.SWMLastGunId = g.assignedId
                m.SWMLastGunType = g.gun and g.gun.fullType or nil
            end
        end)
    else
        -- the gun got taken off her somewhere along the way: give the old one back
        pcall(function()
            local g, b = BridgeGunfight, Bridge.body
            if b and g.assignedId == nil and not g.isAssigned(b) then
                local item = G.findOldGun()
                if item then g.assign(b, item) log("gave back her gun " .. tostring(itemName(item))) end
            end
            -- saving ammo had switched her to melee for now: that's not "no gun"
            g.meleeFallback = false
        end)
    end
    pcall(function() Bridge.setGunUse(on and "always" or "off") end)
    if on then
        say({ "Gun it is.", "Locked and loaded.", "Got it. Shooting, not swinging." })
    else
        say({ "Melee it is. Saving the bullets.", "Back to swinging.", "Okay, gun away." })
    end
    log("gun use " .. (on and "on" or "off"))
end

-- ------------------------------------------------------------- fire rate
-- (their mod waits about half a second between shots; we stretch or shorten that gap after each shot)
G.RATES = { "single", "normal", "auto" }
G.RATE_NAMES = { single = "Careful (single shots)", normal = "Normal", auto = "Full auto" }
function G.rate()
    local m = md()
    local r = m and m.SWMFireRate or "normal"
    if not G.RATE_NAMES[r] then r = "normal" end
    return r
end
function G.setRate(r)
    local m = md() if not m then return end
    m.SWMFireRate = r
    if r == "single" then say({ "One shot at a time. Got it.", "Slow and steady.", "Making every bullet count." })
    elseif r == "auto" then say({ "Spray it is.", "Full auto. Hold on to something.", "Okay, letting rip." })
    else say({ "Normal shooting.", "Back to normal.", "Got it." }) end
    log("fire rate " .. r)
end
function G.nextRate()
    local r = G.rate()
    for i, v in ipairs(G.RATES) do if v == r then return G.RATES[i % #G.RATES + 1] end end
    return "normal"
end
-- can the gun she's holding fire full auto?
function G.canAuto(item)
    local yes = false
    pcall(function()
        if not item then return end
        local list = item:getFireModePossibilities()
        if list then
            for i = 0, list:size() - 1 do
                if tostring(list:get(i)):lower():find("auto") then yes = true end
            end
        end
        if not yes and item.getFireMode and tostring(item:getFireMode()):lower():find("auto") then yes = true end
    end)
    return yes
end
local seenShot = nil
Events.OnTick.Add(function()
    local g = BridgeGunfight
    if not g or not g.lastShotAt or g.lastShotAt == seenShot then return end
    seenShot = g.lastShotAt
    local r = G.rate()
    if r == "single" then
        g.nextShotAt = math.max(g.nextShotAt or 0, g.lastShotAt + 70)       -- just over a second between shots
    elseif r == "auto" then
        if G.canAuto(g.gunItem) then
            g.nextShotAt = g.lastShotAt + 6                                  -- about 10 rounds a second
        else
            g.nextShotAt = g.lastShotAt + 14                                 -- semi-auto only: quick pulls
        end
    end
end)

-- ------------------------------------------------------------- ammo
G.AMMO = { "free", "conserve", "emergency" }
G.AMMO_NAMES = { free = "Use it freely", conserve = "Save it (a few zombies)", emergency = "Emergencies only (a horde)" }
function G.ammo()
    local a = "free"
    pcall(function() a = BridgeData.ammoReserveOf(Bridge.store) end)
    return a
end
function G.nextAmmo()
    local a = G.ammo()
    for i, v in ipairs(G.AMMO) do if v == a then return G.AMMO[i % #G.AMMO + 1] end end
    return "free"
end
function G.setAmmo(a)
    pcall(function() Bridge.setAmmoReserve(a) end)
    if a == "free" then say({ "Okay, shooting whenever.", "Ammo's for using." })
    elseif a == "conserve" then say({ "Saving ammo. Gun only when it gets busy.", "Got it, bullets are precious." })
    else say({ "Only if it's really bad. Got it.", "Gun's for emergencies then." }) end
    log("ammo " .. a)
end

log("ready")

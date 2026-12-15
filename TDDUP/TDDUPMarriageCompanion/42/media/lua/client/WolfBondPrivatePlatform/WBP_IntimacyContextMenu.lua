
-- WBP_IntimacyContextMenu.lua
-- WolfForge v1.10d18p5e
-- Restores the player-facing private scene trigger menu.
--
-- This does not re-enable random mature playback and does not auto-start scenes.
-- It calls the sanitized/renamed direct animation IDs through WolfBondIntimacy.Main,
-- allowing RelationshipCore/Gatekeeper + PrivatePlatform scene effects to do their work.

require "WolfBondPrivatePlatform/WBP_Config"
require "WolfBondPrivatePlatform/WBP_MatureRegistry"
local U = require "WolfBondPrivatePlatform/WBP_Utils"

WolfBondPrivatePlatform = WolfBondPrivatePlatform or {}
local WBP = WolfBondPrivatePlatform
local Registry = WBP.MatureRegistry

local Menu = WBP.IntimacyContextMenu or {}
WBP.IntimacyContextMenu = Menu
Menu.version = "1.1.41-hf68-unified-wheel-implied-route"
Menu.registered = Menu.registered == true

local function cfg()
    WBP.Config = WBP.Config or {}
    if WBP.Config.EnablePrivateIntimacyContextMenu == nil then WBP.Config.EnablePrivateIntimacyContextMenu = false end -- p5c: hidden from normal world context by default
    if WBP.Config.PrivateIntimacyContextMaxRange == nil then WBP.Config.PrivateIntimacyContextMaxRange = 2.75 end
    if WBP.Config.PrivateIntimacyContextRequireNearbyPartner == nil then WBP.Config.PrivateIntimacyContextRequireNearbyPartner = true end
    if WBP.Config.PrivateIntimacyContextShowHighDesire == nil then WBP.Config.PrivateIntimacyContextShowHighDesire = true end
    if WBP.Config.PrivateIntimacyContextShowDebugForce == nil then WBP.Config.PrivateIntimacyContextShowDebugForce = false end
    if WBP.Config.PrivateIntimacyContextShowPrintStatus == nil then WBP.Config.PrivateIntimacyContextShowPrintStatus = true end
    if WBP.Config.PrivateIntimacyContextSurface == nil then WBP.Config.PrivateIntimacyContextSurface = "debug_or_wheel" end -- "world" restores old right-click root
    if WBP.Config.EnablePrivateIntimacyInteractionWheel == nil then WBP.Config.EnablePrivateIntimacyInteractionWheel = true end
    return WBP.Config
end

local function safe(label, fn, fallback)
    local ok, a, b, c = pcall(fn)
    if ok then
        if a == nil then return fallback end
        return a, b, c
    end
    if cfg().Debug == true then print("[WolfBondPrivatePlatform] " .. tostring(label) .. " failed: " .. tostring(a)) end
    return fallback
end

local function toNumber(value, fallback)
    -- Build 42 / Kahlua can hand Java Double values to Lua. Calling tonumber()
    -- directly on a Java Double can throw "Double cannot be cast to String".
    -- Normalize through type/tostring so world-context scans never crash.
    if value == nil then return fallback end
    if type(value) == "number" then return value end
    local n = tonumber(tostring(value))
    if n == nil then return fallback end
    return n
end

local function getPlayerSafe(playerNum)
    if getSpecificPlayer then
        local p = safe("getSpecificPlayer", function() return getSpecificPlayer(playerNum or 0) end, nil)
        if p then return p end
    end
    if getPlayer then return safe("getPlayer", function() return getPlayer() end, nil) end
    return nil
end

local function charName(c)
    if not c then return "partner" end
    if WolfCompanion and WolfCompanion.getFullName then
        local name = safe("WolfCompanion.getFullName", function() return WolfCompanion.getFullName(c) end, nil)
        if name and tostring(name) ~= "" then return tostring(name) end
    end
    if c.getDescriptor then
        local d = safe("descriptor", function() return c:getDescriptor() end, nil)
        if d then
            local forename = d.getForename and safe("forename", function() return d:getForename() end, nil) or nil
            local surname = d.getSurname and safe("surname", function() return d:getSurname() end, nil) or nil
            local full = tostring(forename or "") .. " " .. tostring(surname or "")
            full = full:gsub("^%s+", ""):gsub("%s+$", "")
            if full ~= "" then return full end
        end
    end
    if c.getUsername then
        local u = safe("username", function() return c:getUsername() end, nil)
        if u and tostring(u) ~= "" then return tostring(u) end
    end
    return "partner"
end

local function speak(actor, text)
    if U and U.say then
        return U.say(actor, text)
    end
    if actor and actor.Say then
        local ok = pcall(function() actor:Say(text) end)
        return ok == true
    end
    return false
end

local function distSq(a, b)
    if not a or not b or not a.getX or not b.getX then return 999999 end
    local ax = toNumber(safe("a.x", function() return a:getX() end, 0), 0)
    local ay = toNumber(safe("a.y", function() return a:getY() end, 0), 0)
    local bx = toNumber(safe("b.x", function() return b:getX() end, 0), 0)
    local by = toNumber(safe("b.y", function() return b:getY() end, 0), 0)
    local dx, dy = ax - bx, ay - by
    return dx * dx + dy * dy
end

local function sameZ(a, b)
    if not a or not b or not a.getZ or not b.getZ then return true end
    local az = toNumber(safe("a.z", function() return a:getZ() end, 0), 0)
    local bz = toNumber(safe("b.z", function() return b:getZ() end, 0), 0)
    return math.floor(az) == math.floor(bz)
end

local function isDead(c)
    if not c then return true end
    if c.isDead and safe("isDead", function() return c:isDead() end, false) == true then return true end
    if c.getHealth then
        local hp = toNumber(safe("health", function() return c:getHealth() end, 1), 1)
        if hp <= 0 then return true end
    end
    return false
end

local function findNearbyPartner(playerNum, player)
    local maxRange = toNumber(cfg().PrivateIntimacyContextMaxRange, 2.75)
    local maxD2 = maxRange * maxRange

    if WolfCompanion and WolfCompanion.findNearbyInactiveMember then
        local m = safe("WolfCompanion.findNearbyInactiveMember", function() return WolfCompanion.findNearbyInactiveMember(playerNum or 0) end, nil)
        if m and m ~= player and not isDead(m) and sameZ(player, m) and distSq(player, m) <= maxD2 then return m end
    end

    if WolfCompanion and WolfCompanion.getInactiveMember then
        local m = safe("WolfCompanion.getInactiveMember", function() return WolfCompanion.getInactiveMember() end, nil)
        if m and m ~= player and not isDead(m) and sameZ(player, m) and distSq(player, m) <= maxD2 then return m end
    end

    local best, bestD2 = nil, maxD2
    if WolfCompanion and type(WolfCompanion.members) == "table" then
        for i = 1, #WolfCompanion.members do
            local m = WolfCompanion.members[i]
            if m and m ~= player and not isDead(m) and sameZ(player, m) then
                local d2 = distSq(player, m)
                if d2 <= bestD2 then best, bestD2 = m, d2 end
            end
        end
    end
    return best
end

local function getMain()
    local ok, Main = pcall(require, "WolfBondIntimacy/WBI_Main")
    if ok and Main and Main.PlayById then return Main end
    if WolfBondIntimacy and WolfBondIntimacy.Client and WolfBondIntimacy.Client.PlayById then return WolfBondIntimacy.Client end
    return nil
end

local function getStatusText(Main)
    local status = {}
    if WolfBondIntimacy and type(WolfBondIntimacy.GetStatus) == "function" then
        local ok, s = pcall(WolfBondIntimacy.GetStatus)
        if ok and type(s) == "table" then status = s end
    end
    local registered = Main and Main.AnimationUtils and Main.AnimationUtils.count and Main.AnimationUtils.count() or "?"
    local direct = Main and Main.AnimationUtils and Main.AnimationUtils.directCount and Main.AnimationUtils.directCount() or "?"
    local random = Main and Main.AnimationUtils and Main.AnimationUtils.randomCount and Main.AnimationUtils.randomCount() or "?"
    print("[WolfBondPrivatePlatform] intimacy context status menu=" .. tostring(Menu.version)
        .. " WBI=" .. tostring(status.version)
        .. " enabled=" .. tostring(status.enabled)
        .. " animationEnabled=" .. tostring(status.animationEnabled)
        .. " directPlayback=" .. tostring(status.directPlaybackEnabled)
        .. " randomPlayback=" .. tostring(status.randomPlaybackEnabled)
        .. " registered=" .. tostring(registered)
        .. " directCandidates=" .. tostring(direct)
        .. " randomCandidates=" .. tostring(random)
        .. " mappedActive=" .. tostring(Registry and Registry.ActiveAnimationIds and #Registry.ActiveAnimationIds or "?"))
end

local rows = {
    {
        group = "Soft / conception-capable",
        entries = {
            { label = "Soft: Face-to-face", id = "Bond_Missionary" },
            { label = "Soft: Partner-over", id = "Bond_Cowgirl" },
            { label = "Soft: Side-by-side", id = "Bond_SidePaired" },
            { label = "Soft: Standing/close", id = "Bond_Tower" },
            { label = "Soft: Rear-facing", id = "Bond_Doggy" },
        },
    },
    {
        group = "Oral / hygiene-gated",
        entries = {
            { label = "Oral: Soft", id = "Bond_BJ" },
            { label = "Oral: Dom/close", id = "Bond_OralDomination" },
            { label = "Oral: High desire", id = "RoughBond_KneeBJ" },
        },
    },
    {
        group = "High desire / direct only",
        highDesire = true,
        entries = {
            { label = "High desire: Rear-facing", id = "RoughBond_Doggy" },
            { label = "High desire: Rear-facing 2", id = "RoughBond_DoggyDomination" },
            { label = "High desire: Standing", id = "RoughBond_Stand_Paired" },
            { label = "High desire: Ground", id = "RoughBond_ontheground" },
            { label = "High desire: Faceplant", id = "RoughBond_faceplant" },
            { label = "High desire: Hands", id = "RoughBond_hands" },
            { label = "High desire: Head/close", id = "RoughBond_headz" },
            { label = "High desire: Rear-route acrobat", id = "RoughBond_Acrobat_Tone_Inter" },
        },
    },
}

local function animationKnown(Main, id)
    if not Main or not Main.AnimationUtils or not Main.AnimationUtils.getById then return false end
    return Main.AnimationUtils.getById(id) ~= nil
end

local function mappedBucket(id)
    if not Registry then return nil, nil end
    if Registry.GetBucketForAnimationId then
        return Registry.GetBucketForAnimationId(id, true)
    end
    return nil, nil
end

local function play(player, partner, id, force)
    -- The Relationship wheel can be opened from conversational range; a private
    -- timed action must still require both nearby adult actors at launch.
    local maxRange = toNumber(cfg().PrivateIntimacyContextMaxRange, 2.75)
    if not player or not partner or isDead(player) or isDead(partner)
        or not sameZ(player, partner) or distSq(player, partner) > maxRange * maxRange then
        speak(player, "We need to be closer for a private moment.")
        return nil
    end
    local Main = getMain()
    if not Main then
        speak(player, "Intimacy animation gateway is not ready.")
        print("[WolfBondPrivatePlatform] context trigger failed: WolfBondIntimacy/WBI_Main unavailable")
        return nil
    end

    if Registry and Registry.RebuildActiveAnimationIndex then safe("Registry.RebuildActiveAnimationIndex", function() Registry.RebuildActiveAnimationIndex() end, nil) end

    if not animationKnown(Main, id) then
        speak(player, "That animation is not registered.")
        print("[WolfBondPrivatePlatform] context trigger blocked: unknown animation id=" .. tostring(id))
        return nil
    end

    local options = {
        WBP_contextMenu = true,
        allowRandom = false,
        disableCancel = false,
        cancelOnAim = true,
        directContextTrigger = true,

        -- p5d current-focus test path: make the visual/gameplay presentation
        -- run when the animation starts. This does not enable random scenes.
        autoUndress = true,
        autoRedress = true,
        enableLegacyFx = true,
        enableSounds = WolfBondIntimacy and WolfBondIntimacy.Config
            and WolfBondIntimacy.Config.SoundEventsEnabled == true,
        forcePrivacyOverlay = false,
        wbpScenePresentation = true,
    }
    -- Context wheel always passes the normal consent / hygiene / family gates.
    -- The old force flag is accepted for API compatibility but never bypasses them.

    local result = Main.PlayById({ player, partner }, id, options, nil)
    if not result then
        print("[WolfBondPrivatePlatform] context trigger returned nil id=" .. tostring(id) .. " partner=" .. tostring(charName(partner)) .. " force=" .. tostring(force == true))
    else
        print("[WolfBondPrivatePlatform] context trigger started id=" .. tostring(id) .. " partner=" .. tostring(charName(partner)))
    end
    return result
end

local function addSub(context, parent, label)
    local opt = parent:addOption(label, nil, nil)
    local sub = context:getNew(parent)
    parent:addSubMenu(opt, sub)
    return sub
end

local function addAnimationOption(sub, player, partner, entry, force)
    local Main = getMain()
    local known = Main and animationKnown(Main, entry.id) == true
    local bucketName, bucket = mappedBucket(entry.id)
    local label = entry.label
    if cfg().Debug == true then label = label .. " [" .. tostring(entry.id) .. "]" end
    local opt = sub:addOption(label, { player = player, partner = partner, id = entry.id, force = force == true }, function(data)
        play(data.player, data.partner, data.id, data.force == true)
    end)
    if opt and not known then
        opt.notAvailable = true
        opt.toolTip = ISToolTip and ISToolTip:new() or nil
        if opt.toolTip then
            opt.toolTip:initialise()
            opt.toolTip.description = "This renamed animation ID is not registered in WolfBondIntimacyPlatform."
        end
    elseif opt and bucket and bucket.enabled == false and force ~= true then
        opt.notAvailable = true
        opt.toolTip = ISToolTip and ISToolTip:new() or nil
        if opt.toolTip then
            opt.toolTip:initialise()
            opt.toolTip.description = "This bucket is currently disabled by the private mature registry."
        end
    end
    return opt
end


function Menu.FindNearbyPartner(playerNum, player)
    player = player or getPlayerSafe(playerNum)
    if not player then return nil end
    return findNearbyPartner(playerNum, player)
end

function Menu.PlayById(player, partner, id, force)
    return play(player, partner, id, force == true)
end

function Menu.PrintStatus()
    return getStatusText(getMain())
end

local function addRadialSlice(menu, label, texPath, fn)
    if not menu or not menu.addSlice then return end
    local tex = nil
    if texPath and getTexture then
        local ok, result = pcall(function() return getTexture(texPath) end)
        if ok then tex = result end
    end
    menu:addSlice(label, tex, function(callback)
        if type(callback) == "function" then
            local ok, err = pcall(callback)
            if not ok then print("[WolfBondPrivatePlatform] radial callback failed: " .. tostring(err)) end
        end
    end, fn)
end


local function displayRadial(menu, playerNum)
    if not menu then return false end
    if menu.center then
        menu:center()
    else
        local x = getPlayerScreenLeft(playerNum) + getPlayerScreenWidth(playerNum) / 2 - menu:getWidth() / 2
        local y = getPlayerScreenTop(playerNum) + getPlayerScreenHeight(playerNum) / 2 - menu:getHeight() / 2
        menu:setX(x)
        menu:setY(y)
    end
    menu:addToUIManager()
    if setPlayerButtonsActive then setPlayerButtonsActive(playerNum, false) end
    return true
end

local function tex(path)
    if not path or not getTexture then return nil end
    local ok, t = pcall(function() return getTexture(path) end)
    if ok then return t end
    return nil
end

local ICONS = {
    heart = "media/ui/TDDUPCommandWheel/TDDUP_UI_Affection.png",
    talk = "media/ui/TDDUPCommandWheel/TDDUP_UI_Talk.png",
    follow = "media/ui/TDDUPCommandWheel/TDDUP_UI_Follow.png",
    stay = "media/ui/TDDUPCommandWheel/TDDUP_UI_Stay.png",
    guard = "media/ui/TDDUPCommandWheel/TDDUP_UI_Stay.png",
    relax = "media/ui/TDDUPCommandWheel/TDDUP_UI_Reassure.png",
    back = "media/ui/TDDUPCommandWheel/TDDUP_UI_SwitchBack.png",
    kiss = "media/ui/TDDUPCommandWheel/TDDUP_UI_Kiss.png",
    hug = "media/ui/TDDUPCommandWheel/TDDUP_UI_Hug.png",
    hands = "media/ui/TDDUPCommandWheel/TDDUP_UI_HoldHands.png",
    reassure = "media/ui/TDDUPCommandWheel/TDDUP_UI_Reassure.png",
    affection = "media/ui/TDDUPCommandWheel/TDDUP_UI_Affection.png",
    desire = "media/ui/TDDUPCommandWheel/TDDUP_INT_Desire.png",
    soft = "media/ui/TDDUPCommandWheel/TDDUP_INT_Soft.png",
    oral = "media/ui/TDDUPCommandWheel/TDDUP_INT_Oral.png",
    hard = "media/ui/TDDUPCommandWheel/TDDUP_INT_HighDesire.png",
    privacy = "media/ui/TDDUPCommandWheel/TDDUP_INT_Privacy.png",
    face = "media/ui/TDDUPCommandWheel/TDDUP_INT_FaceToFace.png",
    partner = "media/ui/TDDUPCommandWheel/TDDUP_INT_PartnerOver.png",
    side = "media/ui/TDDUPCommandWheel/TDDUP_INT_Side.png",
    standing = "media/ui/TDDUPCommandWheel/TDDUP_INT_Standing.png",
    rear = "media/ui/TDDUPCommandWheel/TDDUP_INT_Rear.png",
    oral_soft = "media/ui/TDDUPCommandWheel/TDDUP_INT_OralSoft.png",
    oral_close = "media/ui/TDDUPCommandWheel/TDDUP_INT_OralClose.png",
    oral_high = "media/ui/TDDUPCommandWheel/TDDUP_INT_OralHigh.png",
    rear_high = "media/ui/TDDUPCommandWheel/TDDUP_INT_RearHigh.png",
    rear_high2 = "media/ui/TDDUPCommandWheel/TDDUP_INT_RearHigh2.png",
    standing_high = "media/ui/TDDUPCommandWheel/TDDUP_INT_StandingHigh.png",
    ground_high = "media/ui/TDDUPCommandWheel/TDDUP_INT_GroundHigh.png",
}

local function slice(menu, label, icon, fn)
    if not menu or not menu.addSlice then return end
    menu:addSlice(label, tex(ICONS[icon] or icon), fn)
end

local function commandSpouse(cmd, player, partner)
    if not partner then
        speak(player, "No partner close enough.")
        return false
    end
    if not WolfCompanion then
        speak(player, "WolfCompanion commands are not ready.")
        return false
    end
    local ok = false
    if cmd == "follow" and WolfCompanion.commandFollow then ok = safe("commandFollow", function() WolfCompanion.commandFollow(partner); return true end, false) == true end
    if cmd == "stay" and WolfCompanion.commandStay then ok = safe("commandStay", function() WolfCompanion.commandStay(partner); return true end, false) == true end
    if cmd == "guard" and WolfCompanion.commandGuardPosition then ok = safe("commandGuard", function() WolfCompanion.commandGuardPosition(partner); return true end, false) == true end
    if cmd == "relax" and WolfCompanion.commandRelax then ok = safe("commandRelax", function() WolfCompanion.commandRelax(partner); return true end, false) == true end
    if ok then print("[WolfBondPrivatePlatform] spouse wheel command=" .. tostring(cmd) .. " partner=" .. tostring(charName(partner))) end
    return ok
end

local function doAffection(player, partner, kind)
    if WolfBondAffectionBridge and WolfBondAffectionBridge.DoAffection then
        return safe("WBA.DoAffection", function() WolfBondAffectionBridge.DoAffection(player, partner, kind); return true end, false)
    end
    speak(player, "Affection bridge is not ready.")
    return false
end

local function menuBase(playerNum)
    playerNum = tonumber(playerNum) or 0
    local player = getPlayerSafe(playerNum)
    if not player then return nil, nil, nil, nil end
    local partner = findNearbyPartner(playerNum, player)
    if not (getPlayerRadialMenu and ISRadialMenu) then
        print("[WolfBondPrivatePlatform] spouse wheel unavailable: radial menu API missing")
        return nil, player, partner, nil
    end
    local menu = getPlayerRadialMenu(playerNum)
    if not menu then return nil, player, partner, nil end
    menu:clear()
    return menu, player, partner, playerNum
end

function Menu.OpenSpouseWheel(playerNum)
    -- Maintain the one authoritative TDDUP command wheel, including its
    -- Relationship submenu. External emote aliases use this route too.
    local wheel = WolfCompanion and WolfCompanion.CommandWheel
    if wheel and wheel.openFlatCommands then
        wheel.openFlatCommands({playerNum = playerNum or 0})
        return true
    end
    return false
end

local function backToRelationship(playerNum, partner)
    local wheel = WolfCompanion and WolfCompanion.CommandWheel
    if wheel and wheel.openRelationship then
        wheel.openRelationship({playerNum = playerNum or 0, member = partner})
        return true
    end
    return Menu.OpenSpouseWheel(playerNum)
end

function Menu.OpenIntimacyWheel(playerNum)
    local menu, player, partner, pn = menuBase(playerNum)
    if not menu then return false end
    if not partner then speak(player, "No partner close enough.") end

    slice(menu, "Intimate", "affection", function() Menu.OpenIntimateWheel(pn) end)
    slice(menu, "Desire", "desire", function() Menu.OpenDesireWheel(pn) end)
    slice(menu, "Privacy\nToggle", "privacy", function()
        local ok, Censor = pcall(require, "WolfBondIntimacy/WBI_Censorship")
        if ok and Censor and Censor.Toggle then Censor.Toggle(player) end
    end)
    slice(menu, "Status", "talk", function() getStatusText(getMain()) end)
    slice(menu, "Back", "back", function() backToRelationship(pn, partner) end)
    displayRadial(menu, pn)
    return true
end

function Menu.OpenIntimateWheel(playerNum)
    local menu, player, partner, pn = menuBase(playerNum)
    if not menu then return false end
    slice(menu, "Kiss", "kiss", function() doAffection(player, partner, "cheek_kiss") end)
    slice(menu, "Hug", "hug", function() doAffection(player, partner, "comfort_hug") end)
    slice(menu, "Hold\nHands", "hands", function() doAffection(player, partner, "hold_hands") end)
    slice(menu, "Reassure", "reassure", function() doAffection(player, partner, "reassure") end)
    slice(menu, "Back", "back", function() backToRelationship(pn, partner) end)
    displayRadial(menu, pn)
    return true
end

function Menu.OpenDesireWheel(playerNum)
    local menu, player, partner, pn = menuBase(playerNum)
    if not menu then return false end
    slice(menu, "Oral", "oral", function() Menu.OpenOralWheel(pn) end)
    slice(menu, "Soft", "soft", function() Menu.OpenSoftWheel(pn) end)
    slice(menu, "Hard", "hard", function() Menu.OpenHardWheel(pn) end)
    slice(menu, "Back", "back", function() backToRelationship(pn, partner) end)
    displayRadial(menu, pn)
    return true
end

function Menu.OpenSoftWheel(playerNum)
    local menu, player, partner, pn = menuBase(playerNum)
    if not menu then return false end
    slice(menu, "Face\nto Face", "face", function() play(player, partner, "Bond_Missionary", true) end)
    slice(menu, "Partner\nOver", "partner", function() play(player, partner, "Bond_Cowgirl", true) end)
    slice(menu, "Side", "side", function() play(player, partner, "Bond_SidePaired", true) end)
    slice(menu, "Standing", "standing", function() play(player, partner, "Bond_Tower", true) end)
    slice(menu, "Rear", "rear", function() play(player, partner, "Bond_Doggy", true) end)
    slice(menu, "Back", "back", function() Menu.OpenDesireWheel(pn) end)
    displayRadial(menu, pn)
    return true
end

function Menu.OpenOralWheel(playerNum)
    local menu, player, partner, pn = menuBase(playerNum)
    if not menu then return false end
    slice(menu, "Oral\nSoft", "oral_soft", function() play(player, partner, "Bond_BJ", true) end)
    slice(menu, "Oral\nClose", "oral_close", function() play(player, partner, "Bond_OralDomination", true) end)
    slice(menu, "High\nDesire", "oral_high", function() play(player, partner, "RoughBond_KneeBJ", true) end)
    slice(menu, "Back", "back", function() Menu.OpenDesireWheel(pn) end)
    displayRadial(menu, pn)
    return true
end

function Menu.OpenHardWheel(playerNum)
    local menu, player, partner, pn = menuBase(playerNum)
    if not menu then return false end
    slice(menu, "Rear", "rear_high", function() play(player, partner, "RoughBond_Doggy", true) end)
    slice(menu, "Rear 2", "rear_high2", function() play(player, partner, "RoughBond_DoggyDomination", true) end)
    slice(menu, "Standing", "standing_high", function() play(player, partner, "RoughBond_Stand_Paired", true) end)
    slice(menu, "Ground", "ground_high", function() play(player, partner, "RoughBond_ontheground", true) end)
    slice(menu, "Back", "back", function() Menu.OpenDesireWheel(pn) end)
    displayRadial(menu, pn)
    return true
end

-- Backward-compatible alias. p5e opens the full spouse wheel instead of only the
-- current-focus adult test wheel.
function Menu.OpenRadial(playerNum)
    return Menu.OpenSpouseWheel(playerNum)
end


function WolfBond_ShowSpouseIntimacyWheel(playerNum)
    if WolfBondPrivatePlatform and WolfBondPrivatePlatform.IntimacyContextMenu and WolfBondPrivatePlatform.IntimacyContextMenu.OpenSpouseWheel then
        return WolfBondPrivatePlatform.IntimacyContextMenu.OpenSpouseWheel(playerNum or 0)
    end
    print("[WolfBondPrivatePlatform] spouse wheel API unavailable")
    return false
end


function Menu.OnFillWorldObjectContextMenu(playerNum, context, worldobjects, test)
    if test or not context then return end
    local C = cfg()
    if C.PublicFamilyFriendlyMode == true or C.EnablePrivateIntimacyContextMenu ~= true then return end
    if C.PrivateIntimacyContextSurface ~= "world" then return end -- p5c: normal right-click stays clean; use debug root/wheel

    local player = getPlayerSafe(playerNum)
    if not player then return end

    local partner = findNearbyPartner(playerNum, player)
    if not partner and C.PrivateIntimacyContextRequireNearbyPartner == true then return end

    local partnerName = charName(partner)
    local root = context:addOption("WolfBond: Private Intimacy" .. (partner and (" with " .. partnerName) or ""), nil, nil)
    local sub = context:getNew(context)
    context:addSubMenu(root, sub)

    if C.PrivateIntimacyContextShowPrintStatus == true then
        sub:addOption("Print intimacy animation status", player, function()
            getStatusText(getMain())
        end)
    end

    sub:addOption("Toggle privacy overlay", player, function(p)
        local ok, Censor = pcall(require, "WolfBondIntimacy/WBI_Censorship")
        if ok and Censor and Censor.Toggle then Censor.Toggle(p) end
    end)

    if not partner then
        local opt = sub:addOption("No nearby partner in range", nil, function() end)
        if opt then opt.notAvailable = true end
        return
    end

    for _, group in ipairs(rows) do
        if not group.highDesire or C.PrivateIntimacyContextShowHighDesire == true then
            local gsub = addSub(context, sub, group.group)
            for _, entry in ipairs(group.entries or {}) do
                addAnimationOption(gsub, player, partner, entry, false)
            end
        end
    end

    if C.PrivateIntimacyContextShowDebugForce == true then
        local fsub = addSub(context, sub, "Debug force play / skip relationship gate")
        for _, group in ipairs(rows) do
            for _, entry in ipairs(group.entries or {}) do
                addAnimationOption(fsub, player, partner, entry, true)
            end
        end
    end
end

function Menu.Register()
    if Menu.registered == true then return true end
    if Events and Events.OnFillWorldObjectContextMenu then
        Events.OnFillWorldObjectContextMenu.Add(Menu.OnFillWorldObjectContextMenu)
        Menu.registered = true
        print("[WolfBondPrivatePlatform] intimacy context trigger API loaded " .. tostring(Menu.version) .. "; world context hidden by default, spouse hierarchy wheel ready, random disabled")
        return true
    end
    return false
end

Menu.Register()
return Menu

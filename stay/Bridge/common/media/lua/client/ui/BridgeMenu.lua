








BridgeMenu = BridgeMenu or {}

local UI_BORDER_SPACING = 10

local function log(text) if BridgeLog ~= nil and BridgeLog.on() then print("[BridgeMenu] " .. tostring(text)) end end
local function warn(text) print("[BridgeMenu] " .. tostring(text)) end

local function tr(key, a)
    if BridgeData ~= nil and type(BridgeData.text) == "function" then return BridgeData.text(key, a) end
    local text = key
    pcall(function()
        if a ~= nil then text = getText("IGUI_NotAlone_" .. key, a) else text = getText("IGUI_NotAlone_" .. key) end
    end)
    return text
end


local function tip(option, text)
    pcall(function()
        local t = ISInventoryPaneContextMenu.addToolTip()
        t.description = text
        option.toolTip = t
    end)
end

BridgeMenu.TreeContext = {}
BridgeMenu.TreeContext.__index = BridgeMenu.TreeContext

function BridgeMenu.TreeContext.new(parent)
    return setmetatable({
        player = parent and parent.player or 0,
        options = {},
        numOptions = 0,
        submenus = {},
        subOptionNums = 0,
        isTreeContext = true,
    }, BridgeMenu.TreeContext)
end

function BridgeMenu.TreeContext:addOption(name, target, onSelect, p1, p2, p3, p4, p5, p6, p7, p8, p9, p10)
    local option = {
        id = #self.options + 1,
        name = name,
        onSelect = onSelect,
        target = target,
        param1 = p1, param2 = p2, param3 = p3, param4 = p4, param5 = p5,
        param6 = p6, param7 = p7, param8 = p8, param9 = p9, param10 = p10,
        subOption = nil,
    }
    table.insert(self.options, option)
    self.numOptions = #self.options
    return option
end

function BridgeMenu.TreeContext:addOptionOnTop(name, target, onSelect, p1, p2, p3, p4, p5, p6, p7, p8, p9, p10)
    local option = {
        id = 1,
        name = name,
        onSelect = onSelect,
        target = target,
        param1 = p1, param2 = p2, param3 = p3, param4 = p4, param5 = p5,
        param6 = p6, param7 = p7, param8 = p8, param9 = p9, param10 = p10,
        subOption = nil,
    }
    table.insert(self.options, 1, option)
    for i, o in ipairs(self.options) do o.id = i end
    self.numOptions = #self.options
    return option
end

function BridgeMenu.TreeContext:addSubMenu(option, menu)
    self.subOptionNums = self.subOptionNums + 1
    option.subOption = self.subOptionNums
    self.submenus[self.subOptionNums] = menu
end

function BridgeMenu.TreeContext:getOptionFromName(name)
    for _, option in ipairs(self.options) do
        if option.name == name then return option end
    end
    return nil
end

function BridgeMenu.TreeContext:getSubMenu(id)
    return self.submenus[id]
end

function BridgeMenu.TreeContext:isEmpty()
    return #self.options == 0
end

function BridgeMenu.submenu(context)
    if context ~= nil and context.isTreeContext then
        return BridgeMenu.TreeContext.new(context)
    end
    return ISContextMenu:getNew(context)
end

local MISSING_KEY = {
    axe = "Need_Axe",
    implement = "Need_CleanImplement",
    cleaner = "Need_Cleaner",
    both = "Need_CleanSupplies",
    cut = "Need_Cut",
    crowbar = "Need_Crowbar",
    cropFeed = "Need_Feed",
    cureMildew = "Need_Spray",
    cureFlies = "Need_Spray",
    cureSlugs = "Need_Spray",
    cureAphids = "Need_Spray",
}


local function jobTip(option, kind)
    local missing = nil
    pcall(function()
        local def = BridgeTask ~= nil and BridgeTask.kinds[kind] or nil
        if def ~= nil and def.missing ~= nil then missing = def.missing(Bridge.body) end
    end)
    local key = missing ~= nil and MISSING_KEY[missing] or nil
    if key ~= nil then tip(option, tr(key)) end
end

local function name() return Bridge.companionName() end



BridgeMenu.TALK_RANGE = 12

BridgeMenu.SHOW_STATUS = false

BridgeMenu.NEW_SEEN_PREFIX = "bridge/companion_new_"
BridgeMenu.newHintSeen = nil
BridgeMenu.newHintKey = nil


local function hintWorldKey()
    local key = nil
    pcall(function()
        local w = getWorld()
        key = tostring(w:getGameMode()) .. "_" .. tostring(w:getWorld())
    end)
    if key == nil then return nil end
    return (string.gsub(key, "[^%w%-_]", "_"))
end


local function hintFile(key)
    return BridgeMenu.NEW_SEEN_PREFIX .. key .. ".txt"
end


function BridgeMenu.resetNewHintCache()
    BridgeMenu.newHintSeen = nil
    BridgeMenu.newHintKey = nil
end


function BridgeMenu.newHintOn()
    if BridgeData ~= nil and type(BridgeData.wants) == "function" then
        local store = nil
        if Bridge ~= nil then store = Bridge.store end
        if BridgeData.wants(store) == false then return false end
    end
    if BridgeMenu.newHintSeen == false then return true end
    if BridgeMenu.newHintSeen == true then return false end
    local key = hintWorldKey()
    if key == nil then return true end
    if BridgeMenu.newHintKey ~= key then
        BridgeMenu.newHintKey = key
        BridgeMenu.newHintSeen = false
        local seen = false
        pcall(function()
            local reader = getModStorage():reader(hintFile(key))
            if reader == nil then return end
            local line = reader:readLine()
            if line ~= nil then seen = true end
            reader:close()
        end)
        if seen then BridgeMenu.newHintSeen = true end
    end
    return BridgeMenu.newHintSeen ~= true
end


function BridgeMenu.dismissNewHint()
    if not BridgeMenu.newHintOn() then return end
    BridgeMenu.newHintSeen = true
    local key = BridgeMenu.newHintKey or hintWorldKey()
    if key == nil then return end
    local ok = pcall(function()
        local writer = getModStorage():writer(hintFile(key))
        writer:write("seen\n")
        writer:close()
    end)
    if ok then log("new hint dismissed for " .. tostring(key)) end
end


local function present()
    if Bridge.alive() then return true end

    if Bridge.mp and Bridge.store ~= nil and Bridge.store.bodyId ~= nil then
        for _, info in pairs(Bridge.bodiesSeen()) do
            if info.who == BridgeData.me() then return true end
        end
    end
    return false
end

function BridgeMenu.isPresent() return present() end



function BridgeMenu.inCarWithRed()
    return BridgeCar ~= nil and BridgeCar.withRed(BridgeData.owner())
end



function BridgeMenu.lit()
    return (present() and BridgeMenu.inTalkRange()) or BridgeMenu.inCarWithRed()
end



function BridgeMenu.inTalkRange()
    local red = BridgeData.owner()
    if red == nil then return false end
    local function close(z)
        local yes = false
        pcall(function()
            local dx, dy = z:getX() - red:getX(), z:getY() - red:getY()
            yes = dx * dx + dy * dy <= BridgeMenu.TALK_RANGE * BridgeMenu.TALK_RANGE
                and math.abs(z:getZ() - red:getZ()) < 1.5
        end)
        return yes
    end
    if Bridge.alive() then return close(Bridge.body) end
    for z, info in pairs(Bridge.bodiesSeen()) do
        if info.who == BridgeData.me() and close(z) then return true end
    end
    return false
end


local function cursorSquare(playerNum)
    local sq = nil
    pcall(function()
        local pn = playerNum or 0
        local z = 0
        local red = (BridgeData ~= nil and BridgeData.owner ~= nil) and BridgeData.owner() or nil
        if red ~= nil then z = math.floor(red:getZ() + 0.01) end
        local mx, my = getMouseX(), getMouseY()
        local x = math.floor(screenToIsoX(pn, mx, my, z))
        local y = math.floor(screenToIsoY(pn, mx, my, z))
        sq = getCell():getGridSquare(x, y, z)
    end)
    return sq
end

local function clickedSquare(worldobjects, playerNum)
    local sq = cursorSquare(playerNum)
    if sq ~= nil then return sq end
    for _, o in ipairs(worldobjects or {}) do
        local s = nil
        pcall(function() s = o:getSquare() end)
        if s ~= nil then return s end
    end
    return nil
end

local function emptySpaceUnder(worldobjects, playerNum)
    local sq = clickedSquare(worldobjects, playerNum)
    if sq == nil then return false end
    local clear = true
    pcall(function()
        local floor = nil
        pcall(function() floor = sq:getFloor() end)
        local objects = sq:getObjects()
        if objects ~= nil then
            for i = 0, objects:size() - 1 do
                local o = objects:get(i)
                if o ~= nil and o ~= floor then
                    local isFloor = false
                    pcall(function() isFloor = o:hasProperty(IsoFlagType.solidfloor) == true end)
                    if not isFloor then
                        local live = true
                        pcall(function() live = o:getObjectIndex() >= 0 end)
                        if live then clear = false break end
                    end
                end
            end
        end
        if clear then
            local wobs = nil
            pcall(function() wobs = sq:getWorldObjects() end)
            if wobs ~= nil and wobs:size() > 0 then clear = false end
        end
    end)
    return clear
end



function BridgeMenu.statusParts(short)
    local st = Bridge.store
    local mode = BridgeData.modeOf(st)
    local function line(key)
        if short then return tr(key .. "Short") end
        return tr(key, name())
    end
    local tag = ""
    pcall(function() tag = BridgeSocial.label() end)
    if tag == nil then tag = "" end
    local function withTag(text)
        if tag ~= "" then return text, tag end
        return text, ""
    end
    if BridgeMeet ~= nil and type(BridgeMeet.unjoined) == "function" and BridgeMeet.unjoined() then
        return withTag(tr("MeetNotYet"))
    end
    if BridgeCar ~= nil and BridgeCar.inCarForMenu() then
        if BridgeMenu.inCarWithRed() then return withTag(line("StatusInCar")) end
        return line("StatusInCar"), ""
    end
    if present() then
        local key = "StatusHere"
        if mode == "rest" then key = "StatusResting"
        elseif mode == "wait" then key = "StatusWaiting"
        elseif mode == "home" then key = "StatusHome" end
        return withTag(line(key))
    end
    if BridgeData.wants(st) and mode ~= "follow" and st ~= nil and st.waitX ~= nil then
        if mode == "home" then return line("StatusHome"), "" end
        return line("StatusWaiting"), ""
    end
    return line("StatusAway"), ""
end

function BridgeMenu.status(short)
    local left = BridgeMenu.statusParts(short)
    return left
end



function BridgeMenu.onCall()
    if not present() then Bridge.greetOnReveal = true end
    Bridge.call()
end

function BridgeMenu.onReport()
    if BridgeReport == nil or type(BridgeReport.generate) ~= "function" then return end
    local ok, text, path, wrote, copied = pcall(BridgeReport.generate)
    local player = nil
    if BridgeData ~= nil and type(BridgeData.owner) == "function" then player = BridgeData.owner() end
    local msg = nil
    local good = false
    if not ok then
        msg = "error: " .. tostring(text)
    elseif wrote == false then
        msg = "Could not write " .. tostring(path)
    elseif copied then
        msg = tr("ReportDone", "Zomboid\\Lua\\" .. tostring(path))
        good = true
    else
        msg = "Zomboid\\Lua\\" .. tostring(path) .. " (clipboard unavailable)"
    end
    if player ~= nil then
        if good then
            pcall(function() HaloTextHelper.addGoodText(player, msg) end)
        else
            pcall(function() HaloTextHelper.addBadText(player, msg) end)
        end
    end
    log("report menu path=" .. tostring(path) .. " wrote=" .. tostring(wrote) .. " copied=" .. tostring(copied))
end

function BridgeMenu.onFollow()
    local res = Bridge.setMode("follow")
    if res == "mode=follow" then Bridge.noteEvent("order", "follow") end
        Bridge.speakAck("Follow")
end

function BridgeMenu.onWait()
    local res = Bridge.setMode("wait")
    if res == "mode=wait" then Bridge.noteEvent("order", "wait") end
        Bridge.speakAck("Wait")
end

function BridgeMenu.onRest()
    local res = Bridge.setMode("rest")
    if res == "mode=rest" then Bridge.noteEvent("order", "rest") end
        Bridge.speakAck("Rest")
end

function BridgeMenu.onHome()
    local h = nil
    pcall(function() h = BridgeHome ~= nil and BridgeHome.get() or nil end)
    if h == nil then
        Bridge.speakText(tr("HomeNone"))
        return
    end
    local inside = false
    if Bridge ~= nil and Bridge.body ~= nil then
        pcall(function()
            inside = BridgeHome.inArea(Bridge.body:getX(), Bridge.body:getY(), Bridge.body:getZ(), 0) == true
        end)
    end
    if not inside then
        Bridge.speakText(tr("HomeModeOutside"))
        return
    end
    local res = Bridge.setMode("home")
    if res == "no home" then
        Bridge.speakText(tr("HomeNone"))
    else
        Bridge.noteEvent("order", "home")
        Bridge.speakAck("HomeMode")
    end
end

function BridgeMenu.onHeal()
    local res = BridgeHeal.request()
    log("heal from menu: " .. tostring(res))
end

function BridgeMenu.onEquip(playerNum)
    if BridgeEquip ~= nil and type(BridgeEquip.toggle) == "function" then BridgeEquip.toggle(playerNum) end
end

function BridgeMenu.onExercise()
    if BridgeExercise == nil or type(BridgeExercise.start) ~= "function" then return end
    local function go()
        local res = BridgeExercise.start(false)
        log("exercise from menu: " .. tostring(res))
    end
    local rec = Bridge.store
    if BridgeExercise.showNotice ~= nil and not BridgeExercise.noticeShown
        and (rec == nil or rec.exerciseTold ~= true) then
        BridgeExercise.showNotice(go)
    else
        go()
    end
end

function BridgeMenu.onGoodbye()
    Bridge.goodbye()
end


function BridgeMenu.onKeepSide(side)
    local res = Bridge.setKeep(side)
    if res == "keep=" .. tostring(side) then Bridge.noteEvent("order", "keep " .. tostring(side)) end
        if present() then Bridge.speakAck("Keep_" .. tostring(side)) end
end


function BridgeMenu.onKeepDistance(which)
    local far = which == "far"
    Bridge.setFar(far)
    Bridge.noteEvent("order", far and "keep farther" or "keep closer")
        if present() then Bridge.speakAck(far and "KeepFarther" or "KeepCloser") end
end


function BridgeMenu.onCombat(mode)
    local res = Bridge.setCombat(mode)
    if res == "combat=" .. tostring(mode) then Bridge.noteEvent("order", "combat " .. tostring(mode)) end
        if present() then Bridge.speakAck("Combat_" .. tostring(mode)) end
end




function BridgeMenu.onTorch(mode)
    if Bridge ~= nil and type(Bridge.setTorchMode) == "function" then Bridge.setTorchMode(mode) end
end


function BridgeMenu.onGunUse(mode)
    if Bridge ~= nil and type(Bridge.setGunUse) == "function" then Bridge.setGunUse(mode) end
end


function BridgeMenu.onAmmoReserve(mode)
    if Bridge ~= nil and type(Bridge.setAmmoReserve) == "function" then Bridge.setAmmoReserve(mode) end
end


function BridgeMenu.onGunMelee(on)
    if Bridge ~= nil and type(Bridge.setOption) == "function" then Bridge.setOption("gunMelee", on == true) end
end


function BridgeMenu.onGunReloadIdle(on)
    if Bridge ~= nil and type(Bridge.setOption) == "function" then Bridge.setOption("gunReloadIdle", on == true) end
    if BridgeGunfight ~= nil and type(BridgeGunfight.clearManualEjectHold) == "function" then
        BridgeGunfight.clearManualEjectHold()
    end
end


function BridgeMenu.onGunMagCare(on)
    if Bridge ~= nil and type(Bridge.setOption) == "function" then Bridge.setOption("gunMagCare", on == true) end
    if BridgeGunfight ~= nil and type(BridgeGunfight.clearManualEjectHold) == "function" then
        BridgeGunfight.clearManualEjectHold()
    end
end

function BridgeMenu.onRenameDone(target, button, playerNum)
    if button == nil or button.internal ~= "OK" then return end
    local text = nil
    pcall(function() text = button.parent.entry:getText() end)
    Bridge.setName(text)
    Bridge.noteEvent("order", "rename " .. tostring(text or ""))
        if present() then Bridge.speakAck("Renamed", name()) end
end

function BridgeMenu.onRename(playerNum)
    local modal = ISTextBox:new(0, 0, 280, 180, tr("NamePrompt"), name(), nil, BridgeMenu.onRenameDone, playerNum or 0)
    modal:initialise()
    modal:addToUIManager()
    pcall(function() modal.entry:setMaxTextLength(BridgeData.NAME_MAX) end)
end





local function actionsMenu(context)
    local option = context:addOption(tr("Actions"))
    local sub = BridgeMenu.submenu(context)
    context:addSubMenu(option, sub)
    return sub
end


local function buildTalk(context, playerNum, env)
    if env.inRange then pcall(function() BridgeSocial.fillMenu(context, tr) end) end
end

local function buildHeal(context, playerNum, env)
    if not env.inRange then return end
    if BridgeHeal ~= nil and type(BridgeHeal.treatable) == "function"
            and not BridgeHeal.treatable(BridgeData.owner()) then return end
    local heal = context:addOption(tr("HealMe"), nil, BridgeMenu.onHeal)
    if not Bridge.drivable() or not Bridge.alive() then
        heal.notAvailable = true
    elseif BridgeHeal.active then
        heal.notAvailable = true
    end
end

local function buildEquip(context, playerNum, env)
    if env.inRange then
        local equipOption = context:addOption(tr("WindowEquip"), playerNum, BridgeMenu.onEquip)
        if BridgeEquip ~= nil and type(BridgeEquip.withinRange) == "function" and not BridgeEquip.withinRange(playerNum) then
            equipOption.notAvailable = true
            tip(equipOption, tr("EquipTooFar"))
        end
    elseif BridgeEquip ~= nil and BridgeEquip.DEV then
        context:addOption(tr("WindowEquip") .. " (dev)", playerNum, BridgeMenu.onEquip)
    end
end

local function buildWaitOnly(context, playerNum, env)
    context:addOption(tr("WaitHere"), nil, BridgeMenu.onWait)
end

local function buildMindHouse(context, playerNum, env)
    if env.mode == "home" then return end
    local hasHome = false
    pcall(function() hasHome = BridgeHome ~= nil and BridgeHome.get() ~= nil end)
    local inside = false
    if hasHome and Bridge ~= nil and Bridge.body ~= nil then
        pcall(function()
            inside = BridgeHome.inArea(Bridge.body:getX(), Bridge.body:getY(), Bridge.body:getZ(), 0) == true
        end)
    end
    local homeOpt = context:addOption(tr("HomeMode"), nil, BridgeMenu.onHome)
    if not hasHome then
        homeOpt.notAvailable = true
        tip(homeOpt, tr("HomeModeNoHome"))
    elseif not inside then
        homeOpt.notAvailable = true
        tip(homeOpt, tr("HomeModeOutside"))
    end
end

local function buildMindCome(context, playerNum, env)
    if env.mode ~= "follow" then
        context:addOption(tr("ComeWithMe"), nil, BridgeMenu.onFollow)
    end
    buildMindHouse(context, playerNum, env)
end

local function buildActions(context, playerNum, env)
    local actions = actionsMenu(context)
    if env.mode == "rest" then
        if not BridgeData.menuShown(env.st, "wait") then
            actions:addOption(tr("WaitHere"), nil, BridgeMenu.onWait)
        end
    elseif env.inRange then
        actions:addOption(tr("Rest"), nil, BridgeMenu.onRest)
    end
    local canExercise = false
    pcall(function() canExercise = BridgeTask ~= nil and BridgeTask.kinds.exercise.available(Bridge.body) end)
    local exBusy = false
    pcall(function() exBusy = BridgeExercise ~= nil and BridgeExercise.hardBusy ~= nil and BridgeExercise.hardBusy() end)
    local exercise = actions:addOption(tr("Exercise"), nil, BridgeMenu.onExercise)
    if not canExercise or exBusy or (BridgeTask ~= nil and BridgeTask.active) then
        exercise.notAvailable = true
    end
    local exCool = 0
    pcall(function() exCool = (BridgeExercise ~= nil and BridgeExercise.cooldownLeft(nil)) or 0 end)
    if (tonumber(exCool) or 0) > 0 then
        local hours = string.format("%.0f", tonumber(exCool) or 0)
        local coolText = tr("ExReadyIn", hours)
        if type(coolText) ~= "string" or coolText == "" or string.find(coolText, "ExReadyIn", 1, true) ~= nil then
            coolText = string.format("Ready to train again in %sh", hours)
        end
        tip(exercise, coolText)
    end
    actions:addOption(tr("Goodbye"), nil, BridgeMenu.onGoodbye)
end

local function buildGun(context, env)
    local parent = context:addOption(tr("GunMenu"))
    local gun = BridgeMenu.submenu(context)
    context:addSubMenu(parent, gun)

    local function addMenu(key, entries)
        local opt = gun:addOption(tr(key))
        local sub = BridgeMenu.submenu(gun)
        gun:addSubMenu(opt, sub)
        for _, entry in ipairs(entries) do
            local value = entry[1]
            local handler = entry[3]
            local o = sub:addOption(tr(entry[2]), nil, function() handler(value) end)
            if entry[4] then o.isDisabled = true end
            tip(o, tr(entry[5]))
        end
    end

    local use = BridgeData.gunUseOf(env.st)
    addMenu("GunUse", {
        { "always", "GunUseAlways", BridgeMenu.onGunUse, use == "always", "GunUseAlwaysTip" },
        { "off", "GunUseOff", BridgeMenu.onGunUse, use == "off", "GunUseOffTip" },
    })

    local melee = BridgeData.optionOf(env.st, "gunMelee")
    addMenu("GunMelee", {
        { true, "GunOn", BridgeMenu.onGunMelee, melee == true, "GunMeleeOnTip" },
        { false, "GunOff", BridgeMenu.onGunMelee, melee == false, "GunMeleeOffTip" },
    })

    local idle = BridgeData.optionOf(env.st, "gunReloadIdle")
    addMenu("GunReloadIdle", {
        { true, "GunOn", BridgeMenu.onGunReloadIdle, idle == true, "GunReloadIdleOnTip" },
        { false, "GunOff", BridgeMenu.onGunReloadIdle, idle == false, "GunReloadIdleOffTip" },
    })

    local care = BridgeData.optionOf(env.st, "gunMagCare")
    addMenu("GunMagCare", {
        { true, "GunOn", BridgeMenu.onGunMagCare, care == true, "GunMagCareOnTip" },
        { false, "GunOff", BridgeMenu.onGunMagCare, care == false, "GunMagCareOffTip" },
    })

    local reserve = BridgeData.ammoReserveOf(env.st)
    local reserveLabels = { free = "GunReserveFree", conserve = "GunReserveConserve", emergency = "GunReserveEmergency" }
    local reserveEntries = {}
    for _, mode in ipairs({ "free", "conserve", "emergency" }) do
        reserveEntries[#reserveEntries + 1] = { mode, reserveLabels[mode], BridgeMenu.onAmmoReserve,
            reserve == mode, "GunReserve" .. (mode == "free" and "Free" or mode == "conserve" and "Conserve" or "Emergency") .. "Tip" }
    end
    addMenu("GunAmmoReserve", reserveEntries)
end


local function addKeepMenu(parent, env)
    if not BridgeData.KEEP_ON then return end
    local keepOption = parent:addOption(tr("Keep"))
    local keep = BridgeMenu.submenu(parent)
    parent:addSubMenu(keepOption, keep)
    local far = BridgeData.farOf(env.st)
    local side = BridgeData.keepOf(env.st)
    local closer = keep:addOption(tr("KeepCloser"), "near", BridgeMenu.onKeepDistance)
    if not far then closer.isDisabled = true end
    local farther = keep:addOption(tr("KeepFarther"), "far", BridgeMenu.onKeepDistance)
    if far then farther.isDisabled = true end
    if BridgeData.KEEP_SIDES_ON then
        for _, entry in ipairs({ { "behind", "KeepBehind" }, { "left", "KeepLeft" }, { "right", "KeepRight" } }) do
            local o = keep:addOption(tr(entry[2]), entry[1], BridgeMenu.onKeepSide)
            if side == entry[1] then o.isDisabled = true end
        end
    end
end

local function buildFight(context, playerNum, env)
    local combatOption = context:addOption(tr("Combat"))
    local guard = false
    pcall(function() if BridgeFight ~= nil then guard = BridgeFight.guardOnly end end)
    if guard then
        combatOption.isDisabled = true
        tip(combatOption, tr("CombatGuardTip"))
    else
        local combat = BridgeMenu.submenu(context)
        context:addSubMenu(combatOption, combat)
        buildGun(combat, env)
        local combatMode = BridgeData.combatOf(env.st)
        for _, entry in ipairs({ { "bodyguard", "CombatBodyguard" }, { "escort", "CombatEscort" },
            { "aggressive", "CombatAggressive" }, { "backup", "CombatBackMeUp" }, { "stayback", "CombatStayBack" } }) do
            local o = combat:addOption(tr(entry[2]), entry[1], BridgeMenu.onCombat)
            if combatMode == entry[1] then o.isDisabled = true end
            tip(o, tr(entry[2] .. "Tip"))
        end
        addKeepMenu(combat, env)
    end
end

local function buildTorch(context, playerNum, env)
    local torchOption = context:addOption(tr("OptTorch"))
    local torch = BridgeMenu.submenu(context)
    context:addSubMenu(torchOption, torch)
    local torchMode = BridgeData.torchMode(env.st)
    for _, entry in ipairs({ { "off", "OptTorchOff" }, { "auto", "OptTorchAuto" } }) do
        local o = torch:addOption(tr(entry[2]), entry[1], BridgeMenu.onTorch)
        if torchMode == entry[1] then o.isDisabled = true end
    end
end

local function addLootWorkMenu(parent)
    local lootOption = parent:addOption(tr("WindowLoot"))
    local loot = BridgeMenu.submenu(parent)
    parent:addSubMenu(lootOption, loot)
    if BridgeTask.LOOTING_ENABLED == 1 then
        local okLoot = false
        pcall(function() okLoot = BridgeTask.kinds.lootArea.available(Bridge.body) end)
        local l = loot:addOption(tr("JobLootArea"), nil, BridgeMenu.onJobLootArea)
        if not okLoot then jobTip(l, "lootArea") end
        if not okLoot or BridgeTask.active then l.notAvailable = true end
    end
    if BridgeTask.DEPOSIT_ENABLED == 1 and BridgeDeposit ~= nil then
        local area = loot:addOption(tr("JobDepositArea"), nil, BridgeMenu.onJobDepositArea)
        if BridgeTask.active then area.notAvailable = true end
        local home = loot:addOption(tr("DepositLootHome"), nil, BridgeMenu.onDepositHome)
        local homeOk = false
        pcall(function() homeOk = BridgeDeposit.homeHere() == true end)
        local marksOk = false
        pcall(function() marksOk = BridgeDeposit.hasValidMarks() == true end)
        if not homeOk or not marksOk or BridgeTask.active then home.notAvailable = true end
        if homeOk and not marksOk then tip(home, tr("DepositNeedsMarks")) end
    end
    return loot
end

local function sowRows()
    if BridgeGardening == nil or type(BridgeGardening.seedMenuRows) ~= "function" then return {} end
    local stock = nil
    pcall(function()
        if BridgeFetch ~= nil and type(BridgeFetch.seedStock) == "function" then
            stock = BridgeFetch.seedStock(false)
        end
    end)
    local rows = nil
    pcall(function() rows = BridgeGardening.seedMenuRows(stock) end)
    if type(rows) ~= "table" then return {} end
    return rows
end

local function addSowSubMenu(parent, labelKey, onPick)
    if parent == nil or BridgeTask == nil or BridgeGardening == nil or onPick == nil then return nil end
    if BridgeTask.SOWING_ENABLED ~= 1 then return nil end
    local rows = sowRows()
    if #rows == 0 then return nil end
    local opt = parent:addOption(tr(labelKey))
    local sub = BridgeMenu.submenu(parent)
    parent:addSubMenu(opt, sub)
    for i = 1, #rows do
        local row = rows[i]
        local o = sub:addOption(row.label, row.kind, function(kind) onPick(kind) end)
        if BridgeTask.active then o.notAvailable = true end
    end
    return opt, sub
end

local function addGardeningMenu(jobs)
    if BridgeTask == nil or jobs == nil then return end
    local hasHarvest = BridgeTask.HARVESTING_ENABLED == 1
        and BridgeTask.kinds ~= nil and BridgeTask.kinds.harvestCrops ~= nil
    local hasDig = BridgeTask.FURROWS_ENABLED == 1
    local hasSow = BridgeTask.SOWING_ENABLED == 1
        and BridgeTask.kinds ~= nil and BridgeTask.kinds.sowSeeds ~= nil
    local hasTend = BridgeTask.TEND_ENABLED == 1
        and BridgeTask.kinds ~= nil and BridgeTask.kinds.tendCrops ~= nil
    if not hasHarvest and not hasDig and not hasSow and not hasTend then return end
    local gardenOpt = jobs:addOption(tr("Gardening"))
    local garden = BridgeMenu.submenu(jobs)
    jobs:addSubMenu(gardenOpt, garden)
    if hasSow then
        addSowSubMenu(garden, "JobPlantSeeds", BridgeMenu.onJobSowSeeds)
    end
    if hasTend then
        local tend = garden:addOption(tr("TendCrops"), nil, BridgeMenu.onJobTendCrops)
        if BridgeTask.active then tend.notAvailable = true end
    end
    if hasHarvest then
        local harvest = garden:addOption(tr("JobHarvestCrops"), nil, BridgeMenu.onJobHarvestCrops)
        if BridgeTask.active then harvest.notAvailable = true end
    end
    if hasDig then
        local dig = garden:addOption(tr("DigFurrows"), nil, BridgeMenu.onJobDigFurrows)
        if BridgeTask.active then dig.notAvailable = true end
    end
end

local function addAnimalMenu(jobs)
    if jobs == nil or BridgeTask == nil or BridgeTask.kinds == nil then return end
    local pet = BridgeTask.PET_ANIMALS_ENABLED == 1 and BridgeTask.kinds.petAnimals ~= nil
    local trough = BridgeTask.TROUGHS_ENABLED == 1 and BridgeTask.kinds.fillTroughs ~= nil
    local care = BridgeTask.HUTCHCARE_ENABLED == 1 and BridgeTask.kinds.animalCare ~= nil
    if not pet and not trough and not care then return end
    local animalOpt = jobs:addOption(tr("Animals"))
    local animals = BridgeMenu.submenu(jobs)
    jobs:addSubMenu(animalOpt, animals)
    if pet or care then
        local opt = animals:addOption(tr("JobTendAnimals"), nil, BridgeMenu.onJobTendAnimals)
        tip(opt, tr("JobTendAnimalsTip"))
        if BridgeTask.active then opt.notAvailable = true end
    end
    if trough then
        local opt = animals:addOption(tr("JobFillTroughs"), nil, BridgeMenu.onJobFillTroughs)
        if BridgeTask.active then opt.notAvailable = true end
    end
end

local function buildWorkDoors(jobs)
    if BridgeTask == nil then return nil end
    local doorsOn = BridgeTask.DOORS_ENABLED == 1
    local windowsOn = BridgeTask.WINDOWS_ENABLED == 1
    local curtainsOn = BridgeTask.CURTAINS_ENABLED == 1
    local lightsOn = BridgeTask.LIGHTS_ENABLED == 1
    if not doorsOn and not windowsOn and not curtainsOn and not lightsOn then return nil end
    local openingsOption = jobs:addOption(tr("Openings"))
    local openings = BridgeMenu.submenu(jobs)
    jobs:addSubMenu(openingsOption, openings)
    if doorsOn then
        local doorsOption = openings:addOption(tr("Doors"))
        local doors = BridgeMenu.submenu(openings)
        openings:addSubMenu(doorsOption, doors)
        local open = doors:addOption(tr("JobOpenDoors"), nil, BridgeMenu.onJobOpenDoors)
        local close = doors:addOption(tr("JobCloseDoors"), nil, BridgeMenu.onJobCloseDoors)
        if BridgeTask.active then open.notAvailable = true; close.notAvailable = true end
    end
    if windowsOn then
        local windowsOption = openings:addOption(tr("Windows"))
        local windows = BridgeMenu.submenu(openings)
        openings:addSubMenu(windowsOption, windows)
        local inCar = BridgeCar ~= nil and BridgeCar.isInside()
        local blocked = BridgeTask.active or inCar or Bridge == nil or not Bridge.alive()
        local openWin = windows:addOption(tr("JobOpenWindows"), nil, BridgeMenu.onJobOpenWindows)
        local shut = windows:addOption(tr("JobCloseWindows"), nil, BridgeMenu.onJobCloseWindows)
        if blocked then openWin.notAvailable = true; shut.notAvailable = true end
    end
    if curtainsOn then
        local curtainsOption = openings:addOption(tr("Curtains"))
        local curtains = BridgeMenu.submenu(openings)
        openings:addSubMenu(curtainsOption, curtains)
        local inCar = BridgeCar ~= nil and BridgeCar.isInside()
        local blocked = BridgeTask.active or inCar or Bridge == nil or not Bridge.alive()
        local openCur = curtains:addOption(tr("JobOpenCurtains"), nil, BridgeMenu.onJobOpenCurtains)
        local shutCur = curtains:addOption(tr("JobCloseCurtains"), nil, BridgeMenu.onJobCloseCurtains)
        if blocked then openCur.notAvailable = true; shutCur.notAvailable = true end
    end
    return openings
end


local function buildWorkLights(parent)
    if BridgeTask == nil or BridgeTask.LIGHTS_ENABLED ~= 1 then return end
    local host = parent or nil
    if host == nil then return end
    local lightsOption = host:addOption(tr("Lights"))
    local lights = BridgeMenu.submenu(host)
    host:addSubMenu(lightsOption, lights)
    local inCar = BridgeCar ~= nil and BridgeCar.isInside()
    local blocked = BridgeTask.active or inCar or Bridge == nil or not Bridge.alive()
    local on = lights:addOption(tr("JobLightsOn"), nil, BridgeMenu.onJobLightsOn)
    local off = lights:addOption(tr("JobLightsOff"), nil, BridgeMenu.onJobLightsOff)
    if blocked then on.notAvailable = true; off.notAvailable = true end
end


local function buildWorkCleanUp(jobs)
    if BridgeTask == nil or BridgeTask.CLEANING_ENABLED ~= 1 then return end
    local okClean = false
    pcall(function() okClean = BridgeTask.kinds.cleanUp.available(Bridge.body) end)
    local clean = jobs:addOption(tr("JobCleanUp"), nil, BridgeMenu.onJobCleanUp)
    if not okClean then jobTip(clean, "cleanUp") end
    if not okClean or BridgeTask.active then clean.notAvailable = true end
end


local function buildWorkClearPlants(jobs)
    if BridgeTask == nil or BridgeTask.CLEARING_ENABLED ~= 1 then return end
    local okClear = false
    pcall(function() okClear = BridgeTask.kinds.clearPlants.available(Bridge.body) end)
    local clear = jobs:addOption(tr("JobClearPlants"), nil, BridgeMenu.onJobClearPlants)
    jobTip(clear, "clearPlants")
    if not okClear or BridgeTask.active then clear.notAvailable = true end
end


local function buildWorkChopTree(jobs)
    if BridgeTask == nil or BridgeTask.TREECUTTING_ENABLED ~= 1 then return end
    local ok = false
    pcall(function() ok = BridgeTask.kinds.chopTree.available(Bridge.body) end)
    local cut = jobs:addOption(tr("JobChopTree"), nil, BridgeMenu.onJobChopTree)
    if not ok then jobTip(cut, "chopTree") end
    if not ok or BridgeTask.active then cut.notAvailable = true end
end


local function buildWorkMoveCorpses(jobs)
    if BridgeTask == nil or BridgeTask.MOVE_CORPSES_ENABLED ~= 1 then return end
    local ok = false
    pcall(function() ok = BridgeTask.kinds.moveCorpses.available(Bridge.body) end)
    local move = jobs:addOption(tr("JobMoveCorpses"), nil, BridgeMenu.onJobMoveCorpses)
    if not ok then jobTip(move, "moveCorpses") end
    if not ok or BridgeTask.active then move.notAvailable = true end
end


BridgeMenu.WORK_ORDERABLE = {
    { id = "loot", label = "WindowLoot", build = addLootWorkMenu },
    { id = "animals", label = "Animals", build = addAnimalMenu },
    { id = "gardening", label = "Gardening", build = addGardeningMenu },
    { id = "doors", label = "Openings", build = buildWorkDoors },
    { id = "lights", label = "Lights", build = buildWorkLights, parent = "doors" },
    { id = "cleanUp", label = "JobCleanUp", build = buildWorkCleanUp },
    { id = "clearPlants", label = "JobClearPlants", build = buildWorkClearPlants },
    { id = "chopTree", label = "JobChopTree", build = buildWorkChopTree },
    { id = "moveCorpses", label = "JobMoveCorpses", build = buildWorkMoveCorpses },
}

BridgeMenu.WORK_ORDERABLE_BY_ID = {}
for _, entry in ipairs(BridgeMenu.WORK_ORDERABLE) do BridgeMenu.WORK_ORDERABLE_BY_ID[entry.id] = entry end


function BridgeMenu.fillJobs(jobs, only)
    if jobs == nil or Bridge == nil or Bridge.store == nil or BridgeData == nil then return end
    local hidden = BridgeData.workHidden(Bridge.store)
    local isHidden = {}
    for i = 1, #hidden do isHidden[hidden[i]] = true end
    local order = BridgeData.workOrder(Bridge.store)
    local built = {}
    for pass = 1, 2 do
        for i = 1, #order do
            local id = order[i]
            local entry = BridgeMenu.WORK_ORDERABLE_BY_ID[id]
            if entry ~= nil and entry.build ~= nil and isHidden[id] ~= true
                    and (only == nil or only[id] == true) then
                local wantParent = entry.parent ~= nil
                if (pass == 2) == wantParent then
                    local host = jobs
                    if wantParent then host = built[entry.parent] or jobs end
                    local sub = entry.build(host)
                    if sub ~= nil then built[id] = sub end
                end
            end
        end
    end
end


local function buildJobs(context, playerNum, env)
    if BridgeTask == nil or BridgeTask.ENABLED ~= 1 then return end
    local jobsOption = context:addOption(tr("Jobs"))
    local jobs = BridgeMenu.submenu(context)
    context:addSubMenu(jobsOption, jobs)
    BridgeMenu.fillJobs(jobs)
end

local function buildCancel(context, playerNum, env)
    BridgeMenu.addCancelTask(context)
end


local function onHomeSet()
    if BridgeHome ~= nil and type(BridgeHome.requestSet) == "function" then BridgeHome.requestSet(BridgeData.owner()) end
end

local function onHomeClear()
    if BridgeHome ~= nil and type(BridgeHome.confirmClear) == "function" then BridgeHome.confirmClear(BridgeData.owner()) end
end

local function onHomeSetCorpsePile(playerNum)
    local sq = clickedSquare(BridgeMenu.clickObjects, playerNum)
    if sq == nil then
        local p = BridgeData.owner()
        sq = p ~= nil and p:getCurrentSquare() or nil
    end
    if sq == nil then return end
    local res = Bridge.saveCorpseSpot({ x = sq:getX(), y = sq:getY(), z = sq:getZ() })
    if res == "corpse spot set" then
        pcall(function() Bridge.speakAck("CorpsePileSet") end)
    end
end

local function onHomeClearCorpsePile()
    Bridge.clearCorpseSpot()
end

local function buildHome(context, playerNum, env)
    if BridgeHome == nil then return end
    local homeOption = context:addOption(tr("Home"))
    local home = BridgeMenu.submenu(context)
    context:addSubMenu(homeOption, home)
    home:addOption(tr("HomeSetHome"), nil, onHomeSet)
    home:addOption(tr("HomeSetCorpsePile"), playerNum, onHomeSetCorpsePile)
    if BridgeData.corpseSpotOf(env.st) ~= nil then
        home:addOption(tr("HomeClearCorpsePile"), nil, onHomeClearCorpsePile)
    end
    if BridgeData.homeOf(env.st) ~= nil then
        home:addOption(tr("HomeClear"), nil, onHomeClear)
    end
end


BridgeMenu.ORDERABLE = {
    { id = "talk", label = "Talk", build = buildTalk },
    { id = "heal", label = "HealMe", build = buildHeal },
    { id = "equip", label = "WindowEquip", build = buildEquip },
    { id = "wait", label = "MenuWait", build = buildWaitOnly },
    { id = "mind", label = "MenuComeMind", build = buildMindCome },
    { id = "actions", label = "Actions", build = buildActions },
    { id = "fight", label = "Combat", build = buildFight },
    { id = "guns", label = "GunMenu", radialOnly = true },
    { id = "torch", label = "OptTorch", build = buildTorch },
    { id = "jobs", label = "Jobs", build = buildJobs },
    { id = "home", label = "Home", build = buildHome },
    { id = "cancel", label = "CancelTask", build = buildCancel },
}

BridgeMenu.ORDERABLE_BY_ID = {}
for _, entry in ipairs(BridgeMenu.ORDERABLE) do BridgeMenu.ORDERABLE_BY_ID[entry.id] = entry end


function BridgeMenu.fill(context, playerNum, fromIcon)
    if Bridge == nil or Bridge.store == nil then return end
    local st = Bridge.store
    local mode = BridgeData.modeOf(st)
    if fromIcon and BridgeMenu.SHOW_STATUS then
        local status = context:addOption(BridgeMenu.status(true))
        status.isDisabled = true
    end

    if BridgeCar ~= nil and BridgeCar.inCarForMenu() then
        if not fromIcon and BridgeMenu.SHOW_STATUS then
            local status = context:addOption(BridgeMenu.status(false))
            status.isDisabled = true
        end
        if BridgeMenu.inCarWithRed() then
            pcall(function() BridgeSocial.fillMenu(context, tr) end)
            if BridgeCar.isInside() then
                local okay = BridgeHeal == nil or type(BridgeHeal.treatable) ~= "function"
                    or BridgeHeal.treatable(BridgeData.owner())
                if okay then
                    local heal = context:addOption(tr("HealMe"), nil, BridgeMenu.onHeal)
                    local dead = false
                    pcall(function()
                        local red = BridgeData.owner()
                        dead = red ~= nil and red:isDead() == true
                    end)
                    if BridgeHeal == nil or BridgeHeal.active or dead then heal.notAvailable = true end
                end
            end
        end
        return
    end
    if not present() then
        context:addOption(fromIcon and tr("CallShort") or tr("Call", name()), nil, BridgeMenu.onCall)
        return
    end
    local inRange = BridgeMenu.inTalkRange()
    local env = { st = st, mode = mode, inRange = inRange, fromIcon = fromIcon }
    local order = BridgeData.menuOrder(st)
    for _, id in ipairs(order) do
        local entry = BridgeMenu.ORDERABLE_BY_ID[id]
        if entry ~= nil and entry.radialOnly ~= true and BridgeData.menuShown(st, id) then
            entry.build(context, playerNum, env)
        end
    end
    local bathing = BridgeTask ~= nil and BridgeTask.active == true
        and (BridgeTask.kind == "bath" or BridgeTask.kind == "shower")
    if BridgeShower ~= nil and BridgeShower.hasPreShower ~= nil and BridgeShower.hasPreShower()
            and not bathing then
        local label = getText("IGUI_NotAlone_GetDressed")
        if label == nil or label == "" or label == "IGUI_NotAlone_GetDressed" then label = "Get dressed" end
        context:addOption(label, nil, BridgeMenu.onGetDressed)
    end
end



local function iconSize(btn)
    local w = 48
    pcall(function() w = btn:getWidth() end)
    for _, size in ipairs({ 128, 96, 80, 64, 48 }) do
        if w >= size then return size end
    end
    return 48
end



local SIDEBAR_FIRST = 5
local SIDEBAR_STABLE = 30

BridgeMenu.VANILLA_BTNS = { "invBtn", "healthBtn", "craftingBtn", "buildBtn", "movableBtn",
    "zoneBtn", "mapBtn", "searchBtn", "safetyBtn", "adminBtn", "debugBtn", "clientBtn",
    "arfBtn", "warManagerBtn" }


BridgeMenu.sidebarAuto = 0


function BridgeMenu.sidebarAutoSlots()
    local n = tonumber(BridgeMenu.sidebarAuto) or 0
    if n < 0 then n = 0 end
    if n > 12 then n = 12 end
    return math.floor(n)
end


function BridgeMenu.sidebarShift()
    local base = 0
    pcall(function()
        base = BridgeData.sandboxNumber("SidebarOffsetSlots", 0, 0, 12)
    end)
    base = math.floor(base) + BridgeMenu.sidebarAutoSlots()
    if base >= 12 then return false end
    BridgeMenu.sidebarAuto = BridgeMenu.sidebarAutoSlots() + 1
    return true
end


local WINDOW_KEY_NAME = "Companion Menu"
local WINDOW_KEY_SECTION = "[Companion Menu]"





function BridgeMenu.sidebarTarget(panel, btn, screenH)
    local bottom, last = 0, nil


    for _, key in ipairs(BridgeMenu.VANILLA_BTNS) do
        local child = panel[key]
        if child ~= nil and child ~= btn and child:isVisible() and child:getBottom() > bottom then
            bottom, last = child:getBottom(), child
        end
    end
    if last == nil then return nil end
    local slots = 0
    pcall(function()
        slots = BridgeData.sandboxNumber("SidebarOffsetSlots", 0, 0, 12)
    end)
    slots = math.floor(slots) + BridgeMenu.sidebarAutoSlots()
    if slots > 12 then slots = 12 end
    local gap = UI_BORDER_SPACING + 5
    local h = btn:getHeight()
    local x, y = 0, bottom + gap + math.floor(slots) * (h + gap)
    if screenH ~= nil and screenH > 0 and panel:getAbsoluteY() + y + h > screenH then
        x, y = last:getRight() + UI_BORDER_SPACING, last:getY()
    end
    return x, y
end









function BridgeMenu.sidebarStep(panel, btn, screenH)
    local x, y = BridgeMenu.sidebarTarget(panel, btn, screenH)
    if x == nil then return false end
    local S = panel.notAlonePlace
    if S == nil then S = {} panel.notAlonePlace = S end
    if S.x == x and S.y == y then S.n = (S.n or 0) + 1 else S.x, S.y, S.n = x, y, 1 end
    local need = S.shown and SIDEBAR_STABLE or SIDEBAR_FIRST
    if S.n < need then return false end
    local moved = false
    if btn:getX() ~= x or btn:getY() ~= y then
        btn:setX(x)
        btn:setY(y)
        moved = true
    end
    if panel:getHeight() < btn:getBottom() then panel:setHeight(btn:getBottom()) end
    if panel:getWidth() < btn:getRight() then panel:setWidth(btn:getRight()) end
    if not S.shown then
        S.shown = true
        btn:setVisible(true)
        if Bridge ~= nil then
            log(string.format("sidebar diag icon shown t=%.1f tick=%d x=%d y=%d", Bridge.time, Bridge.tick, x, y))
        end
        moved = true
    end
    return moved
end


function BridgeMenu.onButton(panel, button)
    BridgeMenu.dismissNewHint()
    if Bridge == nil or Bridge.store == nil or BridgeWindow == nil then return end
    local x = panel:getAbsoluteX() + button:getRight() + 4
    local y = panel:getAbsoluteY() + button:getY()

    pcall(function()
        local screenH = getCore():getScreenHeight()
        if y + BridgeWindow.HEIGHT > screenH then y = math.max(0, screenH - BridgeWindow.HEIGHT) end
    end)
    BridgeWindow.toggle(x, y)
end


function BridgeMenu.onButtonMenu(panel, button)
    BridgeMenu.dismissNewHint()
    if Bridge == nil or Bridge.store == nil then return end
    local playerNum = 0
    pcall(function() playerNum = panel.chr:getPlayerNum() end)
    local x = panel:getAbsoluteX() + button:getRight() + 4
    local y = panel:getAbsoluteY() + button:getY()
    local context = ISContextMenu.get(playerNum, x, y)
    if BridgeMeet ~= nil and type(BridgeMeet.unjoined) == "function" and BridgeMeet.unjoined()
        and BridgeReport ~= nil and type(BridgeReport.generate) == "function" then
        local label = tr("ReportMenuButton")
        if type(label) ~= "string" or label == "" or label == "ReportMenuButton" or label == "IGUI_NotAlone_ReportMenuButton" then
            label = "Generate bug report"
        end
        local option = context:addOption(label, nil, BridgeMenu.onReport)
        if option ~= nil then
            local tip = nil
            if ISWorldObjectContextMenu ~= nil and type(ISWorldObjectContextMenu.addToolTip) == "function" then
                tip = ISWorldObjectContextMenu.addToolTip()
            elseif ISToolTip ~= nil then
                tip = ISToolTip:new()
                tip:initialise()
            end
            if tip ~= nil then
                tip:setName(label)
                tip.description = tr("ReportMenuTip")
                option.toolTip = tip
            end
        end
    end
    if BridgeMeet ~= nil and type(BridgeMeet.unjoined) == "function" and BridgeMeet.unjoined()
        and type(BridgeMeet.spawnNearPlayer) == "function" then
        local alive = Bridge ~= nil and type(Bridge.alive) == "function" and Bridge.alive() == true
        local label = tr(alive and "RespawnRin" or "FindRin")
        if type(label) ~= "string" or label == "" or label == "FindRin" or label == "RespawnRin"
            or label == "IGUI_NotAlone_FindRin" or label == "IGUI_NotAlone_RespawnRin" then
            label = alive and "Respawn Rin" or "Find Rin"
        end
        local option = context:addOption(label, nil, BridgeMenu.onFindRin)
        if option ~= nil then
            local tipText = tr("FindRinTip")
            if type(tipText) ~= "string" or tipText == "" or tipText == "FindRinTip"
                or tipText == "IGUI_NotAlone_FindRinTip" then
                tipText = "Bring Rin to you. If she is alive she is moved to a safe square near you; otherwise she is spawned nearby."
            end
            tip(option, tipText)
        end
    end
    BridgeMenu.fill(context, playerNum, true)
end


function BridgeMenu.onFindRin()
    if Bridge == nil or Bridge.store == nil then return end
    if BridgeMeet == nil or type(BridgeMeet.spawnNearPlayer) ~= "function" then return end
    local result = nil
    pcall(function() result = BridgeMeet.spawnNearPlayer(Bridge.store) end)
    if type(result) == "string" then log("find rin: " .. result) end
end


function BridgeMenu.installWindowKeybind()
    if BridgeMenu.windowKeybindDone then return end
    if type(keyBinding) ~= "table" then return end
    for _, bind in ipairs(keyBinding) do
        if type(bind) == "table" and bind.value == WINDOW_KEY_NAME then
            BridgeMenu.windowKeybindDone = true
            return
        end
    end
    local section = false
    for _, bind in ipairs(keyBinding) do
        if type(bind) == "table" and bind.value == WINDOW_KEY_SECTION then section = true break end
    end
    if not section then table.insert(keyBinding, { value = WINDOW_KEY_SECTION }) end
    local key = nil
    if Keyboard ~= nil then key = Keyboard.KEY_F8 end
    if key == nil then return end
    table.insert(keyBinding, { value = WINDOW_KEY_NAME, key = key })
    BridgeMenu.windowKeybindDone = true
    log("window keybind registered")
end


function BridgeMenu.applySandboxWindowKey()
    if type(keyBinding) ~= "table" then return false end
    if BridgeRadial == nil or type(BridgeRadial.sandboxKeyCode) ~= "function" then return false end
    local t = nil
    pcall(function() t = (SandboxVars ~= nil) and SandboxVars.StayWithMe or nil end)
    if t == nil then return false end
    local code = BridgeRadial.sandboxKeyCode(t.CompanionMenuKey)
    if code == nil then return false end
    local found = false
    for _, bind in ipairs(keyBinding) do
        if type(bind) == "table" and bind.value == WINDOW_KEY_NAME then
            bind.key = code
            found = true
            pcall(function() getCore():addKeyBinding(WINDOW_KEY_NAME, code, 0, false, false, false) end)
            break
        end
    end
    if not found then return false end
    if MainOptions ~= nil and type(MainOptions.keys) == "table" then
        for _, bind in ipairs(MainOptions.keys) do
            if type(bind) == "table" and bind.value == WINDOW_KEY_NAME then bind.key = code end
        end
    end
    BridgeMenu.windowKeyApplied = true
    return true
end


function BridgeMenu.onWindowKey(key)
    if Bridge == nil or Bridge.store == nil then return end
    if BridgeWindow == nil then return end
    if getSpecificPlayer(0) == nil then return end
    if MainScreen == nil or MainScreen.instance == nil or MainScreen.instance.inGame ~= true then return end
    local hit = false
    pcall(function() hit = getCore():isKey(WINDOW_KEY_NAME, key) == true end)
    if not hit then return end
    local x, y = nil, nil
    pcall(function()
        local panel = ISEquippedItem ~= nil and ISEquippedItem.instance or nil
        if panel == nil then return end
        local btn = panel.notAloneBtn
        if btn == nil or not btn:isVisible() then return end
        x = panel:getAbsoluteX() + btn:getRight() + 4
        y = panel:getAbsoluteY() + btn:getY()
    end)
    BridgeWindow.toggle(x, y)
end


function BridgeMenu.sidebarOverlap(panel)
    if panel == nil then return nil end
    local btn = panel.notAloneBtn
    if btn == nil or not btn:isVisible() then return nil end
    local order = nil
    pcall(function() order = panel:getChildrenInOrder() end)
    if type(order) ~= "table" then return nil end
    local ignored = {}
    for _, name in ipairs(BridgeMenu.VANILLA_BTNS) do
        local child = panel[name]
        if child ~= nil then ignored[child] = true end
    end
    if panel.mainHand ~= nil then ignored[panel.mainHand] = true end
    if panel.offHand ~= nil then ignored[panel.offHand] = true end
    if panel.movableTooltip ~= nil then ignored[panel.movableTooltip] = true end
    if panel.radialIcon ~= nil then ignored[panel.radialIcon] = true end
    ignored[btn] = true
    local mine = nil
    for i = 1, #order do
        if order[i] == btn then mine = i break end
    end
    if mine == nil then return nil end
    local left, top = btn:getX(), btn:getY()
    local right, bottom = btn:getRight(), btn:getBottom()
    for i = mine + 1, #order do
        local other = order[i]
        if other ~= nil and ignored[other] ~= true then
            local visible = false
            pcall(function() visible = other:isVisible() == true end)
            if visible then
                local w, h = other:getWidth(), other:getHeight()
                if w > 0 and h > 0
                        and other:getX() < right and other:getRight() > left
                        and other:getY() < bottom and other:getBottom() > top then
                    return other
                end
            end
        end
    end
    for i = mine - 1, 1, -1 do
        local other = order[i]
        if other ~= nil and ignored[other] ~= true then
            local visible = false
            pcall(function() visible = other:isVisible() == true end)
            if visible then
                local w, h = other:getWidth(), other:getHeight()
                if w > 0 and h > 0 and h <= btn:getHeight() * 3
                        and other:getX() < right and other:getRight() > left
                        and other:getY() < bottom and other:getBottom() > top then
                    return other
                end
            end
        end
    end
    return nil
end


function BridgeMenu.sidebarAvoid(panel, btn)
    local other = BridgeMenu.sidebarOverlap(panel)
    if other == nil then return false end
    local gap = UI_BORDER_SPACING + 5
    local y = other:getBottom() + gap
    if btn:getY() ~= y then
        btn:setY(y)
        if panel:getHeight() < btn:getBottom() then panel:setHeight(btn:getBottom()) end
        local tag = tostring(other.internal or "?")
        if BridgeMenu.sidebarAvoidSeen ~= tag then
            BridgeMenu.sidebarAvoidSeen = tag
            log("sidebar avoid: " .. tag)
        end
        return true
    end
    return false
end


function BridgeMenu.sidebarDiag(panel, other)
    local btn = panel.notAloneBtn
    if btn == nil then return "no-btn" end
    local order = nil
    pcall(function() order = panel:getChildrenInOrder() end)
    if type(order) ~= "table" then return "no-order" end
    local mine = nil
    for i = 1, #order do
        if order[i] == btn then mine = i break end
    end
    if mine == nil then return "btn-not-listed" end
    local x, y = 0, 0
    local w, h = 0, 0
    pcall(function() x, y = btn:getX(), btn:getY() end)
    pcall(function() w, h = btn:getWidth(), btn:getHeight() end)
    local left, top, right, bottom = x, y, x + w, y + h
    local parts = {}
    parts[#parts + 1] = string.format("mine=%d,%d,%d,%d", x, y, w, h)
    parts[#parts + 1] = "shown=" .. tostring(panel.notAlonePlace ~= nil and panel.notAlonePlace.shown == true)
    local alive = false
    pcall(function() alive = Bridge ~= nil and Bridge.alive() == true end)
    parts[#parts + 1] = "alive=" .. tostring(alive)
    parts[#parts + 1] = "other=" .. tostring(other ~= nil and (other.internal or other.type or "?") or "nil")
    for i = mine + 1, #order do
        local c = order[i]
        if c ~= nil then
            local vis = false
            pcall(function() vis = c:isVisible() == true end)
            local cw, ch = 0, 0
            pcall(function() cw, ch = c:getWidth(), c:getHeight() end)
            if vis and cw > 0 and ch > 0 then
                local cx, cy = 0, 0
                local cr, cb = 0, 0
                pcall(function()
                    cx, cy = c:getX(), c:getY()
                    cr, cb = c:getRight(), c:getBottom()
                end)
                local over = cx < right and cr > left and cy < bottom and cb > top
                parts[#parts + 1] = string.format("%s[%d,%d,%d,%d,%s]",
                    tostring(c.internal or c.type or "?"), cx, cy, cw, ch, over and "over" or "clear")
            end
        end
    end
    return table.concat(parts, " ")
end


if ISEquippedItem ~= nil and not ISEquippedItem.notAloneWrapped then
    local originalInit = ISEquippedItem.initialise
    ISEquippedItem.initialise = function(self, ...)
        originalInit(self, ...)
        pcall(function()
            if self.chr == nil or self.chr:getPlayerNum() ~= 0 or self.invBtn == nil then return end
            BridgeMenu.resetNewHintCache()
            BridgeMenu.sidebarDiagSig = nil
            local w, h = self.invBtn:getWidth(), self.invBtn:getHeight()
            local size = iconSize(self.invBtn)
            self.notAloneOff = getTexture("media/ui/Sidebar/NotAlone_Off_" .. size .. ".png")
            self.notAloneOn = getTexture("media/ui/Sidebar/NotAlone_On_" .. size .. ".png")
            local y = self:getHeight() + UI_BORDER_SPACING + 5
            local btn = ISButton:new(0, y, w, h, "", self, BridgeMenu.onButton)
            btn:setImage(self.notAloneOff)
            btn.internal = "NOTALONE"
            btn:initialise()
            btn:instantiate()
            local baseRender = btn.render
            btn.render = function(button, ...)
                if baseRender ~= nil then baseRender(button, ...) end
                if not BridgeMenu.newHintOn() then return end
                local r = math.max(3, math.floor(button.height * 0.12))
                local cx, cy = button.width - r - 3, r + 3
                button:drawRect(cx - r - 1, cy - r - 1, 2 * r + 2, 2 * r + 2, 0.85, 0, 0, 0)
                button:drawRect(cx - r, cy - r, 2 * r, 2 * r, 1, 0.95, 0.25, 0.20)
            end
            btn:setDisplayBackground(false)
            btn:ignoreWidthChange()
            btn:ignoreHeightChange()
            local panel = self
            btn.onRightMouseUp = function(_, x, y) BridgeMenu.onButtonMenu(panel, btn) end
            self:addChild(btn)


            btn:setVisible(false)
            self.notAloneBtn = btn
            self.notAloneLit = false
            self:addMouseOverToolTipItem(btn, tr("Companion"))
            self:setHeight(btn:getBottom())
        end)
    end

    local originalPrerender = ISEquippedItem.prerender
    ISEquippedItem.prerender = function(self, ...)
        originalPrerender(self, ...)
        local btn = self.notAloneBtn
        if btn == nil or Bridge == nil then return end
        pcall(function()
            local lit = BridgeMenu.lit() or BridgeMenu.newHintOn()
            if lit ~= self.notAloneLit then
                self.notAloneLit = lit
                btn:setImage(lit and self.notAloneOn or self.notAloneOff)
            end

            local screenH = nil
            pcall(function() screenH = getCore():getScreenHeight() end)
            BridgeMenu.sidebarStep(self, btn, screenH)
            if btn:isVisible() then pcall(BridgeMenu.sidebarAvoid, self, btn) end

            if not BridgeMenu.windowKeyApplied and Bridge.every(60) then
                pcall(BridgeMenu.applySandboxWindowKey)
            end
            if self.notAlonePlace ~= nil and self.notAlonePlace.shown == true
                    and Bridge.every(60) then
                local other = BridgeMenu.sidebarOverlap(self)
                local sig = BridgeMenu.sidebarDiag(self, other)
                if sig ~= BridgeMenu.sidebarDiagSig then
                    BridgeMenu.sidebarDiagSig = sig
                    log(string.format("sidebar diag t=%.1f tick=%d %s", Bridge.time, Bridge.tick, sig))
                end
                if other ~= nil then
                    local tag = tostring(other.internal or "?")
                    if BridgeMenu.sidebarOverlapSeen ~= tag then
                        BridgeMenu.sidebarOverlapSeen = tag
                        log("sidebar overlap: " .. tag)
                    end
                    if BridgeMenu.sidebarShift() then
                        log("sidebar auto shift: " .. tostring(BridgeMenu.sidebarAutoSlots()))
                    end
                end
            end

            if Bridge.every(30) then
                for _, item in ipairs(self.mouseOverList or {}) do
                    if item.object == btn then item.displayString = BridgeMenu.newHintOn() and tr("SidebarNewTip") or BridgeMenu.status() end
                end
            end
        end)
    end
    ISEquippedItem.notAloneWrapped = true
    log("sidebar button wrapped")
end

BridgeMenu.installWindowKeybind()
if Events ~= nil then
    if Events.OnKeyStartPressed ~= nil then
        Events.OnKeyStartPressed.Add(function(key) pcall(BridgeMenu.onWindowKey, key) end)
    end
    if Events.OnGameStart ~= nil then
        Events.OnGameStart.Add(function()
            pcall(BridgeMenu.installWindowKeybind)
            BridgeMenu.windowKeyApplied = BridgeMenu.applySandboxWindowKey() == true
        end)
    end
end





local function underMouse(z, playerNum)
    local hit = false
    pcall(function()
        local core = getCore()
        local zoom = core:getZoom(playerNum)
        local height = 128 * Core.getTileScale() / 2 / zoom
        local half = height * 0.3
        local sx = isoToScreenX(playerNum, z:getX(), z:getY(), z:getZ())
        local sy = isoToScreenY(playerNum, z:getX(), z:getY(), z:getZ())
        local mx, my = getMouseX(), getMouseY()
        hit = mx >= sx - half and mx <= sx + half and my <= sy + height * 0.1 and my >= sy - height
    end)
    return hit
end




local menuMemo = setmetatable({}, { __mode = "k" })

local function menuEntry(worldobjects)
    if type(worldobjects) ~= "table" then return nil end
    local tick = Bridge ~= nil and tonumber(Bridge.tick) or 0
    local e = menuMemo[worldobjects]
    if e == nil or e.tick ~= tick then
        e = { tick = tick }
        menuMemo[worldobjects] = e
    end
    return e
end

local function bodyNear(worldobjects, playerNum)
    local e = menuEntry(worldobjects)
    if e ~= nil and e.bodyNear ~= nil then return e.bodyNear end
    local function done(v)
        if e ~= nil then e.bodyNear = v end
        return v
    end
    local pn = playerNum or 0
    local me = BridgeData.me()
    local mine, others = {}, {}
    if Bridge.alive() then mine[Bridge.body] = true end
    for z, info in pairs(Bridge.bodiesSeen()) do
        if info.who == me then mine[z] = true else others[z] = true end
    end
    for z in pairs(mine) do if underMouse(z, pn) then return done(true) end end
    for z in pairs(others) do if underMouse(z, pn) then return done(false) end end
    local sq = nil
    for _, o in ipairs(worldobjects or {}) do
        pcall(function() sq = o:getSquare() end)
        if sq ~= nil then break end
    end
    if sq == nil then return done(false) end
    local function dist2(z)
        local d = nil
        pcall(function()
            if math.abs(z:getZ() - sq:getZ()) >= 1 then return end
            local dx, dy = z:getX() - (sq:getX() + 0.5), z:getY() - (sq:getY() + 0.5)
            d = dx * dx + dy * dy
        end)
        return d
    end
    local best, bestMine = 2.25, false
    local found = false
    for z in pairs(mine) do
        local d = dist2(z)
        if d ~= nil and d <= best then best, bestMine, found = d, true, true end
    end
    for z in pairs(others) do
        local d = dist2(z)
        if d ~= nil and d < best then best, bestMine, found = d, false, true end
    end
    return done(found and bestMine)
end

function BridgeMenu.onWorldMenu(playerNum, context, worldobjects, test)
    if test or Bridge == nil or Bridge.store == nil then return end

    if playerNum ~= nil and playerNum ~= 0 then return end
    local ok, yes = pcall(bodyNear, worldobjects, playerNum)
    if not ok or not yes then return end
    BridgeMenu.clickObjects = worldobjects
    local option = context:addOptionOnTop(name())
    local sub = BridgeMenu.submenu(context)
    context:addSubMenu(option, sub)
    BridgeMenu.fill(sub, playerNum)
end

local function treeUnder(worldobjects)
    local e = menuEntry(worldobjects)
    if e ~= nil and e.tree ~= nil then return e.tree or nil end
    local tree = nil
    for _, o in ipairs(worldobjects or {}) do
        pcall(function()
            local sq = o:getSquare()
            if sq ~= nil then
                local t = sq:getTree()
                if t ~= nil and t:getObjectIndex() >= 0 then tree = t end
            end
        end)
        if tree ~= nil then break end
    end
    if e ~= nil then e.tree = tree or false end
    return tree
end

local function seatUnder(worldobjects)
    local e = menuEntry(worldobjects)
    if e ~= nil and e.seat ~= nil then return e.seat or nil end
    for _, o in ipairs(worldobjects or {}) do
        if o ~= nil then
            local isSeat = false
            pcall(function()
                isSeat = BridgeTask ~= nil and BridgeTask.seatIsSeat ~= nil and BridgeTask.seatIsSeat(o) == true
            end)
            if isSeat then
                if e ~= nil then e.seat = o end
                return o
            end
        end
    end
    if e ~= nil then e.seat = false end
    return nil
end

local function bedUnder(worldobjects)
    local e = menuEntry(worldobjects)
    if e ~= nil and e.bed ~= nil then return e.bed or nil end
    for _, o in ipairs(worldobjects or {}) do
        if o ~= nil then
            local isBed = false
            pcall(function()
                isBed = BridgeTask ~= nil and BridgeTask.layTarget ~= nil and BridgeTask.layTarget(o) == true
            end)
            if isBed then
                if e ~= nil then e.bed = o end
                return o
            end
        end
    end
    if e ~= nil then e.bed = false end
    return nil
end

function BridgeMenu.onCutTree(target, tree)
    tree = tree or target
    if BridgeTask == nil or tree == nil then return end
    local sq = nil
    pcall(function() sq = tree:getSquare() end)
    if sq == nil then return end
    local res = BridgeTask.start("chopTree", { { x = sq:getX(), y = sq:getY(), z = sq:getZ() } })
    log("cut tree from menu: " .. tostring(res))
end

function BridgeMenu.onJobChopTree()
    if BridgeTask == nil or BridgeWorkSelect == nil then return end
    if not Bridge.alive() then return end
    BridgeWorkSelect.begin(BridgeData.owner(), "chopTree")
end

function BridgeMenu.onJobCleanUp()
    if BridgeTask == nil or BridgeWorkSelect == nil then return end
    if not Bridge.alive() then return end
    BridgeWorkSelect.begin(BridgeData.owner(), "cleanUp")
end

function BridgeMenu.onJobClearPlants()
    if BridgeTask == nil or BridgeWorkSelect == nil then return end
    if not Bridge.alive() then return end
    BridgeWorkSelect.begin(BridgeData.owner(), "clearPlants")
end

function BridgeMenu.onJobLootArea()
    if BridgeTask == nil or BridgeWorkSelect == nil then return end
    if not Bridge.alive() then return end
    BridgeWorkSelect.begin(BridgeData.owner(), "lootArea")
end

function BridgeMenu.onJobDepositArea()
    if BridgeTask == nil or BridgeWorkSelect == nil or BridgeDeposit == nil then return end
    if not Bridge.alive() then return end
    BridgeWorkSelect.begin(BridgeData.owner(), "depositArea")
end

function BridgeMenu.onDepositHome()
    if BridgeDeposit == nil or type(BridgeDeposit.startHome) ~= "function" then return end
    local res = BridgeDeposit.startHome()
    log("deposit home from menu: " .. tostring(res))
end

function BridgeMenu.onJobMoveCorpses()
    if BridgeTask == nil or BridgeWorkSelect == nil then return end
    if not Bridge.alive() then return end
    BridgeWorkSelect.begin(BridgeData.owner(), "moveCorpses")
end

function BridgeMenu.onJobPetAnimals()
    if BridgeTask == nil or BridgeWorkSelect == nil or BridgeData == nil then return end
    if BridgeAnimalCare == nil then return end
    BridgeWorkSelect.begin(BridgeData.owner(), "petAnimals")
end

function BridgeMenu.onJobTendAnimals()
    if BridgeTask == nil or BridgeWorkSelect == nil or BridgeData == nil then return end
    BridgeWorkSelect.begin(BridgeData.owner(), "tendAnimals")
end

function BridgeMenu.onJobFillTroughs()
    if BridgeTask == nil or BridgeWorkSelect == nil or BridgeData == nil then return end
    BridgeWorkSelect.begin(BridgeData.owner(), "fillTroughs")
end

function BridgeMenu.onJobAnimalCare()
    if BridgeTask == nil or BridgeWorkSelect == nil or BridgeData == nil then return end
    BridgeWorkSelect.begin(BridgeData.owner(), "animalCare")
end

function BridgeMenu.onTendHutch(target)
    if BridgeTask == nil or BridgeTask.kinds == nil or BridgeTask.kinds.animalCare == nil then return end
    if type(target) ~= "table" or target.hutch == nil then return end
    BridgeTask.start("animalCare", { target })
end

function BridgeMenu.onDebugHutchEggs(target)
    if BridgeTask == nil or type(BridgeTask.hutchDebugEggs) ~= "function" then return end
    BridgeTask.hutchDebugEggs(target)
end

function BridgeMenu.onDebugHutchDirty(target)
    if BridgeTask == nil or type(BridgeTask.hutchDebugDirty) ~= "function" then return end
    BridgeTask.hutchDebugDirty(target)
end

function BridgeMenu.onPetAnimalOrder(a)
    if BridgeTask == nil or BridgeAnimalCare == nil then return end
    local target = BridgeAnimalCare.targetFor(a, "pet")
    if target == nil then return end
    BridgeTask.start("petAnimals", { target })
end

function BridgeMenu.onMilkAnimalOrder(a)
    if BridgeTask == nil or BridgeAnimalCare == nil then return end
    if not BridgeAnimalCare.readyForTask(a, "milk") then
        if BridgeAnimalCare.stressOf(a) > 40 then
            Bridge.speak("JobProductStress", BridgeAnimalCare.nameOf(a))
        else
            Bridge.speak("JobPetNotReady")
        end
        return
    end
    local target = BridgeAnimalCare.targetFor(a, "milk")
    if target == nil then return end
    BridgeTask.start("petAnimals", { target })
end

function BridgeMenu.onShearAnimalOrder(a)
    if BridgeTask == nil or BridgeAnimalCare == nil then return end
    if not BridgeAnimalCare.readyForTask(a, "shear") then
        if BridgeAnimalCare.stressOf(a) > 40 then
            Bridge.speak("JobProductStress", BridgeAnimalCare.nameOf(a))
        else
            Bridge.speak("JobPetNotReady")
        end
        return
    end
    local target = BridgeAnimalCare.targetFor(a, "shear")
    if target == nil then return end
    BridgeTask.start("petAnimals", { target })
end

function BridgeMenu.onDebugAnimalMilk(a)
    if BridgeAnimalCare == nil or type(BridgeAnimalCare.debugAnimal) ~= "function" then return end
    BridgeAnimalCare.debugAnimal(a, "milk")
end

function BridgeMenu.onDebugAnimalWool(a)
    if BridgeAnimalCare == nil or type(BridgeAnimalCare.debugAnimal) ~= "function" then return end
    BridgeAnimalCare.debugAnimal(a, "wool")
end

function BridgeMenu.onDebugAnimalCalm(a)
    if BridgeAnimalCare == nil or type(BridgeAnimalCare.debugAnimal) ~= "function" then return end
    BridgeAnimalCare.debugAnimal(a, "calm")
end

function BridgeMenu.onJobOpenDoors()
    if BridgeTask == nil or BridgeWorkSelect == nil then return end
    if not Bridge.alive() and not (BridgeCar ~= nil and BridgeCar.isInside()) then return end
    BridgeWorkSelect.begin(BridgeData.owner(), "openDoors")
end

function BridgeMenu.onJobCloseDoors()
    if BridgeTask == nil or BridgeWorkSelect == nil then return end
    if not Bridge.alive() and not (BridgeCar ~= nil and BridgeCar.isInside()) then return end
    BridgeWorkSelect.begin(BridgeData.owner(), "closeDoors")
end

function BridgeMenu.onJobOpenWindows()
    if BridgeTask == nil or BridgeWorkSelect == nil then return end
    if not Bridge.alive() then return end
    if BridgeCar ~= nil and BridgeCar.isInside() then return end
    BridgeWorkSelect.begin(BridgeData.owner(), "openWindows")
end

function BridgeMenu.onJobCloseWindows()
    if BridgeTask == nil or BridgeWorkSelect == nil then return end
    if not Bridge.alive() then return end
    if BridgeCar ~= nil and BridgeCar.isInside() then return end
    BridgeWorkSelect.begin(BridgeData.owner(), "closeWindows")
end

function BridgeMenu.onJobOpenCurtains()
    if BridgeTask == nil or BridgeWorkSelect == nil then return end
    if not Bridge.alive() then return end
    if BridgeCar ~= nil and BridgeCar.isInside() then return end
    BridgeWorkSelect.begin(BridgeData.owner(), "openCurtains")
end

function BridgeMenu.onJobCloseCurtains()
    if BridgeTask == nil or BridgeWorkSelect == nil then return end
    if not Bridge.alive() then return end
    if BridgeCar ~= nil and BridgeCar.isInside() then return end
    BridgeWorkSelect.begin(BridgeData.owner(), "closeCurtains")
end

function BridgeMenu.onJobLightsOn()
    if BridgeTask == nil or BridgeWorkSelect == nil then return end
    if not Bridge.alive() then return end
    if BridgeCar ~= nil and BridgeCar.isInside() then return end
    BridgeWorkSelect.begin(BridgeData.owner(), "lightsOn")
end

function BridgeMenu.onJobLightsOff()
    if BridgeTask == nil or BridgeWorkSelect == nil then return end
    if not Bridge.alive() then return end
    if BridgeCar ~= nil and BridgeCar.isInside() then return end
    BridgeWorkSelect.begin(BridgeData.owner(), "lightsOff")
end

function BridgeMenu.onJobHarvestCrops()
    if BridgeTask == nil or BridgeWorkSelect == nil then return end
    if BridgeGardening == nil then return end
    if not Bridge.alive() then return end
    BridgeWorkSelect.begin(BridgeData.owner(), "harvestCrops")
end

function BridgeMenu.onJobDigFurrows()
    if BridgeTask == nil or BridgeWorkSelect == nil then return end
    if BridgeGardening == nil then return end
    if not Bridge.alive() then return end
    BridgeWorkSelect.begin(BridgeData.owner(), "digFurrows")
end

function BridgeMenu.onJobSowSeeds(kind)
    if BridgeTask == nil or BridgeWorkSelect == nil then return end
    if BridgeGardening == nil or kind == nil then return end
    if not Bridge.alive() then return end
    BridgeGardening.sowPick = { kind = kind }
    BridgeWorkSelect.begin(BridgeData.owner(), "sowSeeds")
end

function BridgeMenu.onJobTendCrops()
    if BridgeTask == nil or BridgeWorkSelect == nil then return end
    if BridgeGardening == nil then return end
    if not Bridge.alive() then return end
    BridgeWorkSelect.begin(BridgeData.owner(), "tendCrops")
end

function BridgeMenu.onTendCrop(target)
    if BridgeTask == nil or BridgeGardening == nil or target == nil then return end
    local res = BridgeTask.start("tendCrops", { target })
    log("tend crop from menu: " .. tostring(res))
end

function BridgeMenu.onJobWaterPlants()
    if BridgeTask == nil or BridgeWorkSelect == nil then return end
    if BridgeGardening == nil then return end
    if not Bridge.alive() then return end
    BridgeWorkSelect.begin(BridgeData.owner(), "waterPlants")
end

function BridgeMenu.onWaterPlant(target)
    if BridgeTask == nil or BridgeGardening == nil or target == nil then return end
    local res = BridgeTask.start("waterPlants", { target })
    log("water plant from menu: " .. tostring(res))
end

function BridgeMenu.onJobFeedCrops()
    if BridgeTask == nil or BridgeWorkSelect == nil then return end
    if BridgeGardening == nil then return end
    if not Bridge.alive() then return end
    BridgeWorkSelect.begin(BridgeData.owner(), "fertilizePlants")
end

function BridgeMenu.onFeedCrop(target)
    if BridgeTask == nil or BridgeGardening == nil or target == nil then return end
    local res = BridgeTask.start("fertilizePlants", { target })
    log("feed crop from menu: " .. tostring(res))
end

function BridgeMenu.onPlantSeedFurrow(target, kind)
    if BridgeTask == nil or BridgeGardening == nil then return end
    if target == nil or kind == nil then return end
    BridgeGardening.sowPick = { kind = kind }
    local res = BridgeTask.start("sowSeeds", { target })
    if res ~= "started" and res ~= "fetching" then BridgeGardening.sowPick = nil end
    log("plant seed from menu: " .. tostring(res))
end

function BridgeMenu.onHarvestCrop(target)
    if BridgeTask == nil or target == nil then return end
    local res = BridgeTask.start("harvestCrops", { target })
    log("harvest crop from menu: " .. tostring(res))
end


function BridgeMenu.cancelEntry()
    if BridgeTask == nil or BridgeTask.ENABLED ~= 1 then return nil end
    if BridgeTask.isLying ~= nil and BridgeTask.isLying() then
        return { key = "GetUp", handler = BridgeMenu.onLayGetUp }
    end
    if BridgeTask.isSeated ~= nil and BridgeTask.isSeated() then
        return { key = "StandUp", handler = BridgeMenu.onSitStandUp }
    end
    local task = BridgeTask.active == true
    local transfers = BridgeQueue ~= nil and BridgeQueue.jobs ~= nil and #BridgeQueue.jobs > 0
    if not task and not transfers then return nil end
    local key = "CancelTask"
    if task and BridgeTask.kind == "exercise" then
        key = "CancelExercise"
    elseif task and BridgeTask.kind == "shower" then
        key = "CancelShower"
    elseif task and BridgeTask.kind == "bath" then
        key = "CancelBath"
    elseif task and BridgeTask.kind == "read" then
        key = "CancelReading"
    end
    if key == "CancelTask" and Bridge ~= nil and Bridge.mode == "home" then
        key = "CancelCurrentJob"
    end
    return { key = key, handler = BridgeMenu.onCancelTask }
end

function BridgeMenu.addCancelTask(context)
    if context == nil then return end
    local entry = BridgeMenu.cancelEntry()
    if entry == nil then return end
    context:addOption(tr(entry.key), nil, entry.handler)
end

function BridgeMenu.onCancelTask()
    local did = false
    if BridgeTask ~= nil and BridgeTask.active then
        BridgeTask.cancel("menu")
        did = true
    end
    if BridgeQueue ~= nil and BridgeQueue.jobs ~= nil and #BridgeQueue.jobs > 0 then
        pcall(function() BridgeQueue.clear("menu") end)
        did = true
    end
    if did and Bridge ~= nil then Bridge.speak("JobCancel") end
end

function BridgeMenu.onJobsMenu(playerNum, context, worldobjects, test)
    if test or Bridge == nil or Bridge.store == nil then return end
    if playerNum ~= nil and playerNum ~= 0 then return end
    if BridgeTask == nil or BridgeTask.ENABLED ~= 1 then return end
    if not present() then return end
    if context:getOptionFromName(name()) ~= nil then return end
    local option = context:addOptionOnTop(name())
    local sub = BridgeMenu.submenu(context)
    context:addSubMenu(option, sub)
    if BridgeMenu.SHOW_STATUS then
        local status = sub:addOption(BridgeMenu.status(true))
        status.isDisabled = true
    end
    local jobsOption = sub:addOption(tr("Jobs"))
    local jobs = BridgeMenu.submenu(sub)
    sub:addSubMenu(jobsOption, jobs)
    BridgeMenu.fillJobs(jobs)
    BridgeMenu.addCancelTask(sub)
end

local function moveableName(obj)
    if obj == nil then return nil end
    local nm = nil
    if ISWorldObjectContextMenu ~= nil and ISWorldObjectContextMenu.getMoveableDisplayName ~= nil then
        pcall(function()
            local shown = ISWorldObjectContextMenu.getMoveableDisplayName(obj)
            if shown ~= nil and tostring(shown) ~= "" and tostring(shown) ~= "nil" then
                nm = tostring(shown)
            end
        end)
    end
    return nm
end

local function rinMenuForName(context, nm)
    if context == nil or nm == nil or nm == "" then return nil end
    local parentOpt = nil
    pcall(function() parentOpt = context:getOptionFromName(nm) end)
    if parentOpt == nil or parentOpt.subOption == nil then return nil end
    local sub = nil
    pcall(function() sub = context:getSubMenu(parentOpt.subOption) end)
    if sub == nil then return nil end
    local exists = nil
    pcall(function() exists = sub:getOptionFromName(name()) end)
    if exists ~= nil and exists.subOption ~= nil then
        local rin = nil
        pcall(function() rin = sub:getSubMenu(exists.subOption) end)
        if rin ~= nil then return rin end
    end
    if exists ~= nil then return nil end
    local rinOpt = sub:addOption(name())
    local rinMenu = BridgeMenu.submenu(sub)
    sub:addSubMenu(rinOpt, rinMenu)
    return rinMenu
end

local function doorPartObjects(door)
    local parts = {}
    if door == nil then return parts end
    parts[#parts + 1] = door
    pcall(function()
        if IsoDoor == nil then return end
        if IsoDoor.getDoubleDoorIndex ~= nil and IsoDoor.getDoubleDoorIndex(door) ~= -1 and IsoDoor.getDoubleDoorObject ~= nil then
            for i = 1, 4 do
                local p = IsoDoor.getDoubleDoorObject(door, i)
                if p ~= nil and p ~= door then parts[#parts + 1] = p end
            end
        end
        if IsoDoor.getGarageDoorIndex ~= nil and IsoDoor.getGarageDoorIndex(door) ~= -1 then
            local p = IsoDoor.getGarageDoorPrev ~= nil and IsoDoor.getGarageDoorPrev(door) or nil
            while p ~= nil and #parts < 12 do parts[#parts + 1] = p; p = IsoDoor.getGarageDoorPrev(p) end
            p = IsoDoor.getGarageDoorNext ~= nil and IsoDoor.getGarageDoorNext(door) or nil
            while p ~= nil and #parts < 24 do parts[#parts + 1] = p; p = IsoDoor.getGarageDoorNext(p) end
        end
    end)
    return parts
end

local function doorLabels()
    local out = {}
    for _, key in ipairs({ "ContextMenu_Door_option", "ContextMenu_Door", "ContextMenu_Door_Frame",
        "ContextMenu_Wooden_Door", "ContextMenu_Double_Wooden_Door", "ContextMenu_Double_Metal_Door",
        "ContextMenu_BigMetalDoubleDoor", "ContextMenu_Wooden_Fence_Door" }) do
        local t = nil
        pcall(function() t = getText(key) end)
        if type(t) == "string" and t ~= "" and t ~= key then out[#out + 1] = t end
    end
    return out
end

local function isDoorObject(obj)
    local ok = false
    pcall(function()
        ok = instanceof ~= nil and obj ~= nil and (instanceof(obj, "IsoDoor")
            or (instanceof(obj, "IsoThumpable") and obj:isDoor()))
    end)
    return ok
end

local function rinInObject(context, obj)
    local menu = rinMenuForName(context, moveableName(obj))
    if menu ~= nil then return menu end
    if obj == nil then return nil end
    local isWindow, isLight = false, false
    pcall(function()
        isWindow = instanceof(obj, "IsoWindow") == true
        isLight = instanceof(obj, "IsoLightSwitch") == true
    end)
    if isWindow then
        menu = rinMenuForName(context, getText("ContextMenu_Window"))
        if menu == nil then menu = rinMenuForName(context, getText("ContextMenu_escape_rope")) end
        if menu ~= nil then return menu end
    end
    if isLight then
        local nm = nil
        pcall(function() nm = obj:getTileName() end)
        menu = rinMenuForName(context, nm)
        if menu ~= nil then return menu end
    end
    if not isDoorObject(obj) then return nil end
    local parts = doorPartObjects(obj)
    for i = 2, #parts do
        menu = rinMenuForName(context, moveableName(parts[i]))
        if menu ~= nil then return menu end
    end
    local labels = doorLabels()
    for i = 1, #labels do
        menu = rinMenuForName(context, labels[i])
        if menu ~= nil then return menu end
    end
    return nil
end

local function choresBusy()
    if Bridge == nil or Bridge.mode ~= "home" then return false end
    if BridgeChores == nil or type(BridgeChores.isArmed) ~= "function" then return false end
    local armed = false
    pcall(function() armed = BridgeChores.isArmed() == true end)
    return armed
end
BridgeMenu.choresBusy = choresBusy

local function addInObject(context, obj, label, target, fn, allowInChores)
    local menu = rinInObject(context, obj)
    if menu == nil then return nil end
    local existing = nil
    pcall(function() existing = menu:getOptionFromName(label) end)
    if existing ~= nil then return existing end
    local opt = menu:addOption(label, target, fn)
    if allowInChores ~= true and choresBusy() then opt.notAvailable = true end
    return opt
end

local function rinTopMenu(context)
    local label = name()
    local parent = nil
    pcall(function() parent = context:getOptionFromName(label) end)
    local sub = nil
    if parent ~= nil and parent.subOption ~= nil then
        pcall(function() sub = context:getSubMenu(parent.subOption) end)
    end
    if sub ~= nil then return sub end
    if parent == nil then parent = context:addOptionOnTop(label) end
    sub = BridgeMenu.submenu(context)
    context:addSubMenu(parent, sub)
    return sub
end
BridgeMenu.rinTopMenu = rinTopMenu

function BridgeMenu.onAnimalMenu(playerNum, context, animalsList, test)
    if test or Bridge == nil or Bridge.store == nil then return end
    if playerNum ~= nil and playerNum ~= 0 then return end
    if BridgeTask == nil or BridgeTask.kinds == nil or BridgeTask.kinds.petAnimals == nil then return end
    if BridgeTask.PET_ANIMALS_ENABLED ~= 1 then return end
    if BridgeAnimalCare == nil then return end
    if not present() then return end
    if type(animalsList) ~= "table" then return end
    for i = 1, #animalsList do
        local a = animalsList[i]
        local isAnimal = false
        pcall(function() isAnimal = instanceof(a, "IsoAnimal") == true end)
        if isAnimal and BridgeAnimalCare.isTended(a) then
            local label = nil
            pcall(function() label = a:getFullName() end)
            local parent = nil
            if label ~= nil then pcall(function() parent = context:getOptionFromName(label) end) end
            local verified = parent ~= nil and parent.subOption ~= nil
                and parent.onHighlightParams ~= nil and parent.onHighlightParams[1] == a
            if verified then
                local animalSub = nil
                pcall(function() animalSub = context:getSubMenu(parent.subOption) end)
                if animalSub ~= nil then
                    local sub = rinTopMenu(animalSub)
                    if sub ~= nil then
                        local opt = sub:addOption(tr("JobPetAnimal"), a, BridgeMenu.onPetAnimalOrder)
                        tip(opt, tr("JobPetAnimalTip"))
                        if BridgeTask.active or not BridgeAnimalCare.canPet(a) then
                            opt.notAvailable = true
                            tip(opt, tr("JobPetNotReadyTip"))
                        end
                        if BridgeTask.ANIMAL_PRODUCTS_ENABLED == 1 then
                            local milkReady, milkType = BridgeAnimalCare.milkInfo(a)
                            if milkReady then
                                local milk = sub:addOption(tr("JobMilkAnimal"), a, BridgeMenu.onMilkAnimalOrder)
                                tip(milk, tr("JobMilkAnimalTip"))
                                local hasMilkContainer = BridgeAnimalCare.findMilkContainer(Bridge.body, milkType) ~= nil
                                if BridgeTask.active or not hasMilkContainer then
                                    milk.notAvailable = true
                                    tip(milk, tr("JobNoMilkContainerTip"))
                                end
                                if not BridgeAnimalCare.readyForTask(a, "milk") then
                                    milk.notAvailable = true
                                    tip(milk, tr("JobProductStressTip"))
                                end
                            end
                            local shearReady = BridgeAnimalCare.shearInfo(a)
                            if shearReady then
                                local shear = sub:addOption(tr("JobShearAnimal"), a, BridgeMenu.onShearAnimalOrder)
                                tip(shear, tr("JobShearAnimalTip"))
                                local hasShears = BridgeAnimalCare.findShears(Bridge.body) ~= nil
                                if BridgeTask.active or not hasShears then
                                    shear.notAvailable = true
                                    tip(shear, tr("JobNoShearsTip"))
                                end
                                if not BridgeAnimalCare.readyForTask(a, "shear") then
                                    shear.notAvailable = true
                                    tip(shear, tr("JobProductStressTip"))
                                end
                            end
                            if BridgeTask.FARM_DEBUG == true then
                                local data = nil
                                pcall(function() data = a:getData() end)
                                if data ~= nil then
                                    local canHaveMilk = false
                                    pcall(function() canHaveMilk = data:canHaveMilk() == true end)
                                    if canHaveMilk then
                                        sub:addOption(tr("DebugAnimalMilk"), a, BridgeMenu.onDebugAnimalMilk)
                                    end
                                end
                                local canBeSheared = false
                                pcall(function() canBeSheared = a:canBeSheared() == true end)
                                if canBeSheared then
                                    sub:addOption(tr("DebugAnimalWool"), a, BridgeMenu.onDebugAnimalWool)
                                end
                                local stress = 0
                                pcall(function() stress = tonumber(a:getStress()) or 0 end)
                                if stress > 0 then
                                    sub:addOption(tr("DebugAnimalCalm"), a, BridgeMenu.onDebugAnimalCalm)
                                end
                            end
                        end
                    end
                end
            end
        end
    end
end

local function addCompanion(context, obj, label, target, fn, allowInChores)
    return addInObject(context, obj, label, target, fn, allowInChores)
end

function BridgeMenu.onTreeMenu(playerNum, context, worldobjects, test)
    if test or Bridge == nil or Bridge.store == nil then return end
    if playerNum ~= nil and playerNum ~= 0 then return end
    if BridgeTask == nil or BridgeTask.ENABLED ~= 1 or BridgeTask.TREECUTTING_ENABLED ~= 1 then return end
    if not present() then return end
    local tree = treeUnder(worldobjects)
    if tree == nil then return end
    local sub = rinInObject(context, tree)
    if sub == nil then return end
    if sub:getOptionFromName(tr("CutTree")) ~= nil then return end
    local ok = false
    pcall(function() ok = BridgeTask.kinds.chopTree.available(Bridge.body) end)
    local cut = sub:addOption(tr("CutTree"), tree, BridgeMenu.onCutTree)
    if not ok then cut.notAvailable = true end
    if BridgeTask ~= nil and BridgeTask.ENABLED == 1 and BridgeTask.TREECUTTING_ENABLED == 1 then
        local jobsOption = sub:addOption(tr("Jobs"))
        local jobs = BridgeMenu.submenu(sub)
        sub:addSubMenu(jobsOption, jobs)
        BridgeMenu.fillJobs(jobs, { loot = true, gardening = true, chopTree = true })
    end
    BridgeMenu.addCancelTask(sub)
end

local function plantLabel(plant)
    local label = nil
    pcall(function()
        if ISFarmingMenu ~= nil and type(ISFarmingMenu.getPlantName) == "function" then
            label = ISFarmingMenu.getPlantName(plant)
        end
    end)
    if type(label) ~= "string" or label == "" then
        local seed = nil
        pcall(function() seed = plant.typeOfSeed end)
        if seed ~= nil then pcall(function() label = getText("Farming_" .. tostring(seed)) end) end
    end
    if type(label) ~= "string" or label == "" then label = tr("Gardening") end
    return label
end

function BridgeMenu.onCropMenu(playerNum, context, worldobjects, test)
    if test or Bridge == nil or Bridge.store == nil then return end
    if playerNum ~= nil and playerNum ~= 0 then return end
    if BridgeTask == nil or BridgeTask.ENABLED ~= 1 then return end
    if BridgeGardening == nil or type(BridgeGardening.plantUnder) ~= "function" then return end
    if not present() then return end
    local target, ready, growable, state = BridgeGardening.plantUnder(worldobjects)
    if target == nil then return end
    if state == "plow" and BridgeTask.SOWING_ENABLED ~= 1 then return end
    local sub = nil
    if state == "plow" then
        sub = rinTopMenu(context)
    else
        local plant = nil
        pcall(function()
            plant = BridgeGardening.plantAt(BridgeGardening.squareAt(target), false)
        end)
        local label = plantLabel(plant)
        local parent = nil
        pcall(function() parent = context:getOptionFromName(label) end)
        local plantMenu = nil
        if parent ~= nil and parent.subOption ~= nil then
            pcall(function() plantMenu = context:getSubMenu(parent.subOption) end)
        end
        if plantMenu == nil then
            parent = context:addOptionOnTop(label)
            plantMenu = BridgeMenu.submenu(context)
            context:addSubMenu(parent, plantMenu)
        end
        sub = rinTopMenu(plantMenu)
    end
    if sub == nil then return end
    if state == "plow" then
        if sub:getOptionFromName(tr("PlantSeed")) == nil then
            addSowSubMenu(sub, "PlantSeed", function(kind)
                BridgeMenu.onPlantSeedFurrow(target, kind)
            end)
        end
        return
    end
    if BridgeTask.TEND_ENABLED == 1 and BridgeTask.kinds ~= nil
            and BridgeTask.kinds.tendCrops ~= nil
            and sub:getOptionFromName(tr("TendCrop")) == nil then
        local plant = nil
        pcall(function()
            plant = BridgeGardening.plantAt(BridgeGardening.squareAt(target), false)
        end)
        local sq = nil
        pcall(function() sq = BridgeGardening.squareAt(target) end)
        local want = BridgeGardening.needsCure(plant)
            or BridgeGardening.needsWeed(sq, plant)
            or BridgeGardening.needsFeed(plant)
            or BridgeGardening.needsWater(plant)
        if want then
            local opt = sub:addOption(tr("TendCrop"), target, BridgeMenu.onTendCrop)
            if BridgeTask.active then opt.notAvailable = true end
        end
    end
    if BridgeTask.HARVESTING_ENABLED ~= 1 then return end
    if ready and BridgeTask.kinds ~= nil and BridgeTask.kinds.harvestCrops ~= nil
            and sub:getOptionFromName(tr("HarvestCrop")) == nil then
        local opt = sub:addOption(tr("HarvestCrop"), target, BridgeMenu.onHarvestCrop)
        local can = false
        pcall(function() can = BridgeTask.kinds.harvestCrops.available(Bridge.body) == true end)
        if BridgeTask.active or not can then opt.notAvailable = true end
    end
    if BridgeTask.FARM_DEBUG == true and growable and sub:getOptionFromName(tr("DebugRipen")) == nil then
        sub:addOption(tr("DebugRipen"), target, BridgeMenu.onRipenCrop)
    end
end

function BridgeMenu.onRipenCrop(target)
    if BridgeGardening == nil or target == nil then return end
    if Bridge ~= nil and Bridge.mp then
        pcall(function()
            sendClientCommand(BridgeData.owner(), "Bridge", "ripenCrops",
                { x = target.x, y = target.y, z = target.z })
        end)
        log("ripen requested " .. tostring(target.x) .. "," .. tostring(target.y))
        return
    end
    local ok, stages = BridgeGardening.ripenAt(target, true)
    log("ripened " .. tostring(target.x) .. "," .. tostring(target.y)
        .. " ok=" .. tostring(ok) .. " stages=" .. tostring(stages))
end

local function lootTargetsUnder(worldobjects)
    local e = menuEntry(worldobjects)
    if e ~= nil and e.loot ~= nil then return e.loot or nil end
    for _, o in ipairs(worldobjects or {}) do
        if o ~= nil then
            local list = nil
            pcall(function() list = BridgeWorkSelect.lootTargetsForObject(o) end)
            if list ~= nil and #list > 0 then
                if e ~= nil then e.loot = list end
                return list
            end
        end
    end
    local sq = nil
    for _, o in ipairs(worldobjects or {}) do
        pcall(function() sq = o:getSquare() end)
        if sq ~= nil then break end
    end
    if sq == nil then
        if e ~= nil then e.loot = false end
        return nil
    end
    local list = nil
    pcall(function()
        local x, y, z = sq:getX(), sq:getY(), sq:getZ()
        list = BridgeWorkSelect.lootTargets({ x1 = x, y1 = y, x2 = x, y2 = y, z = z })
    end)
    if list ~= nil and #list > 0 then
        if e ~= nil then e.loot = list end
        return list
    end
    if e ~= nil then e.loot = false end
    return nil
end

local function depositTargetsUnder(worldobjects)
    local e = menuEntry(worldobjects)
    if e ~= nil and e.deposit ~= nil then return e.deposit or nil end
    local targets = nil
    if BridgeDeposit ~= nil and type(BridgeDeposit.targetsUnder) == "function" then
        targets = BridgeDeposit.targetsUnder(worldobjects)
    end
    if e ~= nil then e.deposit = targets or false end
    return targets
end

function BridgeMenu.onLootThis(targets)
    if BridgeTask == nil or targets == nil or #targets == 0 then return end
    local res = BridgeTask.start("lootArea", targets)
    log("loot this from menu: " .. tostring(res))
end

function BridgeMenu.onDepositThis(targets)
    if BridgeDeposit == nil or targets == nil or #targets == 0 then return end
    local res = BridgeDeposit.start(targets)
    log("deposit here from menu: " .. tostring(res))
end

local function pryDoorAtObject(o)
    local door = nil
    pcall(function()
        if o == nil then return end
        local isDoor = instanceof(o, "IsoDoor")
            or (instanceof(o, "IsoThumpable") and o:isDoor())
        if not isDoor then return end
        local closed, locked, bar = false, false, false
        pcall(function() closed = not o:IsOpen() end)
        locked = BridgeDoors ~= nil and BridgeDoors.isLockedAny(o) or false
        pcall(function() bar = o:isBarricaded() end)
        if closed and locked and not bar then door = o end
    end)
    return door
end

local function pryDoorInSquare(sq)
    local door = nil
    if sq == nil then return nil end
    pcall(function()
        local objs = sq:getObjects()
        for i = 0, objs:size() - 1 do
            local d = pryDoorAtObject(objs:get(i))
            if d ~= nil then door = d return end
        end
    end)
    return door
end

local function doorUnder(worldobjects)
    for _, o in ipairs(worldobjects or {}) do
        local d = pryDoorAtObject(o)
        if d ~= nil then return d end
    end
    local sq = nil
    for _, o in ipairs(worldobjects or {}) do
        pcall(function() sq = o:getSquare() end)
        if sq ~= nil then break end
    end
    if sq == nil then return nil end
    local door = pryDoorInSquare(sq)
    if door ~= nil then return door end
    local cell = getCell()
    local x, y, z = sq:getX(), sq:getY(), sq:getZ()
    local offsets = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
    for i = 1, #offsets do
        local nsq = nil
        pcall(function() nsq = cell:getGridSquare(x + offsets[i][1], y + offsets[i][2], z) end)
        door = pryDoorInSquare(nsq)
        if door ~= nil then return door end
    end
    return nil
end

local function anyDoorAtObject(o)
    local door = nil
    pcall(function()
        if o == nil then return end
        local isDoor = instanceof(o, "IsoDoor")
            or (instanceof(o, "IsoThumpable") and o:isDoor())
        if isDoor then door = o end
    end)
    return door
end

local function anyDoorInSquare(sq)
    local door = nil
    if sq == nil then return nil end
    pcall(function()
        local objs = sq:getObjects()
        for i = 0, objs:size() - 1 do
            local d = anyDoorAtObject(objs:get(i))
            if d ~= nil then door = d return end
        end
    end)
    return door
end

local function doorHere(worldobjects)
    for _, o in ipairs(worldobjects or {}) do
        local d = anyDoorAtObject(o)
        if d ~= nil then return d end
    end
    local sq = nil
    for _, o in ipairs(worldobjects or {}) do
        pcall(function() sq = o:getSquare() end)
        if sq ~= nil then break end
    end
    if sq == nil then return nil end
    local door = anyDoorInSquare(sq)
    if door ~= nil then return door end
    local cell = getCell()
    local x, y, z = sq:getX(), sq:getY(), sq:getZ()
    local offsets = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
    for i = 1, #offsets do
        local nsq = nil
        pcall(function() nsq = cell:getGridSquare(x + offsets[i][1], y + offsets[i][2], z) end)
        door = anyDoorInSquare(nsq)
        if door ~= nil then return door end
    end
    return nil
end

function BridgeMenu.onPryOpen(target)
    if BridgeTask == nil or target == nil then return end
    local res = BridgeTask.start("pryDoor", { target })
    log("pry open from menu: " .. tostring(res))
end

function BridgeMenu.onToggleDoorIgnore(target)
    if Bridge == nil or target == nil or type(Bridge.setDoorIgnore) ~= "function" then return end
    local key = target.key
    if key == nil and BridgeMove ~= nil and type(BridgeMove.doorKey) == "function" then
        key = BridgeMove.doorKey(target.obj)
    end
    if key == nil then return end
    local marked = Bridge.store ~= nil and Bridge.store.doorIgnore ~= nil and Bridge.store.doorIgnore[key] == true
    Bridge.setDoorIgnore(target.x, target.y, target.z, target.north, not marked, key)
end

function BridgeMenu.onSmashWindow(target)
    if BridgeTask == nil or target == nil then return end
    local res = BridgeTask.start("smashWindow", { target })
    log("smash window from menu: " .. tostring(res))
end

local function curtainUnder(worldobjects)
    for _, o in ipairs(worldobjects or {}) do
        local c = nil
        pcall(function()
            if instanceof(o, "IsoCurtain") and o:getObjectIndex() >= 0 then c = o end
        end)
        if c ~= nil then return c end
    end
    for _, o in ipairs(worldobjects or {}) do
        local c = nil
        pcall(function()
            if (instanceof(o, "IsoWindow") or instanceof(o, "IsoDoor")) and o:HasCurtains() ~= nil then
                c = o:HasCurtains()
            end
        end)
        if c ~= nil then return c end
    end
    local sq = nil
    for _, o in ipairs(worldobjects or {}) do
        pcall(function() sq = o:getSquare() end)
        if sq ~= nil then break end
    end
    if sq == nil then return nil end
    local found = nil
    local function scan(list)
        if list == nil or found ~= nil then return end
        local n = list:size()
        for i = 0, n - 1 do
            local o = list:get(i)
            if o ~= nil and instanceof(o, "IsoCurtain") and o:getObjectIndex() >= 0 then found = o return end
        end
    end
    pcall(function() scan(sq:getObjects()) end)
    if found == nil then pcall(function() scan(sq:getSpecialObjects()) end) end
    if found == nil then pcall(function() scan(sq:getWorldObjects()) end) end
    return found
end

local function windowUnder(worldobjects)
    for _, o in ipairs(worldobjects or {}) do
        local w = nil
        pcall(function()
            if instanceof(o, "IsoWindow") and o:getObjectIndex() >= 0 then w = o end
        end)
        if w ~= nil then return w end
    end
    local sq = nil
    for _, o in ipairs(worldobjects or {}) do
        pcall(function() sq = o:getSquare() end)
        if sq ~= nil then break end
    end
    if sq == nil then return nil end
    local found = nil
    local function scan(list)
        if list == nil or found ~= nil then return end
        local n = list:size()
        for i = 0, n - 1 do
            local o = list:get(i)
            if o ~= nil and instanceof(o, "IsoWindow") and o:getObjectIndex() >= 0 then found = o return end
        end
    end
    pcall(function() scan(sq:getObjects()) end)
    if found == nil then pcall(function() scan(sq:getSpecialObjects()) end) end
    if found == nil then pcall(function() scan(sq:getWorldObjects()) end) end
    return found
end

local function lightUnder(worldobjects)
    for _, o in ipairs(worldobjects or {}) do
        local l = nil
        pcall(function()
            if instanceof(o, "IsoLightSwitch") and o:getObjectIndex() >= 0 then l = o end
        end)
        if l ~= nil then return l end
    end
    local sq = nil
    for _, o in ipairs(worldobjects or {}) do
        pcall(function() sq = o:getSquare() end)
        if sq ~= nil then break end
    end
    if sq == nil then return nil end
    local found = nil
    local function scan(list)
        if list == nil or found ~= nil then return end
        local n = list:size()
        for i = 0, n - 1 do
            local o = list:get(i)
            if o ~= nil and instanceof(o, "IsoLightSwitch") and o:getObjectIndex() >= 0 then found = o return end
        end
    end
    pcall(function() scan(sq:getObjects()) end)
    if found == nil then pcall(function() scan(sq:getSpecialObjects()) end) end
    if found == nil then pcall(function() scan(sq:getWorldObjects()) end) end
    return found
end

function BridgeMenu.onOpeningHere(kind, target)
    if BridgeTask == nil or target == nil then return end
    local res = BridgeTask.start(kind, { target })
    log("opening from menu: " .. tostring(kind) .. " " .. tostring(res))
end

function BridgeMenu.onOpeningsMenu(playerNum, context, worldobjects, test)
    if test or Bridge == nil or Bridge.store == nil then return end
    if playerNum ~= nil and playerNum ~= 0 then return end
    if BridgeTask == nil or BridgeTask.ENABLED ~= 1 then return end
    if not present() then return end

    if BridgeTask.DOORS_ENABLED == 1 then
        local door = doorHere(worldobjects)
        if door ~= nil then
            local open = BridgeTask.doorOpen(door)
            local mode = open and "close" or "open"
            local kind = open and "closeDoors" or "openDoors"
            local label = nil
            pcall(function() label = getText(open and "ContextMenu_Close_door" or "ContextMenu_Open_door") end)
            if label == nil or label == "" or label == (open and "ContextMenu_Close_door" or "ContextMenu_Open_door") then
                label = tr(open and "JobCloseDoors" or "JobOpenDoors")
            end
            local sq = nil
            pcall(function() sq = door:getSquare() end)
            if sq ~= nil then
                local target = { x = sq:getX(), y = sq:getY(), z = sq:getZ(), north = door:getNorth() == true }
                local opt = addCompanion(context, door, label, target, function(t) BridgeMenu.onOpeningHere(kind, t) end, true)
                if opt ~= nil and (BridgeTask.active or BridgeTask.doorBlocked(door, mode) ~= nil) then
                    opt.notAvailable = true
                end
            end
        end
    end

    if BridgeMove ~= nil and type(BridgeMove.doorKey) == "function" then
        local door = doorHere(worldobjects)
        if door ~= nil then
            local key = BridgeMove.doorKey(door)
            if key ~= nil then
                local marked = Bridge.store.doorIgnore ~= nil and Bridge.store.doorIgnore[key] == true
                local label = tr(marked and "DoorIgnoreUnmark" or "DoorIgnoreMark")
                local sq = nil
                pcall(function() sq = door:getSquare() end)
                if sq ~= nil then
                    local target = { x = sq:getX(), y = sq:getY(), z = sq:getZ(), north = door:getNorth() == true, key = key }
                    local opt = addCompanion(context, door, label, target, BridgeMenu.onToggleDoorIgnore, true)
                    if opt ~= nil then tip(opt, tr(marked and "DoorIgnoreUnmarkTip" or "DoorIgnoreMarkTip")) end
                end
            end
        end
    end

    if BridgeTask.CURTAINS_ENABLED == 1 and BridgeDoors ~= nil then
        local curtain = curtainUnder(worldobjects)
        if curtain ~= nil then
            local open = BridgeDoors.curtainOpen(curtain)
            local mode = open and "close" or "open"
            local kind = open and "closeCurtains" or "openCurtains"
            local label = nil
            pcall(function() label = getText(open and "ContextMenu_Close_curtains" or "ContextMenu_Open_curtains") end)
            if label == nil or label == "" or label == (open and "ContextMenu_Close_curtains" or "ContextMenu_Open_curtains") then
                label = tr(open and "JobCloseCurtains" or "JobOpenCurtains")
            end
            local parent = BridgeDoors.curtainParent(curtain) or curtain
            local sq = nil
            pcall(function() sq = curtain:getSquare() end)
            if sq ~= nil then
                local target = { x = sq:getX(), y = sq:getY(), z = sq:getZ(), obj = curtain }
                local opt = addCompanion(context, parent, label, target, function(t) BridgeMenu.onOpeningHere(kind, t) end, true)
                if opt ~= nil and (BridgeTask.active or BridgeDoors.curtainBlocked(curtain) ~= nil) then
                    opt.notAvailable = true
                end
            end
        end
    end

    if BridgeTask.LIGHTS_ENABLED == 1 then
        local light = lightUnder(worldobjects)
        if light ~= nil then
            local on = false
            pcall(function() on = light:isActivated() == true end)
            local mode = on and "close" or "open"
            local kind = on and "lightsOff" or "lightsOn"
            local label = nil
            pcall(function() label = getText(on and "ContextMenu_Turn_Off" or "ContextMenu_Turn_On") end)
            if label == nil or label == "" or label == (on and "ContextMenu_Turn_Off" or "ContextMenu_Turn_On") then
                label = tr(on and "JobLightsOff" or "JobLightsOn")
            end
            local sq = nil
            pcall(function() sq = light:getSquare() end)
            if sq ~= nil then
                local target = { x = sq:getX(), y = sq:getY(), z = sq:getZ(), obj = light }
                local opt = addCompanion(context, light, label, target, function(t) BridgeMenu.onOpeningHere(kind, t) end, true)
                if opt ~= nil and (BridgeTask.active or light:canSwitchLight() ~= true) then
                    opt.notAvailable = true
                end
            end
        end
    end

    if BridgeTask.SMASH_ENABLED == 1 then
        local window = windowUnder(worldobjects)
        if window ~= nil then
            local ok = false
            pcall(function()
                ok = not window:IsOpen()
                    and not window:isSmashed()
                    and not window:isBarricaded()
                    and not window:isInvincible()
                    and window:getObjectIndex() >= 0
            end)
            if ok then
                local sq = nil
                pcall(function() sq = window:getSquare() end)
                if sq ~= nil then
                    local target = { x = sq:getX(), y = sq:getY(), z = sq:getZ(), obj = window }
                    local opt = addCompanion(context, window, tr("SmashWindow"), target, BridgeMenu.onSmashWindow, true)
                    if opt ~= nil then
                        local hasWeapon = false
                        pcall(function() hasWeapon = BridgeTask.findSmashWeapon(Bridge.body) ~= nil end)
                        if BridgeTask.active or not hasWeapon then opt.notAvailable = true end
                        if not hasWeapon then tip(opt, tr("Need_Weapon")) end
                    end
                end
            end
        end
    end
end

local PRY_DOOR_IDS = { "DoorFrontLeft", "DoorFrontRight", "DoorRearLeft", "DoorRearRight", "DoorMiddleLeft", "DoorMiddleRight" }
local SMASH_WINDOW_IDS = {
    "WindowFrontLeft", "WindowFrontRight",
    "WindowRearLeft", "WindowRearRight",
    "Windshield", "WindshieldRear",
}

local function pryablePart(part)
    if part == nil then return false end
    local id = nil
    pcall(function() id = part:getId() end)
    if id == "EngineDoor" then return false end
    local door = nil
    pcall(function() door = part:getDoor() end)
    if door == nil then return false end
    local hasItem = false
    pcall(function() hasItem = part:getInventoryItem() ~= nil end)
    if not hasItem then return false end
    local open, locked = true, false
    pcall(function() open = door:isOpen() end)
    pcall(function() locked = door:isLocked() end)
    return (not open) and locked
end

function BridgeMenu.pryVehicleTarget(playerObj)
    if playerObj == nil then return nil end
    local vehicle = nil
    pcall(function()
        if ISVehicleMenu ~= nil and type(ISVehicleMenu.getVehicleToInteractWith) == "function" then
            vehicle = ISVehicleMenu.getVehicleToInteractWith(playerObj)
        end
    end)
    if vehicle == nil then
        pcall(function() vehicle = IsoObjectPicker.Instance:PickVehicle(getMouseXScaled(), getMouseYScaled()) end)
    end
    if vehicle == nil then return nil end
    local part = nil
    pcall(function() part = vehicle:getUseablePart(playerObj) end)
    if not pryablePart(part) then
        part = nil
        for _, id in ipairs(PRY_DOOR_IDS) do
            local p = nil
            pcall(function() p = vehicle:getPartById(id) end)
            if pryablePart(p) then part = p break end
        end
    end
    if part == nil then return nil end
    local sq = nil
    pcall(function() sq = vehicle:getSquare() end)
    if sq == nil then return nil end
    return { x = sq:getX(), y = sq:getY(), z = sq:getZ(),
             v = vehicle:getId(), part = part:getId() }, vehicle, part
end

function BridgeMenu.pryVehicleSlice(playerObj)
    if BridgeMenu.pryWheelOff == true then return end
    if playerObj == nil or playerObj:getVehicle() ~= nil then return end
    if Bridge == nil or Bridge.store == nil or not present() then return end
    if BridgeTask == nil or BridgeTask.ENABLED ~= 1 or BridgeTask.PRY_ENABLED ~= 1 then return end
    local target = BridgeMenu.pryVehicleTarget(playerObj)
    if target == nil then return end
    local menu = getPlayerRadialMenu(playerObj:getPlayerNum())
    if menu == nil or menu:isEmpty() == true then return end
    local crowbar = nil
    pcall(function() crowbar = BridgeTask.findCrowbar(Bridge.body) end)
    local icon = nil
    if crowbar ~= nil then
        pcall(function() icon = crowbar:getTex() end)
    end
    if icon == nil then
        pcall(function() icon = getTexture("media/textures/weapons/1handed/Crowbar.png") end)
    end
    if icon == nil then
        pcall(function() icon = getTexture("media/textures/RadialMenu/WorkDoorSubmenu.png") end)
    end
    if icon == nil then return end
    local hasTool = crowbar ~= nil
    local label = tr("PryOpen")
    pcall(function() label = name() .. ": " .. tr("PryOpen") end)
    if not hasTool then
        menu:addSlice(label, icon, function()
            pcall(function() Bridge.speakText(tr("Need_Crowbar")) end)
        end)
        return
    end
    if BridgeTask.active then
        menu:addSlice(label, icon, nil)
        return
    end
    menu:addSlice(label, icon, BridgeMenu.onPryOpen, target)
end

function BridgeMenu.smashVehicleTarget(playerObj)
    if playerObj == nil then return nil end
    local vehicle = nil
    pcall(function()
        if ISVehicleMenu ~= nil and type(ISVehicleMenu.getVehicleToInteractWith) == "function" then
            vehicle = ISVehicleMenu.getVehicleToInteractWith(playerObj)
        end
    end)
    if vehicle == nil then
        pcall(function() vehicle = IsoObjectPicker.Instance:PickVehicle(getMouseXScaled(), getMouseYScaled()) end)
    end
    if vehicle == nil then return nil end
    local part, window = nil, nil
    for _, id in ipairs(SMASH_WINDOW_IDS) do
        local p = nil
        pcall(function() p = vehicle:getPartById(id) end)
        if p ~= nil then
            local w = nil
            pcall(function() w = p:getWindow() end)
            if w ~= nil and not w:isDestroyed() and not w:isOpen() then
                part, window = p, w
                break
            end
        end
    end
    if part == nil or window == nil then return nil end
    local sq = nil
    pcall(function() sq = vehicle:getSquare() end)
    if sq == nil then return nil end
    return { x = sq:getX(), y = sq:getY(), z = sq:getZ(),
             v = vehicle:getId(), part = part:getId() }, vehicle, part
end

function BridgeMenu.smashVehicleSlice(playerObj)
    if playerObj == nil or playerObj:getVehicle() ~= nil then return end
    if Bridge == nil or Bridge.store == nil or not present() then return end
    if BridgeTask == nil or BridgeTask.ENABLED ~= 1 or BridgeTask.SMASH_ENABLED ~= 1 then return end
    local target = BridgeMenu.smashVehicleTarget(playerObj)
    if target == nil then return end
    local menu = getPlayerRadialMenu(playerObj:getPlayerNum())
    if menu == nil or menu:isEmpty() == true then return end
    local weapon = nil
    pcall(function() weapon = BridgeTask.findSmashWeapon(Bridge.body) end)
    local icon = nil
    if weapon ~= nil then pcall(function() icon = weapon:getTex() end) end
    if icon == nil then pcall(function() icon = getTexture("media/textures/RadialMenu/WorkWindowsMenu.png") end) end
    if icon == nil then return end
    local label = tr("SmashWindow")
    pcall(function() label = name() .. ": " .. tr("SmashWindow") end)
    if weapon == nil then
        menu:addSlice(label, icon, function()
            pcall(function() Bridge.speakText(tr("Need_Weapon")) end)
        end)
        return
    end
    if BridgeTask.active then
        menu:addSlice(label, icon, nil)
        return
    end
    menu:addSlice(label, icon, BridgeMenu.onSmashVehicle, target)
end

function BridgeMenu.onSmashVehicle(target)
    if BridgeTask == nil or target == nil then return end
    local res = BridgeTask.start("smashWindow", { target })
    log("smash vehicle window from radial: " .. tostring(res))
end

function BridgeMenu.onPryMenu(playerNum, context, worldobjects, test)
    if test or Bridge == nil or Bridge.store == nil then return end
    if playerNum ~= nil and playerNum ~= 0 then return end
    if BridgeTask == nil or BridgeTask.ENABLED ~= 1 or BridgeTask.PRY_ENABLED ~= 1 then return end
    if not present() then return end

    local hasTool = false
    pcall(function() hasTool = BridgeTask.findCrowbar(Bridge.body) ~= nil end)

    local door = doorUnder(worldobjects)
    if door ~= nil then
        if BridgeDoors ~= nil and BridgeLog ~= nil and BridgeLog.on() then
            print("[BridgeDoors] pry " .. tostring(BridgeDoors.keyInfo(door, Bridge.body)))
        end
        local keyed = false
        pcall(function() keyed = BridgeDoors ~= nil and BridgeDoors.hasKey(door, Bridge.body, true) == true end)
        if not keyed then
            local sq = nil
            pcall(function() sq = door:getSquare() end)
            if sq ~= nil then
                local target = { x = sq:getX(), y = sq:getY(), z = sq:getZ() }
                local opt = addCompanion(context, door, tr("PryOpen"), target, BridgeMenu.onPryOpen)
                if opt ~= nil then
                    if not hasTool or BridgeTask.active then opt.notAvailable = true end
                    if not hasTool then tip(opt, tr("Need_Crowbar")) end
                end
            end
        end
    end
end

local GENERIC_LOOT_ICON = "media/textures/WorldItems/CrateBasic.png"

local function iconOf(option, item, withColor)
    if option == nil or item == nil then return end
    pcall(function()
        local tex = item:getTex()
        if tex ~= nil then option.iconTexture = tex:splitIcon() end
    end)
    if withColor then
        pcall(function()
            local c = item:getColor()
            if c ~= nil then option.color = { r = c:getR(), g = c:getG(), b = c:getB() } end
        end)
    end
end

local function lootIcon(option)
    if option == nil then return end
    pcall(function()
        local tex = getTexture(GENERIC_LOOT_ICON)
        if tex ~= nil then option.iconTexture = tex end
    end)
end

local function containerIcon(option, cont)
    if option == nil or cont == nil then return end
    local tex = nil
    local parent = nil
    pcall(function() parent = cont:getParent() end)
    if parent ~= nil then
        local name = nil
        pcall(function() name = parent:getTextureName() end)
        if name ~= nil and name ~= "" then pcall(function() tex = getTexture(name) end) end
    end
    if tex == nil then
        local part = nil
        pcall(function() part = cont:getVehiclePart() end)
        if part ~= nil then lootIcon(option) end
    end
    if tex ~= nil then option.iconTexture = tex end
end

function BridgeMenu.onLootMenu(playerNum, context, worldobjects, test)
    if test or Bridge == nil or Bridge.store == nil then return end
    if playerNum ~= nil and playerNum ~= 0 then return end
    if BridgeTask == nil or BridgeTask.ENABLED ~= 1 or BridgeTask.LOOTING_ENABLED ~= 1 then return end
    if not BridgeData.optionOf(Bridge.store, "lootMenu") then return end
    if not present() then return end
    if BridgeWorkSelect == nil or BridgeWorkSelect.lootTargetFor == nil then return end
    local targets = lootTargetsUnder(worldobjects)
    if targets == nil or #targets == 0 then return end
    local ok = false
    pcall(function() ok = BridgeTask.kinds.lootArea.available(Bridge.body) end)
    local sub = rinTopMenu(context)
    local label = tr("LootContainer")
    if sub:getOptionFromName(label) ~= nil then return end
    local opt = sub:addOption(label, targets, BridgeMenu.onLootThis)
    containerIcon(opt, targets[1] ~= nil and targets[1].cont or nil)
    if not ok or BridgeTask.active then opt.notAvailable = true end
end

function BridgeMenu.onDepositMenu(playerNum, context, worldobjects, test)
    if test or Bridge == nil or Bridge.store == nil then return end
    if playerNum ~= nil and playerNum ~= 0 then return end
    if BridgeTask == nil or BridgeTask.ENABLED ~= 1 or BridgeTask.DEPOSIT_ENABLED ~= 1 then return end
    if BridgeDeposit == nil or type(BridgeDeposit.targetsUnder) ~= "function" then return end
    if not BridgeData.optionOf(Bridge.store, "lootMenu") then return end
    local isPresent = present()
    local markOk = BridgeDeposit.homeMarkHere() == true
    if not isPresent and not markOk then return end
    local targets = depositTargetsUnder(worldobjects)
    if targets == nil or #targets == 0 then return end
    local sub = rinTopMenu(context)
    if isPresent then
        local ok = false
        pcall(function() ok = BridgeTask.kinds.deposit.available(Bridge.body) end)
        local label = tr("DepositLootHere")
        if sub:getOptionFromName(label) == nil then
            local opt = sub:addOption(label, targets, BridgeMenu.onDepositThis)
            if not ok or BridgeTask.active then opt.notAvailable = true end
        end
    end
    if markOk then
        local homeTargets = {}
        for i = 1, #targets do
            if BridgeDeposit.targetAtHome(targets[i]) then homeTargets[#homeTargets + 1] = targets[i] end
        end
        if #homeTargets == 1 then
            local cont = homeTargets[1].cont
            local marked = BridgeDeposit.isMarked(cont)
            local mopt = sub:addOption(tr(marked and "UnmarkStorage" or "MarkStorage"), cont, BridgeMenu.onToggleMark)
        elseif #homeTargets > 1 then
            local mopt = sub:addOption(tr("MarkStorageMenu"))
            local menu = BridgeMenu.submenu(sub)
            sub:addSubMenu(mopt, menu)
            local seenTypes = {}
            for i = 1, #homeTargets do
                local t = homeTargets[i]
                local typeName = "?"
                pcall(function() typeName = tostring(t.cont:getType()) end)
                local n = (seenTypes[typeName] or 0) + 1
                seenTypes[typeName] = n
                local label2 = typeName
                if n > 1 then label2 = label2 .. " " .. tostring(n) end
                local marked = BridgeDeposit.isMarked(t.cont)
                local o = menu:addOption(tr(marked and "UnmarkStorage" or "MarkStorage") .. ": " .. label2, t.cont,
                    BridgeMenu.onToggleMark)
            end
        end
    end
end

function BridgeMenu.onToggleMark(cont)
    if BridgeDeposit == nil or type(BridgeDeposit.toggleMark) ~= "function" then return end
    local state = BridgeDeposit.toggleMark(cont)
    log("mark toggle " .. tostring(state))
    if state ~= nil and BridgeCallout ~= nil and type(BridgeCallout.markSay) == "function" then
        pcall(BridgeCallout.markSay, state == true)
    end
end

local function lootTargetsForItems(list, playerNum, whole)
    local targets = {}
    if BridgeWorkSelect == nil or BridgeWorkSelect.lootTargetForContainer == nil then return targets end
    local playerInv = nil
    pcall(function()
        local p = getSpecificPlayer(playerNum or 0)
        if p ~= nil then playerInv = p:getInventory() end
    end)
    local groups, order = {}, {}
    for _, it in ipairs(list or {}) do
        local c = nil
        pcall(function() c = it:getContainer() end)
        if c ~= nil then
            local outer = c
            pcall(function() outer = BridgeWorkSelect.outerWorldContainer(c) end)
            local mine = false
            pcall(function() mine = playerInv ~= nil and outer == playerInv end)
            if not mine then
                if groups[c] == nil then
                    groups[c] = {}
                    order[#order + 1] = c
                end
                groups[c][#groups[c] + 1] = it
            end
        end
    end
    for i = 1, #order do
        local c = order[i]
        local t = nil
        pcall(function()
            if whole then t = BridgeWorkSelect.lootTargetForContainer(c)
            else t = BridgeWorkSelect.lootTargetForContainer(c, groups[c]) end
        end)
        if t ~= nil then targets[#targets + 1] = t end
    end
    return targets
end

function BridgeMenu.addItemLootOptions(menu, list, playerNum)
    if menu == nil or type(list) ~= "table" or #list == 0 then return 0 end
    if Bridge == nil or Bridge.store == nil then return 0 end
    if BridgeTask == nil or BridgeTask.ENABLED ~= 1 or BridgeTask.LOOTING_ENABLED ~= 1 then return 0 end
    if not BridgeData.optionOf(Bridge.store, "lootMenu") then return 0 end
    if not present() then return 0 end
    if not BridgeMenu.inTalkRange() then return 0 end
    local ok = false
    pcall(function() ok = BridgeTask.kinds.lootArea.available(Bridge.body) end)
    local busy = BridgeTask.active
    local added = 0

    if menu:getOptionFromName(tr("LootThis")) == nil then
        local targets = lootTargetsForItems(list, playerNum, false)
        if #targets > 0 then
            local opt = menu:addOption(tr("LootThis"), targets, BridgeMenu.onLootThis)
            iconOf(opt, list[1], true)
            if not ok or busy then opt.notAvailable = true end
            added = added + 1
        end
    end

    if menu:getOptionFromName(tr("LootAll")) == nil then
        local targets = lootTargetsForItems(list, playerNum, true)
        if #targets > 0 then
            local opt = menu:addOption(tr("LootAll"), targets, BridgeMenu.onLootThis)
            lootIcon(opt)
            if not ok or busy then opt.notAvailable = true end
            added = added + 1
        end
    end
    return added
end

function BridgeMenu.onSitThis(targets)
    if BridgeTask == nil or targets == nil or #targets == 0 then return end
    local res = BridgeTask.start("sit", targets)
    log("sit from menu: " .. tostring(res))
end

function BridgeMenu.onSitReadThis(targets)
    if BridgeTask == nil or targets == nil or #targets == 0 then return end
    targets[1].read = true
    local res = BridgeTask.start("sit", targets)
    log("sit+read test: " .. tostring(res))
end

function BridgeMenu.onSitReadStop()
    if BridgeTask == nil or type(BridgeTask.sitReadStop) ~= "function" then return end
    BridgeTask.sitReadStop(Bridge.body)
end

function BridgeMenu.onSitStandUp()
    if BridgeTask ~= nil and BridgeTask.sitStandUp ~= nil then BridgeTask.sitStandUp() end
end

function BridgeMenu.onSitSleep()
    if BridgeTask ~= nil and BridgeTask.sitSleepStart ~= nil then BridgeTask.sitSleepStart(Bridge.body) end
end

function BridgeMenu.onSitWake()
    if BridgeTask ~= nil and BridgeTask.sitSleepStop ~= nil then BridgeTask.sitSleepStop(Bridge.body) end
end

function BridgeMenu.onSitTogether(target)
    if BridgeTask == nil or target == nil then return end
    local red = BridgeData.owner()
    target.together = true
    target.waitPlayer = false
    target.playerAfter = red ~= nil and not red:isSittingOnFurniture()
    local res = BridgeTask.start("sit", { target })
    log("sit together from menu: " .. tostring(res))
end

function BridgeMenu.onLayTogether(target)
    if BridgeTask == nil or target == nil then return end
    local red = BridgeData.owner()
    target.together = true
    target.waitPlayer = false
    target.playerAfter = red ~= nil and not red:isOnBed()
    local res = BridgeTask.start("lay", { target })
    log("lay together from menu: " .. tostring(res))
end

function BridgeMenu.onSitMenu(playerNum, context, worldobjects, test)
    if test or Bridge == nil or Bridge.store == nil then return end
    if playerNum ~= nil and playerNum ~= 0 then return end
    if BridgeTask == nil or BridgeTask.ENABLED ~= 1 or BridgeTask.SIT_ENABLED ~= 1 then return end
    if not present() then return end
    local seat = seatUnder(worldobjects)
    if seat == nil then return end

    if BridgeTask.isSeated ~= nil and BridgeTask.isSeated() then
        addCompanion(context, seat, tr("StandUp"), nil, BridgeMenu.onSitStandUp, true)
        local isCouch = false
        pcall(function() isCouch = BridgeTask.layTarget ~= nil and BridgeTask.layTarget(seat) == true end)
        if not isCouch then
            if BridgeTask.sitSleep == true then
                addCompanion(context, seat, tr("Wake"), nil, BridgeMenu.onSitWake, true)
            else
                addCompanion(context, seat, tr("Sleep"), nil, BridgeMenu.onSitSleep, true)
            end
        end
        if BridgeTask.READ_TEST == true and BridgeTask.sitRead then
            addCompanion(context, seat, "Stop reading (test)", nil, BridgeMenu.onSitReadStop)
        end
        return
    end

    if BridgeTask.active and BridgeTask.kind == "sit" then
        addCompanion(context, seat, tr("CancelTask"), nil, BridgeMenu.onCancelTask, true)
        return
    end

    local ok = false
    pcall(function() ok = BridgeTask.kinds.sit.available(Bridge.body) end)
    local targets = { { obj = seat, x = 0, y = 0, z = 0 } }
    pcall(function()
        local sq = seat:getSquare()
        if sq ~= nil then targets[1].x, targets[1].y, targets[1].z = sq:getX(), sq:getY(), sq:getZ() end
    end)
    local opt = addCompanion(context, seat, tr("Sit"), targets, BridgeMenu.onSitThis)
    if opt == nil then return end
    if not ok or BridgeTask.active then opt.notAvailable = true end
    pcall(function()
        if BridgeTask.seatTaken({ obj = seat }, Bridge.body) then opt.notAvailable = true end
    end)
    local together = nil
    pcall(function() together = BridgeTask.seatTogetherInfo(Bridge.body, seat) end)
    if together ~= nil then
        local red = BridgeData.owner()
        local seated = false
        if red ~= nil then pcall(function() seated = red:isSittingOnFurniture() == true end) end
        local need = seated and 1 or 2
        if together.count >= need then
            local tTarget = { obj = seat, x = targets[1].x, y = targets[1].y, z = targets[1].z }
            local tOpt = addCompanion(context, seat, tr("SitTogether"), tTarget, BridgeMenu.onSitTogether)
            if tOpt ~= nil then
                local why = nil
                if red == nil then
                    why = "TogetherElsewhere"
                else
                    local alive, inVeh, asleep = true, false, false
                    pcall(function() alive = red:isDead() ~= true end)
                    pcall(function() inVeh = red:getVehicle() ~= nil end)
                    pcall(function() asleep = red:isAsleep() == true end)
                    if not alive or inVeh or asleep then
                        why = "TogetherElsewhere"
                    elseif math.abs(red:getZ() - targets[1].z) > 0.5 then
                        why = "TogetherFar"
                    elseif seated and not red:isSitOnFurnitureObject(seat) then
                        why = "TogetherElsewhere"
                    elseif red:isOnBed() then
                        why = "TogetherElsewhere"
                    end
                end
                if why ~= nil then
                    tOpt.notAvailable = true
                    tip(tOpt, tr(why))
                end
                if not ok or BridgeTask.active then tOpt.notAvailable = true end
            end
        end
    end
    if BridgeTask.READ_TEST == true then
        local readTargets = { { obj = seat, x = targets[1].x, y = targets[1].y, z = targets[1].z, read = true } }
        local readOpt = addCompanion(context, seat, "Sit + read (test)", readTargets, BridgeMenu.onSitReadThis)
        if readOpt ~= nil then
            if not ok or BridgeTask.active then readOpt.notAvailable = true end
            pcall(function()
                if BridgeTask.seatTaken({ obj = seat }, Bridge.body) then readOpt.notAvailable = true end
            end)
        end
    end
end

function BridgeMenu.onClimbLadder(targets)
    if BridgeTask == nil or targets == nil or #targets == 0 then return end
    local res = BridgeTask.start("climbLadder", targets)
    log("climb ladder from menu: " .. tostring(res))
end

function BridgeMenu.onLadderMenu(playerNum, context, worldobjects, test)
    if test or Bridge == nil or Bridge.store == nil then return end
    if playerNum ~= nil and playerNum ~= 0 then return end
    if BridgeTask == nil or BridgeTask.ENABLED ~= 1 or BridgeTask.LADDER_ENABLED ~= 1 then return end
    if not present() then return end
    local sq, upLadder, downLadder = BridgeLadder.square(worldobjects)
    if sq == nil then return end
    local sub = BridgeMenu.rinTopMenu(context)
    if sub == nil then return end
    if BridgeTask.active and BridgeTask.kind == "climbLadder" then
        BridgeMenu.addCancelTask(sub)
        return
    end
    if sub:getOptionFromName(tr("ClimbLadder")) ~= nil then return end
    local cell = getCell()
    local route, ladder, down = nil, nil, false
    pcall(function() route = BridgeLadder.route(cell, upLadder, false) end)
    if route ~= nil then
        ladder = upLadder
    else
        pcall(function() route = BridgeLadder.route(cell, downLadder, true) end)
        if route ~= nil then
            ladder = downLadder
            down = true
        end
    end
    local targets = { { x = sq:getX(), y = sq:getY(), z = sq:getZ(),
        ladder = ladder or upLadder or downLadder, down = down } }
    local opt = sub:addOption(tr("ClimbLadder"), targets, BridgeMenu.onClimbLadder)
    local owner = BridgeData.owner()
    local playerClimbing = owner ~= nil and Bridge.climbSignal(owner) ~= nil
    if BridgeTask.active or not Bridge.drivable() or route == nil or playerClimbing then
        opt.notAvailable = true
    end
end

function BridgeMenu.onLayThis(targets)
    if BridgeTask == nil or targets == nil or #targets == 0 then return end
    local res = BridgeTask.start("lay", targets)
    log("lay from menu: " .. tostring(res))
end

function BridgeMenu.onLayGetUp()
    if BridgeTask ~= nil and BridgeTask.layStandUp ~= nil then
        log("lay get up requested from menu")
        BridgeTask.layStandUp()
    end
end

function BridgeMenu.onLaySleep()
    if BridgeTask ~= nil and BridgeTask.layToggleSleep ~= nil then BridgeTask.layToggleSleep() end
end

local function bedDesignation(context, bed)
    if BridgeTask == nil or BridgeTask.sitIsRealBed == nil then return end
    if BridgeTask.sitIsRealBed(bed) ~= true then return end
    local bs = nil
    pcall(function() bs = bed:getSquare() end)
    if bs == nil then return end
    local herBed = nil
    pcall(function() herBed = Bridge.bedObject() end)
    local isHerBed = false
    if herBed ~= nil then
        local hs = nil
        pcall(function() hs = herBed:getSquare() end)
        if hs ~= nil then
            isHerBed = hs:getX() == bs:getX() and hs:getY() == bs:getY() and hs:getZ() == bs:getZ()
        end
    end
    if not isHerBed then
        addCompanion(context, bed, tr("SetBed", name()), nil, function()
            if Bridge.setBed(bed) == true then
                Bridge.noteEvent("order", "bed set")
                Bridge.speakAck("BedSet")
            end
        end)
    else
        local her = addCompanion(context, bed, tr("HerBed", name()), nil, function() end)
        if her ~= nil then
            her.notAvailable = true
            tip(her, tr("HerBedTip"))
        end
        addCompanion(context, bed, tr("ClearBed", name()), nil, function()
            Bridge.clearBed()
            Bridge.noteEvent("order", "bed clear")
            Bridge.speakAck("BedCleared")
        end)
    end
end

function BridgeMenu.onLayMenu(playerNum, context, worldobjects, test)
    if test or Bridge == nil or Bridge.store == nil then return end
    if playerNum ~= nil and playerNum ~= 0 then return end
    if BridgeTask == nil or BridgeTask.ENABLED ~= 1 or BridgeTask.LAY_ENABLED ~= 1 then return end
    if not present() then return end
    local bed = bedUnder(worldobjects)
    if bed == nil then return end

    if BridgeTask.isLying ~= nil and BridgeTask.isLying() then
        addCompanion(context, bed, tr("GetUp"), nil, BridgeMenu.onLayGetUp, true)
        local asleep = false
        pcall(function() asleep = BridgeTask.laySleep == true end)
        addCompanion(context, bed, tr(asleep and "Wake" or "Sleep"), nil, BridgeMenu.onLaySleep, true)
        bedDesignation(context, bed)
        return
    end

    if BridgeTask.active and BridgeTask.kind == "lay" then
        addCompanion(context, bed, tr("CancelTask"), nil, BridgeMenu.onCancelTask, true)
        bedDesignation(context, bed)
        return
    end

    local ok = false
    pcall(function() ok = BridgeTask.kinds.lay.available(Bridge.body) end)
    local targets = { { obj = bed, x = 0, y = 0, z = 0 } }
    pcall(function()
        local sq = bed:getSquare()
        if sq ~= nil then targets[1].x, targets[1].y, targets[1].z = sq:getX(), sq:getY(), sq:getZ() end
    end)
    local layKey = "Lay"
    pcall(function()
        if BridgeTask.layTarget ~= nil and BridgeTask.layTarget(bed) == true
                and BridgeTask.sitIsRealBed ~= nil and BridgeTask.sitIsRealBed(bed) ~= true then
            layKey = "LayCouch"
        end
    end)
    local opt = addCompanion(context, bed, tr(layKey), targets, BridgeMenu.onLayThis)
    if opt == nil then return end
    if not ok or BridgeTask.active then opt.notAvailable = true end
    local occupied = false
    pcall(function()
        if BridgeTask.seatTaken({ obj = bed }, Bridge.body) then occupied = true end
    end)
    local playerOn = false
    pcall(function() playerOn = BridgeTask.layPlayerOnBed({ obj = bed }) == true end)
    if occupied then
        opt.notAvailable = true
        tip(opt, tr("LayOccupied"))
    elseif playerOn then
        opt.notAvailable = true
        tip(opt, tr("LayPlayerOn"))
    end
    local together = nil
    pcall(function() together = BridgeTask.bedTogetherInfo(Bridge.body, bed) end)
    if together ~= nil and BridgeTask.sitIsRealBed ~= nil and BridgeTask.sitIsRealBed(bed) then
        local red = BridgeData.owner()
        local onBed = false
        if red ~= nil then pcall(function() onBed = red:isOnBed() == true end) end
        local need = onBed and 1 or 2
        if together.count >= need then
            local tTarget = { obj = bed, x = targets[1].x, y = targets[1].y, z = targets[1].z }
            local tOpt = addCompanion(context, bed, tr("LayTogether"), tTarget, BridgeMenu.onLayTogether)
            if tOpt ~= nil then
                local why = nil
                if red == nil then
                    why = "TogetherElsewhere"
                else
                    local alive, inVeh, asleep = true, false, false
                    pcall(function() alive = red:isDead() ~= true end)
                    pcall(function() inVeh = red:getVehicle() ~= nil end)
                    pcall(function() asleep = red:isAsleep() == true end)
                    if not alive or inVeh or asleep then
                        why = "TogetherElsewhere"
                    elseif math.abs(red:getZ() - targets[1].z) > 0.5 then
                        why = "TogetherFar"
                    elseif onBed and not BridgeTask.playerOnBedPart(red, bed) then
                        why = "TogetherElsewhere"
                    elseif red:isSittingOnFurniture() then
                        why = "TogetherElsewhere"
                    end
                end
                if why ~= nil then
                    tOpt.notAvailable = true
                    tip(tOpt, tr(why))
                end
                if not ok or BridgeTask.active then tOpt.notAvailable = true end
            end
        end
    end
    bedDesignation(context, bed)
end

local function waterUnder(worldobjects, playerNum)
    for _, o in ipairs(worldobjects or {}) do
        if o ~= nil and BridgeWash ~= nil and BridgeWash.isWaterObject ~= nil and BridgeWash.isWaterObject(o) then
            if BridgeWash.objInfo ~= nil then pcall(function() log("waterUnder " .. BridgeWash.objInfo(o)) end) end
            return o
        end
    end
    for _, o in ipairs(worldobjects or {}) do
        if o ~= nil then
            local sq = nil
            pcall(function() sq = o:getSquare() end)
            if sq ~= nil then
                local found = nil
                pcall(function()
                    if BridgeWash ~= nil and BridgeWash.waterOn ~= nil then found = BridgeWash.waterOn(sq) end
                end)
                if found ~= nil then
                    if BridgeWash ~= nil and BridgeWash.objInfo ~= nil then
                        pcall(function() log("waterUnder (tile) " .. BridgeWash.objInfo(found)) end)
                    end
                    return found
                end
            end
        end
    end
    local found = nil
    pcall(function()
        if BridgeWash ~= nil and BridgeWash.waterOn ~= nil then
            local sq = cursorSquare(playerNum)
            if sq ~= nil then found = BridgeWash.waterOn(sq) end
        end
    end)
    if found ~= nil then
        log("waterUnder (clicked tile)")
        return found
    end
    return nil
end

function BridgeMenu.onWashSinkThis(sink, scope)
    if BridgeTask == nil or sink == nil then return end
    local sq = nil
    pcall(function() sq = sink:getSquare() end)
    if sq == nil then return end
    local res = BridgeTask.start("washSink",
        { { x = sq:getX(), y = sq:getY(), z = sq:getZ() } }, nil,
        { sink = sink, scope = scope })
    log("wash sink from menu: " .. tostring(res) .. " scope=" .. tostring(scope))
end

function BridgeMenu.onBrushTeethThis(sink)
    if BridgeTask == nil or sink == nil then return end
    local sq = nil
    pcall(function() sq = sink:getSquare() end)
    if sq == nil then return end
    local res = BridgeTask.start("brushTeeth",
        { { x = sq:getX(), y = sq:getY(), z = sq:getZ() } }, nil,
        { sink = sink })
    log("brush teeth from menu: " .. tostring(res))
end

local function washObjectName(sink)
    local nm = nil
    local isItem = false
    if instanceof ~= nil then pcall(function() isItem = instanceof(sink, "IsoWorldInventoryObject") end) end
    if isItem then
        pcall(function()
            local item = sink:getItem()
            if item ~= nil then nm = item:getName() end
        end)
    elseif type(sink) ~= "table" and ISWorldObjectContextMenu ~= nil and ISWorldObjectContextMenu.getMoveableDisplayName ~= nil then
        local shown = nil
        pcall(function() shown = ISWorldObjectContextMenu.getMoveableDisplayName(sink) end)
        if shown ~= nil and tostring(shown) ~= "nil" and tostring(shown) ~= "" then nm = tostring(shown) end
    end
    if nm == nil or nm == "" then
        if isItem then
            pcall(function() nm = sink:getName() end)
        else
            local fluidName = nil
            local fluidContainer = nil
            if type(sink) ~= "table" then
                pcall(function() fluidContainer = sink:getFluidContainer() end)
            end
            if fluidContainer ~= nil then
                pcall(function() fluidName = sink:getFluidUiName() end)
            end
            if fluidName ~= nil and tostring(fluidName) ~= "" and tostring(fluidName) ~= "nil" then
                nm = tostring(fluidName)
            else
                nm = getText("ContextMenu_NaturalWaterSource")
            end
        end
    end
    return nm
end

local function washScopeReady(scope)
    local ok = false
    pcall(function()
        ok = BridgeTask ~= nil and BridgeTask.kinds ~= nil and BridgeTask.kinds.washSink ~= nil
            and BridgeTask.kinds.washSink.available ~= nil
            and BridgeTask.kinds.washSink.available(Bridge.body, scope)
    end)
    return ok
end

function BridgeMenu.onFillThis(sink, list, item)
    if BridgeTask == nil or sink == nil then return end
    local sq = nil
    pcall(function() sq = sink:getSquare() end)
    if sq == nil then return end
    local targets = { { x = sq:getX(), y = sq:getY(), z = sq:getZ() } }
    local opts = { sink = sink }
    if list ~= nil then opts.items = list
    elseif item ~= nil then opts.item = item end
    local res = BridgeTask.start("fillWater", targets, nil, opts)
    log("fill from menu: " .. tostring(res))
end

local function fillNum(v)
    if type(v) ~= "number" then return "0" end
    if math.floor(v) == v then return string.format("%d", v) end
    return string.format("%.2f", v)
end

local function addFillActions(menu, sink)
    local busy = BridgeTask ~= nil and BridgeTask.active
    local list = {}
    local candidates = 0
    pcall(function()
        if BridgeWash ~= nil and BridgeWash.fillables ~= nil then list, candidates = BridgeWash.fillables(Bridge.body) end
    end)
    local water = 0
    pcall(function() water = BridgeWash ~= nil and BridgeWash.waterUnits ~= nil and BridgeWash.waterUnits(sink) or 0 end)
    local room = false
    for _, it in ipairs(list) do
        local dest = nil
        local left = math.huge
        pcall(function() dest = it:getContainer() end)
        if dest ~= nil and type(BridgeTask.remainingCapacity) == "function" then
            pcall(function() left = BridgeTask.remainingCapacity(dest, Bridge.body) end)
        end
        if type(left) ~= "number" or left > 0 then room = true break end
    end
    local fillOpt = menu:addOption(tr("FillHer"), nil, nil)
    log("fill menu containers=" .. tostring(#list) .. (busy and " (busy)" or ""))
    if busy or #list == 0 or water <= 0 or not room then
        fillOpt.notAvailable = true
        if not busy then
            if water <= 0 then tip(fillOpt, tr("Say_JobFillDry"))
            elseif #list == 0 then
                tip(fillOpt, tr((candidates or 0) > 0 and "Say_JobLootFull" or "Say_JobFillNothing"))
            elseif not room then tip(fillOpt, tr("Say_JobLootFull")) end
        end
        return
    end
    local containerMenu = BridgeMenu.submenu(menu)
    menu:addSubMenu(fillOpt, containerMenu)
    if #list >= 1 then
        containerMenu:addOption(getText("ContextMenu_FillAll"), sink, BridgeMenu.onFillThis, list, nil)
    end
    local groups = {}
    pcall(function()
        if BridgeWash ~= nil and BridgeWash.groupByName ~= nil then groups = BridgeWash.groupByName(list) end
    end)
    for _, g in ipairs(groups) do
        local first = g[1]
        local nm = ""
        pcall(function() nm = tostring(first:getName() or "") end)
        if #g > 1 then
            local typeOpt = containerMenu:addOption(nm .. " (" .. #g .. ")", nil, nil)
            pcall(function() typeOpt.itemForTexture = first end)
            local typeMenu = BridgeMenu.submenu(containerMenu)
            containerMenu:addSubMenu(typeOpt, typeMenu)
            typeMenu:addOption(getText("ContextMenu_FillOne"), sink, BridgeMenu.onFillThis, nil, first)
            typeMenu:addOption(getText("ContextMenu_FillAll"), sink, BridgeMenu.onFillThis, g, nil)
        else
            local oneOpt = containerMenu:addOption(nm, sink, BridgeMenu.onFillThis, nil, first)
            pcall(function() oneOpt.itemForTexture = first end)
            pcall(function()
                local fc = first:getFluidContainer()
                if fc == nil then return end
                local t = ISWorldObjectContextMenu.addToolTip()
                t.maxLineWidth = 512
                t.description = getText("ContextMenu_ItemWaterCapacity") .. " "
                    .. fillNum(fc:getFreeCapacity()) .. " / " .. fillNum(fc:getCapacity())
                oneOpt.toolTip = t
            end)
        end
    end
end

local function showerLabel()
    local text = getText("IGUI_NotAlone_ShowerTake")
    if text == nil or text == "" or text == "IGUI_NotAlone_ShowerTake" then text = "Take a shower" end
    return text
end


function BridgeMenu.onShowerThis(showerObj)
    if BridgeTask == nil or BridgeShower == nil then return end
    local res = nil
    pcall(function() res = BridgeShower.start(showerObj) end)
    log("shower from menu: " .. tostring(res))
end


function BridgeMenu.addShowerAction(menu, showerObj)
    if menu == nil or showerObj == nil then return end
    local opt = menu:addOption(showerLabel(), showerObj, BridgeMenu.onShowerThis)
    if BridgeTask ~= nil and BridgeTask.active then
        opt.notAvailable = true
    else
        local cd = 0
        pcall(function() cd = BridgeShower.cooldownLeft(nil) end)
        if cd ~= nil and cd > 0 then
            opt.notAvailable = true
            tip(opt, string.format("She only showers once a day (%.0fh left).", cd))
        elseif BridgeShower ~= nil and BridgeShower.occupied ~= nil and BridgeShower.occupied(showerObj) then
            opt.notAvailable = true
            tip(opt, "The shower is already in use.")
        elseif BridgeShower ~= nil and BridgeShower.waterSink ~= nil then
            local sink = nil
            pcall(function() sink = BridgeShower.waterSink(showerObj) end)
            if sink ~= nil and BridgeShower.waterAvailable(sink) < 1 then
                opt.notAvailable = true
                tip(opt, "The shower has no water.")
            end
        end
    end
end


local function bathLabel()
    local text = getText("IGUI_NotAlone_BathTake")
    if text == nil or text == "" or text == "IGUI_NotAlone_BathTake" then text = "Take a bath" end
    return text
end


function BridgeMenu.onBathThis(faucetObj, tubObj, sink)
    if BridgeTask == nil or BridgeBath == nil then return end
    local res = nil
    pcall(function() res = BridgeBath.startBath(faucetObj, tubObj, sink) end)
    log("bath from menu: " .. tostring(res))
end


function BridgeMenu.addBathAction(menu, faucetObj, sink)
    if menu == nil or faucetObj == nil then return end
    local tub = nil
    pcall(function() tub = BridgeBath.tubOf(faucetObj) end)
    local opt = menu:addOption(bathLabel(), faucetObj, function(obj) BridgeMenu.onBathThis(obj, tub, sink) end)
    if BridgeTask ~= nil and BridgeTask.active then
        opt.notAvailable = true
    else
        local cd = 0
        pcall(function() cd = BridgeShower.bathCooldownLeft(nil) end)
        if cd ~= nil and cd > 0 then
            opt.notAvailable = true
            tip(opt, string.format("She only bathes once a day (%.0fh left).", cd))
        elseif BridgeShower ~= nil and BridgeShower.occupied ~= nil and BridgeShower.occupied(tub or faucetObj) then
            opt.notAvailable = true
            tip(opt, "The bath is already in use.")
        elseif not BridgeBath.bathUsable(faucetObj) then
            opt.notAvailable = true
            tip(opt, "The bath has no water.")
        end
    end
end


function BridgeMenu.onGetDressed()
    if BridgeShower == nil then return end
    local res = nil
    pcall(function() res = BridgeShower.redressNow() end)
    log("get dressed from menu: " .. tostring(res))
end


function BridgeMenu.addRinActions(menu, sink)
    local busy = BridgeTask ~= nil and BridgeTask.active
    local brushOk = false
    pcall(function() brushOk = BridgeTask ~= nil and BridgeTask.brushSinkOk ~= nil and BridgeTask.brushSinkOk(sink) == true end)
    local brushOpt = menu:addOption("Brush teeth", sink, BridgeMenu.onBrushTeethThis)
    if brushOpt ~= nil then
        local hasBrush = false
        pcall(function() hasBrush = BridgeTask.brushItem ~= nil and BridgeTask.brushItem(Bridge.body) ~= nil end)
        local water = 0
        pcall(function() water = BridgeWash ~= nil and BridgeWash.waterUnits ~= nil and BridgeWash.waterUnits(sink) or 0 end)
        local ready = true
        pcall(function() ready = BridgeTask.brushReady == nil or BridgeTask.brushReady() end)
        if busy then
            brushOpt.notAvailable = true
        elseif not ready then
            brushOpt.notAvailable = true
            tip(brushOpt, tr("Say_BrushedRecently"))
        elseif not brushOk then
            brushOpt.notAvailable = true
            tip(brushOpt, tr("Say_SinkCantUse"))
        elseif not hasBrush then
            brushOpt.notAvailable = true
            tip(brushOpt, tr("Say_NoToothbrush"))
        elseif water < 1 then
            brushOpt.notAvailable = true
            tip(brushOpt, tr("Say_NoWater"))
        end
    end
    local selfOpt = menu:addOption(tr("WashSelf"), sink, BridgeMenu.onWashSinkThis, "self")
    local invOpt = menu:addOption(tr("WashInventory"), sink, BridgeMenu.onWashSinkThis, "inventory")
    if busy or not washScopeReady("self") then
        selfOpt.notAvailable = true
        local clean = false
        pcall(function()
            clean = BridgeWash ~= nil and BridgeWash.dirtyParts ~= nil
                and BridgeWash.dirtyParts(Bridge.body, "self") == 0
        end)
        if clean and not busy then tip(selfOpt, tr("Say_AlreadyClean")) end
    end
    if busy or not washScopeReady("inventory") then
        invOpt.notAvailable = true
        local clean = false
        pcall(function()
            clean = BridgeWash ~= nil and BridgeWash.dirtyParts ~= nil
                and BridgeWash.dirtyParts(Bridge.body, "inventory") == 0
        end)
        if clean and not busy then tip(invOpt, tr("Say_AlreadyClean")) end
    end
    addFillActions(menu, sink)
end

function BridgeMenu.onWashSinkMenu(playerNum, context, worldobjects, test)
    if test or Bridge == nil or Bridge.store == nil then return end
    if playerNum ~= nil and playerNum ~= 0 then return end
    if BridgeTask == nil or BridgeTask.ENABLED ~= 1 then return end
    if not present() then return end
    if not BridgeMenu.inTalkRange() then return end
    local sink = waterUnder(worldobjects, playerNum)
    if sink == nil then return end

    local rinMenu = nil
    local objName = washObjectName(sink)
    local parentOpt = nil
    if objName ~= nil then
        pcall(function() parentOpt = context:getOptionFromName(objName) end)
    end
    if parentOpt ~= nil and parentOpt.subOption ~= nil then
        local sub = nil
        pcall(function() sub = context:getSubMenu(parentOpt.subOption) end)
        if sub ~= nil then
            local exists = nil
            pcall(function() exists = sub:getOptionFromName(name()) end)
            if exists == nil then
                local rinOpt = sub:addOption(name())
                rinMenu = BridgeMenu.submenu(sub)
                sub:addSubMenu(rinOpt, rinMenu)
            end
        end
    end
    if rinMenu == nil then return end

    local dupe = nil
    pcall(function() dupe = rinMenu:getOptionFromName(tr("WashSelf")) end)
    if dupe ~= nil then return end

    BridgeMenu.addRinActions(rinMenu, sink)
    log("wash sink menu obj=" .. tostring(objName))
end

function BridgeMenu.addWashTo(menu, worldobjects, playerNum)
    if menu == nil then return end
    local sink = waterUnder(worldobjects, playerNum)
    if sink == nil then return end
    local dupe = nil
    pcall(function() dupe = menu:getOptionFromName(tr("WashSelf")) end)
    if dupe ~= nil then return end
    BridgeMenu.addRinActions(menu, sink)
end

function BridgeMenu.onFillTrough(lua, iso)
    if BridgeTask == nil or BridgeTask.kinds.fillTroughs == nil then return end
    if lua == nil or iso == nil then return end
    local x, y, z = tonumber(lua.x), tonumber(lua.y), tonumber(lua.z)
    if x == nil or y == nil or z == nil then
        pcall(function()
            local sq = iso:getSquare()
            if sq ~= nil then x, y, z = sq:getX(), sq:getY(), sq:getZ() end
        end)
    end
    if x == nil or y == nil or z == nil then return end
    BridgeTask.start("fillTroughs", { { x = x, y = y, z = z, trough = iso, lua = lua } })
end

function BridgeMenu.onTroughMenu(playerNum, context, worldobjects, test)
    if test or Bridge == nil or Bridge.store == nil then return end
    if playerNum ~= nil and playerNum ~= 0 then return end
    if BridgeTask == nil or BridgeTask.ENABLED ~= 1 then return end
    if BridgeTask.TROUGHS_ENABLED ~= 1 or BridgeTask.kinds.fillTroughs == nil then return end
    if CFeedingTroughSystem == nil or CFeedingTroughSystem.instance == nil then return end
    if not present() then return end
    if not BridgeMenu.inTalkRange() then return end
    local lua, iso = nil, nil
    for _, o in ipairs(worldobjects or {}) do
        local sq = nil
        pcall(function() sq = o:getSquare() end)
        if sq ~= nil then
            pcall(function() lua = CFeedingTroughSystem.instance:getLuaObjectOnSquare(sq) end)
            if lua ~= nil then
                pcall(function() iso = lua:getIsoObject() end)
                break
            end
        end
    end
    if lua == nil or iso == nil then return end
    local water, maxWater = nil, nil
    pcall(function() water = tonumber(iso:getWater()) end)
    pcall(function() maxWater = tonumber(iso:getMaxWater()) end)
    if water == nil and lua.water ~= nil then water = tonumber(lua.water) end
    if maxWater == nil and lua.maxWater ~= nil then maxWater = tonumber(lua.maxWater) end
    local feed, maxFeed = 0, 0
    pcall(function() feed = iso:getCurrentFeedAmount() or 0 end)
    pcall(function() maxFeed = iso:getMaxFeed() or 0 end)
    local lowWater = maxWater ~= nil and maxWater > 0 and water ~= nil and water < maxWater * 0.5
    local lowFeed = maxFeed ~= nil and maxFeed > 0 and feed < maxFeed * 0.5
    if not lowWater and not lowFeed then return end
    local sub = context.troughSubmenu
    if sub == nil then
        local names = {}
        pcall(function()
            local n = ISWorldObjectContextMenu.getMoveableDisplayName(iso)
            if n ~= nil then names[#names + 1] = n end
        end)
        pcall(function()
            local n = iso:getFluidUiName()
            if n ~= nil then names[#names + 1] = n end
        end)
        names[#names + 1] = getText("ContextMenu_FeedingTrough")
        for i = 1, #names do
            local nm = names[i]
            if type(nm) == "string" and nm ~= "" then
                local parent = nil
                pcall(function() parent = context:getOptionFromName(nm) end)
                if parent ~= nil and parent.subOption ~= nil then
                    pcall(function() sub = context:getSubMenu(parent.subOption) end)
                    if sub ~= nil then break end
                end
            end
        end
    end
    local rin = nil
    if sub ~= nil then
        local rinOpt = nil
        pcall(function() rinOpt = sub:getOptionFromName(name()) end)
        if rinOpt == nil then
            pcall(function()
                rinOpt = sub:addOption(name())
                local rinSub = BridgeMenu.submenu(sub)
                sub:addSubMenu(rinOpt, rinSub)
                rin = rinSub
            end)
        else
            pcall(function() rin = sub:getSubMenu(rinOpt.subOption) end)
        end
    end
    if rin == nil then rin = BridgeMenu.rinTopMenu(context) end
    if rin == nil then return end
    local dupe = nil
    pcall(function()
        dupe = rin:getOptionFromName(tr("JobFillTrough"))
            or rin:getOptionFromName(tr("JobFillTroughs"))
    end)
    if dupe ~= nil then return end
    local opt = rin:addOption(tr("JobFillTrough"), lua, BridgeMenu.onFillTrough, iso)
    if BridgeTask.active then opt.notAvailable = true end
end

local function fuelSubmenu(context, obj)
    local sub = nil
    local names = {}
    pcall(function()
        local n = ISWorldObjectContextMenu.getMoveableDisplayName(obj)
        if n ~= nil then names[#names + 1] = n end
    end)
    pcall(function()
        local n = obj:getFluidUiName()
        if n ~= nil then names[#names + 1] = n end
    end)
    for i = 1, #names do
        local nm = names[i]
        if type(nm) == "string" and nm ~= "" then
            local parent = nil
            pcall(function() parent = context:getOptionFromName(nm) end)
            if parent ~= nil and parent.subOption ~= nil then
                pcall(function() sub = context:getSubMenu(parent.subOption) end)
                if sub ~= nil then break end
            end
        end
    end
    local rin = nil
    if sub ~= nil then
        local rinOpt = nil
        pcall(function() rinOpt = sub:getOptionFromName(name()) end)
        if rinOpt == nil then
            pcall(function()
                rinOpt = sub:addOption(name())
                local rinSub = BridgeMenu.submenu(sub)
                sub:addSubMenu(rinOpt, rinSub)
                rin = rinSub
            end)
        else
            pcall(function() rin = sub:getSubMenu(rinOpt.subOption) end)
        end
    end
    if rin == nil then rin = BridgeMenu.rinTopMenu(context) end
    return rin
end

local function fuelReachable(sq)
    local ok = false
    pcall(function() ok = sq ~= nil and AdjacentFreeTileFinder.Find(sq, Bridge.body) ~= nil end)
    return ok
end

function BridgeMenu.onFillFuelPump(pump, list, item)
    if BridgeTask == nil or pump == nil then return end
    local sq = nil
    pcall(function() sq = pump:getSquare() end)
    if sq == nil then return end
    if not BridgeWash.fuelPower(sq) then
        Bridge.speak("JobFillNothing")
        return
    end
    if BridgeWash.fuelUnits(pump) <= 0 then
        Bridge.speak("JobFillDry")
        return
    end
    local source = nil
    pcall(function() source = BridgeWash.fuelSource(pump) end)
    if source == nil then return end
    local targets = { { x = sq:getX(), y = sq:getY(), z = sq:getZ() } }
    local opts = { sink = pump, source = source }
    if list ~= nil then opts.items = list elseif item ~= nil then opts.item = item end
    local res = BridgeTask.start("fillWater", targets, nil, opts)
    log("fuel pump fill: " .. tostring(res))
end

function BridgeMenu.onFuelPumpMenu(playerNum, context, worldobjects, test)
    if test or Bridge == nil or Bridge.store == nil then return end
    if playerNum ~= nil and playerNum ~= 0 then return end
    if BridgeTask == nil or BridgeTask.ENABLED ~= 1 then return end
    if BridgeTask.kinds == nil or BridgeTask.kinds.fillWater == nil then return end
    if BridgeWash == nil or type(BridgeWash.isFuelSource) ~= "function" then return end
    if not present() then return end
    if not BridgeMenu.inTalkRange() then return end
    local pump = nil
    local sq = nil
    for _, o in ipairs(worldobjects or {}) do
        if o ~= nil and BridgeWash.isFuelSource(o) then
            pump = o
            pcall(function() sq = o:getSquare() end)
            break
        end
    end
    if pump == nil or sq == nil then return end
    if not fuelReachable(sq) then return end
    local units = BridgeWash.fuelUnits(pump)
    local powered = BridgeWash.fuelPower(sq)
    local list = {}
    pcall(function() list = BridgeWash.fillables(Bridge.body, Fluid.Petrol) end)
    local rin = fuelSubmenu(context, pump)
    if rin == nil then return end
    local label = getText("ContextMenu_TakeGasFromPump")
    local dupe = nil
    pcall(function() dupe = rin:getOptionFromName(label) end)
    if dupe ~= nil then return end
    local opt = rin:addOption(label, pump, nil)
    if not powered then
        opt.notAvailable = true
        tip(opt, getText("ContextMenu_FuelPumpNoPower"))
        return
    elseif units <= 0 then
        opt.notAvailable = true
        tip(opt, getText("ContextMenu_FuelPumpEmpty"))
        return
    elseif #list == 0 then
        opt.notAvailable = true
        tip(opt, getText("ContextMenu_FuelPumpNoContainer"))
        return
    elseif BridgeTask.active then
        opt.notAvailable = true
        return
    end
    local containerMenu = BridgeMenu.submenu(rin)
    rin:addSubMenu(opt, containerMenu)
    containerMenu:addOption(getText("ContextMenu_FillAll"), pump, BridgeMenu.onFillFuelPump, list, nil)
    local groups = {}
    pcall(function() groups = BridgeWash.groupByName(list) end)
    for _, g in ipairs(groups) do
        local first = g[1]
        local nm = ""
        pcall(function() nm = tostring(first:getName() or "") end)
        if #g > 1 then
            local typeOpt = containerMenu:addOption(nm .. " (" .. #g .. ")", nil, nil)
            pcall(function() typeOpt.itemForTexture = first end)
            local typeMenu = BridgeMenu.submenu(containerMenu)
            containerMenu:addSubMenu(typeOpt, typeMenu)
            typeMenu:addOption(getText("ContextMenu_FillOne"), pump, BridgeMenu.onFillFuelPump, nil, first)
            typeMenu:addOption(getText("ContextMenu_FillAll"), pump, BridgeMenu.onFillFuelPump, g, nil)
        else
            local oneOpt = containerMenu:addOption(nm, pump, BridgeMenu.onFillFuelPump, nil, first)
            pcall(function() oneOpt.itemForTexture = first end)
            pcall(function()
                local fc = first:getFluidContainer()
                if fc == nil then return end
                local t = ISWorldObjectContextMenu.addToolTip()
                t.maxLineWidth = 512
                t.description = getText("ContextMenu_FuelCapacity") .. " "
                    .. fillNum(fc:getFreeCapacity()) .. " / " .. fillNum(fc:getCapacity())
                oneOpt.toolTip = t
            end)
        end
    end
end

function BridgeMenu.onRefuelGenerator(gen, can)
    if BridgeTask == nil or gen == nil or can == nil then return end
    local sq = nil
    pcall(function() sq = gen:getSquare() end)
    if sq == nil then return end
    local targets = { { x = sq:getX(), y = sq:getY(), z = sq:getZ() } }
    local res = BridgeTask.start("refuelGenerator", targets, nil, { generator = gen, item = can })
    log("generator refuel: " .. tostring(res))
end

function BridgeMenu.onGeneratorMenu(playerNum, context, worldobjects, test)
    if test or Bridge == nil or Bridge.store == nil then return end
    if playerNum ~= nil and playerNum ~= 0 then return end
    if BridgeTask == nil or BridgeTask.ENABLED ~= 1 then return end
    if BridgeTask.kinds == nil or BridgeTask.kinds.refuelGenerator == nil then return end
    if not present() then return end
    if not BridgeMenu.inTalkRange() then return end
    local gen = nil
    local sq = nil
    for _, o in ipairs(worldobjects or {}) do
        if o ~= nil and instanceof(o, "IsoGenerator") then
            gen = o
            pcall(function() sq = o:getSquare() end)
            break
        end
    end
    if gen == nil or sq == nil then return end
    if not fuelReachable(sq) then return end
    local pct = 100
    pcall(function() pct = tonumber(gen:getFuelPercentage()) or 100 end)
    if pct >= 100 then return end
    local can = nil
    pcall(function()
        for _, it in ipairs(BridgeInventoryScan.items(Bridge.body, { excludeWorn = true })) do
            local fc = nil
            pcall(function() fc = it:getFluidContainer() end)
            if fc ~= nil and fc:contains(Fluid.Petrol) == true and fc:getAmount() > 0 then can = it break end
        end
    end)
    if can == nil then return end
    local rin = fuelSubmenu(context, gen)
    if rin == nil then return end
    local label = getText("ContextMenu_GeneratorAddFuel")
    local dupe = nil
    pcall(function() dupe = rin:getOptionFromName(label) end)
    if dupe ~= nil then return end
    local opt = rin:addOption(label, gen, BridgeMenu.onRefuelGenerator, can)
    if BridgeTask.active then opt.notAvailable = true end
end

function BridgeMenu.onSiphonVehicle(vehicle, list)
    if BridgeTask == nil or vehicle == nil then return end
    local sq = nil
    pcall(function() sq = vehicle:getSquare() end)
    if sq == nil then return end
    local source = nil
    pcall(function() source = BridgeWash.vehicleFuelSource(vehicle) end)
    if source == nil then return end
    local targets = { { x = sq:getX(), y = sq:getY(), z = sq:getZ() } }
    local res = BridgeTask.start("fillWater", targets, nil, { sink = vehicle, source = source, items = list })
    log("vehicle siphon: " .. tostring(res))
end

function BridgeMenu.siphonVehicleSlice(playerObj)
    if BridgeMenu.pryWheelOff == true then return end
    if playerObj == nil or playerObj:getVehicle() ~= nil then return end
    if Bridge == nil or Bridge.store == nil or not present() then return end
    if BridgeTask == nil or BridgeTask.ENABLED ~= 1 then return end
    if BridgeWash == nil or type(BridgeWash.vehicleFuelSource) ~= "function" then return end
    local vehicle = nil
    pcall(function()
        if ISVehicleMenu ~= nil and type(ISVehicleMenu.getVehicleToInteractWith) == "function" then
            vehicle = ISVehicleMenu.getVehicleToInteractWith(playerObj)
        end
    end)
    if vehicle == nil then
        pcall(function() vehicle = IsoObjectPicker.Instance:PickVehicle(getMouseXScaled(), getMouseYScaled()) end)
    end
    if vehicle == nil then return end
    local part = nil
    pcall(function() part = vehicle:getPartById("GasTank") end)
    if part == nil then return end
    local fuel = 0
    pcall(function() fuel = tonumber(part:getContainerContentAmount()) or 0 end)
    if fuel <= 0 then return end
    if BridgeCar ~= nil and type(BridgeCar.moving) == "function" and BridgeCar.moving(vehicle) then return end
    local hose = nil
    pcall(function() hose = Bridge.body:getInventory():getFirstTagRecurse(ItemTag.SIPHON_GAS) end)
    if hose == nil then return end
    local list = {}
    pcall(function() list = BridgeWash.fillables(Bridge.body, Fluid.Petrol) end)
    if #list == 0 then return end
    local menu = getPlayerRadialMenu(playerObj:getPlayerNum())
    if menu == nil or menu:isEmpty() == true then return end
    local icon = nil
    pcall(function() icon = list[1]:getTex() end)
    if icon == nil then
        pcall(function() icon = getTexture("media/textures/RadialMenu/WorkDoorSubmenu.png") end)
    end
    if icon == nil then return end
    local label = getText("ContextMenu_VehicleSiphonGas")
    if BridgeTask.active then
        menu:addSlice(label, icon, nil)
        return
    end
    menu:addSlice(label, icon, BridgeMenu.onSiphonVehicle, vehicle, list)
end

function BridgeMenu.onHutchMenu(playerNum, context, worldobjects, test)
    if test or Bridge == nil or Bridge.store == nil then return end
    if playerNum ~= nil and playerNum ~= 0 then return end
    if BridgeTask == nil or BridgeTask.ENABLED ~= 1 then return end
    if BridgeTask.HUTCHCARE_ENABLED ~= 1 or BridgeTask.kinds == nil or BridgeTask.kinds.animalCare == nil then return end
    if BridgeWorkSelect == nil or type(BridgeWorkSelect.hutchNeedsWork) ~= "function" then return end
    if not present() then return end
    local hutch = nil
    for _, o in ipairs(worldobjects or {}) do
        if o ~= nil and instanceof(o, "IsoHutch") then
            pcall(function() hutch = o:getHutch() end)
            if hutch ~= nil then break end
        end
    end
    if hutch == nil then return end
    local info = nil
    pcall(function() info = BridgeWorkSelect.hutchInfo(hutch) end)
    local need = info ~= nil and info.needsWork == true
    local noRoom = false
    if need and info.needsEggs == true then
        local room = 0
        pcall(function() room = BridgeTask.hutchEggCapacity(Bridge.body) end)
        if room == nil or room <= 0 then noRoom = true end
    end
    local target = BridgeWorkSelect.hutchTarget(hutch)
    if target == nil then return end
    local sub = nil
    pcall(function()
        local parent = context:getOptionFromName(getText("ContextMenu_Hutch"))
        if parent ~= nil and parent.subOption ~= nil then sub = context:getSubMenu(parent.subOption) end
    end)
    local rin = nil
    if sub ~= nil then
        local rinOpt = nil
        pcall(function() rinOpt = sub:getOptionFromName(name()) end)
        if rinOpt == nil then
            pcall(function()
                rinOpt = sub:addOption(name())
                local rinSub = BridgeMenu.submenu(sub)
                sub:addSubMenu(rinOpt, rinSub)
                rin = rinSub
            end)
        else
            pcall(function() rin = sub:getSubMenu(rinOpt.subOption) end)
        end
    end
    if rin == nil then rin = BridgeMenu.rinTopMenu(context) end
    if rin == nil then return end
    local tend = nil
    pcall(function() tend = rin:getOptionFromName(tr("JobTendHutch")) end)
    if tend == nil then
        tend = rin:addOption(tr("JobTendHutch"), target, BridgeMenu.onTendHutch)
        if BridgeTask.active or not need or noRoom then tend.notAvailable = true end
        local tipKey = "JobTendHutchTip"
        if not need then
            tipKey = "JobTendHutchNone"
        elseif noRoom then
            tipKey = "JobHutchNoRoomTip"
        end
        tip(tend, tr(tipKey))
    end
    if BridgeTask.FARM_DEBUG == true then
        local eggs = nil
        pcall(function() eggs = rin:getOptionFromName(tr("DebugHutchEggs")) end)
        if eggs == nil then
            rin:addOption(tr("DebugHutchEggs"), target, BridgeMenu.onDebugHutchEggs)
        end
        local dirty = nil
        pcall(function() dirty = rin:getOptionFromName(tr("DebugHutchDirty")) end)
        if dirty == nil then
            rin:addOption(tr("DebugHutchDirty"), target, BridgeMenu.onDebugHutchDirty)
        end
    end
end

local function onCarDoorMenu(playerNum, context, worldobjects, test)
    if test or Bridge == nil or Bridge.store == nil then return end
    if playerNum ~= nil and playerNum ~= 0 then return end
    if BridgeTask == nil or BridgeTask.ENABLED ~= 1 then return end
    if BridgeTask.DOORS_ENABLED ~= 1 then return end
    if BridgeCar == nil or not BridgeCar.isInside() then return end
    local red = BridgeData.owner()
    if red == nil or not BridgeCar.withRed(red) then return end
    if context:getOptionFromName(name()) ~= nil then return end
    local option = context:addOptionOnTop(name())
    local sub = BridgeMenu.submenu(context)
    context:addSubMenu(option, sub)
    if BridgeTask.active and BridgeTask.fromCar then
        BridgeMenu.addCancelTask(sub)
        return
    end
    local jobsOption = sub:addOption(tr("Jobs"))
    local jobs = BridgeMenu.submenu(sub)
    sub:addSubMenu(jobsOption, jobs)
    BridgeMenu.fillJobs(jobs, { doors = true })
end

Events.OnFillWorldObjectContextMenu.Add(BridgeMenu.onWorldMenu)
Events.OnFillWorldObjectContextMenu.Add(BridgeMenu.onTreeMenu)
Events.OnFillWorldObjectContextMenu.Add(BridgeMenu.onJobsMenu)
Events.OnFillWorldObjectContextMenu.Add(BridgeMenu.onCropMenu)
Events.OnFillWorldObjectContextMenu.Add(BridgeMenu.onLootMenu)
Events.OnFillWorldObjectContextMenu.Add(BridgeMenu.onDepositMenu)
Events.OnFillWorldObjectContextMenu.Add(BridgeMenu.onSitMenu)
Events.OnFillWorldObjectContextMenu.Add(BridgeMenu.onLadderMenu)
Events.OnFillWorldObjectContextMenu.Add(BridgeMenu.onLayMenu)
Events.OnFillWorldObjectContextMenu.Add(BridgeMenu.onPryMenu)
Events.OnFillWorldObjectContextMenu.Add(BridgeMenu.onOpeningsMenu)
Events.OnFillWorldObjectContextMenu.Add(BridgeMenu.onWashSinkMenu)
Events.OnFillWorldObjectContextMenu.Add(BridgeMenu.onTroughMenu)
Events.OnFillWorldObjectContextMenu.Add(BridgeMenu.onFuelPumpMenu)
Events.OnFillWorldObjectContextMenu.Add(BridgeMenu.onGeneratorMenu)
Events.OnFillWorldObjectContextMenu.Add(BridgeMenu.onHutchMenu)
Events.OnFillWorldObjectContextMenu.Add(onCarDoorMenu)
if Events.OnClickedAnimalForContext ~= nil then
    Events.OnClickedAnimalForContext.Add(BridgeMenu.onAnimalMenu)
end

Events.OnFillWorldObjectContextMenu.Add(function(playerNum, context, worldobjects, test)
    if Bridge ~= nil and Bridge.claimMenuFix ~= nil then pcall(Bridge.claimMenuFix, playerNum, context, worldobjects, test) end
end)

pcall(function() require "Vehicles/ISUI/ISVehicleMenu" end)

function BridgeMenu.installPryWheel()
    if BridgeMenu.pryWheelWrapped == true then return true end
    if ISVehicleMenu == nil or type(ISVehicleMenu.showRadialMenuOutside) ~= "function" then return false end
    BridgeMenu.pryWheelWrapped = true
    local vanillaOutside = ISVehicleMenu.showRadialMenuOutside
    ISVehicleMenu.showRadialMenuOutside = function(playerObj, ...)
        vanillaOutside(playerObj, ...)
        local ok, err = pcall(BridgeMenu.pryVehicleSlice, playerObj)
        if not ok then
            BridgeMenu.pryWheelOff = true
            warn("pry wheel slice disabled for this session: " .. tostring(err))
        end
        pcall(BridgeMenu.smashVehicleSlice, playerObj)
        pcall(BridgeMenu.siphonVehicleSlice, playerObj)
    end
    return true
end

BridgeMenu.installPryWheel()

if Events ~= nil and Events.OnGameStart ~= nil then
    Events.OnGameStart.Add(function() pcall(BridgeMenu.installPryWheel) end)
end

log("loaded")



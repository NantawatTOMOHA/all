-- Bulk Pallets - client: context menu, visuals, server sync.
require "BulkPallets/BP_Core"
require "BulkPallets/BP_TransferAction"

local BP = BulkPallets
local Core = BP.Core
local Cfg = BP.Config
local Client = {}
BP.Client = Client

-- ------------------------------------------------------------------ transport

function Client.send(player, command, args)
    if isClient() then
        sendClientCommand(player, BP.MODULE, command, args)
    elseif BP.Server then
        local ok, err = pcall(BP.Server.handle, player, command, args)
        if not ok then Core.log("command failed: " .. tostring(err)) end
    end
end

local function within(player, sq, dist)
    local dx = player:getX() - (sq:getX() + 0.5)
    local dy = player:getY() - (sq:getY() + 0.5)
    return math.abs(player:getZ() - sq:getZ()) < 0.6 and (dx * dx + dy * dy) <= dist * dist
end

-- Length of each item's action. With Faster Item Transfers off this follows
-- vanilla's container <-> inventory timing (50 ticks per unit of weight, up
-- to 3, with the Dextrous / All Thumbs / awkward gloves modifiers); with it on
-- every item takes FastTransferTicks.
function Client.ticksFor(player, obj, command, args)
    local lo, hi = Cfg.MinTicks or 10, Cfg.MaxTicks or 6000
    if command == "bpour" or command == "bfill" or command == "bempty" then
        -- vanilla liquid pace, sped up by Liquid Transfer Speed
        local perL = (ISFluidUtil and ISFluidUtil.getTransferActionTimePerLiter and ISFluidUtil.getTransferActionTimePerLiter()) or 2
        local minT = (ISFluidUtil and ISFluidUtil.getMinTransferActionTime and ISFluidUtil.getMinTransferActionTime()) or 20
        local t = (command == "bempty") and minT * 2 or math.max(minT, (tonumber(args.amount) or 1) * perL)
        local speed = tonumber(BP.option("FluidTransferSpeed")) or 1
        if speed > 1 then t = t / speed end
        return math.max(1, math.min(hi, math.floor(t + 0.5)))
    end
    if command ~= "add" and command ~= "take" then
        return math.max(lo, math.min(hi, Cfg.TicksPerItem or 10))
    end
    if BP.option("FastTransfers") then
        return math.max(1, tonumber(Cfg.FastTransferTicks) or 10)
    end
    local ft = args.ft
    if not ft then
        local c = Core.containerOf(obj)
        if Core.isPalletContainer(c) then ft = Core.contents(c) end
    end
    local w = math.min(3, Core.itemWeight(ft))
    local t = 50 * w
    if CharacterTrait and player.hasTrait then
        if CharacterTrait.DEXTROUS and player:hasTrait(CharacterTrait.DEXTROUS) then t = t * 0.5 end
        if (CharacterTrait.ALL_THUMBS and player:hasTrait(CharacterTrait.ALL_THUMBS))
            or (player.isWearingAwkwardGloves and player:isWearingAwkwardGloves()) then t = t * 2 end
    end
    return math.max(lo, math.min(hi, math.floor(t + 0.5)))
end

local function queue(player, obj, command, args, nItems)
    local sq = obj:getSquare()
    if not sq then return end
    args.x, args.y, args.z = sq:getX(), sq:getY(), sq:getZ()
    if Cfg.UseTimedAction and ISTimedActionQueue and BulkPallets_TransferAction then
        -- One short action per item, each with its own progress bar. Every
        -- finished action moves its item right away, so stopping part way
        -- (walking off, pressing Esc, getting interrupted) keeps what was
        -- already moved.
        if luautils.walkAdj(player, sq, true) then
            local total = math.max(1, math.floor(tonumber(nItems or args.n) or 1))
            local ticks = Client.ticksFor(player, obj, command, args)
            for i = 1, total do
                local one = {}
                for k, v in pairs(args) do one[k] = v end
                one.n = 1
                ISTimedActionQueue.add(BulkPallets_TransferAction:new(player, sq, command, one, ticks))
            end
        end
    else
        if not within(player, sq, Cfg.MaxUseDistance) then
            player:Say("I need to be next to the pallet.")
            return
        end
        Client.send(player, command, args)
    end
end

-- ------------------------------------------------------------------ menu

local function amountMenu(context, parent, label, maxN, onPick)
    local opt = parent:addOption(label, nil, nil)
    if maxN <= 0 then
        opt.notAvailable = true
        return opt
    end
    local sub = ISContextMenu:getNew(context)
    context:addSubMenu(opt, sub)
    sub:addOption("1", nil, function() onPick(1) end)
    if maxN >= 10 then sub:addOption("10", nil, function() onPick(10) end) end
    if maxN > 1 then sub:addOption(string.format("All (%d)", maxN), nil, function() onPick(maxN) end) end
    return opt
end

local function addTooltip(option, title, text)
    local tip = ISToolTip:new()
    tip:initialise()
    tip:setVisible(false)
    tip:setName(title)
    tip.description = text
    option.toolTip = tip
end

local function palletFromWorldObjects(worldObjects)
    local seen = {}
    for _, o in ipairs(worldObjects) do
        if Core.getState(o) or Core.isLegacy(o) or Core.isPalletObject(o) then return o end
        local sq = o.getSquare and o:getSquare()
        if sq and not seen[sq] then
            seen[sq] = true
            local p = Core.findPallet(sq)
            if p then return p end
        end
    end
    return nil
end

-- ------------------------------------------------------------------ barrel liquids
-- One entry per barrel: its spot, colour and liquid, with the game's own
-- Info / Transfer / Empty liquid windows for that barrel's container.
local function openFluid(player, obj, fc, how)
    if not ISFluidContainerMenu then return end
    local sq = obj:getSquare()
    if sq and not within(player, sq, 1.6) then
        if not luautils.walkAdj(player, sq, true) then return end
    end
    if how == "info" then
        ISFluidContainerMenu.showInfo(player, fc)
    elseif how == "transfer" then
        ISFluidContainerMenu.transferFluids(player, fc)
    else
        ISFluidContainerMenu.emptyFluidContainer(player, fc)
    end
end

function Client.barrelMenu(context, parent, player, obj, md)
    local lines = {}
    local layout = md and md.BP_slots
    if not layout or #layout ~= 4 then return lines end
    local objs = Core.slotObjects(obj)
    local opt = parent:addOption("Barrel Liquids", nil, nil)
    local sub = ISContextMenu:getNew(context)
    context:addSubMenu(opt, sub)
    for s = 1, 4 do
        local ch = string.sub(layout, s, s)
        if ch ~= "x" then
            local fc = Core.fluidOf(objs[s])
            local label = string.format("%s barrel (%s): %s", Core.SLOT_NAMES[s], Core.BARREL_COLOURS[ch] or "Metal", Core.liquidText(fc))
            table.insert(lines, label)
            local o = sub:addOption(label, nil, nil)
            if fc then
                local bsub = ISContextMenu:getNew(context)
                context:addSubMenu(o, bsub)
                bsub:addOption(getText("Fluid_Show_Info"), nil, function() openFluid(player, obj, fc, "info") end)
                bsub:addOption(getText("Fluid_Transfer_Fluids"), nil, function() openFluid(player, obj, fc, "transfer") end)
                if fc:getAmount() > 0.001 then
                    bsub:addOption(getText("Fluid_Empty"), nil, function() openFluid(player, obj, fc, "empty") end)
                end
            else
                o.notAvailable = true
            end
        end
    end
    return lines
end

local function fillMenu(playerNum, context, worldObjects, test)
    if test and ISWorldObjectContextMenu.Test then return true end
    local player = getSpecificPlayer(playerNum)
    if not player or player:isDead() then return end
    Core.init()
    local obj = palletFromWorldObjects(worldObjects)
    if not obj then return end
    -- a pallet placed after its square loaded has no container yet
    if not Core.isPalletContainer(Core.containerOf(obj)) then
        local sq = obj:getSquare()
        Client.send(player, "init", { x = sq:getX(), y = sq:getY(), z = sq:getZ() })
    end

    local md = Core.getState(obj)
    local count = Core.count(obj)
    local mat, ft
    if md and count > 0 then
        mat = Core.byId[md.BP_mat]
        ft = md.BP_type
    elseif Core.isLegacy(obj) and count > 0 then
        mat, ft = Core.byId["Plank"], "Base.Plank"
    end

    local title
    if mat then
        title = string.format("%s Pallet (%d/%d)", mat.name, count, mat.capacity)
    else
        title = "Pallet (empty)"
    end
    local root = context:addOption(title, worldObjects, nil)
    local sub = ISContextMenu:getNew(context)
    context:addSubMenu(root, sub)

    if mat then
        local stage = Core.stageFor(count, mat.capacity)
        addTooltip(root, title, string.format("%s: %d / %d <LINE> Stage %d / 4", Core.itemName(ft), count, mat.capacity, stage))
        local room = mat.capacity - count
        -- mixed materials (barrels): offer every type of that material you carry
        local anyType = mat.mix or mat.mixed
        local addTypes = anyType and (mat.valid or {}) or { ft }
        local offered = false
        if mat.retired then addTypes = {} end -- can't add more (barrels)
        for _, t in ipairs(addTypes) do
            local have = Core.countItems(player, t)
            if have > 0 or not anyType then
                offered = true
                local addOpt = amountMenu(context, sub, "Add " .. Core.itemName(t), math.min(have, room), function(n)
                    queue(player, obj, "add", { ft = t, n = n }, n)
                end)
                if room <= 0 then addTooltip(addOpt, "Full", "The pallet is full.") end
            end
        end
        if not offered then
            local o = sub:addOption("Add " .. mat.name, nil, nil)
            o.notAvailable = true
            if mat.retired then addTooltip(o, mat.name, "These can't be stacked on pallets any more. Take them off to use them.") end
        end

        local takeOpt = sub:addOption("Take " .. (anyType and mat.name or Core.itemName(ft)), nil, nil)
        local takeSub = ISContextMenu:getNew(context)
        context:addSubMenu(takeOpt, takeSub)
        -- barrels with liquid in them stay on the pallet, so only queue as
        -- many trips as there are empty barrels
        local takeMax = count
        if mat.mix and Cfg.FluidInBarrels then
            local c = Core.containerOf(obj)
            if Core.isPalletContainer(c) then
                local free, all = 0, c:getItems()
                for i = 0, all:size() - 1 do
                    if Core.barrelFree(obj, all:get(i)) then free = free + 1 end
                end
                takeMax = math.min(count, free)
            end
        end
        if takeMax <= 0 then
            takeOpt.notAvailable = true
            addTooltip(takeOpt, "Barrels hold liquid", "Empty a barrel before taking it off the pallet.")
        elseif mat.heavy then
            -- carried in both hands: one at a time
            takeSub:addOption("1 (in both hands)", nil, function() queue(player, obj, "take", { n = 1 }, 1) end)
        else
            takeSub:addOption("1", nil, function() queue(player, obj, "take", { n = 1 }, 1) end)
            if takeMax >= 10 then takeSub:addOption("10", nil, function() queue(player, obj, "take", { n = 10 }, 10) end) end
            takeSub:addOption("As Many As I Can Carry", nil, function() queue(player, obj, "take", { n = takeMax, fit = true }, takeMax) end)
            takeSub:addOption(string.format("All (%d)", takeMax), nil, function() queue(player, obj, "take", { n = takeMax }, takeMax) end)
        end

        local lines = {}
        if mat.mix and Cfg.FluidInBarrels then
            lines = Client.barrelMenu(context, sub, player, obj, md)
            if #lines > 0 then
                addTooltip(root, title, string.format("%s: %d / %d <LINE> %s", mat.name, count, mat.capacity, table.concat(lines, " <LINE> ")))
            end
        end
        sub:addOption("Examine", nil, function()
            if #lines > 0 then
                player:Say(string.format("%s: %d / %d. %s", mat.name, count, mat.capacity, table.concat(lines, ", ")))
            else
                player:Say(string.format("%s: %d / %d (stage %d/4)", mat.name, count, mat.capacity, stage))
            end
        end)
    else
        local any = false
        for _, m in ipairs(BP.Materials) do
            for _, t in ipairs(m.retired and {} or (m.valid or {})) do
                local have = Core.countItems(player, t)
                if have > 0 then
                    any = true
                    local cap = m.capacity
                    amountMenu(context, sub, "Stack " .. Core.itemName(t), math.min(have, cap), function(n)
                        queue(player, obj, "add", { ft = t, n = n }, n)
                    end)
                end
            end
        end
        if not any then
            local o = sub:addOption("Nothing to stack", nil, nil)
            o.notAvailable = true
            local names = {}
            for _, m in ipairs(BP.Materials) do if not m.retired and #(m.valid or {}) > 0 then table.insert(names, m.name) end end
            addTooltip(o, "Functional Pallets", "Carry one of: " .. table.concat(names, ", "))
        end
    end

    if isDebugEnabled and isDebugEnabled() then
        sub:addOption("[Debug] Print my item types", nil, function()
            local items = player:getInventory():getItems()
            local seen = {}
            for i = 0, items:size() - 1 do
                local t = items:get(i):getFullType()
                if not seen[t] then seen[t] = true; Core.log("inventory type: " .. t) end
            end
        end)
    end
end

Events.OnFillWorldObjectContextMenu.Add(fillMenu)

-- Right-click a barrel in the pallet's loot window: its liquid, the game's
-- liquid windows, and quick pour / fill with the containers you carry.
local function queueFluidTransfer(player, obj, fromFc, toFc, amount)
    if not (ISFluidTransferAction and ISFluidContainer and ISTimedActionQueue) then return end
    local sq = obj:getSquare()
    if sq and not within(player, sq, 1.6) then
        if not luautils.walkAdj(player, sq, true) then return end
    end
    ISTimedActionQueue.add(ISFluidTransferAction:new(player, ISFluidContainer:new(fromFc), fromFc, ISFluidContainer:new(toFc), toFc, amount))
end

local function carriedFluidItems(player)
    local out = {}
    local items = player:getInventory():getItems()
    for i = 0, items:size() - 1 do
        local it = items:get(i)
        local fc = it.getFluidContainer and it:getFluidContainer() or nil
        if fc and (not fc.canPlayerEmpty or fc:canPlayerEmpty()) then table.insert(out, { item = it, fc = fc }) end
    end
    return out
end

local function canTransfer(a, b)
    if FluidContainer and FluidContainer.CanTransfer then return FluidContainer.CanTransfer(a, b) end
    return true
end

-- Gas / jerry cans keep their own liquid; pour or fill them right on the pallet.
function Client.canMenu(player, context, c, can)
    local fc = can.getFluidContainer and can:getFluidContainer() or nil
    if not fc then return end
    local obj = Core.palletOf(c)
    local label = getText("ContextMenu_Fluid") .. ": " .. Core.liquidText(fc)
    local opt = context.addOptionOnTop and context:addOptionOnTop(label, nil, nil) or context:addOption(label, nil, nil)
    opt.iconTexture = getTexture("Item_WaterDrop")
    local sub = ISContextMenu:getNew(context)
    context:addSubMenu(opt, sub)
    local carried = carriedFluidItems(player)
    local function menuFor(title, fromCan)
        local o = sub:addOption(title, nil, nil)
        local s2 = ISContextMenu:getNew(context)
        context:addSubMenu(o, s2)
        local any = false
        for _, e in ipairs(carried) do
            local a, b = e.fc, fc
            if fromCan then a, b = fc, e.fc end
            local amt = math.min(a:getAmount(), b:getCapacity() - b:getAmount())
            if amt > 0.001 and canTransfer(a, b) then
                any = true
                local mine = { kind = "inv", id = e.item:getID() }
                local theirs = { kind = "pallet", id = can:getID() }
                s2:addOption(string.format("%s (%.1f L)", e.item:getName(), amt), nil, function()
                    queue(player, obj, "pour", { src = fromCan and theirs or mine, dst = fromCan and mine or theirs, amount = amt }, 3)
                end)
            end
        end
        if not any then o.notAvailable = true end
    end
    menuFor("Pour into this can", false)
    menuFor("Fill from this can", true)
end

local function fillInventoryMenu(playerNum, context, items)
    local player = getSpecificPlayer(playerNum)
    if not player or not items or not Cfg.FluidInBarrels then return end
    local first = items[1]
    if type(first) == "table" and first.items then first = first.items[1] end
    if not first or first.getContainer == nil then return end
    local c = first:getContainer()
    if not Core.isPalletContainer(c) then return end
    local m = Core.materialForType(first:getFullType())
    if m and m.fluidItems then return Client.canMenu(player, context, c, first) end
    if not (m and m.mix) then return end
    local obj = Core.palletOf(c)
    local fc, slot = Core.barrelFluid(obj, first)
    if not fc then return end

    local label = getText("ContextMenu_Fluid") .. ": " .. Core.liquidText(fc)
    local opt = context.addOptionOnTop and context:addOptionOnTop(label, nil, nil) or context:addOption(label, nil, nil)
    opt.iconTexture = getTexture("Item_WaterDrop")
    local sub = ISContextMenu:getNew(context)
    context:addSubMenu(opt, sub)
    sub:addOption(getText("Fluid_Show_Info"), nil, function() openFluid(player, obj, fc, "info") end)
    sub:addOption(getText("Fluid_Transfer_Fluids"), nil, function() openFluid(player, obj, fc, "transfer") end)
    if fc:getAmount() > 0.001 then
        sub:addOption(getText("Fluid_Empty"), nil, function() openFluid(player, obj, fc, "empty") end)
    end

    local carried = carriedFluidItems(player)
    local room = fc:getCapacity() - fc:getAmount()
    local pourOpt = sub:addOption("Pour into this barrel", nil, nil)
    local pourSub = ISContextMenu:getNew(context)
    context:addSubMenu(pourOpt, pourSub)
    local anyPour = false
    for _, e in ipairs(carried) do
        local amt = math.min(e.fc:getAmount(), room)
        if amt > 0.001 and canTransfer(e.fc, fc) then
            anyPour = true
            pourSub:addOption(string.format("%s (%.1f L)", e.item:getName(), amt), nil, function()
                queueFluidTransfer(player, obj, e.fc, fc, amt)
            end)
        end
    end
    if not anyPour then pourOpt.notAvailable = true end

    local fillOpt = sub:addOption("Fill from this barrel", nil, nil)
    local fillSub = ISContextMenu:getNew(context)
    context:addSubMenu(fillOpt, fillSub)
    local anyFill = false
    for _, e in ipairs(carried) do
        local amt = math.min(fc:getAmount(), e.fc:getCapacity() - e.fc:getAmount())
        if amt > 0.001 and canTransfer(fc, e.fc) then
            anyFill = true
            fillSub:addOption(string.format("%s (%.1f L)", e.item:getName(), amt), nil, function()
                queueFluidTransfer(player, obj, fc, e.fc, amt)
            end)
        end
    end
    if not anyFill then fillOpt.notAvailable = true end
end

Events.OnFillInventoryObjectContextMenu.Add(fillInventoryMenu)

-- Loose barrels in the world. Their liquid lives on an invisible companion
-- object that only the server (or single player) has, so the menu reads the
-- amount the server copies onto the barrel, and every pour / fill / empty is
-- done by the server through a short timed action.
local function barrelState(obj)
    local md = obj.hasModData and obj:hasModData() and obj:getModData() or nil
    if md and md.BP_liqC then
        return tonumber(md.BP_liqA) or 0, tonumber(md.BP_liqC), md.BP_liqText or ""
    end
    if not isClient() then
        local fc = Core.looseFluid(obj)
        if fc then return fc:getAmount(), fc:getCapacity(), Core.liquidText(fc) end
    end
    return nil
end

-- Emptying throws the liquid away, so it always asks first.
local function barrelOnSquare(sq)
    if not sq then return nil end
    local objects = sq:getObjects()
    for i = 0, objects:size() - 1 do
        local o = objects:get(i)
        if Core.isLooseBarrel(o) then return o end
    end
    return nil
end

function Client.confirmEmpty(player, obj)
    local barrel = barrelOnSquare(obj and obj:getSquare()) or obj
    local amt, cap, text = barrelState(barrel)
    if not amt or amt <= 0.001 then return end
    local msg = "Empty this barrel?\n\n" .. (text or "Everything in it") .. " will be poured out and lost."
    local w, h = 420, 150
    local x = getCore():getScreenWidth() / 2 - w / 2
    local y = getCore():getScreenHeight() / 2 - h / 2
    local modal = ISModalDialog:new(x, y, w, h, msg, true, nil, function(_, button)
        if button.internal == "YES" then queue(player, barrel, "bempty", {}, 1) end
    end, player:getPlayerNum())
    modal:initialise()
    modal:addToUIManager()
    if JoypadState and JoypadState.players[player:getPlayerNum() + 1] then
        setJoypadFocus(player:getPlayerNum(), modal)
    end
end

function Client.liquidOptions(context, sub, player, obj, amt, cap)
    -- the game's liquid windows only work where this machine has the container
    local fc = (not isClient()) and Core.looseFluid(obj) or nil
    if fc then
        local comp = Core.looseCompanion(obj)
        sub:addOption(getText("Fluid_Show_Info"), nil, function() openFluid(player, comp, fc, "info") end)
    end
    local carried = carriedFluidItems(player)
    local function menuFor(title, intoBarrel)
        local o = sub:addOption(title, nil, nil)
        local s2 = ISContextMenu:getNew(context)
        context:addSubMenu(o, s2)
        local any = false
        for _, e in ipairs(carried) do
            local n
            if intoBarrel then
                n = math.min(e.fc:getAmount(), cap - amt)
            else
                n = math.min(amt, e.fc:getCapacity() - e.fc:getAmount())
            end
            local ok = true
            if fc then ok = intoBarrel and canTransfer(e.fc, fc) or (not intoBarrel and canTransfer(fc, e.fc)) end
            if n > 0.001 and ok then
                any = true
                s2:addOption(string.format("%s (%.1f L)", e.item:getName(), n), nil, function()
                    queue(player, obj, intoBarrel and "bpour" or "bfill", { id = e.item:getID(), amount = n }, 1)
                end)
            end
        end
        if not any then o.notAvailable = true end
    end
    menuFor("Pour into this barrel", true)
    menuFor("Fill from this barrel", false)
    if amt > 0.001 then
        sub:addOption(getText("Fluid_Empty") .. "...", nil, function() Client.confirmEmpty(player, obj) end)
    end
end

local function looseBarrelFrom(worldObjects)
    local seen = {}
    for _, o in ipairs(worldObjects) do
        if Core.isLooseBarrel(o) then return o end
        local sq = o.getSquare and o:getSquare()
        if sq and not seen[sq] then
            seen[sq] = true
            local objects = sq:getObjects()
            for i = 0, objects:size() - 1 do
                local x = objects:get(i)
                if Core.isLooseBarrel(x) then return x end
            end
        end
    end
    return nil
end

local function fillBarrelMenu(playerNum, context, worldObjects, test)
    if test and ISWorldObjectContextMenu.Test then return true end
    if not Cfg.LooseBarrelsHoldLiquid and not Cfg.OpenDrums then return end
    local player = getSpecificPlayer(playerNum)
    if not player or player:isDead() then return end
    local obj = looseBarrelFrom(worldObjects)
    if not obj then return end
    local sq = obj:getSquare()
    local amt, cap, text = barrelState(obj)
    if not cap then
        -- ask the server to set this barrel up (single player: done right away)
        if sq then Client.send(player, "barrel", { x = sq:getX(), y = sq:getY(), z = sq:getZ() }) end
        amt, cap, text = barrelState(obj)
        if not cap then
            local o = context:addOption("Barrel Liquid (getting ready, right-click again)", nil, nil)
            o.notAvailable = true
            return
        end
    end
    local label = Core.isOpenDrum(obj) and "Open Drum" or "Barrel Liquid"
    local opt = context:addOption(label .. ": " .. text, nil, nil)
    opt.iconTexture = getTexture("Item_WaterDrop")
    local sub = ISContextMenu:getNew(context)
    context:addSubMenu(opt, sub)
    Client.liquidOptions(context, sub, player, obj, amt, cap)
end

Events.OnFillWorldObjectContextMenu.Add(fillBarrelMenu)

-- Multiplayer: the game's own Transfer Liquid / Empty windows can find a
-- barrel's liquid container, but the server can't match it up, so the pour
-- never happens. Turn those into the mod's own barrel actions instead.
local function companionOf(fcObj)
    local owner = fcObj and fcObj.getOwner and fcObj:getOwner() or nil
    if not owner or not instanceof(owner, "IsoObject") or not owner.hasModData or not owner:hasModData() then return nil end
    if owner:getModData().BP_looseBarrel then return owner end
    return nil
end

local function itemOf(fcObj)
    local owner = fcObj and fcObj.getOwner and fcObj:getOwner() or nil
    if owner and instanceof(owner, "InventoryItem") then return owner end
    return nil
end

local function barrelAction(player, comp, command, args)
    local sq = comp:getSquare()
    if not sq then return nil end
    args.x, args.y, args.z = sq:getX(), sq:getY(), sq:getZ()
    return BulkPallets_TransferAction:new(player, sq, command, args, Client.ticksFor(player, comp, command, args))
end

local function patchFluidWindows()
    if not isClient() or BP.fluidWindowsPatched or not BulkPallets_TransferAction then return end
    BP.fluidWindowsPatched = true
    if ISFluidTransferAction and type(ISFluidTransferAction.new) == "function" then
        local orig = ISFluidTransferAction.new
        -- The parameter names must stay exactly vanilla's: multiplayer reads them
        -- to send the action to the server.
        ISFluidTransferAction.new = function(self, character, sourceContainer, sourceFluidObject, targetContainer, targetFluidObject, amount)
            local srcObj, dstObj = sourceFluidObject, targetFluidObject
            local fromComp, toComp = companionOf(srcObj), companionOf(dstObj)
            if toComp and not fromComp then
                local item = itemOf(srcObj)
                if item then
                    local a = barrelAction(character, toComp, "bpour", { id = item:getID(), amount = amount })
                    if a then return a end
                end
            elseif fromComp and not toComp then
                local item = itemOf(dstObj)
                if item then
                    local a = barrelAction(character, fromComp, "bfill", { id = item:getID(), amount = amount })
                    if a then return a end
                end
            end
            return orig(self, character, sourceContainer, sourceFluidObject, targetContainer, targetFluidObject, amount)
        end
    end
    Core.log("barrel liquid windows routed through the server")
end

-- The game's own Empty on a barrel asks first too (single player and
-- multiplayer). The action it was about to queue is swapped for one that
-- does nothing; the real one is queued only if the player says yes.
local function patchEmptyConfirm()
    if BP.emptyConfirmPatched or not BulkPallets_TransferAction then return end
    if not (ISFluidEmptyAction and type(ISFluidEmptyAction.new) == "function") then return end
    BP.emptyConfirmPatched = true
    local orig = ISFluidEmptyAction.new
    -- parameter names kept exactly vanilla's (see above)
    ISFluidEmptyAction.new = function(self, character, containerObject)
        local comp = companionOf(containerObject)
        if comp and comp:getSquare() and not isServer() then
            Client.confirmEmpty(character, comp)
            return BulkPallets_TransferAction:new(character, comp:getSquare(), "bnoop", {}, 1)
        end
        return orig(self, character, containerObject)
    end
end

Events.OnGameStart.Add(patchFluidWindows)
Events.OnGameStart.Add(patchEmptyConfirm)

-- ------------------------------------------------------------------ barrels in the loot panel
-- Barrels next to you get a button in the loot panel's container column. The
-- button's name (and the panel title when it's selected) shows what's in the
-- barrel; right-click it for the liquid menu. It holds no items: liquid isn't
-- an item, so the list stays empty and nothing can be dropped into it.
local BARREL_TYPE = "BP_Barrel"
local barrelContainers = {} -- "x,y,z" -> ItemContainer
local barrelIcons = {}

local function barrelIcon(obj)
    local ft = Core.prop(obj:getSprite(), "CustomItem") or "Base.MetalDrum"
    if barrelIcons[ft] == nil then
        local tex = nil
        local sm = getScriptManager()
        local si = sm and sm:getItem(ft) or nil
        if si and si.getIcon and si:getIcon() then tex = getTexture("Item_" .. si:getIcon()) end
        barrelIcons[ft] = tex or getTexture("Item_WaterDrop") or false
    end
    return barrelIcons[ft] or nil
end

local function barrelTitle(obj)
    local base = Core.isOpenDrum(obj) and "Open Drum" or "Barrel"
    local amt, cap, text = barrelState(obj)
    if not cap then return base .. " (getting ready)", false end
    return base .. ": " .. text, true
end

local function barrelContainer(obj)
    local sq = obj:getSquare()
    local key = sq:getX() .. "," .. sq:getY() .. "," .. sq:getZ()
    local c = barrelContainers[key]
    if not c or c:getParent() ~= obj then
        c = ItemContainer.new(BARREL_TYPE, sq, obj)
        if c.setCapacity then c:setCapacity(0) end
        c:setExplored(true)
        barrelContainers[key] = c
    end
    return c
end

local function barrelRightClick(button)
    local page = button.parent and button.parent.parent
    local playerNum = page and page.player or 0
    local player = getSpecificPlayer(playerNum)
    local obj = button.bpBarrel
    if not player or not obj then return end
    local context = ISContextMenu.get(playerNum, getMouseX(), getMouseY())
    local amt, cap = barrelState(obj)
    if not cap then
        local o = context:addOption("Barrel Liquid (getting ready, right-click again)", nil, nil)
        o.notAvailable = true
        return
    end
    Client.liquidOptions(context, context, player, obj, amt, cap)
end

local function addBarrelButtons(page, state)
    if state ~= "beforeFloor" or page.onCharacter then return end
    if not Cfg.LooseBarrelsHoldLiquid and not Cfg.OpenDrums then return end
    local player = getSpecificPlayer(page.player)
    local psq = player and player:getCurrentSquare()
    if not psq then return end
    local cell = getCell()
    for dy = -1, 1 do
        for dx = -1, 1 do
            local sq = cell:getGridSquare(psq:getX() + dx, psq:getY() + dy, psq:getZ())
            if sq then
                local objects = sq:getObjects()
                for i = 0, objects:size() - 1 do
                    local o = objects:get(i)
                    if Core.isLooseBarrel(o) then
                        local title, ready = barrelTitle(o)
                        if not ready then Client.send(player, "barrel", { x = sq:getX(), y = sq:getY(), z = sq:getZ() }) end
                        local b = page:addContainerButton(barrelContainer(o), barrelIcon(o), title, title)
                        b.capacity = 0
                        b.bpBarrel = o
                        b.onRightMouseDown = barrelRightClick
                        break
                    end
                end
            end
        end
    end
end

if Events.OnRefreshInventoryWindowContainers then
    Events.OnRefreshInventoryWindowContainers.Add(addBarrelButtons)
end

-- Keep the names current as liquid goes in and out (the server's update
-- arrives a moment after the pour).
local labelTicks = 0
Events.OnTick.Add(function()
    labelTicks = labelTicks + 1
    if labelTicks < 30 then return end
    labelTicks = 0
    for pn = 0, getNumActivePlayers() - 1 do
        local page = getPlayerLoot and getPlayerLoot(pn) or nil
        if page and page.backpacks then
            for _, b in ipairs(page.backpacks) do
                if b.bpBarrel and b.inventory and b.inventory:getType() == BARREL_TYPE then
                    local title = barrelTitle(b.bpBarrel)
                    if b.name ~= title then
                        if page.title == b.name then page.title = title end
                        b.name, b.tooltip = title, title
                    end
                end
            end
        end
    end
end)

-- Nothing can be put into a barrel's button.
local function patchBarrelDrop()
    if BP.barrelDropPatched or not ISInventoryTransferAction then return end
    BP.barrelDropPatched = true
    local orig = ISInventoryTransferAction.isValid
    ISInventoryTransferAction.isValid = function(self, ...)
        local d = self.destContainer
        if d and d.getType and d:getType() == BARREL_TYPE then return false end
        return orig(self, ...)
    end
end
Events.OnGameStart.Add(patchBarrelDrop)

-- ------------------------------------------------------------------ texture preload
-- The pallet load images are loose textures that the game only loads the
-- first time one is shown, and for that first frame it can draw a placeholder
-- box. Loading them all in the background right after the game starts means
-- the first stack update of a session shows the real image straight away.
-- Spread over ticks (a few per frame) so loading in doesn't stutter.

local preload, preloadAt = nil, 1
local PRELOAD_PER_TICK = 20

local function preloadList()
    local list = {}
    for _, m in ipairs(BP.Materials) do
        if not m.mix then
            if m.perCount then
                for n = 1, m.capacity do table.insert(list, string.format(Cfg.CountTexture, m.id, n)) end
            else
                local sets, seen = { m.id }, { [m.id] = true }
                if m.variants then
                    for _, v in pairs(m.variants) do
                        if not seen[v] then seen[v] = true; table.insert(sets, v) end
                    end
                end
                for _, id in ipairs(sets) do
                    for stage = 1, 4 do table.insert(list, string.format(Cfg.Texture, id, stage)) end
                end
            end
            table.insert(list, string.format(Cfg.Icon, "_" .. m.id))
        end
    end
    return list
end

local function preloadTick()
    if not preload then return end
    for _ = 1, PRELOAD_PER_TICK do
        local path = preload[preloadAt]
        if not path then
            preload = nil
            Events.OnTick.Remove(preloadTick)
            Core.debug("textures preloaded")
            return
        end
        getTexture(path)
        preloadAt = preloadAt + 1
    end
end

Events.OnGameStart.Add(function()
    preload, preloadAt = preloadList(), 1
    Events.OnTick.Add(preloadTick)
end)

-- ------------------------------------------------------------------ visuals & sync

Events.OnServerCommand.Add(function(module, command, args)
    if module ~= BP.MODULE then return end
    if command == "say" then
        local p = getPlayer()
        if p and args and args.text then p:Say(args.text) end
    elseif command == "sync" then
        local sq = getCell():getGridSquare(args.x, args.y, args.z)
        if not sq then return end
        local obj = Core.findPallet(sq)
        if not obj then return end
        local md = obj:getModData()
        md.BP_mat, md.BP_type, md.BP_count, md.BP_code, md.BP_slots = args.mat, args.ft, args.count, args.code, args.slots
        md.BP_slotIds = args.slotIds
        md.BulkPalletsType, md.BulkPalletsCount = nil, nil
        -- mirror a container the server just added so the loot panel sees it
        if args.container and not Core.containerOf(obj) then
            obj:setContainer(ItemContainer.new(Core.CONTAINER_TYPE, sq, obj))
        end
        Core.applyVisual(obj)
        if ISInventoryPage and ISInventoryPage.dirtyUI then ISInventoryPage.dirtyUI() end
    end
end)

-- Fix up overlays when squares stream in (texture renames, 0.4.x saves).
Events.LoadGridsquare.Add(function(sq)
    local objects = sq:getObjects()
    for i = 0, objects:size() - 1 do
        local o = objects:get(i)
        if Core.getState(o) or Core.isLegacy(o) then
            Core.applyVisual(o)
        end
    end
end)

-- ------------------------------------------------------------------ protection
-- A loaded pallet can't be picked up, scrapped or sledgehammered (the stored
-- items live on the pallet object and would be lost).

local function anyLoaded(...)
    for i = 1, select("#", ...) do
        local a = select(i, ...)
        if type(a) == "userdata" and instanceof(a, "IsoObject") then
            if Core.hasLoad(a) then return true end
            -- a loose barrel with liquid in it would lose the liquid when picked up
            if Core.isLooseBarrel(a) then
                local md = a:hasModData() and a:getModData() or nil
                local amt = (md and tonumber(md.BP_liqA)) or Core.fluidAmount(Core.looseCompanion(a))
                if amt > 0.001 then return true end
            end
        end
    end
    return false
end

local function guardMethod(tbl, name)
    if not tbl or type(tbl[name]) ~= "function" then return end
    local orig = tbl[name]
    tbl[name] = function(self, ...)
        if anyLoaded(...) then return false end
        return orig(self, ...)
    end
end

-- ------------------------------------------------------------------ loot panel
-- Pallet containers get a pallet icon (loaded icon per material) and a title
-- such as "Pallet - Planks 72/100".

local function relabel(c)
    local obj = Core.palletOf(c)
    if not obj then return end
    local md = Core.getState(obj)
    local m = md and Core.byId[md.BP_mat]
    if not (m and m.mix and Cfg.FluidInBarrels) then return end
    local items = c:getItems()
    for i = 0, items:size() - 1 do Core.labelBarrel(obj, items:get(i)) end
end

local function patchLootPanel()
    if not ISInventoryPage then return end
    -- the weight readout: a pallet is rated for its full load (count x weight)
    if type(ISInventoryPage.update) == "function" then
        local origUpdate = ISInventoryPage.update
        ISInventoryPage.update = function(self, ...)
            local r = origUpdate(self, ...)
            local c = self.inventory
            if Core.isPalletContainer(c) then
                local cap = Core.weightCapacity(c)
                if cap then self.capacity = cap end
                self.bpTick = (self.bpTick or 0) + 1
                if self.bpTick >= 20 then
                    self.bpTick = 0
                    relabel(c)
                end
            end
            return r
        end
    end
    if ContainerButtonIcons then
        ContainerButtonIcons[Core.CONTAINER_TYPE] = getTexture(string.format(Cfg.Icon, ""))
    end
    if type(ISInventoryPage.addContainerButton) == "function" then
        local orig = ISInventoryPage.addContainerButton
        ISInventoryPage.addContainerButton = function(self, container, texture, name, tooltip, ...)
            if Core.isPalletContainer(container) then
                local obj = container:getParent()
                if obj then
                    texture = getTexture(Core.iconFor(obj)) or texture
                    name = Core.title(obj)
                    tooltip = name
                    relabel(container)
                end
                local r = orig(self, container, texture, name, tooltip, ...)
                local cap = Core.weightCapacity(container)
                if cap and r and type(r) == "table" then r.capacity = cap end
                return r
            end
            return orig(self, container, texture, name, tooltip, ...)
        end
    end
end

-- ------------------------------------------------------------------ drag & drop
-- Vanilla refuses drops once a container is over its 100-weight cap. Pallets
-- are limited by item count instead, so every UI check that asks "is there
-- room?" is answered with the pallet's own rules, and drops coming from the
-- player's inventory are carried out by the mod's own (server-side) transfer.

local function anyAccepted(c, items)
    for _, it in ipairs(items) do
        if Core.canAccept(c, it) then return true end
    end
    return false
end

local function draggedItems()
    if not (ISMouseDrag and ISMouseDrag.dragging and ISInventoryPane and ISInventoryPane.getActualItems) then return {} end
    return ISInventoryPane.getActualItems(ISMouseDrag.dragging)
end

-- Split items bound for a pallet: ones from the player's own inventory are
-- grouped per type and sent as one "add" each; anything else goes vanilla.
function Client.dropOnPallet(player, c, items)
    local obj = Core.palletOf(c)
    if not obj then return items end
    local inv = player:getInventory()
    local counts, order, rest = {}, {}, {}
    for _, it in ipairs(items) do
        local src = it:getContainer()
        local fromPlayer = src and (src == inv or src:isInCharacterInventory(player))
        if fromPlayer and Core.materialForType(it:getFullType()) then
            local ft = it:getFullType()
            if not counts[ft] then counts[ft] = 0; table.insert(order, ft) end
            counts[ft] = counts[ft] + 1
        elseif not fromPlayer then
            table.insert(rest, it)
        end
    end
    local curFt = Core.contents(c)
    for _, ft in ipairs(order) do
        if Core.sameLoad(curFt, ft) then
            queue(player, obj, "add", { ft = ft, n = counts[ft] }, counts[ft])
            curFt = curFt or ft
        end
    end
    return rest
end

local function patchDragDrop()
    if ISInventoryPane then
        if type(ISInventoryPane.canPutIn) == "function" then
            local orig = ISInventoryPane.canPutIn
            ISInventoryPane.canPutIn = function(self, ...)
                if Core.isPalletContainer(self.inventory) then return anyAccepted(self.inventory, draggedItems()) end
                return orig(self, ...)
            end
        end
        if type(ISInventoryPane.transferItemsByWeight) == "function" then
            local orig = ISInventoryPane.transferItemsByWeight
            ISInventoryPane.transferItemsByWeight = function(self, items, container, ...)
                if Core.isPalletContainer(container) then
                    local player = getSpecificPlayer(self.player)
                    items = Client.dropOnPallet(player, container, items)
                    if #items == 0 then return end
                end
                return orig(self, items, container, ...)
            end
        end
    end
    if ISInventoryPage and type(ISInventoryPage.canPutIn) == "function" then
        local orig = ISInventoryPage.canPutIn
        ISInventoryPage.canPutIn = function(self, ...)
            local c = self.mouseOverButton and self.mouseOverButton.inventory or nil
            if Core.isPalletContainer(c) then return anyAccepted(c, draggedItems()) end
            return orig(self, ...)
        end
    end
    -- red "can't drop" markers while dragging
    if ISInventoryPaneDraggedItems and type(ISInventoryPaneDraggedItems.update) == "function" then
        local orig = ISInventoryPaneDraggedItems.update
        ISInventoryPaneDraggedItems.update = function(self, ...)
            local r = orig(self, ...)
            local c = self.getDropContainer and self:getDropContainer() or nil
            if Core.isPalletContainer(c) and self.items and self.itemNotOK then
                for _, it in ipairs(self.items) do
                    self.itemNotOK[it] = not Core.canAccept(c, it)
                end
            end
            return r
        end
    end
    if ISInventoryPaneContextMenu and type(ISInventoryPaneContextMenu.hasRoomForAny) == "function" then
        local orig = ISInventoryPaneContextMenu.hasRoomForAny
        ISInventoryPaneContextMenu.hasRoomForAny = function(playerObj, container, items, ...)
            if Core.isPalletContainer(container) then return anyAccepted(container, items) end
            return orig(playerObj, container, items, ...)
        end
    end
end

Events.OnGameStart.Add(function()
    Core.init()
    patchLootPanel()
    patchDragDrop()
    guardMethod(ISMoveableSpriteProps, "canPickUpMoveable")
    guardMethod(ISMoveableSpriteProps, "canScrapObject")
    if ISDestroyStuffAction and type(ISDestroyStuffAction.isValid) == "function" then
        local orig = ISDestroyStuffAction.isValid
        ISDestroyStuffAction.isValid = function(self, ...)
            local target = self.item or self.obj or self.object
            if target and type(target) == "userdata" and instanceof(target, "IsoObject") and Core.hasLoad(target) then
                self.character:Say("I should empty the pallet first.")
                return false
            end
            return orig(self, ...)
        end
    end
    Core.log("v" .. BP.VERSION .. " client loaded")
end)

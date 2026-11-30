require "ProjectALife/Core/ALifeText"
require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Phones/ALifePhones"
require "ProjectALife/Audio/ALifeAudioWire"
require "ProjectALife/Audio/ALifeAudioWireClient"
require "ProjectALife/Talk/ALifeTalkChecks"
require "ProjectALife/Talk/ALifeTalkTrees"
require "ProjectALife/UI2/ALifeUI2Answer"
require "ProjectALife/UI2/ALifeUI2Notify"

ProjectALife = ProjectALife or {}

if ProjectALife.PhonesClient ~= nil then return ProjectALife.PhonesClient end

local P = { call = nil, seq = 0, stamps = { scan = 0, check = 0, office = 0 }, cellWeeks = {}, sound = nil,
    metrics = { answered = 0, ended = 0, rings = 0, asks = 0, choices = 0, reasks = 0, timeouts = 0 } }
ProjectALife.PhonesClient = P

P.idPrefix = "PHONE#"

function P.now()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function P.hours()
    local wire = ProjectALife.AudioWire
    return wire ~= nil and wire.hours() or 0
end

function P.player()
    if type(getSpecificPlayer) ~= "function" then return nil end
    return getSpecificPlayer(0)
end

function P.forename(player)
    local name
    pcall(function() name = player:getDescriptor():getForename() end)
    if type(name) ~= "string" or name == "" then name = "friend" end
    return name
end

function P.live()
    local phones = ProjectALife.Phones
    return phones ~= nil and phones.row("phones_cell_item") and phones.enabled()
end

function P.phonesIn(player)
    local out = {}
    if player == nil or type(player.getInventory) ~= "function" then return out end
    local items = player:getInventory():getItems()
    if items == nil or type(items.size) ~= "function" or type(items.get) ~= "function" then return out end
    for index = 0, items:size() - 1 do
        local item = items:get(index)
        if ProjectALife.Phones.ensure(item) ~= nil then out[#out + 1] = item end
    end
    return out
end

function P.toast(text, key)
    local notify = ProjectALife.UI2Notify
    if notify == nil or type(notify.push) ~= "function" or text == nil or text == "" then return false end
    return notify.push({ title = text, cat = "talk", tone = "warn", key = key }) == true
end

function P.say(player, text)
    if player ~= nil and type(player.Say) == "function" then player:Say(text) end
end

function P.stopSound()
    local last = P.sound
    P.sound = nil
    if last == nil or last.emitter == nil or last.handle == nil then return false end
    if type(last.emitter.stopSound) == "function" then pcall(last.emitter.stopSound, last.emitter, last.handle) end
    return true
end

function P.ringOnce(player, item)
    local wire, client = ProjectALife.AudioWire, ProjectALife.AudioWireClient
    local state = ProjectALife.Phones.stateOf(item)
    if wire == nil or client == nil or state == nil then return false end
    if state.cue == nil then state.cue = wire.pick("phoneMobile") end
    local px, py, pz = player:getX(), player:getY(), player:getZ()
    local handle, emitter = client.playAt(state.cue, px, py, pz, ProjectALife.PhonesData.numbers.ringVolume)
    if handle ~= nil then P.sound = { handle = handle, emitter = emitter } end
    P.metrics.rings = P.metrics.rings + 1
    return handle ~= nil
end

function P.startRing(player, item, now)
    local phones = ProjectALife.Phones
    if not P.live() or not phones.startRing(item, now) then return false end
    P.toast(ProjectALife.Text.ui("Your phone is ringing"), "phones:ring")
    return true
end

P.scan = { list = nil, at = 0, size = nil }
P.scanMs = 1000

function P.scanOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("perf14_phone_scan") == true
end

function P.bagSize(player)
    if player == nil or type(player.getInventory) ~= "function" then return nil end
    local items = player:getInventory():getItems()
    if items == nil or type(items.size) ~= "function" then return nil end
    return items:size()
end

function P.phoneList(player, now)
    local scan = P.scan
    if not P.scanOn() then
        scan.list = nil
        return P.phonesIn(player)
    end
    local size = P.bagSize(player)
    local list = scan.list
    local keep = list ~= nil and size ~= nil and scan.size == size and now >= scan.at and now - scan.at < P.scanMs
        and P.call == nil
    if keep then
        local phones = ProjectALife.Phones
        for index = 1, #list do
            if phones.ringing(list[index], now) then keep = false break end
        end
    end
    if keep then return list end
    list = P.phonesIn(player)
    scan.list, scan.at, scan.size = list, now, size
    return list
end

-- ring tick: plays the ring for every phone in the bag that is ringing, and now and then starts a natural ring
function P.tick(now)
    local phones = ProjectALife.Phones
    local player = P.player()
    if player ~= nil and phones.officeLive() then P.officeTick(now, player) end
    if player == nil or not P.live() then return false end
    local data = ProjectALife.PhonesData
    local list = P.phoneList(player, now)
    local ringing = false
    for _, item in ipairs(list) do
        if phones.ringing(item, now) then
            ringing = true
            local state = phones.stateOf(item)
            if state.nextRing == nil or now >= state.nextRing then
                state.nextRing = now + data.numbers.ringGapMs
                P.ringOnce(player, item)
            end
        end
    end
    if ringing or P.call ~= nil or now - P.stamps.check < data.numbers.checkMs then return ringing end
    P.stamps.check = now
    if not phones.row("phones_frequency") then return false end
    local rates = phones.rates()
    for _, item in ipairs(list) do
        local state = phones.stateOf(item)
        if state ~= nil and state.done ~= true and state.test ~= true and phones.weekOpen(P.cellWeeks, P.hours(), rates.cellWeekCap)
                and phones.roll() * 100 < rates.cellChancePct then
            phones.weekNote(P.cellWeeks, P.hours())
            P.startRing(player, item, now)
            return true
        end
    end
    return false
end

function P.onTick()
    local ok, err = pcall(P.tick, P.now())
    if not ok and not P.failedTick then
        P.failedTick = true
        print("[ALIFE-PHONES] tick failed: " .. string.sub(tostring(err), 1, 160))
    end
end

function P.line(raw, call)
    call = call or P.call
    return ProjectALife.Phones.fill(ProjectALife.Text.ui(raw), call.state, call.you)
end

-- the ask for the current view: the caller's lines plus the visible options
function P.buildAsk()
    local call = P.call
    local phones = ProjectALife.Phones
    if call == nil then return nil end
    local tree = call.tree
    local texts, options = {}, {}
    if call.final ~= nil then
        for _, line in ipairs(call.final) do texts[#texts + 1] = P.line(line) end
        options[1] = { id = "hang", label = ProjectALife.Text.ui("Hang up"), tone = "important" }
    else
        for _, line in ipairs(call.lines or tree.nodes[call.node].say) do texts[#texts + 1] = P.line(line) end
        for _, option in ipairs(phones.visible(tree, call.node, call.asked, P.player())) do
            local label = P.line(option.label)
            if option.tag ~= nil then label = "[" .. option.tag .. "] " .. label end
            options[#options + 1] = { id = option.id, label = label }
        end
    end
    P.seq = P.seq + 1
    call.askId = P.idPrefix .. tostring(P.seq)
    local seconds, timed = phones.replySeconds(call.state)
    if timed then
        local now = P.now()
        if call.expiresAt == nil then call.expiresAt = now + seconds * 1000 end
        seconds = math.max(1, math.ceil((call.expiresAt - now) / 1000))
    else
        call.expiresAt = nil
    end
    return { id = call.askId, uid = "phone", name = tree.caller, kind = "callout", text = table.concat(texts, ", "),
        options = options, seconds = seconds, hold = not timed, autoOpen = call.userClosed ~= true }
end

-- the strip of a call stays open for every node; only an explicit close by the player parks it behind the MMB hint
function P.onStripToggle(open)
    local call = P.call
    if call ~= nil then call.userClosed = open ~= true end
end

function P.log(text)
    print("[ALIFE-PHONE] " .. text)
end

function P.nodeName(call)
    if call == nil then return "none" end
    if call.final ~= nil then return "final" end
    return tostring(call.node)
end

-- UI2Answer calls this for every dropped strip; only the strip of the running call is logged
function P.onStripDrop(ask, reason)
    local call = P.call
    if ask == nil or string.sub(tostring(ask.id), 1, #P.idPrefix) ~= P.idPrefix then return false end
    P.log("strip dropped reason=" .. tostring(reason) .. " node=" .. P.nodeName(call))
    if call ~= nil and call.timedOut == true then return true end
    if call ~= nil and reason == "timeout" and call.expiresAt ~= nil then
        call.timedOut = true
    elseif call ~= nil and (reason == "timeout" or reason == "hurt") then
        call.shownAt = 0
    end
    return true
end

-- the caller hangs up on a silent line: not answered, no reward, no second ring from this phone.
-- timedOut is set before the strip drop so the restore logic leaves the strip down
function P.timeout(call)
    call.timedOut = true
    local answer = ProjectALife.UI2Answer
    if answer ~= nil then
        if answer.ask ~= nil and answer.ask.id == call.askId and type(answer.drop) == "function" then answer.drop("timeout") end
        if answer.deferred ~= nil and answer.deferred.id == call.askId then answer.deferred = nil end
    end
    P.stopSound()
    P.log("call ended reason=reply_timeout node=" .. P.nodeName(call))
    P.metrics.timeouts = P.metrics.timeouts + 1
    P.call = nil
    P.metrics.ended = P.metrics.ended + 1
    if call.final ~= nil then return true end
    local player = P.player()
    P.toast(ProjectALife.Text.ui("Hello? ... Hello?"), "phones:hello:" .. tostring(P.seq))
    P.toast(ProjectALife.Text.ui("The line goes dead"), "phones:dead:" .. tostring(P.seq))
    P.record(player, call.tree, "no_answer")
    if call.state ~= nil and call.state.test ~= true then
        call.state.done = true
        if call.office == true then
            local done = P.officeDoneData(player)
            if done ~= nil and call.state.key ~= nil then done[call.state.key] = true end
        end
    end
    return true
end

function P.show()
    local call = P.call
    if call == nil then return false end
    local ask = P.buildAsk()
    if ask == nil then return false end
    if #ask.options == 0 then
        P.finish("no_options", nil)
        return false
    end
    local answer = ProjectALife.UI2Answer
    P.metrics.asks = P.metrics.asks + 1
    call.shownAt = P.now()
    call.pendingAt = nil
    return answer ~= nil and answer.receive("ProjectALife", "standoffAsk", ask) == true
end

-- state = the phone item's state or the office phone record (state.office)
function P.openState(player, state, item)
    local phones = ProjectALife.Phones
    if state == nil then return false end
    local tree = phones.tree(state.tree)
    if tree == nil then return false end
    P.call = { tree = tree, node = tree.start, asked = {}, state = state, item = item, you = P.forename(player), lines = nil,
        office = state.office == true }
    return P.show()
end

function P.open(player, item)
    return P.openState(player, ProjectALife.Phones.stateOf(item), item)
end

-- a running call ends when its own switch goes off
function P.callLive(call)
    if call ~= nil and call.office == true then return ProjectALife.Phones.officeLive() end
    return P.live()
end

function P.answer(playerNum, item)
    local phones = ProjectALife.Phones
    local player = getSpecificPlayer(playerNum or 0)
    if player == nil or not P.live() or P.call ~= nil or not phones.ringing(item, P.now()) then return false end
    phones.stopRing(item)
    P.stopSound()
    P.metrics.answered = P.metrics.answered + 1
    phones.metrics.answered = phones.metrics.answered + 1
    return P.open(player, item)
end

function P.ringNow(playerNum, item)
    local player = getSpecificPlayer(playerNum or 0)
    if player == nil then return false end
    P.stamps.check = P.now()
    return P.startRing(player, item, P.now())
end

function P.morale(player, delta)
    delta = tonumber(delta) or 0
    if delta == 0 or player == nil or type(player.getStats) ~= "function" or CharacterStat == nil or CharacterStat.UNHAPPINESS == nil then return false end
    local stats = player:getStats()
    if stats == nil then return false end
    if delta > 0 and type(stats.add) == "function" then stats:add(CharacterStat.UNHAPPINESS, delta) return true end
    if delta < 0 and type(stats.remove) == "function" then stats:remove(CharacterStat.UNHAPPINESS, -delta) return true end
    return false
end

function P.record(player, tree, endId)
    if player == nil or type(player.getModData) ~= "function" then return end
    local data = player:getModData()
    if type(data.alifePhoneCalls) ~= "table" then data.alifePhoneCalls = {} end
    local log = data.alifePhoneCalls
    log[#log + 1] = { tree = tree.id, ending = endId, hours = math.floor(P.hours()) }
    if #log > ProjectALife.PhonesData.numbers.callLog then table.remove(log, 1) end
end

function P.conclude(call, endId, ending)
    local player = P.player()
    P.toast(P.line(ending.impact, call), "phones:impact:" .. tostring(P.seq))
    P.morale(player, ending.morale)
    P.record(player, call.tree, endId)
    if call.state ~= nil and call.state.test ~= true then
        call.state.done = true
        if call.office == true then
            local done = P.officeDoneData(player)
            if done ~= nil and call.state.key ~= nil then done[call.state.key] = true end
        end
    end
end

function P.finish(endId, ending)
    local call = P.call
    if call == nil then return false end
    P.log("call ended reason=" .. tostring(endId) .. " node=" .. P.nodeName(call))
    P.call = nil
    P.metrics.ended = P.metrics.ended + 1
    if ending ~= nil then P.conclude(call, endId, ending) end
    return true
end

-- UI2Answer routes a picked row here (ids with the PHONE# prefix never go to the server)
function P.onChoice(askId, optionId)
    local call = P.call
    local phones = ProjectALife.Phones
    if call == nil or askId ~= call.askId then return false end
    P.metrics.choices = P.metrics.choices + 1
    if call.final ~= nil then
        P.finish(call.finalId, nil)
        return true
    end
    local result = phones.choose(call.tree, call.node, optionId, call.asked)
    if result == nil then return false end
    P.say(P.player(), P.line(result.option.label))
    call.pendingAt = P.now() + ProjectALife.PhonesData.numbers.nextDelayMs
    call.expiresAt = nil
    if result.kind == "node" then
        call.node, call.lines = result.node, nil
    elseif result.kind == "reply" then
        call.lines = result.lines
    else
        local ending = result.ending
        if ending.say ~= nil and ending.hang == true then
            call.final, call.finalId = ending.say, result.id
            P.conclude(call, result.id, ending)
        else
            P.finish(result.id, ending)
        end
    end
    return true
end

-- the strip drops an answered row after a short flash; the next view follows, and a lost view is shown again
function P.pump(now)
    local call = P.call
    if call == nil then return false end
    local player = P.player()
    if player == nil or not P.callLive(call) or (type(player.isDead) == "function" and player:isDead()) then
        P.log("call ended reason=" .. (player == nil and "no_player" or (not P.callLive(call) and "switched_off" or "dead")) .. " node=" .. P.nodeName(call))
        P.call = nil
        return false
    end
    local answer = ProjectALife.UI2Answer
    if call.pendingAt ~= nil then
        if now >= call.pendingAt then P.show() end
        return true
    end
    if call.expiresAt ~= nil and (call.timedOut == true or now >= call.expiresAt) then
        P.timeout(call)
        return false
    end
    if answer ~= nil and answer.ask == nil and answer.deferred == nil and answer.flash == nil
            and now - (call.shownAt or 0) >= ProjectALife.PhonesData.numbers.reaskMs then
        P.metrics.reasks = P.metrics.reasks + 1
        P.show()
    end
    return true
end

function P.onTickPump()
    local ok, err = pcall(P.pump, P.now())
    if not ok and not P.failedPump then
        P.failedPump = true
        print("[ALIFE-PHONES] pump failed: " .. string.sub(tostring(err), 1, 160))
    end
end

-- ---- office desk phones: a world object rings, the answer opens the same call strip ----

P.officeWeeks = {}
P.officeRing = nil

function P.spriteOf(object)
    if object == nil or type(object.getSprite) ~= "function" then return nil end
    local sprite = object:getSprite()
    if sprite == nil or type(sprite.getName) ~= "function" then return nil end
    return sprite:getName()
end

-- the sprite name of the first desk phone object on a square, or nil
function P.phoneOn(square)
    if square == nil or type(square.getObjects) ~= "function" then return nil end
    local objects = square:getObjects()
    if objects == nil then return nil end
    for index = 0, objects:size() - 1 do
        local object = objects:get(index)
        local name = P.spriteOf(object)
        if ProjectALife.Phones.isOfficeSprite(name) then return name, object end
    end
    return nil
end

-- answered squares are remembered in the player's mod data so a phone rings for one call only
function P.officeDoneData(player)
    if player == nil or type(player.getModData) ~= "function" then return nil end
    local data = player:getModData()
    if type(data.alifePhoneOffice) ~= "table" then data.alifePhoneOffice = {} end
    return data.alifePhoneOffice
end

-- the nearest desk phone inside a building, on the player's floor, outside bases and not answered yet
function P.officeScan(player)
    local phones = ProjectALife.Phones
    if type(getCell) ~= "function" then return nil end
    local cell = getCell()
    if cell == nil then return nil end
    local reach = ProjectALife.PhonesData.office.scanReach
    local px, py, pz = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local done = P.officeDoneData(player) or {}
    local source = ProjectALife.AudioSource
    local rects = (source ~= nil and type(source.rects) == "function") and source.rects() or nil
    local best, bestDist
    for dx = -reach, reach do
        for dy = -reach, reach do
            local dist = dx * dx + dy * dy
            if dist <= reach * reach and (bestDist == nil or dist < bestDist) then
                local square = cell:getGridSquare(px + dx, py + dy, pz)
                if square ~= nil and type(square.getBuilding) == "function" and square:getBuilding() ~= nil then
                    local name, object = P.phoneOn(square)
                    if name ~= nil and done[phones.officeKey(px + dx, py + dy, pz)] ~= true
                            and not (rects ~= nil and type(source.inBase) == "function" and source.inBase(px + dx, py + dy, square, rects)) then
                        best, bestDist = { x = px + dx, y = py + dy, z = pz, sprite = name, object = object }, dist
                    end
                end
            end
        end
    end
    return best
end

function P.officeBegin(entry, object)
    entry.object = object
    P.officeRing = entry
    P.toast(ProjectALife.Text.ui("A desk phone is ringing"), "phones:office")
    return entry
end

function P.officeStartAt(spot, now, test)
    local entry = ProjectALife.Phones.officeStart(spot.x, spot.y, spot.z, spot.sprite, now, test)
    if entry == nil then return nil end
    return P.officeBegin(entry, spot.object)
end

function P.officeRingOnce(entry)
    local wire, client = ProjectALife.AudioWire, ProjectALife.AudioWireClient
    if wire == nil or client == nil then return false end
    local data = ProjectALife.PhonesData
    if entry.cue == nil then entry.cue = wire.pick(data.office.cue) end
    local handle, emitter = client.playAt(entry.cue, entry.x + 0.5, entry.y + 0.5, entry.z, data.numbers.ringVolume)
    if handle ~= nil then P.sound = { handle = handle, emitter = emitter } end
    P.metrics.rings = P.metrics.rings + 1
    return handle ~= nil
end

-- one desk phone rings at a time; the natural ring needs a phone near the player, the weekly cap and the frequency roll
function P.officeTick(now, player)
    local phones, data = ProjectALife.Phones, ProjectALife.PhonesData
    if not phones.officeLive() then return false end
    local entry = P.officeRing
    if entry ~= nil then
        if not phones.officeRinging(entry, now) then
            P.officeRing = nil
            return false
        end
        local dx, dy = player:getX() - entry.x, player:getY() - entry.y
        if dx * dx + dy * dy > data.office.dropDist * data.office.dropDist then
            phones.officeStop(entry)
            P.officeRing = nil
            P.stopSound()
            return false
        end
        if entry.nextRing == nil or now >= entry.nextRing then
            entry.nextRing = now + data.numbers.ringGapMs
            P.officeRingOnce(entry)
        end
        return true
    end
    if P.call ~= nil or now - P.stamps.office < data.numbers.checkMs then return false end
    P.stamps.office = now
    if not phones.row("phones_frequency") then return false end
    local rates = phones.rates()
    if not phones.weekOpen(P.officeWeeks, P.hours(), rates.officeWeekCap) then return false end
    if phones.roll() * 100 >= rates.officeChancePct then return false end
    local spot = P.officeScan(player)
    if spot == nil then return false end
    phones.weekNote(P.officeWeeks, P.hours())
    return P.officeStartAt(spot, now, false) ~= nil
end

function P.officeAnswer(playerNum, entry)
    local phones = ProjectALife.Phones
    local player = getSpecificPlayer(playerNum or 0)
    if player == nil or entry == nil or P.call ~= nil or not phones.officeRinging(entry, P.now()) then return false end
    phones.officeStop(entry)
    if P.officeRing == entry then P.officeRing = nil end
    P.stopSound()
    P.metrics.answered = P.metrics.answered + 1
    phones.metrics.answered = phones.metrics.answered + 1
    return P.openState(player, entry, nil)
end

function P.officeActionClass()
    if P.OfficeAction ~= nil then return P.OfficeAction end
    if type(ISBaseTimedAction) ~= "table" then return nil end
    local Action = ISBaseTimedAction:derive("ALifePhoneAnswer")

    function Action:isValid()
        return P.call == nil and ProjectALife.Phones.officeRinging(self.entry, P.now())
    end

    function Action:waitToStart()
        if self.entry.object == nil then return false end
        self.character:faceThisObject(self.entry.object)
        return self.character:shouldBeTurning()
    end

    function Action:update()
        if self.entry.object ~= nil then self.character:faceThisObject(self.entry.object) end
    end

    function Action:start() end

    function Action:stop()
        ISBaseTimedAction.stop(self)
    end

    function Action:perform()
        ISBaseTimedAction.perform(self)
        P.officeAnswer(self.character:getPlayerNum(), self.entry)
    end

    function Action:new(character, entry)
        local o = ISBaseTimedAction.new(self, character)
        o.entry = entry
        o.maxTime = 20
        o.stopOnWalk = true
        o.stopOnRun = true
        if type(character.isTimedActionInstant) == "function" and character:isTimedActionInstant() == true then o.maxTime = 1 end
        return o
    end

    P.OfficeAction = Action
    return Action
end

-- walk next to the phone, then pick it up (the context row and the interact key both end here)
function P.officeUse(playerNum, entry)
    local player = getSpecificPlayer(playerNum or 0)
    if player == nil or entry == nil then return false end
    local square = entry.object ~= nil and type(entry.object.getSquare) == "function" and entry.object:getSquare() or nil
    local Action = P.officeActionClass()
    if Action == nil or type(ISTimedActionQueue) ~= "table" or square == nil then return P.officeAnswer(playerNum, entry) end
    if type(luautils) == "table" and type(luautils.walkAdj) == "function" and luautils.walkAdj(player, square) ~= true then return false end
    ISTimedActionQueue.add(Action:new(player, entry))
    return true
end

function P.officeRingTest(playerNum, object)
    local phones = ProjectALife.Phones
    local square = object ~= nil and type(object.getSquare) == "function" and object:getSquare() or nil
    if square == nil or P.call ~= nil then return false end
    local entry = phones.officeStart(square:getX(), square:getY(), square:getZ(), P.spriteOf(object), P.now(), true)
    if entry == nil then return false end
    P.stamps.office = P.now()
    P.officeBegin(entry, object)
    return true
end

function P.onWorldMenu(playerNum, context, worldObjects, test)
    local phones = ProjectALife.Phones
    if type(context) ~= "table" or type(context.addOption) ~= "function" or type(worldObjects) ~= "table" or not phones.officeLive() then return end
    local now = P.now()
    for _, object in ipairs(worldObjects) do
        local name = P.spriteOf(object)
        local square = phones.isOfficeSprite(name) and type(object.getSquare) == "function" and object:getSquare() or nil
        if square ~= nil then
            local entry = phones.office[phones.officeKey(square:getX(), square:getY(), square:getZ())]
            local ringing = phones.officeRinging(entry, now)
            local admin = not ringing and not ProjectALife.Phones.row("diag_menu_min") and P.adminAccess(getSpecificPlayer(playerNum or 0))
            if P.call == nil and (ringing or admin) then
                if test then
                    if type(ISWorldObjectContextMenu) == "table" and type(ISWorldObjectContextMenu.setTest) == "function" then
                        return ISWorldObjectContextMenu.setTest()
                    end
                    return true
                end
                if ringing then
                    entry.object = object
                    context:addOption(ProjectALife.Text.ui("Answer the phone"), playerNum, P.officeUse, entry)
                else
                    context:addOption(ProjectALife.Text.ui("Ring this phone (test)"), playerNum, P.officeRingTest, object)
                end
            end
            return
        end
    end
end

-- the record of a ringing phone on the player's own square or the square in front (the interact key)
function P.officeNear(player)
    local phones = ProjectALife.Phones
    local own = type(player.getSquare) == "function" and player:getSquare() or nil
    if own == nil then return nil end
    local ahead = type(own.getAdjacentSquare) == "function" and own:getAdjacentSquare(player:getDir()) or nil
    local now = P.now()
    for pass = 1, 2 do
        local square = pass == 1 and ahead or own
        if square ~= nil then
            local entry = phones.office[phones.officeKey(square:getX(), square:getY(), square:getZ())]
            if phones.officeRinging(entry, now) then return entry end
        end
    end
    return nil
end

function P.onKey(key)
    if key == nil or P.officeRing == nil or P.call ~= nil or type(getCore) ~= "function" then return false end
    if type(KeybindId) ~= "table" or KeybindId.INTERACT == nil or not ProjectALife.Phones.officeLive() then return false end
    local core = getCore()
    if core == nil or core:isKey(KeybindId.INTERACT, key) ~= true then return false end
    local player = P.player()
    local entry = player ~= nil and P.officeNear(player) or nil
    if entry == nil then return false end
    return P.officeUse(0, entry)
end

function P.flatten(items)
    if type(items) ~= "table" then return {} end
    if type(ISInventoryPane) == "table" and type(ISInventoryPane.getActualItems) == "function" then
        return ISInventoryPane.getActualItems(items)
    end
    local list = {}
    for _, entry in ipairs(items) do
        if type(entry) == "table" and type(entry.items) == "table" then list[#list + 1] = entry.items[2] or entry.items[1]
        else list[#list + 1] = entry end
    end
    return list
end

function P.adminAccess(player)
    local prefs = ProjectALife.MenuPrefs
    return prefs ~= nil and type(prefs.adminAccess) == "function" and prefs.adminAccess(player) == true
end

function P.onInventoryMenu(playerNum, context, items)
    if type(context) ~= "table" or type(context.addOption) ~= "function" or not P.live() then return end
    local phones = ProjectALife.Phones
    local now = P.now()
    local player = getSpecificPlayer(playerNum or 0)
    local list = P.flatten(items)
    for index = 1, #list do
        local item = list[index]
        if phones.ensure(item) ~= nil then
            if phones.ringing(item, now) and P.call == nil then
                context:addOption(ProjectALife.Text.ui("Answer the phone"), playerNum, P.answer, item)
            elseif phones.isTestPhone(item) and P.call == nil and not phones.row("diag_menu_min") and P.adminAccess(player) then
                context:addOption(ProjectALife.Text.ui("Ring now (test)"), playerNum, P.ringNow, item)
            end
            return
        end
    end
end

-- ---- dev tools: the Phones (test) submenu of the A-Life right-click menu (Diagnostics only) ----

P.devReach = 14

function P.devSay(playerNum, text)
    local tools = ProjectALife.ToolsMenu
    if tools ~= nil and type(tools.say) == "function" then return tools.say(playerNum, text) end
    P.say(getSpecificPlayer(playerNum or 0), text)
end

function P.devOn(ctx)
    if type(ctx) ~= "table" or ctx.tools ~= true or ctx.menu == nil then return false end
    if not ProjectALife.Phones.row("phones_dev_menu") then return false end
    local prefs = ProjectALife.MenuPrefs
    return prefs ~= nil and type(prefs.menuDevRows) == "function" and prefs.menuDevRows() == true
end

-- the first Test Phone in the bag, or nil
function P.devTestPhone(player)
    for _, item in ipairs(P.phonesIn(player)) do
        if ProjectALife.Phones.isTestPhone(item) then return item end
    end
    return nil
end

function P.devGive(playerNum)
    local player = getSpecificPlayer(playerNum or 0)
    if player == nil or type(player.getInventory) ~= "function" then return nil end
    local item = player:getInventory():AddItem(ProjectALife.PhonesData.testItem)
    if item ~= nil then ProjectALife.Phones.ensure(item) end
    P.devSay(playerNum, item ~= nil and ProjectALife.Text.ui("Test phone added") or ProjectALife.Text.ui("The test phone could not be added"))
    return item
end

function P.devRing(playerNum)
    local player = getSpecificPlayer(playerNum or 0)
    if player == nil then return false end
    local item = P.devTestPhone(player) or P.devGive(playerNum)
    if item == nil then return false end
    P.call = nil
    local ok = P.ringNow(playerNum, item)
    if not ok then P.devSay(playerNum, ProjectALife.Text.ui("Phones are switched off")) end
    return ok
end

-- the nearest desk phone object inside the reach, on the player's floor; ignores the natural-ring filters
function P.devOfficeFind(player)
    if type(getCell) ~= "function" then return nil end
    local cell = getCell()
    if cell == nil then return nil end
    local reach = P.devReach
    local px, py, pz = math.floor(player:getX()), math.floor(player:getY()), math.floor(player:getZ())
    local best, bestDist
    for dx = -reach, reach do
        for dy = -reach, reach do
            local dist = dx * dx + dy * dy
            if dist <= reach * reach and (bestDist == nil or dist < bestDist) then
                local square = cell:getGridSquare(px + dx, py + dy, pz)
                local name, object = P.phoneOn(square)
                if name ~= nil then best, bestDist = object, dist end
            end
        end
    end
    return best
end

function P.devRingOffice(playerNum)
    local player = getSpecificPlayer(playerNum or 0)
    if player == nil then return false end
    local object = P.devOfficeFind(player)
    if object == nil then
        P.devSay(playerNum, ProjectALife.Text.ui("No office phone within {n} tiles", { n = P.devReach }))
        return false
    end
    local phones = ProjectALife.Phones
    local square = object:getSquare()
    local entry = square ~= nil and phones.office[phones.officeKey(square:getX(), square:getY(), square:getZ())] or nil
    if entry ~= nil and entry.done == true then phones.office[entry.key] = nil end
    P.call = nil
    local ok = P.officeRingTest(playerNum, object)
    if not ok then P.devSay(playerNum, ProjectALife.Text.ui("That phone cannot ring now")) end
    return ok
end

-- opens the Answer strip with one tree, no ring
function P.devPreview(playerNum, index)
    local phones = ProjectALife.Phones
    local player = getSpecificPlayer(playerNum or 0)
    local tree = phones.tree(index)
    if player == nil or tree == nil then return false end
    local office = tree.kind == "office"
    if (office and not phones.officeLive()) or (not office and not P.live()) then
        P.devSay(playerNum, ProjectALife.Text.ui("Phones are switched off"))
        return false
    end
    P.stopRingingAll()
    P.call = nil
    local state
    if office then
        state = phones.newOfficeState()
    else
        local female = phones.isFemale(player)
        state = { female = female, lost = phones.pickName(female, phones.roll()) }
    end
    state.tree, state.test = index, true
    return P.openState(player, state, nil)
end

function P.stopRingingAll()
    local phones = ProjectALife.Phones
    local player = P.player()
    if player ~= nil then
        for _, item in ipairs(P.phonesIn(player)) do phones.stopRing(item) end
    end
    for _, entry in pairs(phones.office) do phones.officeStop(entry) end
    P.officeRing = nil
    P.stopSound()
    return true
end

function P.devStop(playerNum)
    P.stopRingingAll()
    P.devSay(playerNum, ProjectALife.Text.ui("Phones stopped ringing"))
    return true
end

function P.addDevMenu(ctx)
    if not P.devOn(ctx) then return nil end
    local Text, playerNum = ProjectALife.Text, ctx.playerNum
    local option = ctx.menu:addOption(Text.ui("Phones (test)"))
    local menu = ctx.menu:getNew(ctx.menu)
    ctx.menu:addSubMenu(option, menu)
    menu:addOption(Text.ui("Give test phone"), playerNum, P.devGive)
    menu:addOption(Text.ui("Ring test phone now"), playerNum, P.devRing)
    menu:addOption(Text.ui("Ring nearest office phone"), playerNum, P.devRingOffice)
    for index, tree in ipairs(ProjectALife.PhonesData.trees) do
        menu:addOption(Text.ui("Preview dialogue: {title}", { title = tree.title }), playerNum, P.devPreview, index)
    end
    menu:addOption(Text.ui("Stop ringing"), playerNum, P.devStop)
    return menu
end

if type(Events) == "table" and Events.OnFillInventoryObjectContextMenu ~= nil
        and type(Events.OnFillInventoryObjectContextMenu.Add) == "function" then
    Events.OnFillInventoryObjectContextMenu.Add(P.onInventoryMenu)
end

if type(Events) == "table" and Events.OnFillWorldObjectContextMenu ~= nil
        and type(Events.OnFillWorldObjectContextMenu.Add) == "function" then
    Events.OnFillWorldObjectContextMenu.Add(P.onWorldMenu)
end

if type(Events) == "table" and Events.OnKeyPressed ~= nil and type(Events.OnKeyPressed.Add) == "function" then
    Events.OnKeyPressed.Add(P.onKey)
end

if ProjectALife.Handlers ~= nil and type(ProjectALife.Handlers.add) == "function" then
    ProjectALife.Handlers.add("OnTick", "ALifePhonesClient", function()
        P.onTick()
        P.onTickPump()
    end, { every = 6 })
end

return P

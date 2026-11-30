require "ProjectALife/Audio/ALifeSoundVolume"
require "ProjectALife/Core/ALifeDeathGuard"
require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifeText"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Ending/ALifeEndingData"
require "ProjectALife/Ending/ALifeEndingRules"
require "ProjectALife/Ending/ALifeEndingPolish"
require "ProjectALife/Ending/ALifeCreditsRoll"

ProjectALife = ProjectALife or {}

local Client = {
    screen = nil,
    fade = { from = 0, to = 0, startMs = 0, ms = 0, alpha = 0 },
    show = nil,
    music = nil,
    interior = nil,
    saved = nil,
    lamps = {},
    bars = { amount = 0, from = 0, to = 0, startMs = 0, ms = 0 },
    subs = {},
    barPanel = nil,
    metrics = { commands = 0, bars = 0, subs = 0, fades = 0, cues = 0, slides = 0, music = 0, interior = 0, lamps = 0, choices = 0 },
}
ProjectALife.EndingClient = Client

function Client.now()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Client.player()
    return type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
end

function Client.audioReady()
    if Client.ready ~= nil then return Client.ready end
    local ok = pcall(require, ProjectALife.EndingData.audio.ready)
    Client.ready = ok == true
    return Client.ready
end

function Client.emitter(x, y, z)
    local emitter
    pcall(function() emitter = getWorld():getFreeEmitter(x, y, z or 0) end)
    return emitter
end

function Client.release(emitter, handle)
    if emitter == nil then return end
    pcall(function()
        if handle ~= nil then emitter:stopSound(handle) end
        if type(emitter.stopAll) == "function" then emitter:stopAll() end
        if type(getWorld) == "function" then getWorld():returnOwnershipOfEmitter(emitter) end
    end)
end

function Client.playUi(name)
    local handle
    pcall(function() handle = ProjectALife.SoundVolume.playUI("music", name) end)
    if handle == nil or handle == 0 then return nil end
    return handle
end

function Client.stopUi(handle)
    if handle == nil then return end
    pcall(function() getSoundManager():stopUISound(handle) end)
end

function Client.playMusic(on)
    if on then
        if Client.music ~= nil or not Client.audioReady() or not ProjectALife.EndingRules.on("ending_audio") then return false end
        local streamer = ProjectALife.StreamerMode
        if streamer ~= nil and streamer.blocks(ProjectALife.EndingData.audio.music) then return false end
        if ProjectALife.EndingRules.on("ending5_music") and type(getSoundManager) == "function" then
            local ride = ProjectALife.HeliRideClient
            local ui = Client.playUi(ride ~= nil and ride.musicFor(ProjectALife.EndingData.audio.music) or ProjectALife.EndingData.audio.music)
            if ui ~= nil then
                Client.music = { ui = ui, endsMs = Client.now() + ProjectALife.EndingData.audio.musicSeconds * 1000 }
                Client.musicPath = "ui2d"
                Client.metrics.music = Client.metrics.music + 1
                print("[ALIFE-ENDING] music path=ui2d handle=" .. tostring(ui))
                return true
            end
        end
        Client.musicPath = "world"
        local player = Client.player()
        local emitter = player ~= nil and Client.emitter(player:getX(), player:getY(), player:getZ()) or nil
        if emitter == nil then return false end
        local handle = ProjectALife.AudioPolicy ~= nil and ProjectALife.AudioPolicy.playLocal(emitter, ProjectALife.EndingData.audio.music, 1.0, "music") or nil
        if handle == nil then pcall(function() handle = ProjectALife.SoundVolume.playImpl("music", emitter, ProjectALife.EndingData.audio.music) end) end
        Client.music = { emitter = emitter, handle = handle, endsMs = Client.now() + ProjectALife.EndingData.audio.musicSeconds * 1000 }
        Client.metrics.music = Client.metrics.music + 1
        return true
    end
    local entry = Client.music
    Client.music = nil
    if entry ~= nil and entry.ui ~= nil then Client.stopUi(entry.ui) elseif entry ~= nil then Client.release(entry.emitter, entry.handle) end
    if entry ~= nil then Client.musicPath = "idle" end
    return entry ~= nil
end

function Client.followListener(entry)
    if entry == nil or entry.emitter == nil then return false end
    local player = Client.player()
    if player == nil then return false end
    return pcall(function() entry.emitter:setPos(player:getX(), player:getY(), player:getZ()) end)
end

function Client.playInterior(on)
    if on then
        if Client.interior ~= nil or not Client.audioReady() or not ProjectALife.EndingRules.on("ending_audio") then return false end
        if ProjectALife.EndingRules.on("ending5_music") and type(getSoundManager) == "function" then
            local ui = Client.playUi(ProjectALife.EndingData.audio.interior)
            if ui ~= nil then
                Client.interior = { ui = ui, again = 0 }
                Client.metrics.interior = Client.metrics.interior + 1
                return true
            end
        end
        local player = Client.player()
        local emitter = player ~= nil and Client.emitter(player:getX(), player:getY(), player:getZ()) or nil
        if emitter == nil then return false end
        local handle
        pcall(function()
            handle = emitter:playSoundLooped(ProjectALife.EndingData.audio.interior)
            ProjectALife.SoundVolume.tune("heli", emitter, handle)
            ProjectALife.SoundVolume.track("heli", emitter, handle, nil)
        end)
        Client.interior = { emitter = emitter, handle = handle, follow = ProjectALife.EndingRules.on("ending5_music") }
        Client.metrics.interior = Client.metrics.interior + 1
        return true
    end
    local entry = Client.interior
    Client.interior = nil
    if entry ~= nil and entry.ui ~= nil then Client.stopUi(entry.ui) elseif entry ~= nil then Client.release(entry.emitter, entry.handle) end
    return entry ~= nil
end

function Client.keepInterior(entry)
    if entry == nil or entry.ui == nil or entry.again >= 400 then return false end
    local playing = true
    pcall(function() playing = getSoundManager():isPlayingUISound(entry.ui) end)
    if playing then return false end
    local ui = Client.playUi(ProjectALife.EndingData.audio.interior)
    if ui == nil then return false end
    entry.ui, entry.again = ui, entry.again + 1
    return true
end

Client.volumes = { VehicleEngine = "OptionVehicleEngineVolume", Ambient = "OptionAmbientVolume" }

Client.stashFile = "alife_ending_volumes.txt"
Client.mutedTo = 0

function Client.hush(on)
    local core = type(getCore) == "function" and getCore() or nil
    if core == nil then return false end
    local heli = ProjectALife.HeliOrbitClient
    if heli ~= nil then heli.muted = on == true end
    if not on then return Client.restoreVolumes(core) end
    if Client.saved ~= nil then return true end
    local ride = ProjectALife.HeliRideClient
    if ride ~= nil and type(ride.yieldMuffle) == "function" then ride.yieldMuffle() end
    Client.saved = Client.recalled() or {}
    for _, key in ipairs(ProjectALife.EndingData.audio.hush) do
        local name = Client.volumes[key]
        if name ~= nil and type(core["get" .. name]) == "function" and type(core["set" .. name]) == "function" then
            if Client.saved[name] == nil then Client.saved[name] = core["get" .. name](core) end
            pcall(core["set" .. name], core, Client.mutedTo)
        end
    end
    Client.remember()
    return true
end

function Client.restoreVolumes(core)
    core = core or (type(getCore) == "function" and getCore() or nil)
    local saved = Client.saved or Client.recalled()
    Client.saved = nil
    local changed = 0
    if core ~= nil and type(saved) == "table" then
        for name, value in pairs(saved) do
            local getter, setter = core["get" .. name], core["set" .. name]
            if type(setter) == "function" and type(getter) == "function" and tonumber(value) ~= nil then
                local now = tonumber(getter(core))
                if now ~= nil and math.abs(now - Client.mutedTo) < 0.001 and math.abs(now - tonumber(value)) >= 0.001 then
                    pcall(setter, core, tonumber(value))
                    changed = changed + 1
                end
            end
        end
        if changed > 0 and type(core.saveOptions) == "function" then pcall(core.saveOptions, core) end
        if changed > 0 then Client.volumeGen = (Client.volumeGen or 0) + 1 end
    end
    Client.forget()
    Client.metrics.restored = (Client.metrics.restored or 0) + changed
    return true
end

function Client.remember()
    local saved = Client.saved
    if saved == nil then return end
    local player = Client.player()
    if player ~= nil then pcall(function() player:getModData().palEndingVolumes = saved end) end
    Client.writeStash(saved)
end

function Client.writeStash(saved)
    if type(getFileWriter) ~= "function" then return false end
    return pcall(function()
        local writer = getFileWriter(Client.stashFile, true, false)
        if writer == nil then return end
        if type(saved) == "table" then
            for name, value in pairs(saved) do writer:write(tostring(name) .. "=" .. tostring(value) .. "\n") end
        end
        writer:close()
    end)
end

function Client.readStash()
    if type(getFileReader) ~= "function" then return nil end
    local out, count = {}, 0
    pcall(function()
        local reader = getFileReader(Client.stashFile, false)
        if reader == nil then return end
        while true do
            local line = reader:readLine()
            if line == nil then break end
            local name, value = string.match(line, "^%s*(Option[%a]+)%s*=%s*([%d%.]+)%s*$")
            if name ~= nil and tonumber(value) ~= nil then
                out[name] = tonumber(value)
                count = count + 1
            end
        end
        reader:close()
    end)
    if count == 0 then return nil end
    return out
end

function Client.recalled()
    local saved = Client.readStash()
    if saved ~= nil then return saved end
    local player = Client.player()
    if player ~= nil then pcall(function() saved = player:getModData().palEndingVolumes end) end
    if type(saved) ~= "table" then return nil end
    return saved
end

function Client.forget()
    local player = Client.player()
    if player ~= nil then pcall(function() player:getModData().palEndingVolumes = nil end) end
    if Client.readStash() ~= nil then Client.writeStash({}) end
end

function Client.restoreLeftovers()
    if Client.saved ~= nil or Client.recalled() == nil then return false end
    return Client.restoreVolumes()
end

function Client.cue(args)
    if type(args) ~= "table" or type(args.name) ~= "string" or not ProjectALife.EndingRules.on("ending_audio") then return false end
    local emitter = Client.emitter(tonumber(args.x) or 0, tonumber(args.y) or 0, tonumber(args.z) or 0)
    if emitter == nil then return false end
    Client.metrics.cues = Client.metrics.cues + 1
    local handle = ProjectALife.AudioPolicy ~= nil and ProjectALife.AudioPolicy.playLocal(emitter, args.name, 1.0) or nil
    return handle ~= nil
end

function Client.speak(args)
    if type(args) ~= "table" or not ProjectALife.EndingRules.on("ending_speech_subtitles") then return false end
    if Client.barsShown() or Client.ensureSubs() ~= nil then
        Client.subtitle(args)
        return true
    end
    return false
end

function Client.say(args)
    if type(args) == "table" and Client.barsShown() then return Client.subtitle(args) end
    if Client.speak(args) then return true end
    local sink = ProjectALife.RadioClient
    if sink == nil or type(sink.push) ~= "function" or type(args) ~= "table" then return false end
    return sink.push({ cat = "talk", icon = "talk", tone = "warn", title = tostring(args.name or ""), text = tostring(args.text or ""),
        label = ProjectALife.Text.ui("RADIO"), key = "ending:say", ttl = 6000 })
end

function Client.hint(args)
    local player = Client.player()
    if type(args) ~= "table" or type(args.text) ~= "string" or player == nil then return false end
    if type(HaloTextHelper) == "table" and type(HaloTextHelper.addBadText) == "function" then
        return pcall(HaloTextHelper.addBadText, player, args.text)
    end
    return Client.say({ name = ProjectALife.EndingData.who.pilot, text = args.text })
end

function Client.lamps_on(args)
    if type(args) ~= "table" or IsoLightSource == nil or type(getCell) ~= "function" then return false end
    Client.pad = { x = args.x, y = args.y, z = args.z }
    return true
end

function Client.padStep()
    local pad, player = Client.pad, Client.player()
    if pad == nil or player == nil or IsoLightSource == nil or type(getCell) ~= "function" then return end
    local cell = getCell()
    if cell == nil then return end
    local near = math.abs(player:getX() - pad.x) < 70 and math.abs(player:getY() - pad.y) < 70
    if near and #Client.lamps == 0 then
        local data = ProjectALife.EndingData.pad
        for _, offset in ipairs(data.lightOffsets) do
            local lamp = IsoLightSource.new(pad.x + offset[1], pad.y + offset[2], pad.z, 1.0, 0.35, 0.3, data.lightRadius)
            cell:getLamppostPositions():add(lamp)
            Client.lamps[#Client.lamps + 1] = lamp
            Client.metrics.lamps = Client.metrics.lamps + 1
        end
    elseif not near and #Client.lamps > 0 then
        for index = #Client.lamps, 1, -1 do
            if type(cell.removeLamppost) == "function" then cell:removeLamppost(Client.lamps[index]) end
            Client.lamps[index] = nil
        end
    end
end

function Client.fadeTo(to, ms)
    local fade = Client.fade
    fade.from, fade.to, fade.startMs, fade.ms = fade.alpha, tonumber(to) or 0, Client.now(), tonumber(ms) or 0
    if fade.ms <= 0 then fade.alpha = fade.to end
    Client.metrics.fades = Client.metrics.fades + 1
    Client.ensureScreen()
end

function Client.fadeAlpha()
    local fade = Client.fade
    if fade.ms > 0 and fade.alpha ~= fade.to then
        local share = (Client.now() - fade.startMs) / fade.ms
        if share >= 1 then fade.alpha = fade.to else fade.alpha = fade.from + (fade.to - fade.from) * math.max(0, share) end
    end
    return fade.alpha
end

function Client.label(key)
    local Text = ProjectALife.Text
    if key == "days" then return Text.ui("Days survived")
    elseif key == "zombies" then return Text.ui("Zombies killed")
    elseif key == "humans" then return Text.ui("People killed")
    elseif key == "reputation" then return Text.ui("Reputation")
    elseif key == "cities" then return Text.ui("Cities flown over")
    elseif key == "km" then return Text.ui("Flight distance")
    elseif key == "factions" then return Text.ui("Factions met")
    elseif key == "regret" then return Text.ui("Your regret")
    elseif key == "miss" then return Text.ui("You will miss")
    elseif key == "worth" then return Text.ui("Was it worth it")
    elseif key == "known" then return Text.ui("Known as")
    elseif key == "helped" then return Text.ui("People helped") end
    return tostring(key)
end

function Client.stats(base)
    local stats = type(base) == "table" and base or {}
    local store = ProjectALife.StatusStore
    local personal = store ~= nil and type(store.reputation) == "table" and store.reputation.personal or nil
    local levels = ProjectALife.RepLevels
    if type(personal) == "table" and levels ~= nil and levels.indexOf(personal.level) ~= nil then
        stats.reputation = levels.name(personal.level)
    end
    if stats.repLevel ~= nil and levels ~= nil and levels.indexOf(stats.repLevel) ~= nil then
        stats.reputation = levels.name(stats.repLevel)
    end
    local relations = store ~= nil and type(store.reputation) == "table" and store.reputation.relations or nil
    if type(relations) == "table" then
        local count = 0
        for _ in pairs(relations) do count = count + 1 end
        stats.factions = count
    end
    return stats
end

function Client.beginSlides(args)
    if type(args) ~= "table" then return false end
    local stats = Client.stats(args.stats)
    local polish = ProjectALife.EndingPolish
    local rows = polish ~= nil and polish.rows(stats) or nil
    if rows == nil then rows = ProjectALife.EndingRules.slides(stats) end
    Client.show = { startMs = Client.now(), rows = rows, keep = args.keep == true, choice = nil, preview = args.preview == true }
    if ProjectALife.EndingCard ~= nil then Client.show.card = ProjectALife.EndingCard.prepare(stats.ending, stats) end
    Client.metrics.slides = Client.metrics.slides + 1
    Client.fadeTo(1, 0)
    return true
end

function Client.timeline()
    local show = Client.show
    local n = ProjectALife.EndingData.numbers
    local at = Client.now() - show.startMs
    local titleFrom = 800
    local slidesFrom = titleFrom + n.titleMs + 900
    local finalFrom = slidesFrom + #show.rows * n.slideMs
    if at < slidesFrom then return "title", at - titleFrom, titleFrom end
    if at < finalFrom then
        local index = math.floor((at - slidesFrom) / n.slideMs) + 1
        return "slide", (at - slidesFrom) - (index - 1) * n.slideMs, index
    end
    local cardMs = show.card ~= nil and show.card.durationMs or 0
    if at < finalFrom + cardMs then return "card", at - finalFrom, 0 end
    return "final", at - finalFrom - cardMs, 0
end

function Client.skip()
    local show = Client.show
    if show == nil then return end
    local n = ProjectALife.EndingData.numbers
    local phase, into, index = Client.timeline()
    local slidesFrom = 800 + n.titleMs + 900
    if phase == "title" then show.startMs = Client.now() - slidesFrom
    elseif phase == "slide" then show.startMs = show.startMs - (n.slideMs - into)
    elseif phase == "card" then show.startMs = show.startMs - (show.card.durationMs - into)
    end
end

function Client.finalButtons(width, height)
    local px = ProjectALife.TalkUi ~= nil and ProjectALife.TalkUi.px or function(v) return v end
    local show = Client.show
    if show ~= nil and show.card ~= nil and ProjectALife.EndingCard ~= nil then return ProjectALife.EndingCard.buttons(width, height, show) end
    local bw, bh = px(260), px(38)
    local y = math.floor(height * 0.62)
    local preview = show ~= nil and show.preview == true
    local list = { { id = preview and "keep" or "menu", x = math.floor(width / 2 - bw / 2), y = y, w = bw, h = bh } }
    if show ~= nil and show.keep and not preview then list[2] = { id = "keep", x = list[1].x, y = y + bh + px(12), w = bw, h = bh } end
    return list
end

function Client.choose(choice)
    local show = Client.show
    if show == nil or show.choice ~= nil then return false end
    show.choice = choice
    Client.metrics.choices = Client.metrics.choices + 1
    Client.hush(false)
    if show.preview == true then
        Client.show = nil
        Client.fadeTo(0, 800)
        return true
    end
    local player = Client.player()
    local director = ProjectALife.EndingDirector
    if type(isClient) == "function" and isClient() and type(sendClientCommand) == "function" and player ~= nil then
        sendClientCommand(player, "ProjectALife", "endingChoice", { choice = choice })
    elseif director ~= nil then
        pcall(director.onChoice, player, choice)
    end
    Client.show = nil
    if choice == "menu" then
        Client.fadeTo(1, 0)
        Client.closeScreen()
        pcall(function() getCore():exitToMenu() end)
    else
        Client.fadeTo(0, 800)
    end
    return true
end

function Client.paint(el, w, h)
    local alpha = Client.fadeAlpha()
    local T = ProjectALife.UI2Theme
    if alpha > 0 then el:drawRect(0, 0, w, h, alpha, 0, 0, 0) end
    local show = Client.show
    if show == nil then
        if alpha <= 0.001 and Client.fade.to <= 0 then Client.closeScreen() end
        return
    end
    local Text = ProjectALife.Text
    local n = ProjectALife.EndingData.numbers
    local cyan, dim, text = T.skin("ending").optSelect, T.skin("ending").dim, T.skin("ending").text
    local phase, into, index = Client.timeline()
    if phase == "final" and show.rolled == nil then Client.rollCredits(show) end
    if phase == "final" and Client.creditsCover(show) then return end
    local function fadeIn(span)
        local value = math.min(1, math.max(0, into / span))
        return value
    end
    if show.card ~= nil and (phase == "card" or phase == "final") and ProjectALife.EndingCard ~= nil then
        ProjectALife.EndingCard.paint(el, w, h, show, phase == "final", into)
        return
    end
    if phase == "title" then
        local a = math.min(fadeIn(900), math.max(0, math.min(1, (n.titleMs - into) / 900)))
        local line = Text.ui("THIS IS HOW YOU SURVIVED")
        el:drawTextCentre(line, w / 2, h / 2 - 18, text.r, text.g, text.b, a, UIFont.Large)
        el:drawRect(w / 2 - 70, h / 2 + 20, 140, 2, a, cyan.r, cyan.g, cyan.b)
    elseif phase == "slide" then
        local row = show.rows[index]
        if row ~= nil then
            local a = math.min(fadeIn(500), math.max(0, math.min(1, (n.slideMs - into) / 500)))
            el:drawTextCentre(string.upper(Client.label(row.key)), w / 2, h / 2 - 44, dim.r, dim.g, dim.b, a, UIFont.Small)
            el:drawTextCentre(row.value, w / 2, h / 2 - 20, text.r, text.g, text.b, a, UIFont.Large)
            el:drawRect(w / 2 - 40, h / 2 + 24, 80, 2, a, cyan.r, cyan.g, cyan.b)
            local pager = tostring(index) .. " / " .. tostring(#show.rows)
            el:drawTextCentre(pager, w / 2, h / 2 + 40, dim.r, dim.g, dim.b, a * 0.8, UIFont.Small)
        end
    else
        local a = math.min(1, into / 900)
        el:drawTextCentre(Text.ui("THIS IS HOW YOU SURVIVED"), w / 2, math.floor(h * 0.4), text.r, text.g, text.b, a, UIFont.Large)
        local mx, my = el:getMouseX(), el:getMouseY()
        for _, button in ipairs(Client.finalButtons(w, h)) do
            local hot = mx >= button.x and mx <= button.x + button.w and my >= button.y and my <= button.y + button.h
            local primary = button.id == "menu"
            local c = primary and cyan or dim
            el:drawRect(button.x, button.y, button.w, button.h, (hot and 0.28 or 0.12) * a, c.r, c.g, c.b)
            el:drawRectBorder(button.x, button.y, button.w, button.h, a, c.r, c.g, c.b)
            local label = primary and Text.ui("Main menu") or Text.ui("Keep playing")
            el:drawTextCentre(string.upper(label), button.x + button.w / 2, button.y + 9, text.r, text.g, text.b, a, UIFont.Small)
        end
    end
end

function Client.rollCredits(show)
    show.rolled = false
    local roll = ProjectALife.CreditsRoll
    if roll == nil or type(roll.wanted) ~= "function" or not roll.wanted(show) then return false end
    show.rolled = roll.open({ source = show.preview == true and "preview" or "ending", onDone = Client.afterCredits }) == true
    return show.rolled
end

function Client.creditsCover(show)
    local roll = ProjectALife.CreditsRoll
    if show == nil or show.rolled ~= true or roll == nil or type(roll.isOpen) ~= "function" or not roll.isOpen() then return false end
    if type(roll.state) == "table" and roll.state.phase == "closing" then return false end
    return type(roll.tightOn) == "function" and roll.tightOn() == true
end

function Client.afterCredits()
    return Client.hush(false)
end

function Client.onPlayerDeath(player)
    if player ~= nil and player ~= Client.player() then return false end
    return Client.hush(false)
end

function Client.onMouseDown(self, x, y)
    local show = Client.show
    if show == nil then return true end
    local phase = Client.timeline()
    if phase == "final" then
        for _, button in ipairs(Client.finalButtons(self.width, self.height)) do
            if x >= button.x and x <= button.x + button.w and y >= button.y and y <= button.y + button.h then
                Client.choose(button.id)
                return true
            end
        end
    else
        Client.skip()
    end
    return true
end

function Client.onRightMouseDown() return true end

function Client.render(self)
    local core = getCore()
    local w, h = core:getScreenWidth(), core:getScreenHeight()
    if self.width ~= w or self.height ~= h then self:setWidth(w); self:setHeight(h) end
    Client.paint(self, w, h)
end

function Client.class()
    if Client.Panel ~= nil then return Client.Panel end
    if ISPanel == nil or type(ISPanel.derive) ~= "function" then return nil end
    local class = ISPanel:derive("ALifeEndingScreen")
    class.render = Client.render
    class.onMouseDown, class.onRightMouseDown = Client.onMouseDown, Client.onRightMouseDown
    Client.Panel = class
    return class
end

function Client.ensureScreen()
    if Client.screen ~= nil then return Client.screen end
    local class = Client.class()
    if class == nil or type(getCore) ~= "function" then return nil end
    local core = getCore()
    local panel = class:new(0, 0, core:getScreenWidth(), core:getScreenHeight())
    panel:initialise()
    panel.backgroundColor = { r = 0, g = 0, b = 0, a = 0 }
    panel.borderColor = { r = 0, g = 0, b = 0, a = 0 }
    panel:addToUIManager()
    panel:setVisible(true)
    pcall(function() panel:bringToTop() end)
    Client.screen = panel
    return panel
end

function Client.closeScreen()
    local panel = Client.screen
    Client.screen = nil
    if panel ~= nil then pcall(function() panel:removeFromUIManager() end) end
end

function Client.barAmount()
    local bars = Client.bars
    if bars.ms > 0 and bars.amount ~= bars.to then
        local share = (Client.now() - bars.startMs) / bars.ms
        if share >= 1 then
            bars.amount = bars.to
        else
            share = math.max(0, share)
            bars.amount = bars.from + (bars.to - bars.from) * share * share * (3 - 2 * share)
        end
    end
    return bars.amount
end

function Client.barsShown()
    return ProjectALife.EndingRules.on("ending2_bars") and Client.bars.to > 0 and Client.barAmount() > 0.5
end

function Client.barsTo(on, ms)
    if not ProjectALife.EndingRules.on("ending2_bars") then return false end
    local bars = Client.bars
    bars.from, bars.to, bars.startMs, bars.ms = Client.barAmount(), on and 1 or 0, Client.now(), tonumber(ms) or 0
    if bars.ms <= 0 then bars.amount = bars.to end
    Client.metrics.bars = Client.metrics.bars + 1
    print("[ALIFE-ENDING] bars " .. (on and "shown" or "hidden") .. " over " .. tostring(bars.ms) .. " ms")
    if on then Client.ensureBars() end
    return true
end

function Client.barState()
    local panel = Client.barPanel
    return { panel = panel ~= nil, amount = Client.barAmount(), to = Client.bars.to }
end

function Client.keepOrder()
    local panel = Client.barPanel
    if panel == nil or Client.bars.to <= 0 then return false end
    if type(panel.bringToTop) == "function" then panel:bringToTop() end
    local answer = ProjectALife.UI2Answer
    if answer ~= nil and answer.ask ~= nil and answer.panel ~= nil and type(answer.panel.bringToTop) == "function" then answer.panel:bringToTop() end
    if Client.screen ~= nil and Client.fade.alpha > 0 and type(Client.screen.bringToTop) == "function" then Client.screen:bringToTop() end
    return true
end

function Client.subtitle(args)
    local n2 = ProjectALife.EndingData.n2
    local list = Client.subs
    local now = Client.now()
    local at = now
    if ProjectALife.EndingRules.on("ending_speech_subtitles") and #list > 0 then
        local last = list[#list]
        at = math.max(now, last.at + last.ms)
    end
    list[#list + 1] = { name = tostring(args.name or ""), text = tostring(args.text or ""), at = at, ms = n2.subtitleMs }
    while #list > (at > now and 8 or 2) do table.remove(list, 1) end
    Client.metrics.subs = Client.metrics.subs + 1
    return true
end

function Client.subtitleAt(now)
    local list = Client.subs
    local shown, alpha = nil, 0
    local queued = ProjectALife.EndingRules.on("ending_speech_subtitles")
    for index = #list, 1, -1 do
        local line = list[index]
        local age = now - line.at
        if age > line.ms then
            table.remove(list, index)
        elseif age >= 0 and (queued or shown == nil) then
            shown = line
        end
    end
    if shown ~= nil then
        local age = now - shown.at
        alpha = math.max(0, math.min(1, math.min(age / 220, (shown.ms - age) / 420)))
    end
    return shown, alpha
end

function Client.paintSubs(el, w, h, line, alpha)
    local T = ProjectALife.UI2Theme
    if T == nil or type(getTextManager) ~= "function" then return end
    local skin = T.skin("ending")
    local tm = getTextManager()
    local top = math.floor(h * 0.8)
    local wide = math.max(tm:MeasureStringX(UIFont.Medium, line.text), tm:MeasureStringX(UIFont.Small, line.name)) + 40
    el:drawRect(math.floor((w - wide) / 2), top - 6, wide, 46, 0.55 * alpha, 0, 0, 0)
    if line.name ~= "" then el:drawTextCentre(string.upper(line.name), w / 2, top, skin.optSelect.r, skin.optSelect.g, skin.optSelect.b, alpha, UIFont.Small) end
    el:drawTextCentre(line.text, w / 2, top + 18, skin.text.r, skin.text.g, skin.text.b, alpha, UIFont.Medium)
end

function Client.renderSubs(self)
    local core = getCore()
    local w, h = core:getScreenWidth(), core:getScreenHeight()
    if self.width ~= w or self.height ~= h then self:setWidth(w); self:setHeight(h) end
    if Client.barsShown() then return end
    local line, alpha = Client.subtitleAt(Client.now())
    if line ~= nil and alpha > 0 then Client.paintSubs(self, w, h, line, alpha) end
end

function Client.ensureSubs()
    if Client.subPanel ~= nil then return Client.subPanel end
    if ISPanel == nil or type(ISPanel.derive) ~= "function" or type(getCore) ~= "function" then return nil end
    if Client.SubsPanel == nil then
        Client.SubsPanel = ISPanel:derive("ALifeEndingSubs")
        Client.SubsPanel.render = Client.renderSubs
    end
    local core = getCore()
    local panel = Client.SubsPanel:new(0, 0, core:getScreenWidth(), core:getScreenHeight())
    panel:initialise()
    panel.backgroundColor = { r = 0, g = 0, b = 0, a = 0 }
    panel.borderColor = { r = 0, g = 0, b = 0, a = 0 }
    if ProjectALife.TalkUi ~= nil and type(ProjectALife.TalkUi.passThrough) == "function" then
        ProjectALife.TalkUi.passThrough(panel)
    end
    panel:addToUIManager()
    panel:setVisible(true)
    Client.subPanel = panel
    return panel
end

function Client.closeSubs()
    local panel = Client.subPanel
    Client.subPanel = nil
    if panel ~= nil then pcall(function() panel:removeFromUIManager() end) end
end

function Client.paintBars(el, w, h)
    local amount = Client.barAmount()
    if amount <= 0.001 and Client.bars.to <= 0 then
        Client.closeBars()
        return
    end
    local n2 = ProjectALife.EndingData.n2
    local bar = math.floor(h * n2.barShare * amount + 0.5)
    el:drawRect(0, 0, w, bar, 1, 0, 0, 0)
    el:drawRect(0, h - bar, w, bar, 1, 0, 0, 0)
    local T = ProjectALife.UI2Theme
    local line, alpha = Client.subtitleAt(Client.now())
    if line == nil or alpha <= 0 or amount < 0.95 or T == nil then return end
    local cyan, text = T.skin("ending").optSelect, T.skin("ending").text
    local top = h - bar + math.floor((bar - 40) / 2)
    if line.name ~= "" then el:drawTextCentre(string.upper(line.name), w / 2, top, cyan.r, cyan.g, cyan.b, alpha, UIFont.Small) end
    el:drawTextCentre(line.text, w / 2, top + 18, text.r, text.g, text.b, alpha, UIFont.Medium)
end

function Client.renderBars(self)
    local core = getCore()
    local w, h = core:getScreenWidth(), core:getScreenHeight()
    if self.width ~= w or self.height ~= h then self:setWidth(w); self:setHeight(h) end
    Client.paintBars(self, w, h)
end

function Client.barsClass()
    if Client.BarsPanel ~= nil then return Client.BarsPanel end
    if ISPanel == nil or type(ISPanel.derive) ~= "function" then return nil end
    local class = ISPanel:derive("ALifeEndingBars")
    class.render = Client.renderBars
    Client.BarsPanel = class
    return class
end

function Client.ensureBars()
    if Client.barPanel ~= nil then return Client.barPanel end
    local class = Client.barsClass()
    if class == nil or type(getCore) ~= "function" then return nil end
    local core = getCore()
    local bars = class:new(0, 0, core:getScreenWidth(), core:getScreenHeight())
    bars:initialise()
    bars.backgroundColor = { r = 0, g = 0, b = 0, a = 0 }
    bars.borderColor = { r = 0, g = 0, b = 0, a = 0 }
    if ProjectALife.TalkUi ~= nil and type(ProjectALife.TalkUi.passThrough) == "function" then
        ProjectALife.TalkUi.passThrough(bars)
    end
    bars:addToUIManager()
    bars:setVisible(true)
    if type(bars.bringToTop) == "function" then bars:bringToTop() end
    Client.barPanel = bars
    return bars
end

function Client.closeBars()
    local panel = Client.barPanel
    Client.barPanel = nil
    if panel ~= nil then pcall(function() panel:removeFromUIManager() end) end
end

function Client.reset()
    Client.playMusic(false)
    Client.playInterior(false)
    Client.bars.amount, Client.bars.to, Client.bars.ms = 0, 0, 0
    Client.subs = {}
    Client.closeBars()
    Client.closeSubs()
    Client.show = nil
    Client.fade.alpha, Client.fade.to, Client.fade.ms = 0, 0, 0
    Client.closeScreen()
    Client.pad, Client.lamps = nil, {}
    Client.ready = nil
end

function Client.onCommand(command, payload)
    Client.metrics.commands = Client.metrics.commands + 1
    if not ProjectALife.EndingRules.on() then return false end
    payload = type(payload) == "table" and payload or {}
    if command == "endingFade" then Client.fadeTo(payload.to, payload.ms)
    elseif command == "endingSay" then Client.say(payload)
    elseif command == "endingBars" then Client.barsTo(payload.on == true, payload.ms)
    elseif command == "endingHush" then Client.hush(payload.on == true)
    elseif command == "endingInterior" then Client.playInterior(payload.on == true)
    elseif command == "endingMusic" then Client.playMusic(payload.on == true)
    elseif command == "endingCue" then Client.cue(payload)
    elseif command == "endingPad" then Client.lamps_on(payload)
    elseif command == "endingSlides" then Client.beginSlides(payload)
    elseif command == "endingHint" then Client.hint(payload)
    else return false end
    return true
end

function Client.onServerCommand(module, command, args)
    if module ~= "ProjectALife" or type(command) ~= "string" or string.sub(command, 1, 6) ~= "ending" then return end
    Client.onCommand(command, args)
end

function Client.step()
    Client.keepOrder()
    local entry = Client.music
    if entry ~= nil and Client.now() >= entry.endsMs then Client.playMusic(false) end
    if Client.interior ~= nil and Client.interior.ui ~= nil then Client.keepInterior(Client.interior) end
    if Client.interior ~= nil and Client.interior.follow == true then Client.followListener(Client.interior) end
    if entry ~= nil and entry.emitter ~= nil and Client.musicPath == "world" then Client.followListener(entry) end
    Client.padStep()
end

function Client.onStart()
    Client.reset()
    Client.restoreLeftovers()
end

if type(Events) == "table" then
    if ProjectALife.Handlers ~= nil then
        ProjectALife.Handlers.add("OnTick", "ALifeEndingClient", Client.step, { every = 30 })
    elseif Events.OnTick ~= nil then
        Events.OnTick.Add(Client.step)
    end
    if Events.OnServerCommand ~= nil then Events.OnServerCommand.Add(Client.onServerCommand) end
    if Events.OnGameStart ~= nil then Events.OnGameStart.Add(Client.onStart) end
    if Events.OnGameBoot ~= nil then Events.OnGameBoot.Add(Client.restoreLeftovers) end
    if Events.OnMainMenuEnter ~= nil then Events.OnMainMenuEnter.Add(Client.restoreLeftovers) end
    if Events.OnPlayerDeath ~= nil then Events.OnPlayerDeath.Add(ProjectALife.DeathGuard.wrap(Client.onPlayerDeath)) end
end

return Client

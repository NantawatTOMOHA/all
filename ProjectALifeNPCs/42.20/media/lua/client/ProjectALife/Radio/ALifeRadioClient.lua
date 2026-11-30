require "ProjectALife/Audio/ALifeSoundVolume"
require "ProjectALife/Core/ALifeText"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Radio/ALifeRadioReach"
require "ProjectALife/Radio/ALifeRadio3"
require "ProjectALife/Radio/ALifeRadioFreq"
require "ProjectALife/Admin/ALifeAdminConsole"

ProjectALife = ProjectALife or {}

local Client = {
    cues = { call = "PALRadioOpen", ["end"] = "PALRadioClose" },
    metrics = { cards = 0, ends = 0, drops = 0, tuned = 0, noNotify = 0, heardSent = 0, marks = 0, unmarks = 0 },
    marks = {},
    retuned = {},
    presetDone = {},
    sinceScan = 0,
}
ProjectALife.RadioClient = Client

function Client.text(str, vars) return ProjectALife.Text.ui(str, vars) end

function Client.cue(kind)
    local name = Client.cues[kind]
    if name == nil then return end
    pcall(function() ProjectALife.SoundVolume.playUI("radio", name) end)
end

function Client.player()
    return type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
end

function Client.tune(freq)
    local Fx = ProjectALife.SafehouseFx
    local player = Client.player()
    if Fx == nil or player == nil or tonumber(freq) == nil then return 0 end
    local found = {}
    Fx.carried(player, found, {})
    local count = 0
    for _, candidate in ipairs(found) do
        local data = candidate.data
        local low, high = tonumber(Fx.ask(data, "getMinChannelRange")), tonumber(Fx.ask(data, "getMaxChannelRange"))
        if Fx.ask(data, "getIsTurnedOn") == true and Fx.ask(data, "getIsTwoWay") == true and low ~= nil and high ~= nil
                and freq >= low and freq <= high and tonumber(Fx.ask(data, "getChannel")) ~= freq
                and type(data.setChannel) == "function" and pcall(data.setChannel, data, freq) then
            count = count + 1
        end
    end
    Client.metrics.tuned = Client.metrics.tuned + count
    return count
end

function Client.nowMs()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Client.canTune(data, freq)
    local Fx = ProjectALife.SafehouseFx
    local low, high = tonumber(Fx.ask(data, "getMinChannelRange")), tonumber(Fx.ask(data, "getMaxChannelRange"))
    return low ~= nil and high ~= nil and freq >= low and freq <= high
end

function Client.live(Fx, data)
    if Fx.ask(data, "getIsTurnedOn") ~= true then return false end
    if Fx.ask(data, "getIsBatteryPowered") == true then return (tonumber(Fx.ask(data, "getPower")) or 0) > 0 end
    return Fx.ask(data, "canBePoweredHere") == true
end

function Client.retune(freq)
    local Fx = ProjectALife.SafehouseFx
    local player = Client.player()
    freq = tonumber(freq)
    if Fx == nil or player == nil or freq == nil then return 0 end
    local found = {}
    Fx.carried(player, found, {})
    local todo = {}
    for _, candidate in ipairs(found) do
        local data = candidate.data
        if Client.live(Fx, data) and Client.canTune(data, freq) then
            if tonumber(Fx.ask(data, "getChannel")) == freq then
                Client.restoreAt = Client.nowMs() + ProjectALife.Radio3.numbers.restoreSeconds * 1000
                return 0
            end
            todo[#todo + 1] = data
        end
    end
    local count = 0
    for _, data in ipairs(todo) do
        local prev = tonumber(Fx.ask(data, "getChannel"))
        if prev ~= nil and type(data.setChannel) == "function" and pcall(data.setChannel, data, freq) then
            Client.retuned[#Client.retuned + 1] = { data = data, prev = prev, freq = freq }
            count = count + 1
        end
    end
    if count > 0 or #Client.retuned > 0 then Client.restoreAt = Client.nowMs() + ProjectALife.Radio3.numbers.restoreSeconds * 1000 end
    Client.metrics.retuned = (Client.metrics.retuned or 0) + count
    return count
end

function Client.holdHint(freq)
    local Fx = ProjectALife.SafehouseFx
    local player = Client.player()
    freq = tonumber(freq)
    if Fx == nil or player == nil or freq == nil then return false end
    local found = {}
    Fx.carried(player, found, {})
    local held, pack = 0, 0
    for _, candidate in ipairs(found) do
        local data = candidate.data
        if Client.live(Fx, data) and tonumber(Fx.ask(data, "getChannel")) == freq then
            if candidate.kind == "held" then held = held + 1 else pack = pack + 1 end
        end
    end
    local now = Client.nowMs()
    if held > 0 or pack == 0 or now - (Client.holdAt or -1000000) < 600000 then return false end
    Client.holdAt = now
    Client.metrics.holdHints = (Client.metrics.holdHints or 0) + 1
    if Client.plainOn() then
        return Client.push({ cat = "talk", icon = "talk", tone = "info", title = ProjectALife.Text.ui("Radio call in your pack"),
            text = ProjectALife.Text.ui("A call is coming in, but your radio is in your backpack. Hold the radio in your hands to hear it"),
            label = ProjectALife.Text.ui("RADIO"), key = "radio:hold", ttl = 9000, once = "radio:hold" })
    end
    return Client.push({ cat = "talk", icon = "talk", tone = "info", title = ProjectALife.Text.ui("Field Band"),
        text = ProjectALife.Text.ui("The call is on your radio but it sits in the pack. Take it in your hands to hear it"),
        label = ProjectALife.Text.ui("RADIO"), key = "radio:hold", ttl = 9000 })
end

function Client.restore()
    local Fx = ProjectALife.SafehouseFx
    local list = Client.retuned
    Client.retuned, Client.restoreAt = {}, nil
    local count = 0
    for _, row in ipairs(list) do
        if Fx ~= nil and tonumber(Fx.ask(row.data, "getChannel")) == row.freq and type(row.data.setChannel) == "function"
                and pcall(row.data.setChannel, row.data, row.prev) then
            count = count + 1
        end
    end
    Client.metrics.restored = (Client.metrics.restored or 0) + count
    return count
end

function Client.presetFor(data, freq)
    local Fx = ProjectALife.SafehouseFx
    local presets = Fx.ask(data, "getDevicePresets")
    local list = presets ~= nil and Fx.ask(presets, "getPresets") or nil
    if list == nil then return false end
    local size = tonumber(Fx.ask(list, "size")) or 0
    for index = 0, size - 1 do
        local entry = Fx.ask(list, "get", index)
        if entry ~= nil and tonumber(Fx.ask(entry, "getFrequency")) == freq then return false end
    end
    if size >= (tonumber(Fx.ask(presets, "getMaxPresets")) or 0) then return false end
    if type(PresetEntry) ~= "table" or type(PresetEntry.new) ~= "function" then return false end
    local ok, entry = pcall(PresetEntry.new, ProjectALife.Text.ui("Field Band"), freq)
    if not ok or entry == nil then return false end
    if Fx.ask(list, "add", entry) ~= true then return false end
    Fx.ask(data, "transmitPresets")
    return true
end

function Client.presets()
    local Fx = ProjectALife.SafehouseFx
    local player = Client.player()
    local freq = tonumber(Client.band)
    if Fx == nil or player == nil or freq == nil then return 0 end
    local found, seen = {}, {}
    Fx.carried(player, found, seen)
    local px, py, pz = Fx.position(player)
    if px ~= nil and type(Fx.worldDevices) == "function" then
        for _, device in ipairs(Fx.worldDevices() or {}) do
            if Fx.isKind(device, "IsoWaveSignal") then Fx.addCandidate(found, seen, device, "world", 3, px, py, pz, 12) end
        end
    end
    local count = 0
    for _, candidate in ipairs(found) do
        local data = candidate.data
        if Client.presetDone[data] ~= freq and Client.canTune(data, freq) then
            Client.presetDone[data] = freq
            if Client.presetFor(data, freq) then count = count + 1 end
        end
    end
    Client.metrics.presets = (Client.metrics.presets or 0) + count
    return count
end

function Client.minute()
    local n = ProjectALife.Radio3.numbers
    if Client.restoreAt ~= nil and Client.nowMs() >= Client.restoreAt then Client.restore() end
    Client.sinceScan = Client.sinceScan + 1
    if Client.sinceScan < n.presetEveryMinutes then return end
    Client.sinceScan = 0
    if Client.band ~= nil and ProjectALife.Radio3.on("radio3_preset") then Client.presets() end
end

function Client.onBand(args)
    if type(args) ~= "table" or tonumber(args.freq) == nil then return false end
    Client.band = tonumber(args.freq)
    Client.presetDone = {}
    Client.metrics.bands = (Client.metrics.bands or 0) + 1
    if ProjectALife.Radio3.on("radio3_preset") then Client.presets() end
    return true
end

function Client.push(spec)
    local sink = ProjectALife.UI2Notify
    if sink ~= nil and type(sink.ready) == "function" and sink.ready() == true then return sink.push(spec) end
    Client.metrics.noNotify = Client.metrics.noNotify + 1
    local player = Client.player()
    local line = tostring(spec.title or "") .. ": " .. tostring(spec.text or "")
    if ProjectALife.Notice ~= nil and type(ProjectALife.Notice.line) == "function" and ProjectALife.Notice.line("system", line, "info") then return true end
    if player ~= nil and type(HaloTextHelper) == "table" and type(HaloTextHelper.addText) == "function" then
        pcall(HaloTextHelper.addText, player, line)
    end
    return false
end

function Client.symbols()
    local instance = ISWorldMap_instance
    if instance == nil or instance.mapAPI == nil or type(instance.mapAPI.getSymbolsAPI) ~= "function" then return nil end
    return instance.mapAPI:getSymbolsAPI()
end

function Client.mark(args)
    if tonumber(args.x) == nil or tonumber(args.y) == nil then return false end
    local text = string.sub(tostring(args.name or "Radio"), 1, 60)
    local sink = ProjectALife.SafehouseClient
    if sink == nil or type(sink.mark) ~= "function" then return false end
    Client.marks[args.id] = { x = tonumber(args.x), y = tonumber(args.y), text = text }
    Client.metrics.marks = Client.metrics.marks + 1
    return sink.mark({ x = args.x, y = args.y, name = text, icon = args.icon or "radio" }, nil) == true
end

function Client.unmark(id)
    local row = Client.marks[id]
    if row == nil then return false end
    Client.marks[id] = nil
    local labels = ProjectALife.MapLabels
    if labels ~= nil and type(labels.clear) == "function" and labels.clear(row.text, row.x, row.y) then
        if type(labels.save) == "function" then labels.save() end
        return true
    end
    local api = Client.symbols()
    if api == nil or type(api.getSymbolCount) ~= "function" or type(api.removeSymbolByIndex) ~= "function" then return false end
    for index = api:getSymbolCount() - 1, 0, -1 do
        local symbol = api:getSymbolByIndex(index)
        if symbol ~= nil and type(symbol.getWorldX) == "function" and type(symbol.getUntranslatedText) == "function"
                and symbol:getUntranslatedText() == row.text
                and math.abs(symbol:getWorldX() - row.x) <= 1.5 and math.abs(symbol:getWorldY() - row.y) <= 1.5 then
            api:removeSymbolByIndex(index)
            Client.metrics.unmarks = Client.metrics.unmarks + 1
            return true
        end
    end
    return false
end

function Client.row(name)
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled(name) == true
end

function Client.plainOn() return Client.row("toast_plain_text") end

function Client.speechLine(name, text, opts)
    if not Client.row("toast_speech_to_subtitles") then return false end
    local subs = ProjectALife.UI2Subtitles
    if subs == nil or type(subs.voice) ~= "function" then return false end
    name = tostring(name or "")
    if name ~= "" then name = ProjectALife.Text.ui("{name} (radio)", { name = name }) end
    return subs.voice(name, tostring(text or ""), opts) == true
end

function Client.endingId(id)
    return type(id) == "string" and string.find(id, "^ending") ~= nil
end

function Client.hint(args)
    local Text = ProjectALife.Text
    local plain = Client.plainOn()
    local text = Text.ui("Your radio is off. Someone could be calling")
    local reach = ProjectALife.RadioReach
    if plain and args.reason ~= "tip_band" and args.reason ~= "tip_noradio" and args.ending ~= true then
        text = Text.ui("Your radio is switched off, so you would miss a call. Turn it on to listen")
    end
    if args.reason == "tip_band" then
        Client.metrics.hints = (Client.metrics.hints or 0) + 1
        if plain then
            return Client.push({ cat = "talk", icon = "talk", tone = "info", title = Text.ui("Voices on the radio"),
                text = Text.ui("Someone is on the radio. Turn it on, tune to {mhz} MHz (Field Band preset) and hold it in your hands",
                    { mhz = ProjectALife.Radio3.mhz(args.freq) }),
                label = Text.ui("RADIO"), key = "radio:tip", ttl = 12000, once = "radio:tip_band" })
        end
        return Client.push({ cat = "talk", icon = "talk", tone = "info", title = Text.ui("Field Band"),
            text = Text.ui("Voices on the air at {mhz} MHz. Turn your radio on, pick the Field Band preset, keep it in your hands",
                { mhz = ProjectALife.Radio3.mhz(args.freq) }),
            label = Text.ui("RADIO"), key = "radio:tip", ttl = 12000 })
    elseif args.reason == "tip_noradio" then
        Client.metrics.hints = (Client.metrics.hints or 0) + 1
        if plain then
            return Client.push({ cat = "talk", icon = "talk", tone = "info", title = Text.ui("Voices on the air"),
                text = Text.ui("You can hear faint voices, but you have no radio. Find a walkie-talkie or ham radio to listen in"),
                label = Text.ui("RADIO"), key = "radio:tip", ttl = 12000, once = "radio:tip_noradio" })
        end
        return Client.push({ cat = "talk", icon = "talk", tone = "info", title = Text.ui("Field Band"),
            text = Text.ui("Faint voices out there somewhere. A walkie talkie or a ham set would catch them"),
            label = Text.ui("RADIO"), key = "radio:tip", ttl = 12000 })
    end
    local answer = ProjectALife.EndingAnswerClient
    if args.ending == true and answer ~= nil then answer.note() end
    if args.ending == true and answer ~= nil and answer.on() then
        text = ProjectALife.Text.ui("A call is coming in on {mhz} MHz. Right-click a powered radio to answer",
            { mhz = tostring(math.floor((tonumber(args.freq) or ProjectALife.RadioFreq.get("field")) / 100 + 0.5) / 10) })
    elseif args.ending == true and args.reason == "answer_radio" then
        text = Text.ui("Find a ham or military radio and turn it on")
    elseif args.ending == true and (reach == nil or reach.hintable[args.reason] ~= true) then
        text = Text.ui("A call is going out on {mhz} MHz. You need a powered radio", { mhz = tostring(math.floor((tonumber(args.freq) or ProjectALife.RadioFreq.get("field")) / 100 + 0.5) / 10) })
    elseif args.reason == "wrong_channel" then
        local mhz = { mhz = tostring(math.floor((tonumber(args.freq) or ProjectALife.RadioFreq.get("field")) / 100 + 0.5) / 10) }
        if plain then
            text = Text.ui("Your radio is on but tuned to the wrong channel. Tune it to {mhz} MHz to hear the call", mhz)
        else
            text = Text.ui("Static on your radio. Someone could be calling on {mhz} MHz", mhz)
        end
    elseif args.reason == "muted_volume" then
        if plain then
            text = Text.ui("Your radio volume is muted. Turn the volume up to hear calls")
        else
            text = Text.ui("Your radio is muted. Someone could be calling")
        end
    end
    Client.metrics.hints = (Client.metrics.hints or 0) + 1
    local title = Text.ui("Radio quiet")
    if plain and args.ending ~= true then title = Text.ui("Radio needs attention") end
    return Client.push({ cat = "talk", icon = "talk", tone = "info", title = title, text = text,
        label = Text.ui("RADIO"), key = "radio:hint", ttl = 6000 })
end

function Client.card(args)
    if type(args) ~= "table" or type(args.id) ~= "string" then return false end
    local key = "radio:" .. args.id
    if args.kind == "hint" then return Client.hint(args) end
    if args.kind == "mark" then return Client.mark(args) end
    if args.kind == "drop" then
        Client.unmark(args.id)
        local sink = ProjectALife.UI2Notify
        if sink ~= nil and type(sink.drop) == "function" then sink.drop(key) end
        Client.metrics.drops = Client.metrics.drops + 1
        return true
    end
    local title = Client.text(tostring(args.title or "Radio"))
    if args.kind == "notice" then
        Client.metrics.notices = (Client.metrics.notices or 0) + 1
        return Client.push({ cat = "task", icon = "alert", tone = "warn", title = title, text = Client.text(tostring(args.text or "")),
            label = Client.text("RADIO"), key = key, ttl = tonumber(args.ttl) or 9000 })
    end
    if args.kind == "end" then
        Client.metrics.ends = Client.metrics.ends + 1
        Client.cue("end")
        return Client.push({ cat = "task", icon = args.good == true and "check" or "task", tone = args.good == true and "good" or "warn",
            title = title, text = tostring(args.text or ""), label = Client.text("RADIO"), key = key .. ":end" })
    end
    local text = tostring(args.name or "") .. ": " .. tostring(args.text or "")
    if args.aired ~= true and tonumber(args.freq) ~= nil then
        text = text .. " (" .. Client.text("Field Band {mhz} MHz", { mhz = tostring(math.floor(args.freq / 100 + 0.5) / 10) }) .. ")"
    end
    Client.metrics.cards = Client.metrics.cards + 1
    if Client.cued ~= args.id then
        Client.cued = args.id
        Client.cue("call")
        if ProjectALife.Experiments ~= nil and ProjectALife.Experiments.enabled("radio_autotune")
                and not ProjectALife.Experiments.enabled("radio2_tuned") then Client.tune(args.freq) end
    end
    if args.retune == true and ProjectALife.Radio3.on("radio3_autocall") then Client.retune(args.freq) end
    if args.kind == "call" and args.aired == true and ProjectALife.Radio3.on("radio3_tips") then Client.holdHint(args.freq) end
    local shown = false
    local ending = string.sub(args.id, 1, 7) == "ending_" and ProjectALife.EndingClient or nil
    if ending ~= nil then
        if ProjectALife.EndingAnswerClient ~= nil then ProjectALife.EndingAnswerClient.note() end
        if type(ending.speak) == "function" then shown = ending.speak({ name = Client.text(tostring(args.name or "")), text = tostring(args.text or "") }) == true end
    end
    if not shown and not Client.endingId(args.id) then shown = Client.speechLine(args.name, args.text) end
    if not shown then
        shown = Client.push({ cat = "talk", icon = "talk", tone = "warn", title = title, text = text, label = Client.text("RADIO"),
            key = key, ttl = 9000 })
    end
    local player = Client.player()
    if player ~= nil and type(sendClientCommand) == "function" and type(isClient) == "function" and isClient() then
        sendClientCommand(player, "ProjectALife", "radioHeard", { id = args.id })
        Client.metrics.heardSent = Client.metrics.heardSent + 1
    elseif ProjectALife.RadioDirector ~= nil then
        ProjectALife.RadioDirector.heard(player, args.id)
    end
    return shown
end

function Client.onServerCommand(module, command, args)
    if module ~= "ProjectALife" then return end
    if command == "radioCard" then
        local ok, err = pcall(Client.card, args)
        if not ok then print("[ALIFE-RADIO] card failed: " .. string.sub(tostring(err), 1, 160)) end
    elseif command == "radioBand" then
        local ok, err = pcall(Client.onBand, args)
        if not ok then print("[ALIFE-RADIO] band failed: " .. string.sub(tostring(err), 1, 160)) end
    end
end

function Client.result(arguments)
    if type(arguments) ~= "table" then return end
    local console = ProjectALife.AdminConsole
    console.log(0, type(arguments.text) == "string" and arguments.text or "Radio request finished", arguments.ok == true and "info" or "error")
end

ProjectALife.AdminConsole.onReply("adminRadioResult", Client.result)

if type(Events) == "table" and Events.OnServerCommand ~= nil then Events.OnServerCommand.Add(Client.onServerCommand) end
if type(Events) == "table" and Events.EveryOneMinute ~= nil then Events.EveryOneMinute.Add(Client.minute) end

return Client

require "radio/ISDynamicRadio"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeFeatures"
require "ProjectALife/Radio/ALifeRadioRules"
require "ProjectALife/Radio/ALifeRadio3"
require "ProjectALife/Radio/ALifeRadioFreq"

ProjectALife = ProjectALife or {}

local Channel = {
    channelUUID = "PAL-FIELD-4410",
    name = "Field Band",
    colors = { { 0.55, 0.95, 0.80 }, { 0.95, 0.85, 0.45 }, { 0.80, 0.70, 0.95 } },
    airing = {},
    metrics = { aired = 0, busy = 0, unavailable = 0, released = 0, lines = 0 },
}
ProjectALife.RadioChannel = Channel

function Channel.enabled()
    if type(isClient) == "function" and isClient() then return false end
    if (ProjectALife.Features ~= nil and not ProjectALife.Features.on("Radio")) then return false end
    return ProjectALife.Experiments ~= nil and ProjectALife.Experiments.enabled("radio_director")
end

function Channel.frequency()
    if Channel.tuned ~= nil then return Channel.tuned end
    local freq = ProjectALife.RadioFreq
    if freq ~= nil and freq.on("radioclash_resolve") then return freq.get("field") end
    return ProjectALife.RadioRules.defaults.fieldFrequency
end

function Channel.OnEveryHour(channel, time) end

function Channel.air(inst, rendered, idleOnly)
    local channel = Channel.channel
    if channel == nil or type(RadioBroadCast) ~= "table" or type(RadioLine) ~= "table" then return false end
    local current = channel:getAiringBroadcast()
    if current ~= nil and (idleOnly == true or current ~= Channel.airing.broadcast) then
        Channel.metrics.busy = Channel.metrics.busy + 1
        return false
    end
    Channel.serial = (Channel.serial or 0) + 1
    local broadcast = RadioBroadCast.new(Channel.channelUUID .. "-" .. tostring(Channel.serial), -1, -1)
    for _, line in ipairs(rendered) do
        local index = tonumber(line.color) or Channel.indexOf(inst, line.who) or 1
        local color = Channel.colors[(index - 1) % #Channel.colors + 1]
        local shown = (line.name ~= nil and line.name ~= "") and (line.name .. ": " .. line.text) or line.text
        broadcast:AddRadioLine(RadioLine.new(shown, color[1], color[2], color[3]))
        Channel.metrics.lines = Channel.metrics.lines + 1
    end
    channel:setAiringBroadcast(broadcast)
    Channel.airing = { broadcast = broadcast, inst = inst.id }
    Channel.metrics.aired = Channel.metrics.aired + 1
    return true
end

function Channel.indexOf(inst, who)
    for index, member in ipairs(inst.def ~= nil and inst.def.cast or {}) do
        if member.key == who then return index end
    end
    return nil
end

function Channel.release(inst)
    if Channel.airing.inst == inst.id then
        Channel.airing = {}
        Channel.metrics.released = Channel.metrics.released + 1
    end
end

function Channel.register()
    if type(isClient) == "function" and isClient() then return end
    if type(DynamicRadio) ~= "table" then return end
    for index, script in ipairs(DynamicRadio.scripts) do
        if script.channelUUID == Channel.channelUUID then
            DynamicRadio.scripts[index] = Channel
            return
        end
    end
    table.insert(DynamicRadio.scripts, Channel)
end

function Channel.load(manager)
    Channel.channel, Channel.tuned, Channel.airing = nil, nil, {}
    if not Channel.enabled() or manager == nil then
        print("[ALIFE-RADIO] Field Band not registered (director off or no script manager)")
        return false
    end
    local function claim(frequency)
        local channel = manager:getRadioChannel(Channel.channelUUID)
        if channel == nil then
            manager:AddChannel(DynamicRadioChannel.new(Channel.name, frequency, ChannelCategory.Amateur, Channel.channelUUID), false)
            channel = manager:getRadioChannel(Channel.channelUUID)
        end
        return channel
    end
    local channel = nil
    if ProjectALife.Radio3.on("radioclash_resolve") and ProjectALife.Radio3.on("radio3_grid") then
        channel = ProjectALife.RadioFreq.claim("field", manager, claim)
    else
        ProjectALife.RadioFreq.attempt("field", manager)
        for _, frequency in ipairs(ProjectALife.Radio3.candidates()) do
            channel = claim(frequency)
            if channel ~= nil then break end
        end
    end
    if channel ~= nil then
        Channel.channel, Channel.tuned = channel, channel:GetFrequency()
        DynamicRadio.cache[Channel.channelUUID] = channel
        print("[ALIFE-RADIO] Field Band ready on " .. ProjectALife.Radio3.mhz(Channel.tuned) .. " MHz")
        return true
    end
    Channel.metrics.unavailable = Channel.metrics.unavailable + 1
    print("[ALIFE-RADIO] Field Band could not claim a free frequency; radio events fall back to cards")
    return false
end

Channel.register()
ProjectALife.RadioFreq.install()

if type(Events) == "table" and Events.OnLoadRadioScripts ~= nil then Events.OnLoadRadioScripts.Add(Channel.load) end

return Channel

require "ProjectALife/Core/ALifeHandlers"
require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeDiagGate"

ProjectALife = ProjectALife or {}

local Probe = { pending = {}, lines = 0, maxLines = 60, afterMs = 1000, checkMs = 250, nextMs = 0, count = 0 }
ProjectALife.OutfitProbe = Probe

function Probe.on()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("outfit_probe") == true and (ProjectALife.DiagGate == nil or ProjectALife.DiagGate.on() == true)
end

function Probe.nowMs()
    return type(getTimestampMs) == "function" and getTimestampMs() or 0
end

function Probe.uid(shell)
    local ok, data = pcall(function() return shell:getModData() end)
    if ok and type(data) == "table" and type(data.ProjectALifeUID) == "string" then return data.ProjectALifeUID end
    return nil
end

function Probe.visualsOn()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("audloot_probe_visuals") == true
end

function Probe.signature(shell)
    local ok, text, mode = pcall(function()
        local names, mode = {}, "worn"
        local list = nil
        if Probe.visualsOn() and type(shell.isUsingWornItems) == "function" and type(shell.getItemVisuals) == "function"
                and shell:isUsingWornItems() ~= true then
            list, mode = shell:getItemVisuals(), "visual"
        end
        if list ~= nil then
            for index = 0, list:size() - 1 do
                local visual = list:get(index)
                if visual ~= nil and type(visual.getItemType) == "function" then names[#names + 1] = tostring(visual:getItemType()) end
            end
        else
            local worn = shell:getWornItems()
            for index = 0, worn:size() - 1 do
                local item = worn:getItemByIndex(index)
                if item ~= nil then names[#names + 1] = tostring(item:getFullType()) end
            end
        end
        table.sort(names)
        return table.concat(names, ","), mode
    end)
    if not ok then return nil end
    return text, mode
end

function Probe.log(text)
    if Probe.lines >= Probe.maxLines then return end
    Probe.lines = Probe.lines + 1
    print("[ALIFE-OUTFIT] " .. text)
end

function Probe.onHit(zombie)
    if not Probe.on() or zombie == nil then return false end
    local uid = Probe.uid(zombie)
    if uid == nil or Probe.pending[uid] ~= nil then return false end
    local signature, mode = Probe.signature(zombie)
    if signature == nil then return false end
    Probe.count = Probe.count + 1
    Probe.pending[uid] = { shell = zombie, before = signature, mode = mode, at = Probe.nowMs() }
    return true
end

function Probe.tick()
    local any = false
    for _ in pairs(Probe.pending) do any = true break end
    if not any then return end
    local now = Probe.nowMs()
    if now < Probe.nextMs then return end
    Probe.nextMs = now + Probe.checkMs
    for uid, entry in pairs(Probe.pending) do
        if now - entry.at >= Probe.afterMs then
            Probe.pending[uid] = nil
            local after, mode = Probe.signature(entry.shell)
            if after ~= nil and mode == entry.mode and after ~= entry.before then
                Probe.log("changed uid=" .. uid .. " before=" .. entry.before .. " after=" .. after)
            end
        end
    end
end

if type(Events) == "table" then
    if Events.OnHitZombie ~= nil then Events.OnHitZombie.Add(function(zombie) Probe.onHit(zombie) end) end
    local tick = Events.OnTick
    if tick ~= nil then
        local handlers = ProjectALife.Handlers
        if handlers ~= nil and type(handlers.add) == "function" then handlers.add("OnTick", "ALifeOutfitProbe", Probe.tick)
        else tick.Add(Probe.tick) end
    end
end

return Probe

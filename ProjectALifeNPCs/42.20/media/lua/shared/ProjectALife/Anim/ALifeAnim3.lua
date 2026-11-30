require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Anim/ALifeRappelNet"
require "ProjectALife/Driving/ALifeCarWindowPose"

ProjectALife = ProjectALife or {}

local Anim3 = {
    data = {
        driveMult = { approach = 1.6, run = 1.5, break_off = 1.7, chase = 1.6, done = 1.7 },
        driveMaxKmh = 90,
        ladderLengths = { "Length1", "Length2", "Length3", "Length4" },
        rappelFastVar = "ALifeRappelFast",
        shotVar = "ALifeDrivingShot",
    },
    metrics = { driveScaled = 0, shots = 0, ladderHidden = 0, rappelOn = 0, rappelOff = 0, struggles = 0, strugglesSkipped = 0 },
}
ProjectALife.Anim3 = Anim3

function Anim3.on(row)
    local lab = ProjectALife.Experiments
    return lab ~= nil and lab.enabled(row) == true
end

function Anim3.driveKmh(kmh, phase)
    if type(kmh) ~= "number" or not Anim3.on("anim3_driveby_speed") then return kmh end
    local mult = Anim3.data.driveMult[phase]
    if mult == nil then return kmh end
    local scaled = kmh * mult
    if scaled > Anim3.data.driveMaxKmh then scaled = Anim3.data.driveMaxKmh end
    if scaled < kmh then return kmh end
    Anim3.metrics.driveScaled = Anim3.metrics.driveScaled + 1
    return scaled
end

function Anim3.driveShot(shell)
    if shell == nil or not Anim3.on("anim3_drive_fire") then return false end
    if type(shell.setVariable) ~= "function" then return false end
    local window = ProjectALife.CarWindowPose
    if window and not window.allowed(shell) then return false end
    if not window or not window.shot(shell) then shell:setVariable(Anim3.data.shotVar, true) end
    local sync = ProjectALife.CarFirePresentation
    if sync ~= nil then pcall(sync.shot, shell) end
    Anim3.metrics.shots = Anim3.metrics.shots + 1
    return true
end

function Anim3.ladderHide(car, profile)
    if car == nil or profile == nil or type(profile.ropes) ~= "table" or not Anim3.on("anim3_ladder_hide") then return 0 end
    local hidden = 0
    for index = 1, #profile.ropes do
        local part = car:getPartById(profile.ropes[index])
        if part ~= nil and type(part.setModelVisible) == "function" then
            for slot = 1, #Anim3.data.ladderLengths do
                part:setModelVisible(Anim3.data.ladderLengths[slot], false)
            end
            hidden = hidden + 1
        end
    end
    Anim3.metrics.ladderHidden = Anim3.metrics.ladderHidden + hidden
    return hidden
end

function Anim3.rappel(npc, on)
    if npc == nil or type(npc.setVariable) ~= "function" then return false end
    if on == true then
        if not Anim3.on("anim3_rappel") then
            if ProjectALife.RappelNet ~= nil then ProjectALife.RappelNet.push(npc) end
            return false
        end
        npc:setVariable(Anim3.data.rappelFastVar, true)
        Anim3.metrics.rappelOn = Anim3.metrics.rappelOn + 1
        if ProjectALife.RappelNet ~= nil then ProjectALife.RappelNet.push(npc) end
        return true
    end
    if type(npc.clearVariable) == "function" then npc:clearVariable(Anim3.data.rappelFastVar) end
    Anim3.metrics.rappelOff = Anim3.metrics.rappelOff + 1
    if ProjectALife.RappelNet ~= nil then ProjectALife.RappelNet.push(npc) end
    return true
end

function Anim3.qa()
    local m = Anim3.metrics
    return "anim3 qa: driveScaled=" .. m.driveScaled .. " shots=" .. m.shots .. " ladderHidden=" .. m.ladderHidden
        .. " rappel=" .. m.rappelOn .. "/" .. m.rappelOff .. " struggles=" .. m.struggles .. " skipped=" .. m.strugglesSkipped
end

return Anim3

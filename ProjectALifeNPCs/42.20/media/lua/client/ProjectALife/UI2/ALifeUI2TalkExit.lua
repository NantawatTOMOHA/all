require "ProjectALife/Core/ALifeExperiments"

ProjectALife = ProjectALife or {}

local Exit = { row = "talkmenu_exitlast", tightRow = "talkmenu_tight", exitId = "FAREWELL" }
ProjectALife.UI2TalkExit = Exit
Exit.keepRow = "talkux_farewell_keep"

function Exit.enabled(name)
    local ex = ProjectALife.Experiments
    return ex ~= nil and type(ex.enabled) == "function" and ex.enabled(name) == true
end

function Exit.on()
    return Exit.enabled(Exit.row)
end

function Exit.tight()
    return Exit.enabled(Exit.tightRow)
end

function Exit.isExit(choice)
    return type(choice) == "table" and choice.id == Exit.exitId
end

function Exit.arrange(list, slots)
    if type(list) ~= "table" then return list, false end
    local real, leave = {}, nil
    for _, choice in ipairs(list) do
        if Exit.isExit(choice) then
            leave = leave or choice
        else
            real[#real + 1] = choice
        end
    end
    if leave == nil then return list, false end
    Exit.held = leave
    if #real >= math.max(1, tonumber(slots) or 4) then return real, true end
    real[#real + 1] = leave
    return real, false
end

function Exit.keepOn()
    return Exit.enabled(Exit.keepRow)
end

function Exit.keep(win)
    if type(win) ~= "table" or not Exit.keepOn() then return false end
    return win.joypadData ~= nil or win.exitNoRoom == true
end

function Exit.restore(list, slots)
    local leave = Exit.held
    if type(list) ~= "table" or leave == nil then return list end
    local at = math.min(#list + 1, math.max(1, tonumber(slots) or 4))
    table.insert(list, at, leave)
    return list
end

function Exit.noRoom(win)
    if type(win) ~= "table" or win.exitNoRoom == true or not Exit.keepOn() then return end
    win.exitNoRoom, win.exitRebuild = true, true
end

function Exit.tick(win)
    if type(win) ~= "table" or win.exitRebuild ~= true then return end
    win.exitRebuild = nil
    if type(win.refreshChoices) == "function" then win:refreshChoices() end
end

function Exit.plates(leadX, hgap, tagH, width, height)
    local pad = math.floor(hgap / 2)
    local split = math.max(0, math.min(leadX - pad, width))
    return { x = 0, y = 0, w = split, h = tagH }, { x = split, y = 0, w = math.max(0, width - split), h = height }
end

function Exit.captionTop(top, h, sh, hotbar, reserve)
    local limit
    if hotbar ~= nil then limit = hotbar.y - h - 6 else limit = sh - h - reserve end
    if top > limit then return limit end
    return top
end

function Exit.hintFits(x, total, width, startX)
    return x >= startX and x + total <= width
end

return Exit

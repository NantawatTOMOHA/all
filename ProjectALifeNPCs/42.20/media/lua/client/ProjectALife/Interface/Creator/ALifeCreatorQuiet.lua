require "ProjectALife/Interface/Creator/ALifeCreatorCore"
require "ProjectALife/Interface/Creator/ALifeCreatorUx"
require "ProjectALife/Interface/Creator/ALifeCreatorDense"
require "ProjectALife/Interface/ALifeMenuQuiet"
require "ProjectALife/Core/ALifeText"

ProjectALife = ProjectALife or {}

local Creator = ProjectALife.CreatorScreen
local Ux = Creator.ux

local Hook = { opening = false }
Creator.quiet = Hook

function Hook.module()
    return ProjectALife.MenuQuiet
end

function Hook.alive()
    return Creator.window ~= nil
end

function Hook.label()
    local quiet = Hook.module()
    if quiet ~= nil and quiet.isMuted() then return ProjectALife.Text.ui("MUSIC: MUTED") end
    return ProjectALife.Text.ui("MUSIC: ON")
end

function Hook.refresh()
    local window = Creator.window
    local button = window ~= nil and window.uxMusicButton or nil
    if button == nil then return end
    local label = Hook.label()
    button.fullTitle = label
    if type(button.setTitle) == "function" then button:setTitle(label) else button.title = label end
end

function Hook.toggle()
    local quiet = Hook.module()
    if quiet ~= nil then pcall(quiet.toggle) end
    Hook.refresh()
end

function Hook.acquire()
    local quiet = Hook.module()
    if quiet == nil or not quiet.enabled() or Creator.window == nil then return false end
    quiet.acquire("creator", Hook.alive)
    Hook.refresh()
    return true
end

function Hook.release()
    local quiet = Hook.module()
    if quiet ~= nil then quiet.release("creator") end
end

Hook.priorOpen = Creator.open
Hook.priorClose = Creator.close

function Creator.open(...)
    Hook.opening = true
    local ok, result = pcall(Hook.priorOpen, ...)
    Hook.opening = false
    if not ok then
        pcall(Hook.release)
        error(result, 0)
    end
    if Creator.window ~= nil then
        pcall(Hook.acquire)
    else
        pcall(Hook.release)
    end
    return result
end

function Creator.close(...)
    local result = Hook.priorClose(...)
    if Creator.window == nil and not Hook.opening then pcall(Hook.release) end
    return result
end

function Ux.installQuiet(window)
    local quiet = Hook.module()
    if quiet == nil or not quiet.enabled() then return end
    local anchor = window.uxSaveButton
    if anchor == nil then return end
    local px = Creator.px
    local width = px(120)
    local x = anchor.x - px(8) - width
    if x < px(200) then return end
    local button = Creator.addButton(window, x, anchor.y, width, Hook.label(), function() Hook.toggle() end)
    Creator.addTooltip(button, ProjectALife.Text.ui("Menu music is muted while the Creator is open. Click to hear it again"))
    window.uxMusicButton = button
    local strip = window.uxStrip
    if strip ~= nil and strip.x + strip.width > x - px(8) then strip:setWidth(math.max(px(120), x - px(8) - strip.x)) end
end

local stages = Ux.stages
table.insert(stages, #stages, "installQuiet")

return Hook

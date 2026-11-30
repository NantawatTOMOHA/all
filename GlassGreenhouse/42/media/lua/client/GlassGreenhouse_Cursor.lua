-- The build window closes when the player chooses to build (with the 3D view's mods), and closing it clears the cursor.
-- For our parts the cursor stays. Without the window nothing refreshes the cursor's materials or lifts the block it
-- sets after each placement, so this does what ISBuildPanel does. Right click or Esc cancels.

require "GlassGreenhouse"

local REFRESH_MS = 500

local detached = nil
local nextRefresh = 0

local function drop(cursor, playerNum)
    if detached == cursor then detached = nil end
    if getCell():getDrag(playerNum) == cursor then getCell():setDrag(nil, playerNum) end
end

local function refresh()
    if not detached then return end
    local player = getPlayer()
    if not player or getCell():getDrag(player:getPlayerNum()) ~= detached then
        detached = nil
        return
    end
    local now = getTimestampMs()
    if now < nextRefresh then return end
    nextRefresh = now + REFRESH_MS
    local logic = detached.buildPanelLogic
    if logic then
        logic:setContainers(ISInventoryPaneContextMenu.getContainers(player))
        if not logic:isCraftActionInProgress() then logic:autoPopulateInputs() end
        detached.blockBuild = not (player:isBuildCheat() or logic:canPerformCurrentRecipe())
            or logic:isCraftActionInProgress()
    end
end

local function cancel()
    local player = getPlayer()
    if detached and player then drop(detached, player:getPlayerNum()) end
end

Events.OnGameStart.Add(function()
    if not ISBuildPanel or ISBuildPanel.glassGreenhouseWrapped then return end
    ISBuildPanel.glassGreenhouseWrapped = true

    local vanillaClose = ISBuildPanel.OnCloseWindow
    function ISBuildPanel:OnCloseWindow(...)
        local playerNum = self.player:getPlayerNum()
        local cursor = getCell():getDrag(playerNum)
        local result = vanillaClose(self, ...)
        if type(cursor) == "table" and GlassGreenhouse.isOurCursor(cursor) then
            getCell():setDrag(cursor, playerNum)
            detached = cursor
            nextRefresh = 0
        end
        return result
    end

    -- with the 3D view's mouse captured the game's mouse events don't come; Isometric No More reads the button itself
    local wasDown = false
    Events.OnTick.Add(function()
        refresh()
        local native = INMNative
        local down = native and native.buttonDown and native.buttonDown(10001) == true
        if down and not wasDown then cancel() end
        wasDown = down
    end)
    Events.OnRightMouseDown.Add(cancel)
    Events.OnKeyPressed.Add(function(key)
        if key == Keyboard.KEY_ESCAPE then cancel() end
    end)
end)

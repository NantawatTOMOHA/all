--[[
    Stay With Me: Sim Life - her stuff.
      * Favourite her items: right-click something in her inventory > "Favourite (they keep it)".
        Stay With Me already never drops, stores or hands over a favourite - the game just didn't let you mark
        her things. Same again to take the star off.
      * No chat box popping up: when a line of theirs can't show over their head (in the car, out of sight),
        their mod opened the chat window. Now the line shows as a little note over you instead.
]]
SWMHerStuff = SWMHerStuff or {}
local H = SWMHerStuff
local function log(m) print("[SWMHerStuff] " .. tostring(m)) end

-- ------------------------------------------------------------- favourites
local function herInv()
    local inv = nil
    pcall(function() if Bridge and Bridge.alive and Bridge.alive() and Bridge.body then inv = Bridge.body:getInventory() end end)
    return inv
end
local function isHers(item, inv)
    local yes = false
    pcall(function()
        local c = item:getContainer()
        if not c then return end
        yes = c == inv or c:getOutermostContainer() == inv
        if not yes then
            local parent = c:getContainingItem() and c:getContainingItem():getContainer()
            yes = parent == inv
        end
    end)
    return yes
end
local function flatten(items)
    local out = {}
    for _, v in ipairs(items or {}) do
        if instanceof(v, "InventoryItem") then out[#out + 1] = v
        elseif type(v) == "table" and v.items then
            for i = 1, #v.items do if instanceof(v.items[i], "InventoryItem") then out[#out + 1] = v.items[i] end end
        end
    end
    return out
end
local function refresh(playerNum)
    pcall(function() ISInventoryPage.dirtyUI() end)
    pcall(function() getPlayerLoot(playerNum):refreshBackpacks() end)
    pcall(function() getPlayerInventory(playerNum):refreshBackpacks() end)
end
Events.OnFillInventoryObjectContextMenu.Add(function(playerNum, context, items)
    local inv = herInv() if not inv then return end
    local list = flatten(items)
    local mine = {}
    -- (a stack shows the first item twice: count each once)
    local seen = {}
    for _, it in ipairs(list) do
        if not seen[it] and isHers(it, inv) then seen[it] = true mine[#mine + 1] = it end
    end
    if #mine == 0 then return end
    local allFav = true
    for _, it in ipairs(mine) do
        local f = false pcall(function() f = it:isFavorite() end)
        if not f then allFav = false end
    end
    local text = allFav and "Unfavourite (they can drop it again)" or "Favourite (they keep it)"
    context:addOption(text, nil, function()
        for _, it in ipairs(mine) do pcall(function() it:setFavorite(not allFav) end) end
        refresh(playerNum)
        log((allFav and "unfavourited " or "favourited ") .. #mine .. " of her items")
    end)
end)

-- ------------------------------------------------------------- no chat box popping up
local function hook()
    if not (BridgeChat and BridgeChat.show) or H.chatHooked then return end
    H.chatHooked = true
    BridgeChat.show = function()
        local text = Bridge and Bridge.lastSpokeText or nil
        if not text or text == "" then return false end
        pcall(function()
            local name = (Bridge.companionName and Bridge.companionName()) or "Them"
            getPlayer():setHaloNote(name .. ": " .. tostring(text), 242, 140, 191, 400)
        end)
        return true
    end
    log("their lines show over you instead of opening the chat box")
end
Events.OnGameStart.Add(hook)
hook()

log("ready")

local function add(page)
    local playerObj = getSpecificPlayer(page.player)
    local here = playerObj and playerObj:getCurrentSquare()
    if not here then return end
    local list = RealLimbs_dyingLoot(playerObj)
    if not list then return end
    local i = 1
    local z = list[i]
    while z do
        local sq = z:getCurrentSquare()
        if sq and (sq == here or here:canReachTo(sq)) then
            local inv = z:getInventory()
            local title = getTextOrNull("IGUI_ContainerTitle_" .. inv:getType()) or getText("IGUI_ContainerTitle_inventorymale")
            page:addContainerButton(inv, nil, title, title)
        end
        i = i + 1
        z = list[i]
    end
end

local function addDying(page, state)
    if state == "beforeFloor" and not page.onCharacter and RealLimbs_dyingLoot then pcall(add, page) end
end

Events.OnRefreshInventoryWindowContainers.Add(addDying)


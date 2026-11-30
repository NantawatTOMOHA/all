require "ProjectALife/Shells/ALifeItemUses"
ProjectALife = ProjectALife or {}
local R = { recent = {}, order = {}, cursors = {}, sentAt = {} }
ProjectALife.CorpseItemRepair = R

function R.refresh(page, phase)
    if phase ~= "end" or type(page) ~= "table" or type(page.backpacks) ~= "table" then return end
    local count = #page.backpacks
    if count == 0 then return end
    local playerIndex = tonumber(page.player) or 0
    if playerIndex ~= playerIndex or playerIndex < 0 or playerIndex > 3 or playerIndex ~= math.floor(playerIndex) then playerIndex = 0 end
    local client = type(isClient) == "function" and isClient()
    local now = type(getTimestampMs) == "function" and getTimestampMs() or os.time() * 1000
    local sentAt = R.sentAt[playerIndex]
    if client and sentAt ~= nil and now >= sentAt and now - sentAt < 250 then return end
    local start = (R.cursors[playerIndex] or 1) - 1
    for offset = 1, math.min(count, 16) do
        local index = (start + offset - 1) % count + 1
        R.cursors[playerIndex] = index % count + 1
        local container = page.backpacks[index].inventory
        local parent = container ~= nil and container:getParent() or nil
        if parent ~= nil and type(instanceof) == "function" and instanceof(parent, "IsoDeadBody") and ProjectALife.ItemUses.bodyOwned(parent) then
            if client then
                local square, uid = parent:getSquare(), ProjectALife.ItemUses.bodyUid(parent)
                local key = square ~= nil and tostring(uid) .. "@" .. square:getX() .. ":" .. square:getY() .. ":" .. square:getZ() or nil
                local last = key ~= nil and R.recent[key] or nil
                if square ~= nil and (last == nil or now < last or now - last >= 1000) and type(sendClientCommand) == "function" then
                    ProjectALife.ItemUses.keep(R.recent, R.order, key, now, 128)
                    R.sentAt[playerIndex] = now
                    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(playerIndex) or nil
                    if player ~= nil then sendClientCommand(player, "ProjectALifeItemUses", "repairCorpse",
                        { x = square:getX(), y = square:getY(), z = square:getZ(), bodyUid = uid })
                    else sendClientCommand("ProjectALifeItemUses", "repairCorpse",
                        { x = square:getX(), y = square:getY(), z = square:getZ(), bodyUid = uid }) end
                    return
                end
            else ProjectALife.ItemUses.container(container) end
        end
    end
end

if Events ~= nil and Events.OnRefreshInventoryWindowContainers ~= nil then
    Events.OnRefreshInventoryWindowContainers.Add(R.refresh)
end
return R

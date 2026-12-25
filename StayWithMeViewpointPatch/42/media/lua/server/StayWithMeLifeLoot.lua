-- [B42] Viewpoint Stay With Me: Sim Life - Surprise boxes in loot.
-- Runs where containers are filled (the server in multiplayer, the game in single player).
-- Who may pick them up / open them is checked per player on their side (one box, one person).
Events.OnFillContainer.Add(function(roomName, containerType, container)
    local mode, chance = 1, 3
    pcall(function()
        mode = SandboxVars.SWMLife.MeetMode or 1
        chance = SandboxVars.SWMLife.LootChance or 3
    end)
    if mode ~= 3 then return end
    if ZombRand(1000) >= chance then return end
    pcall(function()
        container:AddItem(ZombRand(2) == 0 and "SWMLife.FriendBox" or "SWMLife.FriendBottle")
    end)
end)

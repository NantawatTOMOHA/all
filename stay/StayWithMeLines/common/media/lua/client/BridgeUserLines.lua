local function load()
    if BridgeSpeech ~= nil and type(BridgeSpeech.loadUserOverrides) == "function" then
        BridgeSpeech.loadUserOverrides("StayWithMeLines/IG_UI.json")
    end
end

Events.OnGameStart.Add(load)

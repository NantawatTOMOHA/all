local MODULE = "RPGSkillTree"

local function dbg(tag, msg)
    print("[" .. tostring(tag) .. "][Client] " .. tostring(msg))
end

Events.OnServerCommand.Add(function(module, command, args)
    if module ~= MODULE then return end

    local pl = getSpecificPlayer(0)
    if not pl or (pl.isDead and pl:isDead()) then return end

    local text = args and args.text
    -- The server sends a key so each player sees the message in THEIR language.
    local key = args and args.textKey
    if type(key) == "string" and key:match("^UI_RPG_Randombox_[%w_]+$") and getText then
        local translated = getText(key)
        if translated and translated ~= key then text = translated end
    end
    if type(text) ~= "string" or text == "" then return end
    text = require("PRPGE_SayText").T(text)   -- v0.10.100: in this player's language

    -- ✅ Randombox
    if command == "RandomboxSay" then
        dbg("RPG Randombox Say", "Say: " .. text)
        if pl.Say then pl:Say(text) end
        return
    end

    -- ✅ MemoryStone
    if command == "MemoryStoneSay" then
        dbg("RPG MemoryStone Say", "Say: " .. text)
        if pl.Say then pl:Say(text) end
        return
    end
end)

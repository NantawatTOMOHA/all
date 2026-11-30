ProjectALife = ProjectALife or {}

local Keys = { section = "[ProjectALife]" }
ProjectALife.UI2Keys = Keys

function Keys.register(name, default)
    if type(keyBinding) ~= "table" or type(Keyboard) ~= "table" then return false end
    local code = default or Keyboard.KEY_NONE
    if code == nil then return false end
    local header = nil
    for index, bind in ipairs(keyBinding) do
        if bind.value == name then return true end
        if bind.value == Keys.section then header = index end
    end
    local entry = { value = name, key = code }
    if header == nil then
        table.insert(keyBinding, { value = Keys.section })
        table.insert(keyBinding, entry)
        return true
    end
    local at = header + 1
    while keyBinding[at] ~= nil and string.sub(tostring(keyBinding[at].value), 1, 1) ~= "[" do at = at + 1 end
    table.insert(keyBinding, at, entry)
    return true
end

function Keys.registered(name)
    if type(keyBinding) ~= "table" then return false end
    for _, bind in ipairs(keyBinding) do
        if bind.value == name then return true end
    end
    return false
end

function Keys.code(name)
    if type(getCore) ~= "function" then return nil end
    local core = getCore()
    if core == nil or type(core.getKey) ~= "function" then return nil end
    local code = core:getKey(name)
    if type(code) ~= "number" or code == 0 then return nil end
    return code
end

function Keys.label(name, fallback)
    local code = Keys.code(name)
    if code ~= nil and code >= 10000 then
        if type(getKeyName) == "function" then
            local okName, name = pcall(getKeyName, code)
            if okName and type(name) == "string" and name ~= "" then return name end
        end
        return "Mouse " .. tostring(code - 10000)
    end
    if code ~= nil and code > 0 and code < 256 and type(Keyboard) == "table" and type(Keyboard.getKeyName) == "function" then
        local ok, label = pcall(Keyboard.getKeyName, code)
        if ok and type(label) == "string" and label ~= "" then return label end
    end
    return fallback
end

function Keys.pressed(name, key)
    if key == nil or key == 0 or type(getCore) ~= "function" then return false end
    local core = getCore()
    if core == nil or type(core.isKey) ~= "function" then return false end
    return core:isKey(name, key) == true
end

function Keys.fixOn()
    local E = ProjectALife.Experiments
    return E == nil or type(E.enabled) ~= "function" or E.enabled("talk_keys_fix") == true
end

function Keys.hold(win, key)
    if win == nil or key == nil or not Keys.fixOn() then return false end
    win.heldKeys = win.heldKeys or {}
    win.heldKeys[key] = true
    return true
end

function Keys.drop(win, key)
    if win ~= nil and win.heldKeys ~= nil and key ~= nil then win.heldKeys[key] = nil end
end

function Keys.eatHeld(win)
    local held = win ~= nil and win.heldKeys or nil
    if held == nil then return 0 end
    win.heldKeys = nil
    if GameKeyboard == nil or GameKeyboard.eatKeyPress == nil then return 0 end
    local eaten = 0
    for key in pairs(held) do
        if type(isKeyDown) ~= "function" or isKeyDown(key) then
            GameKeyboard.eatKeyPress(key)
            eaten = eaten + 1
        end
    end
    return eaten
end

function Keys.closingEats(closingAt, now, ms)
    if not Keys.fixOn() then return false end
    return closingAt ~= nil and now ~= nil and now - closingAt <= (ms or 1000)
end

return Keys

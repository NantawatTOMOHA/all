--[[
    Stay With Me: Sim Life - their language.
    Sandbox > Sim Life > "Their language": what they say comes out in that language
    (Game language = whatever language your game is set to).
    The lines live in media/lua/shared/SWMLang_<CODE>.lua as { ["English line"] = "translated line" }.
    Letters outside plain English are stored as &#N; (so every file stays plain text) and turned back here.
    Lines that change with the game (numbers) are matched with %d. {a|o} picks the word ending for
    a woman or a man (Spanish, Portuguese...). Anything not translated yet stays in English.
]]
SWMLang = SWMLang or {}
local L = SWMLang
L.data = L.data or {}
local function log(m) print("[SWMLang] " .. tostring(m)) end

-- sandbox values: 1 = game language, then these
local CODES = { [2] = "EN", [3] = "ES", [4] = "PTBR", [5] = "RU", [6] = "DE", [7] = "FR", [8] = "PL", [9] = "IT", [10] = "CN" }

-- Options > Mods > Sim Life - Language: change it any time, even on an old save (beats the sandbox setting)
pcall(function()
    if not (PZAPI and PZAPI.ModOptions) then return end
    local opt = PZAPI.ModOptions:create("SimLifeLanguage", "Sim Life - Language")
    if not opt.addComboBox then return end
    L.opt = opt:addComboBox("lang", "Their language", "What the companion talks in. 'Sandbox setting' uses the save's setting.")
    for i, name in ipairs({ "Sandbox setting", "Game language", "English", "Espanol (Spanish)", "Portugues BR (Portuguese)",
                            "Russkiy (Russian)", "Deutsch (German)", "Francais (French)", "Polski (Polish)", "Italiano (Italian)",
                            "Zhongwen (Chinese - needs the game in Chinese for the letters)" }) do
        L.opt:addItem(name, i == 1)
    end
end)

function L.code()
    local o = 1
    if L.opt and L.opt.getValue then pcall(function() o = tonumber(L.opt:getValue()) or 1 end) end
    if o == 2 then local g = "EN" pcall(function() g = tostring(Translator.getLanguage():name()) end) return g end
    if o >= 3 then return CODES[o - 1] or "EN" end
    local v = 1
    pcall(function() v = SandboxVars.SWMLife.Language or 1 end)
    if v ~= 1 then return CODES[v] or "EN" end
    local g = "EN"
    pcall(function() g = tostring(Translator.getLanguage():name()) end)
    return g
end

local function isMan()
    local m = false
    pcall(function() m = BridgeData.genderOf(Bridge.store) == "male" end)
    return m
end

local function decode(s)
    s = s:gsub("&#(%d+);", function(n) return string.char(tonumber(n)) end)
    -- {woman|man} word endings
    local man = isMan()
    s = s:gsub("{([^|{}]*)|([^|{}]*)}", function(f, m) return man and m or f end)
    return s
end

function L.tr(text)
    if type(text) ~= "string" or text == "" then return text end
    local code = L.code()
    if code == "EN" then return text end
    local d = L.data[code]
    if not d then return text end
    local t = d[text]
    if t then
        L.shown = (L.shown or 0) + 1
        if L.shown <= 5 then log("translated: " .. text) end
        return decode(t)
    end
    -- a line with a number in it ("12 so far...")
    local n = text:match("%d+")
    if n then
        local key = text:gsub("%d+", "%%d", 1)
        local t2 = d[key]
        if t2 then
            local out = decode(t2):gsub("%%d", n, 1)
            return out
        end
    end
    return text
end

-- ------------------------------------------------------------- Stay With Me's own lines
-- Their mod speaks through the game's language. When you pick a different language here, we read
-- their own translation file for it (they ship ES, DE, FR, RU, IT) and use that instead.
local THEIRS = {}
local function gameCode() local g = "EN" pcall(function() g = tostring(Translator.getLanguage():name()) end) return g end
local function unesc(v)
    v = v:gsub('\\"', '"'):gsub("\\n", "\n"):gsub("\\\\", "\\")
    return v
end
local function loadTheirs(code)
    if THEIRS[code] ~= nil then return THEIRS[code] end
    THEIRS[code] = false
    for _, path in ipairs({ "media/lua/shared/Translate/" .. code .. "/IG_UI.json",
                            "common/media/lua/shared/Translate/" .. code .. "/IG_UI.json",
                            "../common/media/lua/shared/Translate/" .. code .. "/IG_UI.json" }) do
        local t, n = {}, 0
        pcall(function()
            local r = getModFileReader("Bridge", path, false)
            if not r then return end
            local line = r:readLine()
            while line do
                local k, v = line:match('^%s*"(IGUI_NotAlone_[^"]+)"%s*:%s*"(.*)"%s*,?%s*$')
                if k then t[k] = unesc(v) n = n + 1 end
                line = r:readLine()
            end
            r:close()
        end)
        if n > 0 then THEIRS[code] = t log("their " .. code .. " lines: " .. n .. " (" .. path .. ")") break end
    end
    if not THEIRS[code] then log("no " .. code .. " lines in Stay With Me, theirs stay in the game's language") end
    return THEIRS[code]
end
local function hookTheirText()
    if not (BridgeData and BridgeData.text) or BridgeData.SWMLangHooked then return BridgeData ~= nil end
    BridgeData.SWMLangHooked = true
    local base = BridgeData.text
    BridgeData.text = function(key, a, b)
        local code = L.code()
        if code ~= gameCode() then
            local t = loadTheirs(code)
            if t then
                local full = key
                pcall(function()
                    if BridgeData.GENDERED_KEYS[key] and BridgeData.isMale(Bridge.store) and t["IGUI_NotAlone_" .. key .. "Male"] then
                        full = key .. "Male"
                    end
                end)
                local v = t["IGUI_NotAlone_" .. full]
                if v then
                    if a ~= nil then v = v:gsub("%%1", tostring(a)) end
                    if b ~= nil then v = v:gsub("%%2", tostring(b)) end
                    return v
                end
            end
        end
        return base(key, a, b)
    end
    return true
end

-- Stay With Me also asks the game for text directly in lots of places (their "Coming!" etc.).
-- Catch those too, only for their own keys, only when a different language is picked.
local PRE = "IGUI_NotAlone_"
local function theirs(key)
    if type(key) ~= "string" or key:sub(1, #PRE) ~= PRE then return nil, false end
    local code = L.code()
    if code == gameCode() then return nil, false end
    local t = loadTheirs(code)
    if not t then return nil, false end
    return t[key], true
end
local function fill(v, a, b, c, d)
    if a ~= nil then v = v:gsub("%%1", tostring(a)) end
    if b ~= nil then v = v:gsub("%%2", tostring(b)) end
    if c ~= nil then v = v:gsub("%%3", tostring(c)) end
    if d ~= nil then v = v:gsub("%%4", tostring(d)) end
    return v
end
local function hookGetText()
    if L.gtHooked or not getText then return L.gtHooked end
    L.gtHooked = true
    local baseGT, baseGTN = getText, getTextOrNull
    local newGT = function(key, ...)
        local v = theirs(key)
        if v then return fill(v, ...) end
        return baseGT(key, ...)
    end
    getText = newGT
    pcall(function() _G.getText = newGT end)
    if baseGTN then
        local newGTN = function(key, ...)
            local v, have = theirs(key)
            if v then return fill(v, ...) end
            if have then return nil end -- not in that language: let them fall back to the plain line
            return baseGTN(key, ...)
        end
        getTextOrNull = newGTN
        pcall(function() _G.getTextOrNull = newGTN end)
    end
    return true
end

-- their spoken lines ("Follow" -> "Coming!"): swap the key for the chosen language before it's said
local ENTEXT = nil   -- their English line -> its key (for lines that arrive already as English text)
local function enMap()
    if ENTEXT then return ENTEXT end
    ENTEXT = {}
    local en = loadTheirs("EN")
    if en then for k, v in pairs(en) do if not v:find("%%%d") then ENTEXT[v] = k end end end
    return ENTEXT
end
local function hookSpeak()
    if not (Bridge and Bridge.speak and Bridge.speakText) or Bridge.SWMLangSpeak then return Bridge ~= nil end
    Bridge.SWMLangSpeak = true
    local baseSpeak = Bridge.speak
    Bridge.speak = function(key, a, b)
        local v
        pcall(function()
            if BridgeData.isMale(Bridge.store) then v = theirs(PRE .. "SayM_" .. tostring(key)) end
            if not v then v = theirs(PRE .. "Say_" .. tostring(key)) end
        end)
        if v then
            L.spoke = (L.spoke or 0) + 1
            if L.spoke <= 5 then log("their line: " .. tostring(key)) end
            return Bridge.speakText(fill(v, a, b))
        end
        return baseSpeak(key, a, b)
    end
    local baseText = Bridge.speakText
    Bridge.speakText = function(text, ...)
        if type(text) == "string" then
            pcall(function()
                local code = L.code()
                if code ~= gameCode() and code ~= "EN" then
                    local k = enMap()[text]
                    local v = k and theirs(k)
                    if v then text = v end
                end
            end)
        end
        return baseText(text, ...)
    end
    return true
end

-- every line they say goes through here (ours and Stay With Me's own: theirs simply won't be in the list)
local function hook()
    if not (Bridge and Bridge.say) or Bridge.SWMLangHooked then return Bridge ~= nil end
    Bridge.SWMLangHooked = true
    local baseSay = Bridge.say
    Bridge.say = function(text, ...) return baseSay(L.tr(text), ...) end
    if Bridge.carLine then
        local baseCar = Bridge.carLine
        Bridge.carLine = function(text, ...) return baseCar(L.tr(text), ...) end
    end
    log("ready: their lines in " .. tostring(L.code()))
    return true
end
Events.OnGameStart.Add(function()
    -- after the other Sim Life hooks, so this one runs first
    local tries = 0
    local function again()
        tries = tries + 1
        local ok1, ok2, ok3, ok4 = hook(), hookTheirText(), hookGetText(), hookSpeak()
        if (ok1 and ok2 and ok3 and ok4) or tries > 600 then Events.OnTick.Remove(again) end
    end
    Events.OnTick.Add(again)
end)

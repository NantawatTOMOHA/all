-- ProjectALifeJimmy_TH: Thai for text the server words itself.
-- A dedicated server has no translations loaded, so Jimmy (J.loadServerText) reads the English JSON from its own
-- folder and the lines residents say out loud (Announce, ResTalk, ...) come out in English. Notices and window text
-- travel as keys and are already shown in each player's language; this only touches the server's fallback table.
-- Server only: clients and single player use the game's TH translation as usual. Upstream code is not changed.

local TAG = "[Jimmy TH]"
local done = false

local function onServer()
    if type(isServer) ~= "function" then return false end
    local ok, v = pcall(isServer)
    return ok and v == true
end

local function apply()
    if done or not onServer() then return end
    local J = ProjectALifeJimmy
    if type(J) ~= "table" then return end
    if type(ProjectALifeJimmyTH) ~= "table" or type(ProjectALifeJimmyTH.ServerText) ~= "table" then
        local ok, err = pcall(require, "ProjectALifeJimmyTH/ServerText")
        if not ok then print(TAG .. " ServerText failed to load: " .. tostring(err)) return end
    end
    local map = ProjectALifeJimmyTH and ProjectALifeJimmyTH.ServerText
    if type(map) ~= "table" then print(TAG .. " no ServerText table") return end
    -- Read Jimmy's English first, so a key we lack keeps its English instead of showing the raw key.
    if J.serverTextLoaded == nil and type(J.loadServerText) == "function" then pcall(J.loadServerText) end
    J.textFallback = J.textFallback or {}
    local n = 0
    for k, v in pairs(map) do J.textFallback[k] = v n = n + 1 end
    if type(J.textCache) == "table" then for k in pairs(J.textCache) do J.textCache[k] = nil end end
    done = true
    print(string.format("%s server text: %d Thai texts in place of English", TAG, n))
end

apply()
if type(Events) == "table" then
    for _, name in ipairs({ "OnGameBoot", "OnServerStarted", "OnGameStart" }) do
        local ev = Events[name]
        if ev ~= nil and type(ev.Add) == "function" then ev.Add(apply) end
    end
end

require "ProjectALife/Core/ALifeExperiments"
require "ProjectALife/Core/ALifeSafeCall"

ProjectALife = ProjectALife or {}

if ProjectALife.VersionCheck ~= nil then return ProjectALife.VersionCheck end

local Check = {
    metrics = { hellos = 0, answers = 0, mismatches = 0, silent = 0 },
    settings = { startMs = 4000, retryMs = 10000, giveUpMs = 30000, logCap = 24, beat = 60 },
    state = { startAt = nil, sentAt = nil, sends = 0, answered = false, done = false, logs = 0, shown = false, ticks = 0 },
}
ProjectALife.VersionCheck = Check

function Check.on()
    local lab = ProjectALife.Experiments
    return lab ~= nil and type(lab.enabled) == "function" and lab.enabled("mp_version_check") == true
end

function Check.now()
    if type(getTimestampMs) == "function" then return getTimestampMs() end
    return 0
end

function Check.mine()
    local out = { version = "unknown", build = "" }
    local version = ProjectALife.Version
    if type(version) == "table" and type(version.number) == "function" then
        local ok, value = pcall(version.number)
        if ok and value ~= nil then out.version = tostring(value) end
    end
    local catalog = ProjectALife.Catalog
    if type(catalog) == "table" and catalog.BUILD_STAMP ~= nil then out.build = tostring(catalog.BUILD_STAMP) end
    return out
end

function Check.same(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return true end
    if a.build ~= "" and b.build ~= "" and a.build ~= b.build then return false end
    if a.version ~= "unknown" and b.version ~= "unknown" and a.version ~= b.version then return false end
    return true
end

function Check.label(row)
    return tostring(row.version) .. " build " .. tostring(row.build)
end

function Check.say(line)
    local state = Check.state
    if state.logs >= Check.settings.logCap then return end
    state.logs = state.logs + 1
    print("[ALIFE-VERSION] " .. line)
end

function Check.onClientCommand(module, command, player, args)
    if module ~= "ProjectALife" or command ~= "versionHello" then return false end
    if not Check.on() then return true end
    args = type(args) == "table" and args or {}
    local mine = Check.mine()
    local theirs = { version = tostring(args.version or "unknown"), build = tostring(args.build or "") }
    local match = Check.same(mine, theirs)
    Check.metrics.hellos = Check.metrics.hellos + 1
    if not match then Check.metrics.mismatches = Check.metrics.mismatches + 1 end
    local who = "?"
    if player ~= nil and type(player.getUsername) == "function" then who = tostring(player:getUsername()) end
    Check.say("player=" .. who .. " client " .. Check.label(theirs) .. " server " .. Check.label(mine)
        .. (match and " match" or " MISMATCH"))
    if player ~= nil and type(sendServerCommand) == "function" then
        sendServerCommand(player, "ProjectALife", "versionHelloResult", { version = mine.version, build = mine.build, match = match })
    end
    return true
end

function Check.notice(mine, theirs)
    local state = Check.state
    if state.shown then return false end
    state.shown = true
    local compat = ProjectALife.ModCompat
    local dialog = ISModalDialog
    if compat == nil or type(compat.openNotice) ~= "function" or type(dialog) ~= "table" or type(dialog.new) ~= "function" then
        return false
    end
    local text = "Project A-Life: this server runs " .. Check.label(theirs) .. " but your game runs " .. Check.label(mine)
        .. ".\nUpdate the mod on the side that is behind (a server needs a restart after a Workshop update), or NPCs and menus may not work."
    local ok, failure = pcall(compat.openNotice, dialog, text)
    if not ok then print("[ALIFE-VERSION] notice failed: " .. tostring(failure)) end
    return ok
end

function Check.onServerCommand(module, command, args)
    if module ~= "ProjectALife" or command ~= "versionHelloResult" then return false end
    local state = Check.state
    state.answered, state.done = true, true
    Check.metrics.answers = Check.metrics.answers + 1
    args = type(args) == "table" and args or {}
    local theirs = { version = tostring(args.version or "unknown"), build = tostring(args.build or "") }
    local mine = Check.mine()
    if Check.same(mine, theirs) then
        Check.say("client " .. Check.label(mine) .. " matches the server")
        return true
    end
    Check.metrics.mismatches = Check.metrics.mismatches + 1
    Check.say("MISMATCH client " .. Check.label(mine) .. " server " .. Check.label(theirs))
    Check.notice(mine, theirs)
    return true
end

function Check.send()
    local player = type(getSpecificPlayer) == "function" and getSpecificPlayer(0) or nil
    if player == nil or type(sendClientCommand) ~= "function" then return false end
    local mine = Check.mine()
    sendClientCommand(player, "ProjectALife", "versionHello", { version = mine.version, build = mine.build })
    return true
end

function Check.finish()
    Check.state.done = true
    if type(Events) == "table" and Events.OnTick ~= nil and type(Events.OnTick.Remove) == "function" then
        Events.OnTick.Remove(Check.onTick)
    end
    Check.ticking = false
end

function Check.rearm()
    local state = Check.state
    if not state.done then return end
    Check.state = { startAt = nil, sentAt = nil, sends = 0, answered = false, done = false, logs = state.logs, shown = false, ticks = 0 }
    if Check.ticking ~= true and type(Events) == "table" and Events.OnTick ~= nil and type(Events.OnTick.Add) == "function" then
        Events.OnTick.Add(Check.onTick)
        Check.ticking = true
    end
end

function Check.beat()
    local state, set = Check.state, Check.settings
    if state.done then
        Check.finish()
        return
    end
    if not Check.on() or type(isClient) ~= "function" or isClient() ~= true then
        Check.finish()
        return
    end
    local now = Check.now()
    if state.startAt == nil then state.startAt = now end
    local waited = now - state.startAt
    if waited < set.startMs then return end
    if state.sends == 0 or (state.sends == 1 and now - state.sentAt >= set.retryMs) then
        if Check.send() then
            state.sends = state.sends + 1
            state.sentAt = now
        end
        return
    end
    if waited >= set.giveUpMs then
        Check.metrics.silent = Check.metrics.silent + 1
        Check.say("no answer from the server to the version check: it runs an older A-Life build or A-Life did not load there")
        Check.finish()
    end
end

function Check.onTick()
    local state = Check.state
    state.ticks = state.ticks + 1
    if state.ticks < Check.settings.beat then return end
    state.ticks = 0
    Check.beat()
end

function Check.register()
    if Check.registered or type(Events) ~= "table" then return false end
    Check.registered = true
    local safe = ProjectALife.SafeCall
    local function wrap(label, fn)
        if safe ~= nil and type(safe.wrap) == "function" then return safe.wrap(label, fn) end
        return fn
    end
    if Events.OnClientCommand ~= nil and type(Events.OnClientCommand.Add) == "function" then
        Events.OnClientCommand.Add(wrap("OnClientCommand:VersionCheck.onClientCommand", Check.onClientCommand))
    end
    if Events.OnServerCommand ~= nil and type(Events.OnServerCommand.Add) == "function" then
        Events.OnServerCommand.Add(wrap("OnServerCommand:VersionCheck.onServerCommand", Check.onServerCommand))
    end
    if Events.OnTick ~= nil and type(Events.OnTick.Add) == "function" then
        Events.OnTick.Add(Check.onTick)
        Check.ticking = true
    end
    if Events.OnGameStart ~= nil and type(Events.OnGameStart.Add) == "function" then
        Events.OnGameStart.Add(wrap("OnGameStart:VersionCheck.rearm", Check.rearm))
    end
    return true
end

Check.register()

return Check

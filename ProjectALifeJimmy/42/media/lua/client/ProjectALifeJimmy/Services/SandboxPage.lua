-- Our sandbox options on A-Life 1.5's trimmed sandbox screen. A-Life 1.5 cuts the sandbox and server settings screens
-- down to its own picked options (ProjectALife.SandboxSlim, wrapping ServerSettingsScreen.getSandboxSettingsTable, on
-- while its sandbox2_slim experiment is) and takes every option whose name starts with "ALife" for one of its own
-- (SandboxSlim.isAlife). Ours are all "ALifeJimmy.*", so the whole A-Life Jimmy page was swept into its list and
-- dropped as not picked: the options still applied, nobody could see or change them. We tell it ours aren't its own,
-- so our pages stay as the game builds them. A-Life 1.4 has no SandboxSlim: nothing is installed.

require "ProjectALifeJimmy/Core"
local J = ProjectALifeJimmy

local S = { prefix = "ALifeJimmy." }
J.SandboxPage = S

-- Is this sandbox option one of ours?
function S.ours(name)
    return type(name) == "string" and string.sub(name, 1, #S.prefix) == S.prefix
end

function S.isAlifeWrap(original)
    return function(name, ...)
        if S.ours(name) then return false end
        return original(name, ...)
    end
end

-- Put the hook in where A-Life 1.5's trimming is loaded (its client Lua, at boot: the screens open from the main menu,
-- before any game starts, so OnGameStart would be too late). True once it's in.
function S.install()
    if J.resolve("ProjectALife.SandboxSlim.isAlife") == nil then return false end
    return J.wrap("sandbox_page", "ProjectALife.SandboxSlim", "isAlife", S.isAlifeWrap)
end

S.install()
if Events ~= nil and Events.OnGameBoot then Events.OnGameBoot.Add(function() pcall(S.install) end) end
if Events ~= nil and Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(function() pcall(S.install) end) end

return S

-- P16.20 R3: optional external child policy. Never deletes or marks a child dead.
require 'TDDUPCompat/00_Core'
local C=TDDUPCompat
if C.TheodoreSpawnPolicy then return end
local G={}
C.TheodoreSpawnPolicy=G
local function setting(name)
    local s=SandboxVars and SandboxVars.TDDUPCompat
    local v=s and s[name]
    return not (v==false or v==0 or v=='false' or v=='0')
end
function G.providerEnabled()
    return C.isSP() and C.hasMod('Theodore') and setting('TheodoreIntegration') and C.Config.TheodoreFamilyIntegration~=false
end
-- Independent of the provider setting: disabling spawn does not unload Theodore.
function G.blocked()
    if not C.isSP() or not C.hasMod('Theodore') then return false end
    if G.decision~=nil then return G.decision end
    local p=getPlayer and getPlayer()
    if not p then return false end
    local md=C.call(p,'getModData')
    if not md then return false end
    local d=md.Theodore
    -- Fail open on an established child, including an absent/dead child.
    if not setting('SpawnTheodore') and type(d)=='table' and (d.spawned or d.died or d.x or d.riding or d.resting or d.sleeping) then
        G.decision=false
        C.trace('P16.20 R3 Theodore spawn disabled setting ignored: existing child preserved; use a new game')
    else
        G.decision=not setting('SpawnTheodore')
        C.trace('P16.20 R3 Theodore spawn policy: '..(G.decision and 'native-child-only' or 'external child allowed'))
    end
    return G.decision
end
local function install()
    if not C.isSP() or not C.hasMod('Theodore') or not G.blocked() or not Theodore then return end
    -- This exported predicate is consumed by the original local ensureTheodore()
    -- before it reaches any initial spawn or rebuild. No global zombie settings change.
    if type(Theodore.zombiesOff)=='function' and Theodore.zombiesOff~=G.spawnGuard then
        G.originalGuard=Theodore.zombiesOff
        local previous=G.originalGuard
        G.spawnGuard=function(...) if G.blocked() then return true end;return previous(...) end
        Theodore.zombiesOff=G.spawnGuard
        C.trace('P16.20 R3 Theodore original spawn guard installed')
    end
    -- Secondary guard for public spawn requests from the bedtime/vehicle modules.
    if type(Theodore.spawnBodyAt)=='function' and Theodore.spawnBodyAt~=G.publicGuard then
        local original=Theodore.spawnBodyAt
        G.publicGuard=function(...) if G.blocked() then return false end;return original(...) end
        Theodore.spawnBodyAt=G.publicGuard
    end
end
-- Only Theodore-owned panels. Leave all TDDUP and vanilla UI unchanged.
local uiTypes={TheodoreTButton=true,TheodorePanel=true,TheodoreNeedsPanel=true,
    TheodoreRoomButton=true,TheodoreRoomBuilder=true,TheodoreTalkDialog=true,
    TheodoreBirthdayBox=true,TheodoreDrawingViewer=true,TheodoreGameBoard=true,
    TheodoreJokeBox=true,TheodoreJournalReader=true,TheodoreMedicalWindow=true,
    TheodoreProudMoodle=true,TheodoreSpeechLayer=true,TheodoreZzzLayer=true}
local function hookUI()
    if not ISUIElement or type(ISUIElement.addToUIManager)~='function' or G.uiHook then return end
    local original=ISUIElement.addToUIManager
    G.uiHook=function(self,...)
        if self and uiTypes[self.Type] and G.blocked() then
            -- Native code still owns its Lua object, but it is not mounted to the UI.
            return
        end
        return original(self,...)
    end
    ISUIElement.addToUIManager=G.uiHook
end
local function menuFilter(playerNum,context,worldobjects,test)
    if not test and G.blocked() and context and context.removeOptionByName then
        context:removeOptionByName('Theodore')
    end
end
if C.hasMod('Theodore') then
    require 'ISUI/ISUIElement'
    hookUI()
end
if Events and Events.OnGameStart then Events.OnGameStart.Add(function()
    if not C.hasMod('Theodore') or not C.isSP() then return end
    G.blocked(); install(); hookUI()
    -- Register after the native mod has loaded its menu callbacks.
    if Events.OnFillWorldObjectContextMenu and not G.menuRegistered then
        G.menuRegistered=true;Events.OnFillWorldObjectContextMenu.Add(menuFilter)
    end
end) end
-- Retry on early ticks for late-loaded APIs; stop polling once both hooks are installed.
if Events and Events.OnTick then Events.OnTick.Add(function()
    if G.decision==false then return end
    if G.spawnGuard and G.publicGuard and Theodore and Theodore.zombiesOff==G.spawnGuard and Theodore.spawnBodyAt==G.publicGuard then return end
    install()
end) end

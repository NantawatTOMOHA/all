-- Survivor PDA: the key of the admin panel (Options > Key Bindings > Survivor PDA). Shift + F7 by default: the game
-- itself uses no F7 and the Shift keeps it apart from other mods' plain keys. The game checks the Shift itself
-- (Core.isKey); a player can change or clear it in the options like any game key.
local K={NAME='PRPGE_AdminPanel',SECTION='[SurvivorPDA]',DEFAULT=Keyboard.KEY_F7}
local function register()
 if type(keyBinding)~='table' then pcall(require,'keyBinding') end
 if type(keyBinding)~='table' then return false end
 for _,e in ipairs(keyBinding) do if e.value==K.NAME then return true end end
 table.insert(keyBinding,{value=K.SECTION})
 table.insert(keyBinding,{value=K.NAME,key=K.DEFAULT,shift=true})
 return true
end
register()   -- before the options screen reads the list
-- a game whose key file has no entry yet gets the default (a key the player set or cleared is kept)
local function ensure()
 local core=getCore and getCore();if not core then return end
 local ok,b=pcall(function() return core:getKeyBinding(K.NAME) end)
 if ok and b~=nil then return end
 pcall(function() core:addKeyBinding(K.NAME,K.DEFAULT,0,true,false,false) end)
end
function K.Pressed(key)
 local core=getCore and getCore();if not core then return false end
 local ok,hit=pcall(function() return core:isKey(K.NAME,key) end)
 return ok and hit==true
end
local function onKey(key)
 if not K.Pressed(key) then return end
 local ok,A=pcall(require,'PRPGE_AdminConsole');if ok and type(A)=='table' and A.Toggle then A.Toggle(getSpecificPlayer and getSpecificPlayer(0)) end
end
if Events then
 if Events.OnGameBoot then Events.OnGameBoot.Add(ensure) end
 if Events.OnGameStart then Events.OnGameStart.Add(ensure) end
 if Events.OnKeyPressed then Events.OnKeyPressed.Add(onKey) end
end
PRPGE_AdminKey=K
return K

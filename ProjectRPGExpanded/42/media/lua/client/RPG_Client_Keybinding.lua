-- RPG Skill Tree B42.21: native Options > Key Bindings integration.
-- Binding is per-player, not per-world; no third-party ModOptions dependency.
local Bind = {}
Bind.NAME = "RPGSkillTree_ToggleSkillTree"
Bind.DEFAULT = Keyboard.KEY_K
Bind.VAULT_NAME = "RPGSkillTree_ToggleDimensionalVault"
Bind.VAULT_DEFAULT = Keyboard.KEY_F10

local function registerInOptions()
    -- Both shortcuts appear in the native Options > Key Bindings panel.
    if type(keyBinding) ~= "table" then pcall(require, "keyBinding") end
    if type(keyBinding) ~= "table" then return false end

    local section, skillKey, vaultKey = false, false, false
    for _, entry in ipairs(keyBinding) do
        if entry.value == "[RPG Skill Tree]" then section = true end
        if entry.value == Bind.NAME then skillKey = true end
        if entry.value == Bind.VAULT_NAME then vaultKey = true end
    end
    if not section then table.insert(keyBinding, {value="[RPG Skill Tree]"}) end
    if not skillKey then table.insert(keyBinding, {value=Bind.NAME, key=Bind.DEFAULT}) end
    if not vaultKey then table.insert(keyBinding, {value=Bind.VAULT_NAME, key=Bind.VAULT_DEFAULT}) end
    return true
end

local function ensureEngineDefault(name, default)
    local core=getCore and getCore()
    if not core then return false end
    -- Keep user-defined bindings (including keys deliberately set to unbound).
    if core.getKeyBinding then
        local ok,binding=pcall(function() return core:getKeyBinding(name) end)
        if ok and binding~=nil then return true end
    end
    if core.getKey then
        local ok,key=pcall(function() return core:getKey(name) end)
        if ok and type(key)=='number' and key~=0 then return true end
    end
    if core.addKeyBinding then
        local ok=pcall(function() core:addKeyBinding(name,default,0,false,false,false) end)
        return ok
    end
    return false
end

local function matches(name, default, key)
    local core=getCore and getCore()
    if not core then return key==default end
    if not core.getKey then return key==default end
    local ok,assigned=pcall(function() return core:getKey(name) end)
    if not ok then return key==default end
    if assigned==nil or assigned==0 then return false end
    if core.isKey then
        local checked,match=pcall(function() return core:isKey(name,key) end)
        if checked then return match==true end
    end
    return key==assigned
end

function Bind.isToggle(key)
    return matches(Bind.NAME,Bind.DEFAULT,key)
end
function Bind.isVaultToggle(key)
    return matches(Bind.VAULT_NAME,Bind.VAULT_DEFAULT,key)
end

local function initialize()
    registerInOptions()
    ensureEngineDefault(Bind.NAME,Bind.DEFAULT)
    ensureEngineDefault(Bind.VAULT_NAME,Bind.VAULT_DEFAULT)
end

registerInOptions() -- entry available as soon as the key-binding menu is created
if Events and Events.OnGameBoot then Events.OnGameBoot.Add(initialize) end
if Events and Events.OnGameStart then Events.OnGameStart.Add(initialize) end

return Bind

-- TDDUP HF94 R8: experimental pre-world use of our own full creator.
-- No third-party code or assets; single-player only. A lost Lua draft falls
-- back to the original in-world creator rather than spawning an altered NPC.
WolfCompanion = WolfCompanion or {}
local P = WolfCompanion.Pregame or {}
WolfCompanion.Pregame = P
if P.loaded then return end
P.loaded=true
P.version = "HF94-R8-pregame-preview"
local function log(msg) print("[TDDUP R8 Pregame] " .. tostring(msg)) end
local function attempt(fn) local ok,v=pcall(fn); if ok then return v end end
local function worldKey()
    local w = attempt(function() return getWorld():getWorld() end)
    return type(w)=="string" and w or ""
end
local function gateStage()
    local g = TDDUP and TDDUP.MoodArc and TDDUP.MoodArc.StartRadioGate
    if g and g.GetStartStage then return g.GetStartStage() end
end
local function copyTraits()
    local list = getWorld():getLuaTraits()
    local out = {}
    local n = list:size()
    for i=0,n-1 do out[#out+1]=list:get(i) end
    return out
end
local function putTraits(values)
    getWorld():getLuaTraits():clear()
    for _,trait in ipairs(values) do getWorld():addLuaTrait(trait) end
end
local function allowed(owner,button)
    if P.active or P.continuing or P.disabled then return false end
    local ms = MainScreen and MainScreen.instance
    if not ms or ms.createWorld ~= true or ms.inGame == true then return false end
    if owner ~= ms.charCreationMain or not button or button.internal ~= "NEXT" or button.enable == false then return false end
    if isClient and isClient() then return false end
    if isServer and isServer() then return false end
    if attempt(function() return getCore():isChallenge() end)==true then return false end
    if attempt(function() return getCore():getGameMode() end)=="LastStand" then return false end
    -- Two mods must not both intercept the last player-creation button.
    if attempt(function() return getActivatedMods():contains("Bridge") end)==true then return false end
    if worldKey()=="" then return false end
    local stage=gateStage()
    return stage~=nil and stage~="none"
end
local function restoreEditor()
    local state=P.active
    if not state then return nil end
    P.active=nil
    local ui=state.ui
    if ui then
        pcall(function() ui:setVisible(false) end)
        pcall(function() ui:removeFromUIManager() end)
    end
    WolfCompanionCharacterCreation.instance=nil
    WolfCompanionCharacterCreationMain.instance=nil
    WolfCompanionCharacterCreationProfession.instance=nil
    local ms=state.ms
    ms.desc=state.desc
    ms.avatar=state.avatar
    ms.charCreationMain=state.main
    ms.charCreationProfession=state.prof
    CharacterCreationMain.instance=state.mainInstance
    CharacterCreationProfession.instance=state.profInstance
    if state.traits then pcall(putTraits,state.traits) end
    pcall(function() state.owner:setVisible(true,state.owner.joyfocus) end)
    return state
end
function P.cancel(ui)
    if not P.active or P.active.ui~=ui then return false end
    P.profile=nil
    restoreEditor()
    log("returned to player creator")
    return true
end
function P.accept(ui)
    local state=P.active
    if not state or state.ui~=ui then return false end
    local ok,profile=pcall(function()
        ui:initPlayerDesc()
        local desc=MainScreen.instance.desc
        assert(desc and desc~=state.desc,"companion descriptor missing or shared")
        local traits={}
        for _,v in pairs(ui.charCreationProfession.listboxTraitSelected.items) do
            traits[#traits+1]=v.item:getType()
        end
        return {descriptor=desc,traits=traits,world=state.world,stage=state.stage}
    end)
    if not ok then
        log("profile capture failed: "..tostring(profile))
        pcall(function() ui.charCreationMain:setVisible(true,ui.joyfocus) end)
        return false
    end
    restoreEditor()
    P.profile=profile
    P.newWorld=false
    P.continuing=true
    local ran,err=pcall(state.continue,state.owner,state.button,state.x,state.y)
    P.continuing=false
    if not ran then P.profile=nil; log("player creation continuation failed: "..tostring(err)); return false end
    log("profile staged for "..profile.world.." stage="..profile.stage)
    return true
end
function P.intercept(owner,button,x,y,continuation)
    if not allowed(owner,button) then return false end
    local ms=MainScreen.instance
    if not ms.desc then return false end
    local state={ms=ms,desc=ms.desc,avatar=ms.avatar,main=ms.charCreationMain,
        prof=ms.charCreationProfession,mainInstance=CharacterCreationMain.instance,
        profInstance=CharacterCreationProfession.instance,owner=owner,button=button,
        x=x,y=y,continue=continuation,stage=gateStage(),world=worldKey(),traits=attempt(copyTraits)}
    P.profile=nil
    P.active=state
    local ok,err=pcall(function()
        local ui=WolfCompanionCharacterCreation:new(nil,nil,0)
        state.ui=ui
        ui.tddupPregame=true
        ui:initialise()
        ui:addToUIManager()
        -- The original player screen stays intact behind the companion editor.
        owner:setVisible(false)
        ui.charCreationProfession:setVisible(true)
        if ui.charCreationMain.playButton then ui.charCreationMain.playButton:setTitle("Start with companion") end
        pcall(function() ui:bringToTop() end)
    end)
    if not ok then
        restoreEditor()
        log("editor unavailable; using original start flow: "..tostring(err))
        return false
    end
    log("opened companion editor before world loading")
    return true
end
function P.trySpawn()
    local profile=P.profile
    if not profile then return false end
    -- Only the real new-game onboarding may consume this draft, never radio.
    local gate=TDDUP and TDDUP.MoodArc and TDDUP.MoodArc.StartRadioGate
    if gate and gate.pending and gate.pending.kind=="radio" then return false end
    P.profile=nil
    if P.newWorld~=true or profile.world~=worldKey() or profile.stage~=gateStage() then
        log("draft rejected: world or relationship changed; using original creator")
        return false
    end
    local player=getSpecificPlayer(0)
    if not player or WolfCompanion.countCreatedCompanions()>0 then return false end
    local oldTraits=attempt(copyTraits)
    if oldTraits==nil then log("trait snapshot unavailable; using original creator"); return false end
    local oldDesc=attempt(function() return getWorld():getLuaPlayerDesc() end) or player:getDescriptor()
    local ok,member=pcall(function()
        putTraits(profile.traits)
        getWorld():setLuaPlayerDesc(profile.descriptor)
        return WolfCompanion.spawnRecruitDescriptor(profile.descriptor,
            math.floor(player:getX()+1),math.floor(player:getY()),math.floor(player:getZ()),"pregame_accept")
    end)
    local restored,err=pcall(function() getWorld():setLuaPlayerDesc(oldDesc); putTraits(oldTraits) end)
    if not restored then log("player world metadata restore failed: "..tostring(err)) end
    if ok and member then log("staged companion spawned"); return true end
    if WolfCompanion.countCreatedCompanions()>0 then
        log("spawn partially completed; refusing a duplicate creator: "..tostring(member)); return true
    end
    log("staged spawn failed; using original creator: "..tostring(member))
    return false
end
function P.install()
    if P.installed or not CharacterCreationMain or type(CharacterCreationMain.onOptionMouseDown)~="function" then return end
    local original=CharacterCreationMain.onOptionMouseDown
    local function nextAction(owner,button,x,y)
        if P.intercept(owner,button,x,y,original) then return end
        return original(owner,button,x,y)
    end
    CharacterCreationMain.onOptionMouseDown=nextAction
    P.installed=true
    log("menu hook installed; pregame experiment enabled")
end
if Events and Events.OnNewGame then Events.OnNewGame.Add(function() P.newWorld=true end) end
if Events and Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(function()
    P.profile=nil; P.newWorld=false; P.install()
end) end
if Events and Events.OnGameBoot then Events.OnGameBoot.Add(P.install) end
function TDDUP_Pregame_Status()
    log("installed="..tostring(P.installed).." active="..tostring(P.active~=nil).." staged="..tostring(P.profile~=nil).." newWorld="..tostring(P.newWorld))
end
P.install()

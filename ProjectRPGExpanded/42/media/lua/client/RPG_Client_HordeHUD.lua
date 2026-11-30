-- Project RPG | Moveable horde raid HUD. Independent of the existing XP Bar.
-- SP reads the authoritative local world ModData; MP receives server snapshots.
require('ISUI/ISPanel')
local Raid = require('RPG_Shared_HordeRaid')
local Config=require 'RPG_Shared_HUDConfig'
local HUD=require 'RPG_Client_HUDOptions'
local MODULE='RPGSkillTree'
local PREF_KEY='ProjectRPG_HordeHUD_v1'
local WIDTH,HEIGHT=320,60

RPG_HordeHUD=ISPanel:derive('RPG_HordeHUD')
RPG_HordeHUD.instance=nil
HUD.installSkin(RPG_HordeHUD)
local mpState=nil
local synced=false
local requestTicks=0
local lastPlayer=nil
local visiblePreference=true -- default ON, independently of XPBar
local preferences={}
local prefsRevision=nil

local function isMP()
    return type(isMultiplayer)=='function' and isMultiplayer()
end

local function localPlayer()
    return (getSpecificPlayer and getSpecificPlayer(0)) or (getPlayer and getPlayer()) or nil
end

local function dimensions()
    local scale=Config.read('raid',preferences).scale
    return math.floor(WIDTH*scale+0.5),math.max(52,math.floor(HEIGHT*scale+0.5))
end
local function bounds(x,y,w,h)
    local core=getCore and getCore() or nil
    local sw=core and core:getScreenWidth() or 1280
    local sh=core and core:getScreenHeight() or 720
    x=math.max(0,math.min(sw-(w or WIDTH),tonumber(x) or 0))
    y=math.max(0,math.min(sh-(h or HEIGHT),tonumber(y) or 0))
    return math.floor(x),math.floor(y)
end

local function defaultPosition(w,h)
    local core=getCore and getCore() or nil
    local sw=core and core:getScreenWidth() or 1280
    local sh=core and core:getScreenHeight() or 720
    -- Above the vanilla Project RPG XP Bar's bottom-center position.
    w,h=w or WIDTH,h or HEIGHT
    return bounds(math.floor((sw-w)/2),sh-h-78,w,h)
end

local function localPrefs()
    local pl=localPlayer()
    if not pl or not pl.getModData then return nil end
    local md=pl:getModData()
    if not md then return nil end
    if type(md[PREF_KEY])~='table' then md[PREF_KEY]={} end
    return md[PREF_KEY]
end

-- Show/hide is immediate, with each character's preference saved separately.
function RPG_HordeHUD.IsVisible()
    return visiblePreference
end

function RPG_HordeHUD.SetVisible(visible)
    if type(visible)~='boolean' then return false end
    local pl=localPlayer()
    if not pl then return false end
    visiblePreference=visible
    preferences.visible=visible
    if RPG_HordeHUD.instance then
        RPG_HordeHUD.instance:setVisible(visible)
        if visible then HUD.touch(RPG_HordeHUD.instance,5) end
    end
    if isMP() then
        if sendClientCommand then
            sendClientCommand(pl,MODULE,'HordeHUDSave',{visible=visible})
        end
    else
        local prefs=localPrefs()
        if prefs then prefs.visible=visible end
    end
    return true
end
function RPG_HordeHUD:getSettings()
    return Config.read('raid',preferences)
end
function RPG_HordeHUD:saveSettings(patch)
    Config.apply('raid',preferences,patch)
    if Config.finite(patch.x) and Config.finite(patch.y) then
        local w,h=dimensions()
        preferences.x,preferences.y=bounds(patch.x,patch.y,w,h)
        patch.x,patch.y=preferences.x,preferences.y
    end
    if type(patch.visible)=='boolean' then visiblePreference=patch.visible end
    HUD.touch(self,3)
    if isMP() then
        local pl=localPlayer()
        if pl and sendClientCommand then sendClientCommand(pl,MODULE,'HordeHUDSave',patch) end
    else
        local prefs=localPrefs()
        if prefs then
            Config.apply('raid',prefs,patch)
            if patch.x~=nil and patch.y~=nil then prefs.x=patch.x;prefs.y=patch.y end
        end
    end
    return true
end
function RPG_HordeHUD:moveTo(name)
    local w,h=dimensions()
    local dx,dy=defaultPosition(w,h)
    local x,y=HUD.position(name,w,h,dx,dy)
    x,y=bounds(x,y,w,h)
    self:saveSettings({x=x,y=y})
end
function RPG_HordeHUD:resetSettings()
    local defaults=Config.defaults('raid')
    defaults.x,defaults.y=defaultPosition(WIDTH,HEIGHT)
    self:saveSettings(defaults)
end

local function tr(key, fallback)
    if type(getText)~='function' then return fallback end
    local v=getText('UI_RPG_RaidHUD_'..key)
    if not v or v=='UI_RPG_RaidHUD_'..key then return fallback end
    return v
end

local function currentTime()
    return (Raid.worldTime and Raid.worldTime()) or 0
end

local function currentState()
    if isMP() then return mpState end
    local st=Raid.worldState and Raid.worldState() or nil
    if not st then return nil end
    return {
        active=st.active == true, owner=st.owner,
        startsAt=tonumber(st.startsAt) or 0,
        endsAt=tonumber(st.endsAt) or 0,
        nextEligibleAt=tonumber(st.nextEligibleAt) or 0,
        spawned=tonumber(st.spawned) or 0,
        eligibleKillRolls=tonumber(st.eligibleKillRolls) or 0,
        targetCount=tonumber(st.targetCount) or Raid.TOTAL_ZOMBIES,
    }
end

-- Time remaining in *game* time (not real time).
local function timeLabel(hoursLeft)
    local minutes=math.max(0,math.ceil((tonumber(hoursLeft) or 0)*60))
    local h=math.floor(minutes/60)
    local m=minutes%60
    return string.format('%02d:%02d',h,m)
end

local function statusFor(st,now)
    if not st then return tr('Sync','Synchronizing'),0,'--:--',0,0, 'sync' end
    local finish=tonumber(st.endsAt) or 0
    local nextAt=tonumber(st.nextEligibleAt) or 0
    local start=tonumber(st.startsAt) or 0
    if st.active==true and now<finish then
        local duration=math.max(0.00001,finish-start)
        local progress=math.max(0,math.min(1,(now-start)/duration))
        return tr('Active','IN PROGRESS'),progress,timeLabel(finish-now),
               math.max(0,tonumber(st.spawned) or 0),
               math.max(1,tonumber(st.targetCount) or 1), 'active'
    end
    if now<nextAt then
        local duration=math.max(0.00001,nextAt-finish)
        local progress=math.max(0,math.min(1,(now-finish)/duration))
        return tr('Cooldown','COOLDOWN'),progress,timeLabel(nextAt-now),0,0,'cooldown'
    end
    return tr('Ready','READY'),1,'--:--',0,0,'ready'
end
RPG_HordeHUD.statusFor=statusFor

function RPG_HordeHUD:new(x,y)
    local o=ISPanel:new(x,y,WIDTH,HEIGHT)
    setmetatable(o,self)
    self.__index=self
    o.moveWithMouse=true
    o.dragging=false
    o.backgroundColor={r=0.035,g=0.045,b=0.07,a=0}
    o.borderColor={r=0.30,g=0.35,b=0.42,a=0}
    o.lastActivity=HUD.now()
    o.revealUntil=o.lastActivity+5
    return o
end

function RPG_HordeHUD:render()
    ISPanel.render(self)
    local now=currentTime()
    local st=currentState()
    local status,progress,remaining,spawned,total,phase=statusFor(st,now)
    local r,g,b=0.22,0.72,0.45
    if phase=='active' then r,g,b=0.93,0.25,0.24
    elseif phase=='cooldown' then r,g,b=1.0,0.67,0.25
    elseif phase=='sync' then r,g,b=0.52,0.56,0.65 end
    local w,h=self.width,self.height
    if self.collapsed then
        HUD.collapsed(self,'RAID',phase=='cooldown' and remaining or status,r,g,b)
        return
    end
    HUD.background(self,0,0,w,h,0.035,0.045,0.07)
    self:drawRectBorder(0,0,w,h,0.9,0.30,0.35,0.42)
    self:drawRect(8,8,3,17,1,r,g,b)
    self:drawText(w<300 and 'RAID' or 'HORDE RAID',17,6,0.94,0.95,0.98,1,UIFont.Small)
    self:drawText(status,w<300 and 64 or 119,6,r,g,b,1,UIFont.Small)
    if phase=='active' or phase=='cooldown' then
        self:drawTextRight(remaining,w-10,6,1,1,1,1,UIFont.Small)
    end
    local bx,by,bw,bh=9,math.floor(h/2),w-18,math.max(8,math.floor(12*self:getSettings().scale))
    self:drawRect(bx,by,bw,bh,0.9,0.08,0.10,0.14)
    self:drawRect(bx,by,math.floor(bw*progress+0.5),bh,0.98,r,g,b)
    self:drawRectBorder(bx,by,bw,bh,0.75,0.27,0.29,0.34)
    local detail=''
    if phase=='active' then
        detail=tr('Spawned','Spawned')..' '..math.floor(spawned)..' / '..math.floor(total)
        if st.owner and st.owner~='' then detail=detail..' @ '..tostring(st.owner) end
    elseif phase=='cooldown' then
        detail=tr('Next','Next raid in')..' '..remaining
    elseif phase=='ready' then
        detail=tr('Rolls','Raid rolls')..': '..tostring(math.floor(tonumber(st and st.eligibleKillRolls) or 0))
            ..' ('..string.format('%.4f',Raid.chancePercent())..'% / kill)' 
    else
        detail=tr('Sync','Synchronizing')
    end
    -- Long MP owner names may not fit a small HUD; keep text inside this bar.
    self:drawText(HUD.clip(detail,w-20),10,h-17,0.77,0.81,0.86,1,UIFont.Small)
end

function RPG_HordeHUD:onMouseDown(x,y)
    if self.locked then return false end
    -- Keep the compact auto-hidden tab draggable without expanding mid-drag.
    self.dragCollapsed=self.collapsed==true
    self.dragging=true
    self:bringToTop()
    self:setCapture(true)
    return ISPanel.onMouseDown(self,x,y)
end

function RPG_HordeHUD:onMouseUp(x,y)
    ISPanel.onMouseUp(self,x,y)
    if self.dragging then
        self.dragging=false
        self:setCapture(false)
        local w,h=dimensions()
        local offset=self.dragCollapsed and h-24 or 0
        local newX,newY=bounds(self.x,self.y-offset,w,h)
        self:setX(newX)
        self:setY(newY+offset)
        self.dragCollapsed=nil
        self:saveSettings({x=newX,y=newY})
    end
    return true
end
function RPG_HordeHUD:onMouseUpOutside(x,y)
    return self:onMouseUp(x,y)
end
function RPG_HordeHUD:onRightMouseDown(x,y)
    HUD.touch(self,3)
    return true
end
function RPG_HordeHUD:onRightMouseUp(x,y)
    return HUD.openMenu(self,'raid')
end

local function ensureHUD()
    local pl=localPlayer()
    if not pl then return end
    if pl~=lastPlayer then
        lastPlayer=pl
        synced=false
        mpState=nil
        requestTicks=0
        visiblePreference=true
        preferences={};prefsRevision=nil
        if not isMP() then
            local prefs=localPrefs()
            if prefs then preferences=prefs end
            if prefs and type(prefs.visible)=='boolean' then
                visiblePreference=prefs.visible
            end
        end
        if RPG_HordeHUD.instance then
            RPG_HordeHUD.instance:removeFromUIManager()
            RPG_HordeHUD.instance=nil
        end
    end
    if not RPG_HordeHUD.instance then
        local x,y=defaultPosition()
        if not isMP() then
            local cfg=localPrefs()
            if cfg and cfg.x~=nil and cfg.y~=nil then
                local w,h=dimensions();x,y=bounds(cfg.x,cfg.y,w,h)
            end
        end
        local hud=RPG_HordeHUD:new(x,y)
        hud:initialise()
        hud:addToUIManager()
        RPG_HordeHUD.instance=hud
        hud:setVisible(visiblePreference)
    end
    local hud=RPG_HordeHUD.instance
    local settings=hud:getSettings()
    local w,h=dimensions()
    local now=HUD.now()
    local _,_,_,_,_,phase=statusFor(currentState(),currentTime())
    if hud.observedPhase~=phase then
        hud.observedPhase=phase
        HUD.touch(hud,phase=='active' and 5 or 2)
    end
    local interacting,hovered=HUD.isInteracting(hud,now)
    hud.locked=settings.locked
    hud.moveWithMouse=not hud.locked
    hud.collapsed=(hud.dragging and hud.dragCollapsed==true) or
        (not hud.dragging and (settings.autoHide=='fixed' or (not interacting and
        (phase=='ready' and settings.autoHide~='off'
        or phase=='cooldown' and settings.autoHide=='inactive'))))
    HUD.appearance(hud,settings,hovered)
    hud:setWidth(hud.collapsed and math.min(w,180) or w)
    hud:setHeight(hud.collapsed and 24 or h)
    hud:setVisible(visiblePreference)
    if not hud.dragging then
        local x,y=defaultPosition(w,h)
        if preferences.x~=nil and preferences.y~=nil then x,y=bounds(preferences.x,preferences.y,w,h) end
        hud:setX(x);hud:setY(y+(hud.collapsed and h-24 or 0))
    end
    if isMP() and not synced and
        (not pl.getOnlineID or pl:getOnlineID() ~= -1) then
        requestTicks=requestTicks+1
        if requestTicks==1 or requestTicks%180==0 then
            if sendClientCommand then sendClientCommand(pl,MODULE,'HordeHUDRequest',{protocol=1}) end
        end
    end
end

Events.OnServerCommand.Add(function(module,command,args)
    if module~=MODULE or command~='HordeHUDState' or type(args)~='table' then return end
    -- Only the server is authoritative for multiplayer raid state.
    mpState={
        active=args.active==true, owner=type(args.owner)=='string' and args.owner or nil,
        startsAt=tonumber(args.startsAt) or 0,
        endsAt=tonumber(args.endsAt) or 0,
        nextEligibleAt=tonumber(args.nextEligibleAt) or 0,
        spawned=tonumber(args.spawned) or 0,
        eligibleKillRolls=tonumber(args.eligibleKillRolls) or 0,
        targetCount=tonumber(args.targetCount) or 1,
    }
    -- Periodic status pushes omit preferences and do not complete join sync.
    if args.hasPrefs then synced=true end
    local revision=tonumber(args.hudPrefsRevision)
    if args.hasPrefs and (not revision or not prefsRevision or revision>prefsRevision) then
        if revision then prefsRevision=revision end
        Config.apply('raid',preferences,args.hudPrefs)
        if type(args.visible)=='boolean' then
            visiblePreference=args.visible;preferences.visible=args.visible
        end
        if Config.finite(args.x) and Config.finite(args.y) then preferences.x=args.x;preferences.y=args.y end
    end
end)
-- Survivor PDA 1.0.4: hidden under the player card (PRPGE_StandaloneHUD) this bar is never drawn: updated twice a
-- second instead of every tick, except while a multiplayer client still waits for its first state.
local hordeTicks=0
require('PRPGE_Tick').Add(function()
    if RPG_HordeHUD._PRPGE_CARD_44 and RPG_HordeHUD.instance and (synced or not isMP()) then
        hordeTicks=hordeTicks+1
        if hordeTicks<30 then return end
    end
    hordeTicks=0
    ensureHUD()
end)
return true

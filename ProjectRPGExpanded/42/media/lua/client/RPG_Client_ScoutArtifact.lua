-- Project RPG 1.10.00 WIP: Mythic Scout Artifact radar, Build 42.21.
-- A successful kill pulse exposes nearby LOADED zombies on the local client's
-- radar; no expensive permanent scan, no map edits, no server-side zombie dump.
require('ISUI/ISPanel')
local Scout=require('RPG_Shared_ScoutArtifact')

local Radar=ISPanel:derive('RPG_ScoutArtifactRadar')
Radar.instance=nil
local pulseEndsAt=0
local points={}
local nearbyCount=0
local tickCount=0
local previousPlayer=nil
local previousKillCount=nil

local function nowMs()
    if type(getTimestampMs)=='function' then return getTimestampMs() end
    if os and os.time then return os.time()*1000 end
    return 0
end

local function currentPlayer()
    return (getSpecificPlayer and getSpecificPlayer(0)) or
           (getPlayer and getPlayer()) or nil
end

-- Saved per character: SP persists in player modData; MP is also stored server-side.
local RADAR_POSITION_KEY='ProjectRPG_ScoutRadarPosition_v1'
local RADAR_WIDTH,RADAR_HEIGHT=232,258
local rememberedPosition=nil
local movedThisSession=false

local function validCoordinate(value)
    local n=tonumber(value)
    return n and n==n and n>=0 and n<=65535
end

local function screenPosition(x,y)
    if not validCoordinate(x) or not validCoordinate(y) then return nil end
    local core=getCore and getCore() or nil
    local sw=core and core.getScreenWidth and core:getScreenWidth() or 1280
    local sh=core and core.getScreenHeight and core:getScreenHeight() or 720
    local mx=math.max(0,sw-RADAR_WIDTH)
    local my=math.max(0,sh-RADAR_HEIGHT)
    return math.floor(math.min(mx,tonumber(x))),math.floor(math.min(my,tonumber(y)))
end

local function readPosition(player)
    if not player or not player.getModData then return nil end
    local md=player:getModData()
    local p=md and md[RADAR_POSITION_KEY] or nil
    if type(p)~='table' then return nil end
    local x,y=screenPosition(p.x,p.y)
    if x==nil then return nil end
    return {x=x,y=y}
end

local function rememberPosition(x,y,fromUser)
    x,y=screenPosition(x,y)
    if x==nil then return end
    rememberedPosition={x=x,y=y}
    if fromUser then movedThisSession=true end
    local player=currentPlayer()
    if player and player.getModData then
        local md=player:getModData()
        if md then md[RADAR_POSITION_KEY]={x=x,y=y} end
    end
    if fromUser and player and type(isMultiplayer)=='function' and isMultiplayer() and sendClientCommand then
        sendClientCommand(player,Scout.MODULE,'SaveRadarPosition',{x=x,y=y})
    end
    return x,y
end


local function isSP()
    return type(isMultiplayer)=='function' and not isMultiplayer()
end

local function tr(key,fallback)
    if type(getText)~='function' then return fallback end
    local str=getText(key)
    if str and str~=key then return str end
    return fallback
end

function Radar:new(x,y)
    local o=ISPanel.new(self,x,y,RADAR_WIDTH,RADAR_HEIGHT)
    o.background=false
    o.borderColor={r=0,g=0,b=0,a=0}
    o.moveWithMouse=true
    return o
end

-- ISPanel.moveWithMouse handles the drag. Keep its final coordinates when released.
function Radar:onMouseUp(x,y)
    ISPanel.onMouseUp(self,x,y)
    local savedX,savedY=rememberPosition(self.x,self.y,true)
    if savedX~=nil then
        self:setX(savedX)
        self:setY(savedY)
    end
    return true
end

function Radar:onMouseUpOutside(x,y)
    return self:onMouseUp(x,y)
end

function Radar:prerender()
    -- Draw a fixed, lightweight 2D radar, independent of world-screen projection.
    local w,h=self.width,self.height
    self:drawRect(0,0,w,h,0.84,0.035,0.045,0.070)
    self:drawRectBorder(0,0,w,h,0.92,0.94,0.23,0.30)
    self:drawRect(0,0,w,4,1,1.0,0.20,0.24)
    self:drawText(tr('UI_RPG_Scout_Title','MYTHIC SCAN'),12,10,1.0,0.40,0.44,1,UIFont.Small)
    local secs=math.max(0,math.ceil((pulseEndsAt-nowMs())/1000))
    self:drawText(string.format('%ds  |  %d',secs,nearbyCount),w-91,10,1,0.92,0.83,1,UIFont.Small)
    local cx,cy=116,128
    local radius=88
    self:drawRect(cx-radius,cy,2*radius,1,0.30,0.70,0.55,0.60)
    self:drawRect(cx,cy-radius,1,2*radius,0.30,0.70,0.55,0.60)
    self:drawRectBorder(cx-radius,cy-radius,2*radius,2*radius,0.72,0.70,0.29,0.34)
    self:drawRectBorder(cx-radius/2,cy-radius/2,radius,radius,0.35,0.50,0.26,0.32)
    self:drawRect(cx-3,cy-3,7,7,1,0.20,0.95,0.95)
    for i=1,#points do
        local p=points[i]
        local x=cx+(p.dx/Scout.RADIUS)*radius
        local y=cy+(p.dy/Scout.RADIUS)*radius
        self:drawRect(x-2,y-2,5,5,0.96,1.0,0.23,0.30)
    end
    self:drawText(tr('UI_RPG_Scout_Footer','Nearby zombies')..'  |  '..Scout.RADIUS..' tiles',12,h-23,0.86,0.91,0.95,1,UIFont.Small)
end

local function ensureRadar()
    if Radar.instance then return end
    if not getCore then return end
    local core=getCore()
    local width=core and core.getScreenWidth and core:getScreenWidth() or 1280
    local x,y=math.max(8,width-246),105
    local p=rememberedPosition or readPosition(currentPlayer())
    if p then
        local px,py=screenPosition(p.x,p.y)
        if px~=nil then x,y=px,py end
    end
    local o=Radar:new(x,y)
    o:initialise()
    o:instantiate()
    o:addToUIManager()
    Radar.instance=o
end

local function closeRadar()
    if Radar.instance then
        Radar.instance:removeFromUIManager()
        Radar.instance=nil
    end
    points={}
    nearbyCount=0
    pulseEndsAt=0
end

local function startPulse()
    local player=currentPlayer()
    if not player or not Scout.isEquipped(player) then return end
    -- Repeated procs refresh the window, never stack additional scanning loops.
    pulseEndsAt=nowMs()+Scout.DURATION_MS
    ensureRadar()
    if player.Say then
        player:Say(tr('UI_RPG_Scout_Activated','Nearby zombies detected!'))
    end
    tickCount=0
end

local function refreshPoints(player)
    local cell=getCell and getCell() or nil
    local zombies=cell and cell.getZombieList and cell:getZombieList() or nil
    points={}
    nearbyCount=0
    if not zombies or not zombies.size then return end
    local px,py=player:getX(),player:getY()
    local squared=Scout.RADIUS*Scout.RADIUS
    for i=0,zombies:size()-1 do
        local z=zombies:get(i)
        if z and z.getX and z.getY and (not z.isDead or not z:isDead()) and not require('PRPGE_NPCs').IsNPC(z) then   -- 1.0.3: zombies only
            local dx=z:getX()-px
            local dy=z:getY()-py
            if dx*dx+dy*dy<=squared then
                nearbyCount=nearbyCount+1
                if #points<200 then
                    points[#points+1]={dx=dx,dy=dy}
                end
            end
        end
    end
end

local function pollSingleplayerKills(player)
    if not isSP() or not player.getZombieKills then return end
    local ok,raw=pcall(function() return player:getZombieKills() end)
    if not ok or type(raw)~='number' then return end
    local kills=math.max(0,math.floor(raw))
    if previousKillCount==nil or kills<previousKillCount then
        previousKillCount=kills
        return
    end
    if kills<=previousKillCount then return end
    local gained=kills-previousKillCount
    -- Don't silently discard the 101st kill in a heavy frame.
    local processed=math.min(100,gained)
    previousKillCount=previousKillCount+processed
    if not Scout.isEquipped(player) then return end
    for i=1,require('PRPGE_KillGuard').Seen(player,processed,'sp_scout') do   -- Survivor PDA 1.0.3: only deaths seen
        if Scout.roll() then startPulse() end
    end
end

local function tick()
    tickCount=tickCount+1
    if tickCount%15~=0 then return end
    local player=currentPlayer()
    if player~=previousPlayer then
        closeRadar()
        previousPlayer=player
        previousKillCount=nil
        rememberedPosition=readPosition(player)
        movedThisSession=false
    end
    if not player or (player.isDead and player:isDead()) then
        closeRadar()
        return
    end
    pollSingleplayerKills(player)
    if pulseEndsAt<=0 then return end
    if nowMs()>=pulseEndsAt or not Scout.isEquipped(player) then
        closeRadar()
        return
    end
    ensureRadar()
    refreshPoints(player)
end

local function onServerCommand(module,command,args)
    if module==Scout.MODULE and command=='Pulse' then
        -- Server keeps the authoritative MP position across reconnections.
        -- Never override a position the user already dragged this session.
        if not movedThisSession and type(args)=='table' then
            local px,py=screenPosition(args.radarX,args.radarY)
            if px~=nil then
                rememberPosition(px,py,false)
                if Radar.instance then
                    Radar.instance:setX(px)
                    Radar.instance:setY(py)
                end
            end
        end
        -- Server validates artifact and kill. The client only controls display.
        startPulse()
    end
end

if Events then
    if Events.OnTick then require('PRPGE_Tick').Add(tick,1,'ScoutArtifact') end
    if Events.OnServerCommand then Events.OnServerCommand.Add(onServerCommand) end
end
return true

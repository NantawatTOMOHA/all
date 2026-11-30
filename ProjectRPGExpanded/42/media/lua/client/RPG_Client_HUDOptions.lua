-- Shared XP/Raid HUD presentation helpers. No gameplay commands or tick writes.
require 'ISUI/ISContextMenu'
local Config=require 'RPG_Shared_HUDConfig'
local HUD={}
function HUD.text(key,fallback)
    local name='UI_RPG_HUD_'..key
    local value=getText and getText(name)
    return value and value~=name and value or fallback
end
function HUD.now()
    if getTimestampMs then return getTimestampMs()/1000 end
    if getTimeInMillis then return getTimeInMillis()/1000 end
    return 0
end
function HUD.hovered(bar)
    if not getMouseX or not getMouseY then return false end
    local x,y=getMouseX(),getMouseY()
    local bx,by=bar:getAbsoluteX(),bar:getAbsoluteY()
    return x>=bx and x<bx+bar.width and y>=by and y<by+bar.height
end
function HUD.touch(bar,seconds)
    local now=HUD.now()
    bar.lastActivity=now
    bar.revealUntil=math.max(bar.revealUntil or 0,now+(seconds or 2))
end
function HUD.isInteracting(bar,now)
    local hovered=HUD.hovered(bar)
    local menu=bar.hudContext and bar.hudContext:isVisible()
    if hovered or menu or bar.dragging then HUD.touch(bar) end
    return hovered or menu or bar.dragging or now<(bar.revealUntil or 0),hovered
end
function HUD.appearance(bar,settings,hovered)
    bar.hudOpacity=(settings.hoverBright and hovered) and 1 or settings.opacity
    bar.hudContentOpacity=(settings.hoverBright and hovered) and 1 or settings.contentOpacity
end
-- Only these two HUD classes inherit the alpha wrappers; ISPanel stays intact.
function HUD.installSkin(class)
    function class:drawRect(x,y,w,h,a,r,g,b)
        return ISPanel.drawRect(self,x,y,w,h,a*(self.hudContentOpacity or 1),r,g,b)
    end
    function class:drawRectBorder(x,y,w,h,a,r,g,b)
        return ISPanel.drawRectBorder(self,x,y,w,h,a*(self.hudContentOpacity or 1),r,g,b)
    end
    for _,name in ipairs({'drawText','drawTextRight','drawTextCentre'}) do
        local draw=ISPanel[name]
        class[name]=function(self,text,x,y,r,g,b,a,font)
            return draw(self,text,x,y,r,g,b,a*(self.hudContentOpacity or 1),font)
        end
    end
end
function HUD.background(bar,x,y,w,h,r,g,b,weight)
    return ISPanel.drawRect(bar,x,y,w,h,(bar.hudOpacity or 0.65)*(weight or 1),r,g,b)
end
function HUD.collapsed(bar,title,detail,r,g,b)
    HUD.background(bar,0,0,bar.width,bar.height,0.035,0.045,0.07)
    bar:drawRectBorder(0,0,bar.width,bar.height,0.7,0.30,0.35,0.42)
    bar:drawRect(6,5,3,bar.height-10,1,r,g,b)
    bar:drawText(title,14,3,0.9,0.92,0.95,1,UIFont.Small)
    bar:drawTextRight(detail,bar.width-8,3,r,g,b,1,UIFont.Small)
end
local function check(menu,option,selected)
    option.checkMark=selected==true
end
function HUD.clip(text,width)
    local tm=getTextManager and getTextManager()
    if not tm or not tm.MeasureStringX then return text end
    local clipped=false
    while #text>0 and tm:MeasureStringX(UIFont.Small,text..(clipped and '...' or ''))>width do
        -- Remove one complete UTF-8 character, including Korean player names.
        local at=#text
        while at>1 and text:byte(at)>=128 and text:byte(at)<192 do at=at-1 end
        text=text:sub(1,at-1);clipped=true
    end
    return text..(clipped and '...' or '')
end
local function change(bar,key,value)
    HUD.touch(bar,3)
    bar:saveSettings({[key]=value})
end
local function toggle(bar,key)
    change(bar,key,not bar:getSettings()[key])
end
local function submenu(context,title)
    local option=context:addOption(title,nil,nil)
    local menu=ISContextMenu:getNew(context)
    context:addSubMenu(option,menu)
    return menu
end
local function choices(context,title,bar,key,rows,current)
    local menu=submenu(context,title)
    for _,row in ipairs(rows) do
        local option=menu:addOption(row[2],bar,change,key,row[1])
        check(menu,option,current==row[1])
    end
    return menu
end
function HUD.openMenu(bar,kind)
    HUD.touch(bar,3)
    local player=(getSpecificPlayer and getSpecificPlayer(0)) or (getPlayer and getPlayer())
    local index=player and player.getPlayerNum and player:getPlayerNum() or 0
    local context=ISContextMenu.get(index,getMouseX(),getMouseY())
    bar.hudContext=context
    local settings=bar:getSettings()
    local title=context:addOption(kind=='xp' and 'XP Bar' or 'Raid Bar',nil,nil)
    title.notAvailable=true
    if kind=='xp' and bar.openSkillTree then
        context:addOption(HUD.text('OpenSkillTree','Open Skill Tree'),bar,bar.openSkillTree)
    end
    choices(context,HUD.text('Opacity','Background opacity'),bar,'opacity',{
        {0.25,'25%'},{0.40,'40%'},{0.55,'55%'},{0.65,'65% ('..HUD.text('Default','Default')..')'},
        {0.80,'80%'},{1,'100%'}},settings.opacity)
    choices(context,HUD.text('ContentOpacity','Text / meter opacity'),bar,'contentOpacity',{
        {0.5,'50%'},{0.75,'75%'},{1,'100%'}},settings.contentOpacity)
    choices(context,HUD.text('Size','Size'),bar,'scale',{
        {0.75,'75%'},{1,'100%'},{1.25,'125%'},{1.5,'150%'},{2,'200%'}},settings.scale)
    local rows={{'off',HUD.text('AlwaysShow','Always show')},
        {'fixed',HUD.text('AutoHideFixed','Lock auto-hide (keep small tab)')}}
    if kind=='xp' then
        rows[#rows+1]={'idle',HUD.text('XPIdle','Hide when XP / points are unchanged')}
    else
        rows[#rows+1]={'ready',HUD.text('RaidReady','Hide while waiting for a raid')}
        rows[#rows+1]={'inactive',HUD.text('RaidInactive','Show only during raids')}
    end
    choices(context,HUD.text('AutoHide','Auto hide (small tab remains)'),bar,'autoHide',rows,settings.autoHide)
    if kind=='xp' then
        choices(context,HUD.text('HideDelay','Idle delay'),bar,'hideDelay',{
            {5,'5 '..HUD.text('Seconds','seconds')},{15,'15 '..HUD.text('Seconds','seconds')},
            {30,'30 '..HUD.text('Seconds','seconds')},{60,'60 '..HUD.text('Seconds','seconds')}},settings.hideDelay)
    end
    check(context,context:addOption(HUD.text('Lock','Lock position'),bar,toggle,'locked'),settings.locked)
    check(context,context:addOption(HUD.text('HoverBright','Brighten on mouse hover'),bar,toggle,'hoverBright'),settings.hoverBright)
    local positions=submenu(context,HUD.text('Position','Position'))
    for _,row in ipairs({{'default','DefaultPosition','Default position'},
        {'bottomLeft','BottomLeft','Bottom left'},{'bottomRight','BottomRight','Bottom right'},
        {'topCenter','TopCenter','Top center'}}) do
        positions:addOption(HUD.text(row[2],row[3]),bar,bar.moveTo,row[1])
    end
    context:addOption(HUD.text('Reset','Restore defaults (this bar)'),bar,bar.resetSettings)
    context:addOption(HUD.text('Hide','Hide bar (restore with K > bar ON)'),bar,function(target)
        if kind=='xp' then RPG_XPBar.SetVisible(false) else RPG_HordeHUD.SetVisible(false) end
    end)
    return true
end
function HUD.position(name,w,h,defaultX,defaultY)
    local core=getCore()
    local sw,sh=core:getScreenWidth(),core:getScreenHeight()
    if name=='bottomLeft' then return 10,math.max(0,sh-h-10) end
    if name=='bottomRight' then return math.max(0,sw-w-10),math.max(0,sh-h-10) end
    if name=='topCenter' then return math.max(0,math.floor((sw-w)/2)),10 end
    return defaultX,defaultY
end
return HUD

-- Project RPG 1.00.76: use fixed-width paged module tabs with stronger clipping to prevent overlap on later pages.
-- Only the server validates/mutates multiplayer catalog data.
require 'ISUI/ISPanel'
require 'ISUI/ISButton'
require 'ISUI/ISScrollingListBox'
require 'ISUI/ISTextEntryBox'
local Catalog=require('RPG_Shared_BoxCatalog')
local UI=ISPanel:derive('RPG_BoxAdminUI')
UI.instance=nil
UI.catalog={}
UI.revision=0
local MODULE='RPGSkillTree'
local TIERS={'Normal','Rare','Epic','Legendary','Mythic'}
-- The UI always starts with an original box, even before the server answers.
-- Multiplayer edits are DISABLED until a server-authoritative snapshot arrives.
UI.catalogReady=false
UI.catalogSource='init'
-- Multiplayer permission is authoritative on the server and rechecked each
-- time the skill tree is opened, including after an in-session role change.
UI.permissionKnown=false
UI.adminAllowed=false
UI.permissionRequestSerial=0
local function inMP()
    if type(isClient)=='function' and isClient() then return true end
    if type(isServer)=='function' and isServer() then return true end
    return type(isMultiplayer)=='function' and isMultiplayer() or false
end
local function bootstrapBoxList()
    local fallback=Catalog.defaultBox()
    return fallback and {fallback} or {}
end
local function safeLocalCatalog()
    local ok,rows=pcall(Catalog.list)
    if ok and type(rows)=='table' and #rows>0 then return rows end
    return bootstrapBoxList()
end
local function usableSnapshot(boxes)
    if type(boxes)~='table' then return nil end
    local rows={}
    -- Both number-indexed arrays and numeric-string-keyed Kahlua tables.
    local ordered={}
    for key,box in pairs(boxes) do
        local number=tonumber(key)
        if number and number>=1 and number%1==0 and type(box)=='table' and type(box.id)=='string' then
            ordered[#ordered+1]={number=number,box=box}
        end
    end
    table.sort(ordered,function(a,b) return a.number<b.number end)
    for _,item in ipairs(ordered) do rows[#rows+1]=item.box end
    if #rows==0 then return nil end
    local hasDefault=false
    for _,box in ipairs(rows) do if box.id=='default' then hasDefault=true end end
    if not hasDefault then table.insert(rows,1,Catalog.defaultBox()) end
    return rows
end
-- PRPGE v0.10.52: common white, rare blue, epic purple.
local TIER_COLORS={Normal={0.92,0.92,0.92},Rare={0.33,0.62,1},Epic={0.70,0.38,1},Legendary={1,0.77,0.33},Mythic={1,0.18,0.25}}
local function T(key,fallback)
    local name='UI_RPG_BoxAdmin_'..key
    local value=getText and getText(name)
    return (value and value~=name and value) or fallback
end
-- Do not trust the locally cached access level in MP: it may remain stale
-- after /setaccesslevel promotes or demotes a connected player.
function UI.CanEdit(player)
    if not inMP() then return true end
    return UI.permissionKnown == true and UI.adminAllowed == true
end
function UI.PermissionPending()
    return inMP() and not UI.permissionKnown
end
function UI.RequestPermission(player)
    player=player or (getSpecificPlayer and getSpecificPlayer(0))
    if not inMP() then
        UI.permissionKnown=true;UI.adminAllowed=true
        return true
    end
    -- Invalidate a previous result before requesting a fresh server check.
    UI.permissionKnown=false
    UI.adminAllowed=false
    UI.permissionRequestSerial=UI.permissionRequestSerial+1
    if player and sendClientCommand then
        sendClientCommand(player,MODULE,'BoxAdminPermission',{requestId=UI.permissionRequestSerial})
    end
    return false
end
local function isAdmin(player)
    return UI.CanEdit(player)
end
local function refreshSkillTreeAccess()
    local tree=RPGSkillTreeUI and RPGSkillTreeUI.instance
    if tree and tree.refreshRandomBoxEditorAccess then
        tree:refreshRandomBoxEditorAccess()
    end
end
local function request(player,command,args)
    if not inMP() then
        -- 1.00.78: SP is local; do not depend on server permissions or a
        -- synthetic OnServerCommand acknowledgement to complete a local edit.
        -- Keep the same validation, revision checks and world ModData catalog.
        args=args or {}
        if command=='BoxAdminList' then
            UI.catalog=safeLocalCatalog();UI.catalogSource='singleplayer';UI.catalogReady=true
            UI.revision=Catalog.revision()
        elseif command=='BoxAdminSave' then
            local ok,err=Catalog.save(args.box,args.revision)
            if not ok then
                if UI.instance then
                    UI.instance.pendingSelectId=nil
                    UI.instance.message='ERROR: '..tostring(err)
                end
                return false
            end
            UI.catalog=safeLocalCatalog();UI.revision=Catalog.revision()
        elseif command=='BoxAdminDelete' then
            local ok,err=Catalog.delete(args.id,args.revision)
            if not ok then
                if UI.instance then
                    UI.instance.pendingSelectId=nil
                    UI.instance.message='ERROR: '..tostring(err)
                end
                return false
            end
            UI.catalog=safeLocalCatalog();UI.revision=Catalog.revision()
        elseif command=='BoxAdminGrant' then
            local inv=player and player.getInventory and player:getInventory()
            local box=Catalog.get(args.id)
            if not inv or not box then return false end
            local item=inv:AddItem(Catalog.PHYSICAL)
            if not item then return false end
            Catalog.markItem(item,args.id)
            if UI.instance then UI.instance.message='Granted: '..tostring(box.name) end
            return true
        else
            return false
        end
        UI.catalogReady=true;UI.catalogSource='singleplayer'
        if UI.instance then
            local id=UI.instance.pendingSelectId or UI.instance.savedSelectionId
            local previousTier=UI.instance.currentTier
            UI.instance.pendingSelectId=nil
            UI.instance:refreshBoxes(id)
            UI.instance.currentTier=previousTier or 'Normal'
            UI.instance:refreshRewards()
            UI.instance:refreshBoxButtons()
            if command=='BoxAdminSave' then
                UI.instance.message='Changes saved ('..#UI.catalog..' boxes).'
            elseif command=='BoxAdminDelete' then
                UI.instance.message='Box deleted ('..#UI.catalog..' boxes remain).'
            else
                UI.instance.message='Singleplayer catalog loaded ('..#UI.catalog..' boxes).'
            end
        end
        return true
    elseif sendClientCommand then
        sendClientCommand(player,MODULE,command,args or {})
        return true
    end
    return false
end
local function entry(parent,x,y,w,h,initial)
    local e=ISTextEntryBox:new(initial or '',x,y,w,h)
    e:initialise();e:instantiate()
    -- B42 text entry widgets are partially translucent on some UI themes.
    -- This opaque backing keeps old text from other UI layers from showing through.
    e.background = true
    e.backgroundColor = {r=0.018,g=0.023,b=0.034,a=1}
    e.borderColor = {r=0.36,g=0.40,b=0.49,a=1}
    parent:addChild(e)
    return e
end
local function button(parent,x,y,w,caption,handler)
    local b=ISButton:new(x,y,w,29,caption,parent,handler)
    b:initialise();b:instantiate();parent:addChild(b)
    return b
end
local function clone(box) return Catalog.copyBox(box) end
local function rate(v) return string.format('%.6f',tonumber(v) or 0) end
local function trim(s)
    s=tostring(s or '')
    return s:match('^%s*(.-)%s*$')
end
local function clipped(s,maxWidth)
    if maxWidth<30 then return '' end
    if not getTextManager or not getTextManager() then return tostring(s or '') end
    local tm=getTextManager()
    s=tostring(s or '')
    if not tm.MeasureStringX or tm:MeasureStringX(UIFont.Small,s)<=maxWidth then return s end
    while #s>4 and tm:MeasureStringX(UIFont.Small,s..'...')>maxWidth do s=s:sub(1,-2) end
    return s..'...'
end
local iconCache={}
local function getIcon(fullType)
    if iconCache[fullType]~=nil then return iconCache[fullType] or nil end
    -- Existing Mythic Elixir item icon; do not require the script lookup to
    -- succeed before trying the texture in media/textures.
    if fullType=='RPGSkillTree.MythicElixir' and getTexture then
        local tex=getTexture('Item_RPGMythicElixir')
            or getTexture('media/textures/Item_RPGMythicElixir.png')
        if tex then iconCache[fullType]=tex;return tex end
    end
    local texture
    if getScriptManager and getTexture then
        local ok,icon=pcall(function()
            local it=getScriptManager():FindItem(fullType)
            return it and it:getIcon()
        end)
        if ok and icon and tostring(icon)~='' then
            texture=getTexture('Item_'..tostring(icon))
        end
    end
    -- v0.10.79: items without an Icon field (Build 42 IconsForTexture: tools, knives, axes, bags) use
    -- the full lookup the traders use, so every item shows its icon.
    if not texture and PRPGE_TradersClient and PRPGE_TradersClient.ItemIcon then
        local okT,t=pcall(PRPGE_TradersClient.ItemIcon,fullType);if okT and t then texture=t end
    end
    if texture or fullType~='RPGSkillTree.MythicElixir' then iconCache[fullType]=texture or false end
    return texture
end
local function itemName(fullType)
    if getItemNameFromFullType then
        local ok,name=pcall(getItemNameFromFullType,fullType)
        if ok and type(name)=='string' and name~='' and name~=fullType then return name end
    end
    if getScriptManager then
        local ok,name=pcall(function()
            local it=getScriptManager():FindItem(fullType)
            return it and it:getDisplayName()
        end)
        if ok and type(name)=='string' and name~='' then return name end
    end
    return fullType
end
local function drawListBackdrop(list)
    list:drawRectStatic(0,0,list.width,list.height,1,0.025,0.030,0.045)
    ISScrollingListBox.prerender(list)
end
local function rowBase(list,y,item,alt)
    local height=(item and item.height) or list.itemheight or 27
    if y+list:getYScroll()+height<=0 or y+list:getYScroll()>=list.height then return height,nil end
    local selected=(list.selected==item.index)
    if selected then
        list:drawRect(0,y,list.width,height,1,0.20,0.25,0.35)
        list:drawRect(0,y,4,height,1,0.98,0.75,0.34)
    elseif alt then
        list:drawRect(0,y,list.width,height,1,0.055,0.068,0.094)
    else
        list:drawRect(0,y,list.width,height,1,0.038,0.048,0.069)
    end
    list:drawRect(0,y+height-1,list.width,1,0.65,0.14,0.17,0.22)
    return height,selected
end
function UI.drawBoxRow(list,y,item,alt)
    local height,selected=rowBase(list,y,item,alt)
    if selected~=nil then
        local box=item.item
        local label=box and ((box.name or 'Unnamed')..' ['..(box.id or '?')..']') or item.text
        list:drawText(clipped(label,list.width-26),11,y+5,0.9,0.93,0.99,1,UIFont.Small)
    end
    return y+height
end
local function drawItemIcon(list,fullType,y)
    local tex=getIcon(fullType)
    if tex then list:drawTextureScaledAspect(tex,9,y+3,21,21,1,1,1,1)
    else list:drawRect(11,y+7,15,15,1,0.18,0.23,0.30) end
end
function UI.drawRewardRow(list,y,item,alt)
    local height,selected=rowBase(list,y,item,alt)
    if selected~=nil then
        local row=item.item
        local reward=row and row.reward
        if reward then
            local cw=94
            drawItemIcon(list,reward.type,y)
            local label=string.format('%02d %s',row.sourceIndex,itemName(reward.type))
            list:drawText(clipped(label,list.width-cw-45),36,y+5,0.9,0.93,0.99,1,UIFont.Small)
            list:drawRect(list.width-cw,y,cw-1,height-1,1,selected and 0.20 or 0.055,selected and 0.25 or 0.068,selected and 0.35 or 0.094)
            list:drawText(string.format('%.4f%%',tonumber(reward.chance) or 0),list.width-cw+5,y+5,1,0.81,0.5,1,UIFont.Small)
        end
    end
    return y+height
end
function UI.drawBrowserRow(list,y,item,alt)
    local height,selected=rowBase(list,y,item,alt)
    if selected~=nil then
        local row=item.item
        if row then
            drawItemIcon(list,row.fullType,y)
            list:drawText(clipped(row.name,list.width-50),36,y+2,0.94,0.96,1,1,UIFont.Small)
            list:drawText(clipped(row.fullType,list.width-50),36,y+18,0.61,0.71,0.84,1,UIFont.Small)
        end
    end
    return y+height
end
local allItems=nil
local function loadScriptItems()
    if allItems then return allItems end
    local result,seen={},{}
    if getScriptManager then
        local ok,items=pcall(function() return getScriptManager():getAllItems() end)
        if ok and items then
            local size=(items.size and items:size()) or (type(items)=='table' and #items or 0)
            for i=0,math.min(size,100000)-1 do
                local it=items.get and items:get(i) or items[i+1]
                if it then
                    local okay,ft=pcall(function()
                        if it.getFullName then
                            local n=it:getFullName()
                            if n and n~='' then return n end
                        end
                        return it:getModule():getName()..'.'..it:getName()
                    end)
                    if okay and type(ft)=='string' and ft:match('^[%w_]+%.[%w_]+$') and not seen[ft] then
                        seen[ft]=true
                        local name=itemName(ft)
                        local moduleId=ft:match('^([%w_]+)%.')
                        result[#result+1]={fullType=ft,name=name,module=moduleId,search=(ft..' '..name):lower()}
                    end
                end
            end
        end
    end
    table.sort(result,function(a,b) return a.search<b.search end)
    allItems=result
    return allItems
end
-- Script item module IDs (Base, RPGSkillTree, and any enabled third-party mod)
-- are discovered from the same live ScriptManager list used by the item browser.
local ALL_MODULES='__ALL__'
local function loadedModules()
    local found={}
    for _,item in ipairs(loadScriptItems()) do
        if item.module then found[item.module]=true end
    end
    local modules={ALL_MODULES}
    -- Keep the two most-used tabs in a predictable order, then append mods.
    if found.Base then modules[#modules+1]='Base';found.Base=nil end
    if found.RPGSkillTree then modules[#modules+1]='RPGSkillTree';found.RPGSkillTree=nil end
    local extra={}
    for moduleId in pairs(found) do extra[#extra+1]=moduleId end
    table.sort(extra,function(a,b) return a:lower()<b:lower() end)
    for _,moduleId in ipairs(extra) do modules[#modules+1]=moduleId end
    return modules
end
local function moduleLabel(moduleId)
    if moduleId==ALL_MODULES then return T('ModuleAll','All') end
    return moduleId
end
local function moduleButtonWidth(name)
    local width=#name*7 + 22
    if getTextManager then
        local mgr=getTextManager()
        if mgr and mgr.MeasureStringX then
            local ok,n=pcall(function() return mgr:MeasureStringX(UIFont.Small,name) end)
            if ok and type(n)=='number' then width=n+22 end
        end
    end
    return math.min(166,math.max(55,math.ceil(width)))
end
-- B42 ISButton doesn't clip its caption to the button rectangle. Module
-- names may exceed the capped tab width and bleed across adjacent tabs,
-- especially after clicking the page arrows. Keep the full ID in .internal,
-- but paint only a label that fits with room for its button padding.
local function fitModuleTabTitle(label,width)
    label=tostring(label or '')
    local maxTextWidth=math.max(10,(tonumber(width) or 55)-28)
    local manager=getTextManager and getTextManager()
    local function measure(text)
        if manager and manager.MeasureStringX then
            local ok,n=pcall(function() return manager:MeasureStringX(UIFont.Small,text) end)
            if ok and type(n)=='number' then return n end
        end
        return #text*8
    end
    if measure(label)<=maxTextWidth then return label end
    local dots='...'
    local remaining=math.max(0,maxTextWidth-measure(dots))
    local cut=label
    while #cut>0 and measure(cut)>remaining do
        -- Remove a complete UTF-8 character to avoid broken Korean labels.
        local last=#cut
        while last>1 do
            local b=cut:byte(last)
            if not b or b<128 or b>=192 then break end
            last=last-1
        end
        cut=cut:sub(1,last-1)
    end
    return cut..dots
end
function UI:new(player)
    local core=getCore()
    local sw=core and core:getScreenWidth() or 1440
    local sh=core and core:getScreenHeight() or 900
    local w,h=math.min(1270,sw-20),math.min(810,sh-20)
    local o=ISPanel:new(math.max(0,(sw-w)/2),math.max(0,(sh-h)/2),w,h)
    setmetatable(o,self);self.__index=self
    o.player=player
    o.background=true
    o.backgroundColor={r=0.045,g=0.058,b=0.09,a=0.985}
    o.borderColor={r=0.55,g=0.48,b=0.32,a=1}
    o.moveWithMouse=true
    o.draft=nil;o.boxSelection=-1;o.rewardSelection=-1;o.browserSelection=-1
    o.boxPage=1;o.boxPageSize=1;o.boxRows={};o.catalogRetryTicks=0
    o.savedSelectionId=nil;o.pendingSelectId=nil
    o.currentTier='Normal';o.browserPage=1;o.filteredItems={};o.lastSearch=nil
    o.currentModule=ALL_MODULES;o.lastModule=nil
    o.moduleTabPage=1;o.moduleTabPages={};o.moduleButtons={};o.modules={}
    o.message='Fetching catalog from server...'
    o:initialise()
    return o
end
function UI:createChildren()
    ISPanel.createChildren(self)
    local w,h=self.width,self.height
    local leftW=math.max(206,math.floor(w*0.215))
    local x=leftW+28
    local browserX=math.floor(w*0.645)
    local rw=browserX-x-12
    local browserW=w-browserX-16
    self.editX=x;self.rewardWidth=rw;self.browserX=browserX
    -- Place catalog buttons DIRECTLY on the root editor, not in a nested
    -- ISPanel. Some B42 builds omit the child ISButtons when a nested panel
    -- changes visibility. The root paints the opaque catalog backdrop.
    local boxX,boxY,boxH=15,91,h-272
    self.boxList={x=boxX,y=boxY,width=leftW,height=boxH}
    self.boxPageSize=math.max(1,math.floor((boxH-48)/31))
    for row=1,self.boxPageSize do
        local b=ISButton:new(boxX+5,boxY+5+(row-1)*31,leftW-10,29,'',self,UI.onBoxButton)
        b:initialise();b:instantiate();self:addChild(b)
        b.boxRow=row
        b.background=true
        b.backgroundColor={r=0.065,g=0.078,b=0.11,a=1}
        b.borderColor={r=0.20,g=0.25,b=0.32,a=1}
        b:setVisible(false)
        self.boxRows[row]=b
    end
    local pageY=boxY+boxH-35
    self.boxPrev=ISButton:new(boxX+5,pageY,70,29,'<',self,UI.onBoxPrev)
    self.boxPrev:initialise();self.boxPrev:instantiate();self:addChild(self.boxPrev)
    self.boxNext=ISButton:new(boxX+leftW-75,pageY,70,29,'>',self,UI.onBoxNext)
    self.boxNext:initialise();self.boxNext:instantiate();self:addChild(self.boxNext)
    self.idField=entry(self,x+73,94,rw-76,25,'')
    self.nameField=entry(self,x+73,132,rw-76,25,'')
    self.dropField=entry(self,x+145,170,math.min(134,rw-150),25,'0')
    self.dropField:setVisible(false)   -- 1.0.8: no drop % (the Mystery Box node sets the chance)
    self.tabs={}
    local tabGap=5
    local tabW=math.floor((rw-3*tabGap)/4)
    for i,tier in ipairs(TIERS) do
        local btn=button(self,x+(i-1)*(tabW+tabGap),214,tabW,tier,UI.onTier)
        btn.internal=tier
        self.tabs[tier]=btn
    end
    self.rewardList=ISScrollingListBox:new(x,254,rw,h-440)
    self.rewardList:initialise();self.rewardList:instantiate();self.rewardList.itemheight=28
    self.rewardList.font=UIFont.Small
    self.rewardList.backgroundColor={r=0.025,g=0.030,b=0.045,a=1}
    self.rewardList.textColor={r=0.92,g=0.94,b=0.98,a=1}
    self.rewardList.drawBorder=true;self.rewardList.prerender=drawListBackdrop;self.rewardList.doDrawItem=UI.drawRewardRow
    self.rewardList:setOnMouseDownFunction(self,UI.onSelectReward);self:addChild(self.rewardList)
    local ry=h-164
    self.typeField=entry(self,x+6,ry,rw-130,26,'')
    self.chanceField=entry(self,x+rw-103,ry,103,26,'1')
    local actionGap=6
    local abw=math.floor((rw-2*actionGap)/3)
    button(self,x,ry+38,abw,T('Add','Add reward'),UI.onAddReward)
    button(self,x+abw+actionGap,ry+38,abw,T('Update','Update'),UI.onUpdateReward)
    button(self,x+(abw+actionGap)*2,ry+38,abw,T('Remove','Remove'),UI.onRemoveReward)
    local lx=15;local by=h-166
    local lw=math.floor((leftW-12)/3)
    button(self,lx,by,lw,T('New','New'),UI.onNew)
    button(self,lx+lw+6,by,lw,T('Duplicate','Duplicate'),UI.onDuplicate)
    button(self,lx+(lw+6)*2,by,lw,T('Delete','Delete'),UI.onDelete)
    button(self,lx,by+38,lw,T('Save','Save'),UI.onSave)
    button(self,lx+lw+6,by+38,lw,T('Grant','Give'),UI.onGrant)
    button(self,lx+(lw+6)*2,by+38,lw,T('Refresh','Refresh'),UI.onRefresh)
    button(self,w-112,h-45,94,T('Close','Close'),UI.onClose)
    -- Integrated browser for every currently loaded vanilla/mod script item.
    self.searchField=entry(self,browserX,135,browserW,27,'')
    -- Scrollable rows of real module tabs; no hardcoded third-party mod IDs.
    -- The top of the list moves down without changing its bottom edge.
    self.browserTabWidth=browserW
    self.modules=loadedModules()
    self.modulePrev=button(self,browserX,190,24,'<',UI.onModulePrev)
    self.moduleNext=button(self,browserX+browserW-24,190,24,'>',UI.onModuleNext)
    -- Rebuild module tab buttons per page instead of reusing hidden ones.
    -- This avoids stale ISButton visuals remaining behind the current page.
    self.moduleButtons={}
    self:buildModulePages()
    self:refreshModuleTabs()
    self.browserList=ISScrollingListBox:new(browserX,226,browserW,h-410)
    self.browserList:initialise();self.browserList:instantiate();self.browserList.itemheight=36
    self.browserList.font=UIFont.Small
    self.browserList.backgroundColor={r=0.025,g=0.030,b=0.045,a=1}
    self.browserList.textColor={r=0.92,g=0.94,b=0.98,a=1}
    self.browserList.drawBorder=true;self.browserList.prerender=drawListBackdrop;self.browserList.doDrawItem=UI.drawBrowserRow
    self.browserList:setOnMouseDownFunction(self,UI.onSelectBrowserItem);self:addChild(self.browserList)
    self.browserPrev=button(self,browserX,h-169,79,T('Prev','Prev'),UI.onBrowserPrev)
    self.browserNext=button(self,browserX+browserW-79,h-169,79,T('Next','Next'),UI.onBrowserNext)
    self.browserAdd=button(self,browserX,h-126,browserW,T('AddSelected','Add selected item to tier'),UI.onBrowserAdd)
    self:refreshBoxes()
    self:refreshBrowser(true)
    self:refreshTabs()
end
-- Pagination keeps all enabled modules reachable even with a narrow editor.
-- Each page fits the actual rendered text instead of truncating mod IDs.
function UI:buildModulePages()
    self.moduleTabPages={}
    self.moduleTabsPerPage=5
    local page={}
    for _,moduleId in ipairs(self.modules or {}) do
        page[#page+1]={module=moduleId}
        if #page>=self.moduleTabsPerPage then
            self.moduleTabPages[#self.moduleTabPages+1]=page
            page={}
        end
    end
    if #page>0 then self.moduleTabPages[#self.moduleTabPages+1]=page end
    if #self.moduleTabPages==0 then self.moduleTabPages[1]={{module=ALL_MODULES}} end
    self.moduleTabPage=math.max(1,math.min(self.moduleTabPage or 1,#self.moduleTabPages))
end
local function destroyModuleButtons(self)
    if not self.moduleButtons then self.moduleButtons={} return end
    for i=#self.moduleButtons,1,-1 do
        local btn=self.moduleButtons[i]
        if btn then
            btn:setVisible(false)
            btn:setTitle('')
            btn.internal=nil
            if self.removeChild then pcall(function() self:removeChild(btn) end) end
            if btn.removeFromUIManager then pcall(function() btn:removeFromUIManager() end) end
        end
        self.moduleButtons[i]=nil
    end
    self.moduleButtons={}
end

function UI:refreshModuleTabs()
    if not self.moduleButtons then self.moduleButtons={} end
    local page=self.moduleTabPages and self.moduleTabPages[self.moduleTabPage] or {}
    local gap=5
    local x=(self.browserX or 0)+27
    local available=(self.browserTabWidth or 400)-56
    destroyModuleButtons(self)
    local count=math.max(1,#page)
    local tabWidth=math.floor((available-gap*(count-1))/count)
    if tabWidth < 60 then tabWidth=60 end
    for _,tab in ipairs(page) do
        local btn=button(self,x,190,tabWidth,'',UI.onModuleTab)
        btn.font=UIFont.Small
        btn.internal=tab.module
        btn:setWidth(tabWidth)
        btn:setTitle(fitModuleTabTitle(moduleLabel(tab.module),tabWidth))
        btn.tooltip=moduleLabel(tab.module)
        local selected=tab.module==self.currentModule
        btn.background=true
        btn.backgroundColor=selected and {r=0.20,g=0.27,b=0.39,a=1}
            or {r=0.075,g=0.095,b=0.14,a=1}
        btn.borderColor=selected and {r=1,g=0.76,b=0.33,a=1}
            or {r=0.28,g=0.32,b=0.42,a=1}
        self.moduleButtons[#self.moduleButtons+1]=btn
        x=x+tabWidth+gap
    end
    if self.modulePrev then self.modulePrev.enable=self.moduleTabPage>1 end
    if self.moduleNext then self.moduleNext.enable=self.moduleTabPage<#(self.moduleTabPages or {}) end
end
function UI:onModuleTab(btn)
    if not btn or not btn.internal or btn.internal==self.currentModule then return end
    self.currentModule=btn.internal
    self.browserPage=1
    self:refreshModuleTabs()
    self:refreshBrowser(true)
end
function UI:onModulePrev()
    self.moduleTabPage=math.max(1,(self.moduleTabPage or 1)-1)
    self:refreshModuleTabs()
end
function UI:onModuleNext()
    self.moduleTabPage=math.min(#(self.moduleTabPages or {}),(self.moduleTabPage or 1)+1)
    self:refreshModuleTabs()
end
function UI:onBoxButton(button)
    local index=button and button.boxIndex
    local box=index and UI.catalog and UI.catalog[index]
    if not box then return end
    self.boxSelection=index
    self:loadBox(box,true)
    self:refreshBoxButtons()
    self.message='Selected: '..tostring(box.name)..' ['..tostring(box.id)..']'
end
function UI:onBoxPrev()
    self.boxPage=math.max(1,self.boxPage-1)
    self:refreshBoxButtons()
end
function UI:onBoxNext()
    local pages=math.max(1,math.ceil(#(UI.catalog or {})/self.boxPageSize))
    self.boxPage=math.min(pages,self.boxPage+1)
    self:refreshBoxButtons()
end
function UI:refreshBoxButtons()
    if not self.boxRows then return end
    if not UI.catalog or #UI.catalog==0 then
        UI.catalog=bootstrapBoxList()
    end
    local count=#UI.catalog
    local pages=math.max(1,math.ceil(count/self.boxPageSize))
    self.boxPage=math.max(1,math.min(self.boxPage,pages))
    for row,btn in ipairs(self.boxRows) do
        local index=(self.boxPage-1)*self.boxPageSize+row
        local box=UI.catalog[index]
        btn.boxIndex=box and index or nil
        if box then
            btn:setTitle(tostring(box.name or box.id)..' ['..tostring(box.id)..']')
            local active=(index==self.boxSelection)
            btn.backgroundColor=active and {r=0.20,g=0.25,b=0.37,a=1}
                or {r=0.065,g=0.078,b=0.11,a=1}
            btn.borderColor=active and {r=1,g=0.75,b=0.32,a=1}
                or {r=0.24,g=0.27,b=0.32,a=1}
            btn:setVisible(true)
        else
            btn:setVisible(false)
        end
    end
    if self.boxPrev then self.boxPrev.enable=self.boxPage>1 end
    if self.boxNext then self.boxNext.enable=self.boxPage<pages end
end
function UI:onSelectReward(row)
    if type(row)~='table' or not row.reward then return end
    self.rewardSelection=self.rewardList and self.rewardList.selected or -1
    self.typeField:setText(tostring(row.reward.type or ''))
    self.chanceField:setText(rate(row.reward.chance))
end
function UI:onSelectBrowserItem(item)
    if not item then return end
    self.browserSelection=self.browserList.selected
    self.typeField:setText(item.fullType)
    self.message=item.name..' ['..item.fullType..']'
end
function UI:refreshBoxes(wanted)
    if not self.boxList then return end
    -- Never let an empty / malformed snapshot silently hide the original box.
    if #(UI.catalog or {})==0 then
        UI.catalog=inMP() and bootstrapBoxList() or safeLocalCatalog()
        if not inMP() then UI.revision=Catalog.revision();UI.catalogReady=true end
    end
    local selected=nil
    for index,box in ipairs(UI.catalog or {}) do
        if wanted and box.id==wanted then selected=index;break end
    end
    if not selected and #UI.catalog>0 then selected=1 end
    self.boxSelection=selected or -1
    if selected then
        self.boxPage=math.floor((selected-1)/self.boxPageSize)+1
        self:loadBox(UI.catalog[selected],true)
    else
        self.savedSelectionId=nil;self.draft=nil
    end
    self:refreshBoxButtons()
end
function UI:loadBox(box,persisted)
    if not box then return end
    self.draft=clone(box)
    self.savedSelectionId=persisted and box.id or nil
    self.pendingDelete=nil
    self.idField:setText(box.id);self.nameField:setText(box.name)
    self.dropField:setText(rate(box.drop))
    self.currentTier='Normal';self.rewardSelection=-1
    self:refreshRewards();self:refreshTabs()
end
function UI:refreshTabs()
    for _,tier in ipairs(TIERS) do
        local btn=self.tabs and self.tabs[tier]
        if btn then
            local count=0
            for _,r in ipairs(self.draft and self.draft.rewards or {}) do
                if Catalog.rewardTier(r)==tier then count=count+1 end
            end
            local title=T('Tier'..tier,tier)
            btn:setTitle(title..' ('..count..')')
            local c=TIER_COLORS[tier]
            btn.backgroundColor=self.currentTier==tier and {r=c[1]*0.24,g=c[2]*0.24,b=c[3]*0.24,a=1} or {r=0.10,g=0.12,b=0.18,a=1}
            btn.borderColor={r=c[1],g=c[2],b=c[3],a=self.currentTier==tier and 1 or 0.55}
        end
    end
end
function UI:onTier(btn)
    if not btn or not TIER_COLORS[btn.internal] then return end
    self.currentTier=btn.internal
    self.rewardSelection=-1
    self:refreshRewards();self:refreshTabs()
end
function UI:refreshRewards(wantedSource)
    if not self.rewardList then return end
    self.rewardList:clear()
    local wanted=nil
    for i,r in ipairs(self.draft and self.draft.rewards or {}) do
        if Catalog.rewardTier(r)==self.currentTier then
            self.rewardList:addItem(r.type,{reward=r,sourceIndex=i})
            if wantedSource==i then wanted=#self.rewardList.items end
        end
    end
    self.rewardList.selected=wanted or -1
    self.rewardSelection=wanted or -1
    if wanted and self.rewardList.ensureVisible then self.rewardList:ensureVisible(wanted) end
    self:refreshTabs()
end
function UI:refreshBrowser(reset)
    if not self.browserList then return end
    local query=trim(self.searchField:getText()):lower()
    if not reset and query==self.lastSearch and self.currentModule==self.lastModule then return end
    if query~=self.lastSearch or self.currentModule~=self.lastModule then self.browserPage=1 end
    self.lastSearch=query
    self.lastModule=self.currentModule
    self.filteredItems={}
    for _,item in ipairs(loadScriptItems()) do
        if (self.currentModule==ALL_MODULES or item.module==self.currentModule)
                and (query=='' or item.search:find(query,1,true)) then
            self.filteredItems[#self.filteredItems+1]=item
        end
    end
    self:refreshBrowserPage()
end
function UI:refreshBrowserPage()
    if not self.browserList then return end
    local total=#self.filteredItems
    local pages=math.max(1,math.ceil(total/120))
    self.browserPage=math.max(1,math.min(self.browserPage,pages))
    self.browserList:clear()
    local first=(self.browserPage-1)*120+1
    for i=first,math.min(first+119,total) do
        local item=self.filteredItems[i]
        self.browserList:addItem(item.name,item)
    end
    self.browserList.selected=-1;self.browserSelection=-1
    self.browserPrev.enable=self.browserPage>1
    self.browserNext.enable=self.browserPage<pages
end
function UI:onBrowserPrev()
    self.browserPage=self.browserPage-1
    self:refreshBrowserPage()
end
function UI:onBrowserNext()
    self.browserPage=self.browserPage+1
    self:refreshBrowserPage()
end
function UI:onBrowserAdd()
    local idx=self.browserList and self.browserList.selected
    local row=idx and self.browserList.items[idx]
    if not row or not row.item then
        self.message=T('ChooseItem','Select an item from the item list first.');return
    end
    self.typeField:setText(row.item.fullType)
    self:onAddReward()
end
function UI:onNew()
    local n=1;local exists={}
    for _,b in ipairs(UI.catalog) do exists[b.id]=true end
    while exists['custom_'..n] do n=n+1 end
    local draft={id='custom_'..n,name='New Random Box',drop=0,rewards={{type='Base.Axe',chance=100,tier='Normal'}}}
    self.boxSelection=-1;self:refreshBoxButtons()
    self:loadBox(draft,false)
    self.message=T('NewNotice','New draft. Configure and save the box.')
end
function UI:onDuplicate()
    if not self.draft then return end
    local copy=clone(self.draft);self:readFields(copy)
    local id=copy.id..'_copy';local exists={}
    for _,b in ipairs(UI.catalog) do exists[b.id]=true end
    local n=1
    while exists[id] do n=n+1;id=copy.id..'_copy'..n end
    copy.id=id;copy.name=copy.name..' (copy)';copy.drop=0
    self.boxSelection=-1;self:refreshBoxButtons()
    self:loadBox(copy,false)
    self.message='Duplicate draft; save to create.'
end
function UI:readFields(box)
    box.id=trim(self.idField:getText())
    box.name=trim(self.nameField:getText())
    box.drop=tonumber(self.dropField:getText())
end
function UI:onSave()
    if inMP() and not UI.catalogReady then
        self.message='Waiting for server box catalog. Check server [ProjectRPG][BoxAdmin] logs.'
        self:onRefresh();return
    end
    if not self.draft then return end
    local box=clone(self.draft);self:readFields(box)
    if self.draft.id~='default' and box.id=='default' then
        self.message='Cannot overwrite original box with a new ID';return
    end
    local checked,err=Catalog.validate(box)
    if not checked then self.message=err;return end
    self.pendingSelectId=checked.id
    self.message='Saving (server validation)...'
    request(self.player,'BoxAdminSave',{box=checked,revision=UI.revision})
end
function UI:onDelete()
    if inMP() and not UI.catalogReady then self.message='Waiting for server box catalog.';return end
    local id=self.savedSelectionId
    if not id then self.message='Select a saved random box before deleting.';return end
    if id=='default' then self.message='Original box cannot be deleted';return end
    local exists=false
    for _,b in ipairs(UI.catalog) do if b.id==id then exists=true;break end end
    if not exists then self.message='Unsaved box: nothing to delete';return end
    if self.pendingDelete~=id then
        self.pendingDelete=id
        self.message='CONFIRM: click Delete again to permanently remove '..id
        return
    end
    self.pendingDelete=nil;self.pendingSelectId='default'
    self.message='Deleting '..id..'...'
    request(self.player,'BoxAdminDelete',{id=id,revision=UI.revision})
end
function UI:onGrant()
    if inMP() and not UI.catalogReady then self.message='Waiting for server box catalog.';return end
    if not self.draft then return end
    self.message='Requesting box for admin inventory...'
    request(self.player,'BoxAdminGrant',{id=self.draft.id,count=1})
end
function UI:onRefresh()
    self.message='Refreshing catalog...'
    if not inMP() then
        UI.catalog=safeLocalCatalog();UI.revision=Catalog.revision();UI.catalogReady=true
        UI.catalogSource='singleplayer'
        self:refreshBoxes(self.savedSelectionId)
    end
    request(self.player,'BoxAdminList',{})
end
function UI:readReward()
    local t=trim(self.typeField:getText())
    local c=tonumber(self.chanceField:getText())
    if not t:match('^[%w_]+%.[%w_]+$') or not c or c<=0 or c>100 then
        self.message='Select an item and enter chance > 0 / <= 100';return nil
    end
    return {type=t,chance=c,tier=self.currentTier}
end
function UI:onAddReward()
    if not self.draft then return end
    if #self.draft.rewards>=Catalog.MAX_REWARDS then self.message='80 rewards maximum';return end
    local reward=self:readReward();if not reward then return end
    if getScriptManager and not getScriptManager():FindItem(reward.type) then
        self.message='Unknown item: '..reward.type;return
    end
    table.insert(self.draft.rewards,reward)
    self:refreshRewards(#self.draft.rewards)
    self.message='Reward added to '..T('Tier'..self.currentTier,self.currentTier)..'. All tiers together must total 100%.'
end
function UI:onUpdateReward()
    local idx=self.rewardList and self.rewardList.selected
    local row=idx and self.rewardList.items[idx]
    local source=row and row.item and row.item.sourceIndex
    if not self.draft or not source then return end
    local reward=self:readReward();if not reward then return end
    if getScriptManager and not getScriptManager():FindItem(reward.type) then
        self.message='Unknown item: '..reward.type;return
    end
    self.draft.rewards[source]=reward
    self:refreshRewards(source)
end
function UI:onRemoveReward()
    local idx=self.rewardList and self.rewardList.selected
    local row=idx and self.rewardList.items[idx]
    local source=row and row.item and row.item.sourceIndex
    if not self.draft or not source then return end
    if #self.draft.rewards<=1 then self.message='At least one reward required';return end
    table.remove(self.draft.rewards,source)
    self:refreshRewards()
end
function UI:update()
    ISPanel.update(self)
    -- Request retry only while the server has not returned any catalog data.
    -- A visible status message distinguishes network failure from hidden rows.
    if inMP() and not UI.catalogReady then
        self.catalogRetryTicks=(self.catalogRetryTicks or 0)+1
        if self.catalogRetryTicks % 240==0 then
            self.message='Server catalog pending. Check server mod/version and [ProjectRPG][BoxAdmin] log.'
            request(self.player,'BoxAdminList',{})
        end
    end
    local idx=self.rewardList and self.rewardList.selected or -1
    if idx and idx>0 and idx~=self.rewardSelection then
        local row=self.rewardList.items[idx]
        if row and row.item then self:onSelectReward(row.item) end
    end
    if self.searchField and trim(self.searchField:getText()):lower()~=self.lastSearch then self:refreshBrowser(false) end
end
function UI:prerender()
    ISPanel.prerender(self)
    local w,h=self.width,self.height
    local x=self.editX or 305
    local bx=self.browserX or 820
    self:drawText('PROJECT RPG | '..T('EditorTitle','RANDOM BOX EDITOR'),18,14,1,0.8,0.46,1,UIFont.Medium)
    local status=UI.catalogReady and (inMP() and 'SERVER OK' or 'SINGLEPLAYER OK') or 'SERVER WAITING'
    self:drawText(status..' | Revision '..tostring(UI.revision),18,43,UI.catalogReady and 0.58 or 1,UI.catalogReady and 0.92 or 0.68,0.71,1,UIFont.Small)
    if self.boxList then
        self:drawRect(self.boxList.x,self.boxList.y,self.boxList.width,self.boxList.height,1,0.025,0.030,0.045)
        self:drawRectBorder(self.boxList.x,self.boxList.y,self.boxList.width,self.boxList.height,1,0.26,0.28,0.33)
    end
    -- Always repaint the entire tab strip before drawing its ISButton
    -- children: switching pages must erase pixels/text from the old tabs.
    if self.browserX and self.browserTabWidth then
        self:drawRect(self.browserX,187,self.browserTabWidth,39,1,0.018,0.023,0.034)
    end
    self:drawText(T('Boxes','BOXES')..' ('..tostring(#(UI.catalog or {}))..')  '..tostring(self.boxPage)..'/'..tostring(math.max(1,math.ceil(#(UI.catalog or {})/self.boxPageSize))),15,70,0.9,0.9,0.97,1,UIFont.Small)
    -- Opaque, repainted every frame: eliminate gray remnants behind ID/name/drop.
    local fields={self.idField,self.nameField,self.typeField,self.chanceField,self.searchField}
    for _,e in ipairs(fields) do
        if e then
            self:drawRect(e.x-2,e.y-2,e.width+4,e.height+4,1,0.018,0.023,0.034)
            self:drawRectBorder(e.x-2,e.y-2,e.width+4,e.height+4,1,0.34,0.38,0.46)
        end
    end
    self:drawText(T('ID','ID'),x,99,0.75,0.82,0.93,1,UIFont.Small)
    self:drawText(T('Name','NAME'),x,137,0.75,0.82,0.93,1,UIFont.Small)
    local total=0
    for _,reward in ipairs(self.draft and self.draft.rewards or {}) do total=total+(tonumber(reward.chance) or 0) end
    local ok=math.abs(total-100)<=0.011
    self:drawText(string.format('%s: %d  |  %s %.5f%% / 100%%',T('Rewards','REWARDS'),#(self.draft and self.draft.rewards or {}),T('Total','TOTAL'),total),x,198,ok and 0.5 or 1,ok and 0.95 or 0.42,0.55,1,UIFont.Small)
    self:drawText(T('Item','ITEM FULLTYPE'),x,h-187,0.8,0.85,0.94,1,UIFont.Small)
    self:drawText(T('Chance','CHANCE %'),x+self.rewardWidth-103,h-187,0.8,0.85,0.94,1,UIFont.Small)
    self:drawText(T('AllItems','ALL LOADED ITEMS')..' ('..#loadScriptItems()..')',bx,92,0.91,0.87,0.70,1,UIFont.Medium)
    self:drawText(T('Search','SEARCH (NAME / FULLTYPE)'),bx,115,0.72,0.80,0.92,1,UIFont.Small)
    local matches=#(self.filteredItems or {})
    local pages=math.max(1,math.ceil(matches/120))
    self:drawText(string.format('%s: %d  |  %d / %d  |  %s',T('Matches','Matches'),matches,self.browserPage,pages,moduleLabel(self.currentModule)),bx,166,0.72,0.8,0.88,1,UIFont.Small)
    self:drawText(clipped(T('ChooseTip','Select an item, then press Add selected.'),self.width-bx-16),bx,h-86,0.74,0.80,0.89,1,UIFont.Small)
    self:drawText(clipped(tostring(self.message or ''),w-35),15,h-74,1,0.83,0.5,1,UIFont.Small)
    self:drawText(T('Tip','Total chance across all rarity tiers must equal 100%.'),15,h-55,0.73,0.76,0.82,1,UIFont.Small)
end
function UI:onClose()
    self:removeFromUIManager();UI.instance=nil
end
function UI:onKeyPress(key)
    if key==Keyboard.KEY_ESCAPE then self:onClose();return true end
    return false
end
function UI.Open(player)
    player=player or (getSpecificPlayer and getSpecificPlayer(0))
    if not isAdmin(player) then return end
    if UI.instance then UI.instance:bringToTop();return UI.instance end
    if not inMP() then
        UI.catalog=safeLocalCatalog();UI.revision=Catalog.revision()
        UI.catalogReady=true;UI.catalogSource='singleplayer'
    else
        -- Always show at least the default box while waiting for server sync.
        UI.catalog=bootstrapBoxList();UI.revision=0
        UI.catalogReady=false;UI.catalogSource='server-pending'
    end
    local win=UI:new(player)
    win:createChildren();win:addToUIManager();win:bringToTop()
    UI.instance=win
    request(player,'BoxAdminList',{})
    return win
end
-- Apply a server-confirmed catalog immediately, without relying on any
-- later broadcast/refresh. Discard older network snapshots by revision.
local function applyServerCatalog(packet,isMutationAck)
    if type(packet)~='table' or type(packet.boxes)~='table' then return false end
    local rows=usableSnapshot(packet.boxes)
    if not rows then
        if UI.instance then UI.instance.message='Server sent an empty box catalog; retrying...' end
        return false
    end
    local rev=tonumber(packet.revision) or 0
    if UI.catalogReady and rev<(tonumber(UI.revision) or 0) then return false end
    UI.catalog=rows;UI.revision=rev
    UI.catalogReady=true;UI.catalogSource='server'
    local win=UI.instance
    if win then
        -- A deleted box is never selected again; immediately show the original.
        local deleted=isMutationAck and packet.action=='BoxAdminDelete'
        local id=deleted and 'default' or
            (win.pendingSelectId or win.savedSelectionId or (win.draft and win.draft.id))
        local previousTier=win.currentTier
        win.pendingSelectId=nil
        win:refreshBoxes(id)
        win.currentTier=previousTier or 'Normal'
        win:refreshRewards()
        win:refreshBoxButtons()
        if deleted then
            win.message='Deleted '..tostring(packet.id or 'box')..' ('..#UI.catalog..' boxes remain).'
        else
            win.message='Synced from server ('..#UI.catalog..' boxes).'
        end
    end
    return true
end
Events.OnServerCommand.Add(function(module,command,args)
    if module~=MODULE then return end
    if command=='BoxAdminPermissionData' then
        local requestId=tonumber(args and args.requestId)
        -- Ignore replies from earlier skill-tree openings or permission checks.
        if requestId and requestId==UI.permissionRequestSerial then
            UI.permissionKnown=true
            UI.adminAllowed=(args.admin==true)
            refreshSkillTreeAccess()
            -- If an admin is demoted while the editor is open, immediately
            -- close it instead of leaving stale editing controls accessible.
            if not UI.adminAllowed and UI.instance then UI.instance:onClose() end
        end
    elseif command=='BoxAdminData' then
        applyServerCatalog(args,false)
    elseif command=='BoxAdminError' then
        if UI.instance then UI.instance.message='ERROR: '..tostring(args and args.message) end
    elseif command=='BoxAdminSaved' then
        local updated=applyServerCatalog(args,true)
        if UI.instance and not updated then
            UI.instance.message=tostring(args and args.message or 'Saved')
            -- Older servers may not include a catalog in the success reply.
            if args and (args.action=='BoxAdminDelete' or args.action=='BoxAdminSave') then
                request(UI.instance.player,'BoxAdminList',{})
            end
        end
    end
end)
Events.OnGameStart.Add(function()
    UI.instance=nil;UI.catalog=bootstrapBoxList();UI.revision=0
    UI.catalogReady=false;UI.catalogSource='init';allItems=nil;iconCache={}
    UI.permissionKnown=false;UI.adminAllowed=false;UI.permissionRequestSerial=0
end)
RPG_BoxAdminUI=UI
return UI

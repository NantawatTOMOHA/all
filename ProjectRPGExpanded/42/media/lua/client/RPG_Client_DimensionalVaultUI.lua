require 'ISUI/ISPanel'
require 'ISUI/ISButton'
require 'ISUI/ISScrollingListBox'
require 'ISUI/ISTextEntryBox'
require 'ISUI/ISComboBox'
local V=require 'RPG_Shared_DimensionalVault'
local Client=require 'RPG_Client_DimensionalVault'
local UI=ISPanel:derive('RPGDimensionalVaultUI')
UI.instance=nil
local function text(key,fallback) return V.text(key,fallback) end
local function short(s,width,font)
    local tm=getTextManager()
    if tm:MeasureStringX(font,s)<=width then return s end
    while #s>0 and tm:MeasureStringX(font,s..'...')>width do
        local n=#s
        while n>0 and s:byte(n)>=128 and s:byte(n)<=191 do n=n-1 end
        s=s:sub(1,n-1)
    end
    return s..'...'
end
function UI:new(x,y,w,h,player)
    local o=ISPanel:new(x,y,w,h)
    setmetatable(o,self);self.__index=self
    o.player=player;o.tab=1;o.message='';o.messageOK=true
    o.background=true;o.backgroundColor={r=0.025,g=0.045,b=0.075,a=0.98}
    o.borderColor={r=0.15,g=0.53,b=0.92,a=1}
    o.moveWithMouse=true
    o:initialise()
    return o
end
function UI:button(x,y,w,label,callback)
    local b=ISButton:new(x,y,w,28,label,self,callback)
    b:initialise();b:instantiate();self:addChild(b)
    return b
end
function UI:entry(x,y,w)
    local e=ISTextEntryBox:new('',x,y,w,26)
    e:initialise();e:instantiate();self:addChild(e)
    return e
end
local function listBackdrop(list)
    list:drawRectStatic(0,0,list.width,list.height,1,0.025,0.04,0.065)
    ISScrollingListBox.prerender(list)
end
function UI.drawItem(list,y,wrapped,alt)
    local h=wrapped.height or list.itemheight or 42
    local scroll=list:getYScroll()
    if y+scroll+h<=0 or y+scroll>=list.height then return y+h end
    local row=wrapped.item
    local selected=list.items[list.selected]==wrapped
    if selected then list:drawRect(0,y,list.width,h,1,0.08,0.22,0.38)
    elseif alt then list:drawRect(0,y,list.width,h,1,0.04,0.065,0.10)
    else list:drawRect(0,y,list.width,h,1,0.025,0.04,0.065) end
    list:drawRect(0,y+h-1,list.width,1,1,0.08,0.14,0.21)
    if row then
        local x=9
        if row.icon then list:drawTextureScaled(row.icon,8,y+9,24,24,1,1,1,1);x=40 end
        local r,g,b=row.error and 0.65 or 0.92,row.error and 0.62 or 0.95,row.error and 0.62 or 1
        list:drawText(short(row.name or '',list.width-x-14,UIFont.Small),x,y+4,r,g,b,1,UIFont.Small)
        local detail=string.format('%.2f  |  x%d',row.weight or 0,row.quantity or row.count or 1)
        if row.error then detail=detail..'  |  '..text(row.error,row.error)
        elseif row.condition and row.conditionMax and row.conditionMax>0 then
            detail=detail..'  |  '..text('Condition','Condition')..' '..tostring(row.condition)..'/'..tostring(row.conditionMax)
        end
        list:drawText(short(detail,list.width-x-14,UIFont.Small),x,y+23,0.53,0.72,0.87,1,UIFont.Small)
    end
    return y+h
end
function UI:list(x,y,w,h)
    local l=ISScrollingListBox:new(x,y,w,h)
    l:initialise();l:instantiate();l.itemheight=42;l.font=UIFont.Small
    l.doDrawItem=UI.drawItem;l.prerender=listBackdrop;l.drawBorder=true
    l.backgroundColor={r=0.025,g=0.04,b=0.065,a=1}
    self:addChild(l);return l
end
function UI:createChildren()
    if self.inventoryList then return end
    if ISPanel.createChildren then ISPanel.createChildren(self) end
    local col=(self.width-48)/2
    self.closeButton=self:button(self.width-86,10,70,text('Close','Close'),UI.onClose)
    self.unlockButton=self:button(240,10,215,text('Unlock','Learn Dimensional Vault [1 SP]'),UI.onUnlock)
    self.upgradeButtons={}
    local part=(self.width-48)/3
    for i,kind in ipairs({'weight','count','tabs'}) do
        local b=self:button(16+(i-1)*(part+8),86,part,'',UI.onUpgrade)
        b.kind=kind;self.upgradeButtons[kind]=b
    end
    self.tabButtons={}
    for t=1,V.MAX_TABS do
        local b=self:button(16+(t-1)*112,130,106,'',UI.onTab)
        b.tab=t;self.tabButtons[t]=b
    end
    self.renameEntry=self:entry(self.width-314,130,132)
    self.renameButton=self:button(self.width-176,130,72,text('Rename','Rename'),UI.onRename)
    self.refreshButton=self:button(self.width-98,130,82,text('Refresh','Refresh'),UI.onRefresh)
    self.inventorySearch=self:entry(16,184,col)
    self.storageSearch=self:entry(self.width/2+8,184,col)
    self.inventoryList=self:list(16,216,col,self.height-352)
    self.storageList=self:list(self.width/2+8,216,col,self.height-352)
    self.depositQty=self:entry(120,self.height-130,78)
    self.withdrawQty=self:entry(self.width/2+112,self.height-130,78)
    self.depositQty:setText('1');self.withdrawQty:setText('1')
    self.depositButton=self:button(16,self.height-92,col,text('Deposit','Store selection'),UI.onDeposit)
    self.withdrawButton=self:button(self.width/2+8,self.height-92,col/2-4,text('Withdraw','Take selection'),UI.onWithdraw)
    self.moveTarget=ISComboBox:new(self.width/2+12+col/2,self.height-92,col/2-80,28,self,nil)
    self.moveTarget:initialise();self.moveTarget:instantiate();self:addChild(self.moveTarget)
    self.moveButton=self:button(self.width-90,self.height-92,74,text('Move','Move'),UI.onMove)
    self:refresh()
end
local function selected(list)
    local entry=list.items[list.selected]
    return entry and entry.item
end
local function fill(list,rows,search)
    local old=selected(list)
    local id=old and old.id
    local scroll=list:getYScroll()
    list:clear()
    for _,row in ipairs(rows) do
        if search=='' or string.find(string.lower(row.name),search,1,true)
            or string.find(string.lower(row.fullType),search,1,true) then
            list:addItem(row.name,row)
            if row.id==id then list.selected=#list.items end
        end
    end
    list:setYScroll(scroll)
end
function UI:snapshot() return Client.snapshots[self.player:getPlayerNum()] end
function UI:refreshLists()
    if not self.inventoryList then return end
    fill(self.inventoryList,Client.inventoryRows(self.player),string.lower(self.inventorySearch:getText()))
    local rows={}
    local s=self:snapshot()
    if s then for _,row in ipairs(s.rows or {}) do if row.tab==self.tab then rows[#rows+1]=row end end end
    -- Localize per record before grouping. GroupRows appends ' xN' to names;
    -- neither saved item names nor item properties are modified.
    for _,row in ipairs(rows) do
        row.name=Client.storedName(row.fullType,row.name)
    end
    local grouped=V.groupRows(rows)
    for _,row in ipairs(grouped) do
        row.icon=Client.storedIcon(row.fullType)
    end
    fill(self.storageList,grouped,string.lower(self.storageSearch:getText()))
end
function UI:tabName(t)
    local s=self:snapshot()
    local tab=s and s.tabs and s.tabs[t]
    return tab and tab.name or text('Tab','Vault')..' '..tostring(t)
end
function UI:refresh()
    if not self.inventoryList then return end
    local s=self:snapshot()
    local limits=s and s.limits
    local busy=Client.busy(self.player)
    local visible=s and s.visibleTabs or 1
    self.unlockButton:setVisible(s~=nil and not s.limits.active)
    self.unlockButton.enable=not busy and s and s.canUnlockRoot and s.sp>=1 or false
    self.tab=math.min(self.tab,visible)
    for t,b in ipairs(self.tabButtons) do
        b:setVisible(t<=visible)
        local locked=s and s.tabs and s.tabs[t] and not s.tabs[t].unlocked
        local suffix=locked and ' ['..text('Locked','locked')..']' or ''
        local room=90-getTextManager():MeasureStringX(UIFont.Small,suffix)
        b:setTitle(short(self:tabName(t),room,UIFont.Small)..suffix)
        b.borderColor={r=t==self.tab and 0.25 or 0.12,g=t==self.tab and 0.7 or 0.3,b=0.95,a=1}
        b.enable=not busy
    end
    local suffix={weight='+25',count='+5',tabs='+1'}
    for kind,b in pairs(self.upgradeButtons) do
        local label=text(kind=='weight' and 'WeightUpgrade' or kind=='count' and 'CountUpgrade' or 'TabsUpgrade',kind)
        local nextNode=s and s.nextNodes and s.nextNodes[kind]
        b:setTitle(label..'  '..(nextNode and suffix[kind]..'  [1 SP]' or text('Max','MAX')))
        b.enable=not busy and limits and limits.active and nextNode~=nil and s.sp>=1 or false
    end
    self.moveTarget:clear();self.moveTabs={}
    for t=1,limits and limits.tabs or 0 do
        self.moveTabs[#self.moveTabs+1]=t;self.moveTarget:addOption(self:tabName(t))
    end
    self.moveTarget.selected=math.min(self.tab,#self.moveTabs)
    self.renameEntry:setText(self:tabName(self.tab))
    self.renameButton.enable=not busy and limits and self.tab<=limits.tabs or false
    self.refreshButton.enable=not busy
    self:refreshLists();self:updateButtons()
end
function UI:updateButtons()
    local s=self:snapshot();local limits=s and s.limits
    local busy=Client.busy(self.player)
    local held=selected(self.inventoryList);local stored=selected(self.storageList)
    self.depositButton.enable=not busy and limits and limits.active and self.tab<=limits.tabs
        and held~=nil and not held.error or false
    self.withdrawButton.enable=not busy and stored~=nil and s~=nil or false
    self.moveButton.enable=not busy and stored~=nil and limits and limits.active and #self.moveTabs>1 or false
    self.moveTarget.enable=self.moveButton.enable
    self.depositQty.enable=self.depositButton.enable
    self.withdrawQty.enable=self.withdrawButton.enable
end
function UI:send(command,args)
    if Client.busy(self.player) then return end
    self.message=text('Working','Processing...');self.messageOK=true
    Client.request(self.player,command,args);self:refresh()
end
local function chosenQty(box,row)
    local n=tonumber(box:getText())
    if not n or n~=math.floor(n) or n<1 or n>(row.quantity or 1) then return nil end
    return n
end
function UI:onDeposit()
    local row=selected(self.inventoryList)
    local n=row and chosenQty(self.depositQty,row)
    if row and not row.error and n then self:send('Deposit',{itemId=row.id,tab=self.tab,quantity=n})
    else self.message=text('InvalidQuantity','Choose a valid quantity.');self.messageOK=false end
end
function UI:onWithdraw()
    local row=selected(self.storageList)
    local n=row and chosenQty(self.withdrawQty,row)
    if row and n then self:send('Withdraw',{itemId=row.id,quantity=n})
    else self.message=text('InvalidQuantity','Choose a valid quantity.');self.messageOK=false end
end
function UI:onMove()
    local row=selected(self.storageList)
    local t=self.moveTabs[self.moveTarget.selected]
    if row and t then self:send('Move',{itemId=row.id,tab=t,quantity=row.quantity}) end
end
function UI:onRename() self:send('RenameTab',{tab=self.tab,name=self.renameEntry:getText()}) end
function UI:onRefresh() self:send('Refresh',{}) end
function UI:onUpgrade(b)
    local s=self:snapshot();local id=s and s.nextNodes[b.kind]
    if id then self:send('Upgrade',{nodeId=id}) end
end
function UI:onUnlock() self:send('Upgrade',{nodeId=V.NODE}) end
function UI:onTab(b) self.tab=b.tab;self:refresh() end
function UI:prerender()
    ISPanel.prerender(self)
    self:drawText(text('Title','Dimensional Vault'),16,15,0.46,0.78,1,1,UIFont.Medium)
    local s=self:snapshot()
    local part=(self.width-48)/3
    local usage=s and s.tabs and s.tabs[self.tab]
    local stats={text('Weight','Weight')..': '..string.format('%.2f / %d',usage and usage.weight or 0,s and s.limits.weight or 0),
        text('Count','Types')..': '..string.format('%d / %d',usage and usage.count or 0,s and s.limits.count or 0),
        text('Tabs','Tabs')..': '..tostring(s and s.limits.tabs or 0)..'  |  SP '..tostring(s and s.sp or 0)}
    for i,label in ipairs(stats) do
        local x=16+(i-1)*(part+8)
        self:drawRect(x,48,part,29,1,0.04,0.095,0.16)
        self:drawText(short(label,part-16,UIFont.Small),x+8,55,0.7,0.87,1,1,UIFont.Small)
    end
    self:drawText(text('Inventory','Carried inventory'),16,164,0.8,0.88,0.97,1,UIFont.Small)
    local tab=s and s.tabs and s.tabs[self.tab]
    local caption=text('Stored','Stored items')..(tab and string.format('   %d %s / %d %s',tab.items,text('Items','items'),tab.count,text('Count','types')) or '')
    self:drawText(short(caption,self.width/2-32,UIFont.Small),self.width/2+8,164,0.8,0.88,0.97,1,UIFont.Small)
    local msg=self.message
    if s and not s.limits.active and not Client.busy(self.player) then msg=text('WithdrawOnly','Skill inactive: withdrawal only.') end
    self:drawText(text('Quantity','Quantity')..':',16,self.height-123,0.7,0.85,1,1,UIFont.Small)
    self:drawText(text('Quantity','Quantity')..':',self.width/2+8,self.height-123,0.7,0.85,1,1,UIFont.Small)
    self:drawText(short(msg,self.width-32,UIFont.Small),16,self.height-56,
        self.messageOK and 0.55 or 1,self.messageOK and 0.85 or 0.55,self.messageOK and 1 or 0.5,1,UIFont.Small)
    self:drawText(short(text('Hint','Each tab has its own weight and item-type limits. Same types stack.'),self.width-32,UIFont.Small),
        16,self.height-29,0.51,0.65,0.77,1,UIFont.Small)
end
function UI:update()
    ISPanel.update(self)
    if self.player:isDead() then self:onClose();return end
    Client.poll(self.player)
    if not self.inventoryList then return end
    local tm=getTimestampMs and getTimestampMs() or getTimeInMillis()
    local invText=self.inventorySearch:getText();local storeText=self.storageSearch:getText()
    if not self.lastRefresh or tm-self.lastRefresh>1000 or self.invSearch~=invText or self.storeSearch~=storeText then
        self.lastRefresh=tm;self.invSearch=invText;self.storeSearch=storeText;self:refreshLists()
    end
    local st=RPG_ClientState and RPG_ClientState.state
    local l=st and V.limits(st.nodes)
    local key=l and tostring(l.active)..':'..l.weight..':'..l.count..':'..l.tabs
    if key and self.limitKey and key~=self.limitKey and not Client.busy(self.player) then self:send('Refresh',{}) end
    if key and not Client.busy(self.player) then self.limitKey=key end
    self:updateButtons()
end
function UI:onKeyPress(key)
    if key==Keyboard.KEY_ESCAPE then self:onClose();return true end
    return false
end
function UI:onClose() self:removeFromUIManager();if UI.instance==self then UI.instance=nil end end
function UI.open(player)
    player=player or getSpecificPlayer(0)
    if not player or player:isDead() then return end
    if UI.instance then
        if UI.instance.player==player then UI.instance:bringToTop();return end
        UI.instance:onClose()
    end
    local core=getCore()
    local w=math.min(900,core:getScreenWidth()-24)
    local h=math.min(640,core:getScreenHeight()-24)
    if w<700 or h<460 then return end
    local ui=UI:new(math.floor((core:getScreenWidth()-w)/2),math.floor((core:getScreenHeight()-h)/2),w,h,player)
    UI.instance=ui;ui:addToUIManager();ui:bringToTop();ui:setWantKeyEvents(true);ui:send('Open',{})
end
Client.onResult=function(player,result)
    local ui=UI.instance
    if not ui or ui.player~=player then return end
    ui.message=result.code and text(result.code,result.code) or ''
    ui.messageOK=result.ok==true;ui:refresh()
end
Client.onNewPlayer=function(pn)
    if UI.instance and UI.instance.player:getPlayerNum()==pn then UI.instance:onClose() end
end
return UI

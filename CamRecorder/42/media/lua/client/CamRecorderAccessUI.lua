require "CamRecorderAccess"
require "CamRecorderEscape"
require "ISUI/ISPanel"
require "ISUI/ISButton"
require "ISUI/ISComboBox"
require "ISUI/ISTextEntryBox"
require "ISUI/ISScrollingListBox"
require "ISUI/ISTextBox"
CamRecorderAccessUI={}
local UI=CamRecorderAccessUI
local Panel=ISPanel:derive("CamRecorderAccessPanel")
local roles={"view","control","admin"}
local roleIndex={view=1,control=2,admin=3}
local function role(combo) return roles[combo.selected] or "view" end
local function fit(text,width,font) return PZVideoPlaybackUI.fit(text,width,font) end

function Panel:close()
    local device=self.device
    if device then
        if device.accessPanel==self then
            device:removeChild(self)
            device.accessPanel=nil
            CamRecorderSecurityCameraUI.showControls(device,true)
        end
    else
        self:removeFromUIManager()
    end
    if UI.panel==self then UI.panel=nil end
end

function Panel:act(action,values)
    if not isClient() or not CamRecorderAccess.can(self.camera,"ownerAccess",self.playerNum) then return end
    self.message=CamRecorderText("AccessSaving")
    CamRecorderAccess.send(self.camera,action,values,self.playerNum,function(ok,reason)
        self.message=CamRecorderText(ok and "AccessSaved" or "AccessRejected",reason or "")
    end)
end

function Panel:prerender()
    ISPanel.prerender(self)
    self:drawRect(0,0,self.width,self.height,self.device and .87 or 1,.064,.088,.104)
    self:drawRectBorder(0,0,self.width,self.height,1,.42,.56,.60)
    local info=CamRecorderAccess.status(self.camera,self.playerNum)
    local px,py=self.px,self.py
    local function label(value,x,y,w,accent,font)
        local r,g,b=.86,.87,.75
        if accent then r,g,b=.66,.79,.87 end
        self:drawText(fit(value,px(w),font),px(x),py(y),r,g,b,1,font or UIFont.Small)
    end
    local function line(y) self:drawRect(px(15),py(y),px(470),1,.62,.44,.60,.67) end
    label(CamRecorderText("AccessShort"),15,15,280,true,UIFont.Medium)
    label(CamRecorderText("AccessOwner",info and info.owner~="" and info.owner or CamRecorderText("AccessUnclaimed")),15,44,470)
    line(73)
    label(CamRecorderText("SecurityAccessMembers"),15,82,470,true,UIFont.Medium)
    self:drawRect(px(15),py(149),px(368),py(23),1,.13,.17,.17)
    label(CamRecorderText("SecurityAccessUser"),23,151,156)
    label(CamRecorderText("SecurityAccessRole"),195,151,175)
    line(305)
    label(CamRecorderText("SecurityAccessSharing"),15,315,470,true,UIFont.Medium)
    label(CamRecorderText("AccessFaction"),15,344,470)
    label(CamRecorderText("AccessPIN"),15,416,470)
    label(CamRecorderText("AccessPINHint"),15,476,470)
    local unclaimed=info and info.unclaimed and info.serverAdmin or false
    label(self.message or CamRecorderText("AccessCircuitHint"),15,unclaimed and 519 or 505,470)
    local admin=isClient() and info and info.ownerAccess==true
    for _,button in ipairs(self.adminButtons) do button:setEnable(admin==true) end
    self.transfer:setEnable(admin==true)
    self.claim:setVisible(unclaimed)
    self.faction:setTitle(fit(CamRecorderText(info and info.faction and "AccessDisable" or "AccessEnable"),self.faction.width-12))
    self.public:setTitle(fit(CamRecorderText(info and info.public and "AccessPrivate" or "AccessPublic"),self.public.width-12))
    self.public:setEnable(admin==true and SandboxVars and SandboxVars.CamRecorder and SandboxVars.CamRecorder.AllowPublic==true or false)
    if info and info.factionRole~=self.savedFactionRole then
        self.savedFactionRole=info.factionRole
        self.factionRole.selected=roleIndex[info.factionRole] or 1
    end
    if info~=self.memberInfo and (isClient() or not self.memberInfo) then
        self.memberInfo=info
        local selected=self.list.items[self.list.selected or 0]
        local previous=selected and selected.item.user
        local names={}
        local members=info and info.members or {}
        for user in pairs(members) do names[#names+1]=user end
        table.sort(names)
        self.list:clear()
        for index,user in ipairs(names) do
            self.list:addItem(user,{user=user,role=members[user]})
            if user==previous then self.list.selected=index end
        end
    end
end

function UI.open(camera,playerNum,parent)
    if not CamRecorderAccess.can(camera,"ownerAccess",playerNum) then return end
    if UI.panel then UI.panel:close() end
    local L=parent and parent.layout
    local x,y,width,height=50,65,500,590
    if L then x,y,width,height=L.side,L.accessY,L.sideW,L.accessH end
    local function px(value) return math.floor(value*width/500+.5) end
    local function py(value) return math.floor(value*height/590+.5) end
    local p=Panel:new(x,y,width,height)
    p:initialise();p.camera=camera;p.playerNum=playerNum;p.moveWithMouse=not parent;p.adminButtons={}
    p.device=parent;p.px=px;p.py=py
    p.background=false
    local function button(x,y,w,text,fn,admin)
        local bw=px(w)
        local b=ISButton:new(px(x),py(y),bw,py(31),fit(text,bw-12),p,fn)
        b:initialise();b.originalWidth=bw;b:setWidth(bw);b.tooltip=text;p:addChild(b)
        b.backgroundColor={r=.15,g=.19,b=.18,a=1}
        b.backgroundColorMouseOver={r=.24,g=.32,b=.33,a=1}
        b.borderColor={r=.45,g=.55,b=.56,a=1}
        if admin then p.adminButtons[#p.adminButtons+1]=b end
        return b
    end
    local function combo(x,y,w)
        local c=ISComboBox:new(px(x),py(y),px(w),py(31),p,nil)
        c:initialise()
        for _,name in ipairs(roles) do c:addOption(CamRecorderText("AccessRole_"..name)) end
        c.selected=1;p:addChild(c);return c
    end
    local function entry(x,y,w)
        local field=ISTextEntryBox:new("",px(x),py(y),px(w),py(31))
        field:initialise();p:addChild(field);return field
    end
    if not parent then button(321,13,164,CamRecorderText("InstallationClose"),Panel.close) end
    p.username=entry(15,112,208)
    if p.username.setPlaceholderText then p.username:setPlaceholderText(CamRecorderText("SecurityAccessUser")) end
    p.role=combo(231,112,145)
    button(384,112,101,CamRecorderText("AccessAdd"),function() p:act("invite",{user=p.username:getText(),role=role(p.role)}) end,true)
    local memberHeight=math.floor(py(123)/4)
    p.list=ISScrollingListBox:new(px(15),py(172),px(368),4*memberHeight)
    p.list:initialise();p.list.itemheight=memberHeight;p.list.font=UIFont.Small;p:addChild(p.list)
    p.list.borderColor={r=.34,g=.41,b=.38,a=1}
    function p.list:doDrawItem(y,item)
        local h=self.itemheight
        item.height=h
        if self.selected==item.index then self:drawRect(0,y,self.width,h,1,.18,.26,.28) end
        self:drawRect(0,y+h-1,self.width,1,.65,.34,.41,.38)
        local top=y+math.max(1,math.floor((h-16)/2))
        self:drawText(fit(item.item.user,px(157)),px(8),top,.86,.87,.75,1,UIFont.Small)
        self:drawText(fit(CamRecorderText("AccessRole_"..item.item.role),px(163)),px(180),top,.86,.87,.75,1,UIFont.Small)
        return y+h
    end
    button(391,190,94,CamRecorderText("AccessRemove"),function()
        local selected=p.list.items[p.list.selected or 0]
        if selected then p:act("revoke",{user=selected.item.user}) end
    end,true)
    p.factionRole=combo(15,369,184)
    p.faction=button(209,369,123,"",function()
        local info=CamRecorderAccess.status(camera,playerNum)
        if info then p:act("faction",{enabled=not info.faction,role=role(p.factionRole)}) end
    end,true)
    p.public=button(342,369,143,"",function()
        local info=CamRecorderAccess.status(camera,playerNum)
        if info then p:act("public",{enabled=not info.public}) end
    end,true)
    p.pin=entry(15,440,208)
    if p.pin.setMasked then p.pin:setMasked(true) end
    button(231,440,123,CamRecorderText("AccessSetPIN"),function() p:act("pin",{pin=p.pin:getText()});p.pin:setText("") end,true)
    button(362,440,123,CamRecorderText("AccessClearPIN"),function() p:act("pin",{pin=""}) end,true)
    p.claim=button(15,489,470,CamRecorderText("AccessClaim"),function() p:act("claim",{}) end)
    p.claim:setVisible(false)
    p.transfer=button(15,548,470,CamRecorderText("AccessTransfer"),function()
        local user=p.username:getText()
        local box=ISTextBox:new(0,0,380,170,CamRecorderText("AccessTransferConfirm",user),"",p,
            function(_,b) if b.internal=="OK" then p:act("transfer",{user=user}) end end)
        box:initialise();CamRecorderEscape.attach(box,CamRecorderEscape.cancelDialog);box:addToUIManager()
    end)
    CamRecorderEscape.attach(p,Panel.close)
    if parent then
        parent:addChild(p);parent.accessPanel=p
        CamRecorderSecurityCameraUI.showControls(parent,false)
    else
        p:addToUIManager()
    end
    UI.panel=p;CamRecorderAccess.request(camera,playerNum);return p
end

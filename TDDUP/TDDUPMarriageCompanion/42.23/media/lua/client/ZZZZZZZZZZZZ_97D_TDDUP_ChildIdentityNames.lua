-- HF67G3L.4 Child Identity + Family Names
-- Central source for child portrait label and family-dialogue address names.
-- Old records with name="Baby" / actor forename="Child" are placeholders, not
-- real names. The player can set a first name and two family pet names.

pcall(require, "ISUI/ISCollapsableWindow")
pcall(require, "ISUI/ISTextEntryBox")
pcall(require, "ISUI/ISButton")

TDDUPChildIdentityNames = TDDUPChildIdentityNames or {}
local I = TDDUPChildIdentityNames
I.VERSION = "0.1-hf67g3l4-child-name-pet-names"
I._window = I._window or nil

local function safe(label,fn,fallback)
    local ok,a,b,c=pcall(fn)
    if ok then
        if a==nil then return fallback,b,c end
        return a,b,c
    end
    print("[TDDUP ChildIdentity] "..tostring(label).." failed: "..tostring(a))
    return fallback
end

local function trim(v)
    local s=tostring(v or "")
    s=s:gsub("^%s+",""):gsub("%s+$","")
    return s
end

local function genericName(v)
    local s=trim(v):lower()
    if s=="" then return true end
    if s=="baby" or s=="child" or s=="kid" or s=="kiddo" or s=="toddler" then return true end
    if s:match("^baby%s") or s:match("^child%s") then return true end
    return false
end

local function md(actor)
    if not actor or not actor.getModData then return nil end
    return safe("getModData",function() return actor:getModData() end,nil)
end

function I.ResolveChild()
    if TDDUPChildLocomotion and type(TDDUPChildLocomotion.ResolveChild)=="function" then
        local a=select(1,safe("ResolveChild",function() return TDDUPChildLocomotion.ResolveChild() end,nil))
        if a then return a end
    end
    if TDDUPMorph and type(TDDUPMorph.GetLastActor)=="function" then
        local a=safe("GetLastActor",function() return TDDUPMorph.GetLastActor() end,nil)
        if a then return a end
    end
    if TDDUPChildRetention and TDDUPChildRetention._lastActor then
        return TDDUPChildRetention._lastActor
    end
    return nil
end

function I.Record(child)
    child=child or I.ResolveChild()
    local m=md(child) or {}
    local r=m.WolfBondChildhood or m.WolfBondChildRecord
    if type(r)=="table" then return r end
    return nil
end

local function descriptorNames(child)
    if not child or not child.getDescriptor then return "","" end
    local d=safe("descriptor",function() return child:getDescriptor() end,nil)
    if not d then return "","" end
    local first=d.getForename and safe("forename",function() return d:getForename() end,"") or ""
    local last=d.getSurname and safe("surname",function() return d:getSurname() end,"") or ""
    return trim(first),trim(last)
end

function I.GetGivenName(child)
    child=child or I.ResolveChild()
    local r=I.Record(child) or {}
    for _,key in ipairs({"displayName","firstName","childName","name"}) do
        local v=trim(r[key])
        if not genericName(v) then return v end
    end
    local first=descriptorNames(child)
    if not genericName(first) then return first end
    return nil
end

function I.GetPetNames(child)
    local r=I.Record(child) or {}
    local out={}
    for _,key in ipairs({"petName1","petName2"}) do
        local v=trim(r[key])
        if v~="" and not genericName(v) then out[#out+1]=v end
    end
    return out
end

function I.GetPortraitName(child)
    local given=I.GetGivenName(child)
    if given then return given end
    local pets=I.GetPetNames(child)
    if pets[1] then return pets[1] end
    return "Kiddo"
end

function I.GetAddressName(child,allowPet)
    local given=I.GetGivenName(child)
    local pets=I.GetPetNames(child)
    if allowPet~=false and #pets>0 then
        local usePet=true
        if given and ZombRand then
            usePet=safe("ZombRand",function() return ZombRand(100)<60 end,true)==true
        end
        if usePet then
            local idx=1
            if #pets>1 and ZombRand then
                idx=(safe("ZombRandPet",function() return ZombRand(#pets) end,0) or 0)+1
            end
            return pets[idx] or pets[1]
        end
    end
    return given or pets[1] or "kiddo"
end

local function applyDescriptor(child,first)
    if not child or not child.getDescriptor then return end
    local d=safe("descriptor",function() return child:getDescriptor() end,nil)
    if d and d.setForename then
        safe("setForename",function() d:setForename(first) return true end,false)
    end
end

function I.SetNames(first,pet1,pet2)
    local child=I.ResolveChild()
    local r=I.Record(child)
    if not child or not r then return false,"child_or_record_missing" end

    first=trim(first)
    pet1=trim(pet1)
    pet2=trim(pet2)
    if genericName(first) then first="" end

    if first~="" then
        r.name=first
        r.displayName=first
        r.firstName=first
        r.childName=first
        applyDescriptor(child,first)
    end
    r.petName1=pet1~="" and pet1 or nil
    r.petName2=pet2~="" and pet2 or nil
    r.identityNamesVersion=I.VERSION

    local m=md(child)
    if m then
        m.WolfBondChildDisplayName=first~="" and first or nil
        m.WolfBondChildPetName1=r.petName1
        m.WolfBondChildPetName2=r.petName2
    end

    if TDDUPChildRetention and type(TDDUPChildRetention.CaptureLive)=="function" then
        safe("CaptureLive",function()
            return TDDUPChildRetention.CaptureLive(child,"child_identity_update")
        end,false)
    end

    print("[TDDUP ChildIdentity] saved"
        .." first="..tostring(first~="" and first or "<placeholder>")
        .." pet1="..tostring(r.petName1)
        .." pet2="..tostring(r.petName2)
        .." portrait="..tostring(I.GetPortraitName(child)))
    return true
end

TDDUPChildIdentityWindow = TDDUPChildIdentityWindow or ISCollapsableWindow:derive("TDDUPChildIdentityWindow")

function TDDUPChildIdentityWindow:prerender()
    ISCollapsableWindow.prerender(self)
    self:drawText("Child Identity & Family Names",16,28,1,1,1,1,UIFont.Medium)
    self:drawText("First name",16,66,0.9,0.9,0.9,1,UIFont.Small)
    self:drawText("Pet name 1",16,106,0.9,0.9,0.9,1,UIFont.Small)
    self:drawText("Pet name 2",16,146,0.9,0.9,0.9,1,UIFont.Small)
    self:drawText("Portrait uses the first real name; family dialogue may use either pet name.",16,182,0.75,0.75,0.75,1,UIFont.Small)
end

function TDDUPChildIdentityWindow:createChildren()
    ISCollapsableWindow.createChildren(self)
    local child=I.ResolveChild()
    local r=I.Record(child) or {}
    local first=I.GetGivenName(child) or ""

    self.first=ISTextEntryBox:new(first,125,60,260,24)
    self.first:initialise(); self.first:instantiate(); self.first:setMaxLines(1); self.first:setMaxTextLength(40); self:addChild(self.first)
    self.pet1=ISTextEntryBox:new(trim(r.petName1),125,100,260,24)
    self.pet1:initialise(); self.pet1:instantiate(); self.pet1:setMaxLines(1); self.pet1:setMaxTextLength(40); self:addChild(self.pet1)
    self.pet2=ISTextEntryBox:new(trim(r.petName2),125,140,260,24)
    self.pet2:initialise(); self.pet2:instantiate(); self.pet2:setMaxLines(1); self.pet2:setMaxTextLength(40); self:addChild(self.pet2)

    self.save=ISButton:new(16,self.height-38,110,26,"Save",self,TDDUPChildIdentityWindow.onSave)
    self.save:initialise(); self.save:instantiate(); self:addChild(self.save)
    self.defaults=ISButton:new(136,self.height-38,120,26,"Pet Defaults",self,TDDUPChildIdentityWindow.onDefaults)
    self.defaults:initialise(); self.defaults:instantiate(); self:addChild(self.defaults)
    self.close=ISButton:new(self.width-126,self.height-38,110,26,"Close",self,TDDUPChildIdentityWindow.onClose)
    self.close:initialise(); self.close:instantiate(); self:addChild(self.close)
end

function TDDUPChildIdentityWindow:onDefaults()
    if self.pet1 then self.pet1:setText("Kiddo") end
    if self.pet2 then self.pet2:setText("Sweetheart") end
end

function TDDUPChildIdentityWindow:onSave()
    local ok,why=I.SetNames(
        self.first and self.first:getText() or "",
        self.pet1 and self.pet1:getText() or "",
        self.pet2 and self.pet2:getText() or "")
    if ok then self:removeFromUIManager(); I._window=nil end
end

function TDDUPChildIdentityWindow:onClose()
    self:removeFromUIManager(); I._window=nil
end

function I.OpenEditor()
    if I._window then
        safe("existingWindow",function() I._window:bringToTop(); return true end,false)
        return true
    end
    if not I.ResolveChild() then return false,"child_missing" end
    local w,h=420,250
    local sw=getCore and getCore():getScreenWidth() or 1280
    local sh=getCore and getCore():getScreenHeight() or 720
    local win=TDDUPChildIdentityWindow:new((sw-w)/2,(sh-h)/2,w,h)
    win:initialise(); win:instantiate(); win:addToUIManager()
    I._window=win
    return true
end

function TDDUP_ChildIdentity_OpenEditor() return I.OpenEditor() end
function TDDUP_ChildIdentity_SetName(name) return I.SetNames(name,nil,nil) end
function TDDUP_ChildIdentity_Status()
    local child=I.ResolveChild(); local r=I.Record(child) or {}; local pets=I.GetPetNames(child)
    print("[TDDUP ChildIdentity] STATUS"
        .." version="..I.VERSION
        .." actor="..tostring(child)
        .." recordName="..tostring(r.name)
        .." given="..tostring(I.GetGivenName(child))
        .." portrait="..tostring(I.GetPortraitName(child))
        .." pet1="..tostring(pets[1])
        .." pet2="..tostring(pets[2])
        .." placeholderRecord="..tostring(genericName(r.name)))
    return child,r
end

print("[TDDUP ChildIdentity] loaded "..I.VERSION
    .." portraitUsesRealName=true familyPetNames=true placeholderBabyChildRejected=true")

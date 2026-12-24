-- TDDUP B42.23 NPC appearance editor. TDDUP-owned; no Bridge dependency.
-- Preview is built from a disposable SurvivorDesc. Apply is the only NPC mutation.
require "ISUI/ISCollapsableWindow"
require "ISUI/ISLabel"
require "ISUI/ISTextEntryBox"
require "ISUI/ISButton"
require "ISUI/ISComboBox"
require "ISUI/ISUI3DModel"

TDDUPAppearanceEditor = TDDUPAppearanceEditor or {}
local A = TDDUPAppearanceEditor
A.VERSION, A.MAX_LOOKS = "0.4.0-b42.23", 40
A.instance = A.instance or nil

local function safe(fn, fallback)
    local ok, value = pcall(fn)
    if ok and value ~= nil then return value end
    return fallback
end
local function javaList(list)
    local out = {}
    if list then pcall(function() for i=0,list:size()-1 do out[#out+1]=list:get(i) end end) end
    return out
end
local function colorRead(c)
    if not c then return {r=.2,g=.14,b=.1} end
    return {r=safe(function() return c:getRedFloat() end,.2),g=safe(function() return c:getGreenFloat() end,.14),b=safe(function() return c:getBlueFloat() end,.1)}
end
local function colorMake(c)
    local r,g,b=tonumber(c and c.r) or 0,tonumber(c and c.g) or 0,tonumber(c and c.b) or 0
    if ImmutableColor then return safe(function() return ImmutableColor.new(r,g,b) end,nil) end
    if Color then return safe(function() return Color.new(r,g,b,1) end,nil) end
    return nil
end
local function visualOf(actor) return safe(function() return actor:getHumanVisual() end,nil) end
local function genderOf(actor)
    local desc=safe(function() return actor:getDescriptor() end,nil)
    return safe(function() return desc:isFemale() end,false) and "female" or "male"
end
local function actorMD(actor) return safe(function() return actor:getModData() end,nil) end
local function skinNameFor(gender,index)
    local prefix=gender=="male" and "MaleBody" or "FemaleBody"
    return prefix..string.format("%02d",math.max(1,math.min(5,math.floor(tonumber(index) or 0)+1)))
end

local function vsmModules()
    local d,p,m=rawget(_G,"VSMDetails"),rawget(_G,"VSMPolicy"),rawget(_G,"VSMMorphPolicy")
    if not d then d=safe(function() return require "VSMDetails" end,nil) end
    if not p then p=safe(function() return require "VSMPolicy" end,nil) end
    if not m then m=safe(function() return require "VSMMorphPolicy" end,nil) end
    if type(d)=="table" and type(p)=="table" and type(m)=="table" then return d,p,m end
end
local function vsmDefaults(actor)
    local d,p,m=vsmModules()
    if not d then return nil end
    local md=actorMD(actor) or {}
    return {
        height=tonumber(md.ZomboidTest1_HeightCm_v1) or 175,
        shape=tonumber(md.VSM_BodyShape) or 0,
        muscle=tonumber(md.VSM_Muscular) or 0,
        details=type(md.VSM_Details)=="string" and md.VSM_Details or (d.ZERO or ""),
        bodyModel=tostring(md.VSM_BodyModel or "original")
    }
end
local function snapshot(actor)
    local v=visualOf(actor); if not v then return nil end
    local md=actorMD(actor); local old=md and md.TDDUPAppearance or {}
    local details=type(old.details)=="table" and old.details or {}
    local makeup=type(old.makeup)=="table" and old.makeup or {}
    local skin=tonumber(safe(function() return v:getSkinTextureIndex() end,0)) or 0
    local hair=safe(function() return v:getHairModel() end,"")
    local beard=safe(function() return v:getBeardModel() end,"")
    local gender=genderOf(actor)
    return {
        gender=gender,skin=skin,skinName=skinNameFor(gender,skin),
        hair=tostring(hair or ""),beard=tostring(beard or ""),
        hairColor=colorRead(safe(function() return v:getHairColor() end,nil)),
        beardColor=colorRead(safe(function() return v:getBeardColor() end,nil)),
        face=tostring(old.face or ""),details=details,muscle=tonumber(old.muscle) or 0,
        makeup=makeup,vsm=vsmDefaults(actor)
    }
end
local function copyData(d)
    d=type(d)=="table" and d or {}
    local hc=type(d.hairColor)=="table" and d.hairColor or {}
    local bc=type(d.beardColor)=="table" and d.beardColor or {}
    local details=type(d.details)=="table" and d.details or {}
    local makeup=type(d.makeup)=="table" and d.makeup or {}
    local o={gender=d.gender=="female" and "female" or "male",skin=tonumber(d.skin) or 0,skinName=tostring(d.skinName or ""),
        hair=tostring(d.hair or ""),beard=tostring(d.beard or ""),hairColor={r=tonumber(hc.r) or .2,g=tonumber(hc.g) or .14,b=tonumber(hc.b) or .1},
        beardColor={r=tonumber(bc.r) or .2,g=tonumber(bc.g) or .14,b=tonumber(bc.b) or .1},face=tostring(d.face or ""),details={},muscle=tonumber(d.muscle) or 0,makeup={}}
    for i,v in ipairs(details) do o.details[i]=v end
    for i,v in ipairs(makeup) do o.makeup[i]=v end
    if type(d.vsm)=="table" then o.vsm={height=tonumber(d.vsm.height) or 175,shape=tonumber(d.vsm.shape) or 0,muscle=tonumber(d.vsm.muscle) or 0,details=tostring(d.vsm.details or ""),bodyModel=tostring(d.vsm.bodyModel or "original")} end
    return o
end

local function hairCatalog(gender)
    local out,seen={},{}
    local female=gender=="female"
    local ids=safe(function() return getAllHairStyles(female) end,nil)
    local manager=safe(function() return getHairStylesInstance() end,nil)
    if ids and manager then
        local count=tonumber(safe(function() return ids:size() end,0)) or 0
        for i=0,count-1 do
            local id=tostring(safe(function() return ids:get(i) end,"") or "")
            if not seen[id] then
                local style
                if id=="" then style=true
                elseif female then style=safe(function() return manager:FindFemaleStyle(id) end,nil)
                else style=safe(function() return manager:FindMaleStyle(id) end,nil) end
                local selectable=id=="" or (style and safe(function() return not style:isNoChoose() end,false))
                if selectable then
                    seen[id]=true
                    local key=id=="" and "IGUI_Hair_Bald" or ("IGUI_Hair_"..id)
                    local label=safe(function() return getText(key) end,id=="" and "Bald" or id)
                    if not label or label==key then label=id=="" and "Bald" or id end
                    out[#out+1]={label=tostring(label),value=id}
                end
            end
        end
    end
    table.sort(out,function(a,b) return a.label<b.label end)
    return out
end
local function beardCatalog()
    local out={{label="None",value=""}}
    pcall(function()
        for _,id in ipairs(javaList(getAllBeardStyles())) do
            id=tostring(id or "")
            local label=id=="" and "None" or safe(function() return getText("IGUI_Beard_"..id) end,id)
            if not label or label=="IGUI_Beard_"..id then label=id end
            out[#out+1]={label=tostring(label),value=id}
        end
    end)
    return out
end
local function colorCatalog()
    local out={}
    pcall(function()
        local d=SurvivorFactory.CreateSurvivor()
        local cs=d:getCommonHairColor()
        for i=0,cs:size()-1 do local c=cs:get(i); out[#out+1]={label="Color "..(i+1),value={r=c:getRedFloat(),g=c:getGreenFloat(),b=c:getBlueFloat()}} end
    end)
    if #out==0 then
        for i,c in ipairs({{.05,.03,.02},{.2,.1,.05},{.42,.2,.08},{.68,.4,.16},{.82,.7,.45},{.62,.62,.62},{.92,.92,.92},{.55,.12,.12}}) do out[#out+1]={label="Color "..i,value={r=c[1],g=c[2],b=c[3]}} end
    end
    return out
end
local function spnccData() return safe(function() return require "CharacterCustomisation/SPNCC_Data" end,nil) end
local function muscleItemFor(gender)
    local data=spnccData()
    if type(data)~="table" or type(data.Muscle)~="table" then return nil end
    return gender=="male" and data.Muscle[1] or data.Muscle[2]
end
local function spnccCatalog(gender,kind)
    local out={}
    local d=spnccData(); if type(d)~="table" then return out end
    local srcs=kind=="face" and {gender=="male" and d.MaleFaces or d.FemaleFaces} or {d.BodyDetails}
    for _,src in ipairs(srcs) do
        if type(src)=="table" then for _,e in pairs(src) do
            if type(e)=="table" and type(e.name)=="string" then
                local ok=kind=="face" or (gender=="male" and e.male~=false or gender=="female" and e.female~=false)
                if ok then
                    local key=(kind=="face" and "IGUI_Face_" or "IGUI_Detail_")..tostring(e.display or e.name)
                    local label=safe(function() return getText(key) end,tostring(e.display or e.name))
                    if not label or label==key then label=tostring(e.display or e.name) end
                    out[#out+1]={label=label,value=e.name,entry=e}
                end
            end
        end end
    end
    table.sort(out,function(a,b) return a.label<b.label end)
    return out
end
local function makeupCatalog()
    local out={FullFace={},Eyes={},EyesShadow={},Lips={}}
    local defs=rawget(_G,"MakeUpDefinitions")
    if type(defs)=="table" and type(defs.makeup)=="table" then
        for _,m in ipairs(defs.makeup) do if type(m)=="table" and type(m.item)=="string" and out[m.category or "FullFace"] then
            local name=tostring(m.name or m.item); local key="MakeUpType_"..name
            local label=safe(function() return getText(key) end,name); if not label or label==key then label=name end
            out[m.category or "FullFace"][#out[m.category or "FullFace"]+1]={label=label,value=m.item}
        end end
    end
    return out
end
local function findEntry(entries,name) for _,e in ipairs(entries or {}) do if e.value==name then return e.entry end end end
local function addOverlay(desc,itemType,texture)
    if type(itemType)~="string" or itemType=="" then return end
    local item=safe(function() return InventoryItemFactory.CreateItem(itemType) end,nil); if not item then return end
    pcall(function() if texture~=nil and item:getVisual() then item:getVisual():setBaseTexture(texture); item:getVisual():setTextureChoice(texture) end end)
    local loc=safe(function() return item:getBodyLocation() end,nil)
    if loc then pcall(function() desc:setWornItem(loc,item) end) end
end
local function buildPreviewDesc(d)
    local desc=safe(function() return SurvivorFactory.CreateSurvivor() end,nil); if not desc then return nil end
    pcall(function() desc:setFemale(d.gender=="female"); desc:getWornItems():clear() end)
    local v=safe(function() return desc:getHumanVisual() end,nil); if not v then return desc end
    pcall(function() v:clear() end)
    pcall(function() if v.setSkinTextureIndex then v:setSkinTextureIndex(math.floor(d.skin or 0)) end end)
    pcall(function() if v.setSkinTextureName then v:setSkinTextureName(skinNameFor(d.gender,d.skin)) end end)
    pcall(function() v:setHairModel(d.hair or "") end)
    local hc=colorMake(d.hairColor); if hc then pcall(function() v:setHairColor(hc) end) end
    pcall(function() v:setBeardModel(d.gender=="male" and (d.beard or "") or "") end)
    local bc=colorMake(d.beardColor)
    if bc then pcall(function() v:setBeardColor(bc); v:setNaturalBeardColor(bc) end) end
    local idx=math.floor(tonumber(d.skin) or 0)
    local face=findEntry(spnccCatalog(d.gender,"face"),d.face)
    if face then addOverlay(desc,face.id,face.textures and face.textures[idx+1] or ((tonumber(face.textureOffset) or 0)+idx)) end
    local muscleId=muscleItemFor(d.gender)
    if muscleId and (tonumber(d.muscle) or 0)>0 then addOverlay(desc,muscleId,idx+((tonumber(d.muscle)==2) and 5 or 0)) end
    for _,name in ipairs(d.details or {}) do
        local e=findEntry(spnccCatalog(d.gender,"detail"),name)
        if e then addOverlay(desc,e.id,e.textures and e.textures[idx+1] or ((tonumber(e.textureOffset) or 0)+idx)) end
    end
    for _,item in ipairs(d.makeup or {}) do addOverlay(desc,item,nil) end
    return desc
end
local function actorOverlay(actor,itemType,texture)
    local item=safe(function() return InventoryItemFactory.CreateItem(itemType) end,nil)
    if not item then return nil,"item creation failed: "..tostring(itemType) end
    if texture~=nil and item.getVisual then
        local ok,err=pcall(function() local visual=item:getVisual(); if visual then visual:setBaseTexture(texture); visual:setTextureChoice(texture) end end)
        if not ok then return nil,"texture setup failed for "..tostring(itemType)..": "..tostring(err) end
    end
    local loc=safe(function() return item:getBodyLocation() end,nil)
    if not loc then return nil,"body location unavailable for "..tostring(itemType) end
    local inv=safe(function() return actor:getInventory() end,nil)
    if not inv then return nil,"NPC inventory unavailable for "..tostring(itemType) end
    local added,addErr=pcall(function() inv:AddItem(item) end)
    if not added then return nil,"inventory add failed for "..tostring(itemType)..": "..tostring(addErr) end
    local worn,wornErr=pcall(function() actor:setWornItem(loc,item) end)
    if not worn then
        pcall(function() inv:Remove(item) end)
        return nil,"wear failed for "..tostring(itemType)..": "..tostring(wornErr)
    end
    local fullType=tostring(safe(function() return item:getFullType() end,itemType))
    local attached=safe(function() return actor:getWornItem(loc) end,nil)
    if not attached or tostring(safe(function() return attached:getFullType() end,""))~=fullType then
        pcall(function() inv:Remove(item) end)
        return nil,"NPC did not retain worn overlay: "..tostring(itemType)
    end
    return {location=tostring(loc),itemType=fullType}
end
local function applyAppearance(actor,d)
    local v=visualOf(actor); if not v then return false,"NPC human visual unavailable" end
    local desc=safe(function() return actor:getDescriptor() end,nil)
    local visualErrors={}
    local function visualCall(fn)
        local ok,err=pcall(fn)
        if not ok then visualErrors[#visualErrors+1]=tostring(err) end
    end
    if desc and desc.setFemale then visualCall(function() desc:setFemale(d.gender=="female") end) end
    if v.setSkinTextureIndex then visualCall(function() v:setSkinTextureIndex(math.max(0,math.floor(tonumber(d.skin) or 0))) end) end
    if v.setSkinTextureName then visualCall(function() v:setSkinTextureName(skinNameFor(d.gender,d.skin)) end) end
    if v.setHairModel then visualCall(function() v:setHairModel(d.hair or "") end) end
    if v.setBeardModel then visualCall(function() v:setBeardModel(d.gender=="male" and (d.beard or "") or "") end) end
    local hc=colorMake(d.hairColor); if hc and v.setHairColor then visualCall(function() v:setHairColor(hc) end) end
    local bc=colorMake(d.beardColor)
    if bc and v.setBeardColor then visualCall(function() v:setBeardColor(bc); if v.setNaturalBeardColor then v:setNaturalBeardColor(bc) end end) end
    if #visualErrors>0 then
        local message="Appearance partially applied; visual setters failed: "..table.concat(visualErrors,"; ")
        print("[TDDUP Appearance] "..message)
        return false,message
    end
    local md=actorMD(actor); if not md then return false,"NPC ModData unavailable" end
    if type(md.TDDUPAppearance)~="table" then md.TDDUPAppearance={} end
    local saved=md.TDDUPAppearance
    local inv=safe(function() return actor:getInventory() end,nil)
    local previousOverlays=type(saved.overlayItems)=="table" and saved.overlayItems or {}
    for _,old in ipairs(previousOverlays) do
        if type(old)=="table" and old.location and old.itemType then
            local worn=safe(function() return actor:getWornItem(old.location) end,nil)
            if worn and safe(function() return worn:getFullType() end,"")==old.itemType then
                pcall(function() actor:setWornItem(old.location,nil) end)
                if inv then pcall(function() inv:Remove(worn) end) end
            end
        end
    end
    saved.overlayItems={}
    local idx=math.floor(tonumber(d.skin) or 0)
    local face=findEntry(spnccCatalog(d.gender,"face"),d.face)
    local muscleId=muscleItemFor(d.gender)
    local overlayErrors={}
    local function addActorOverlay(itemType,texture)
        local rec,err=actorOverlay(actor,itemType,texture)
        if rec then saved.overlayItems[#saved.overlayItems+1]=rec
        else overlayErrors[#overlayErrors+1]=tostring(err or itemType) end
    end
    if muscleId and (tonumber(d.muscle) or 0)>0 then
        addActorOverlay(muscleId,idx+((tonumber(d.muscle)==2) and 5 or 0))
    end
    if face and face.id then
        local tex=face.textures and face.textures[idx+1] or ((tonumber(face.textureOffset) or 0)+idx)
        addActorOverlay(face.id,tex)
    end
    for _,name in ipairs(d.details or {}) do
        local e=findEntry(spnccCatalog(d.gender,"detail"),name)
        if e and e.id then
            local tex=e.textures and e.textures[idx+1] or ((tonumber(e.textureOffset) or 0)+idx)
            addActorOverlay(e.id,tex)
        end
    end
    for _,itemType in ipairs(d.makeup or {}) do addActorOverlay(itemType,nil) end
    if #overlayErrors>0 then
        local message="Appearance partially applied; clothing overlays failed: "..table.concat(overlayErrors,"; ")
        print("[TDDUP Appearance] "..message)
        return false,message
    end
    saved.face=d.face or ""; saved.details={}; saved.makeup={}
    for i,x in ipairs(d.details or {}) do saved.details[i]=x end
    for i,x in ipairs(d.makeup or {}) do saved.makeup[i]=x end
    saved.muscle=tonumber(d.muscle) or 0
    if type(d.vsm)=="table" then
        md.ZomboidTest1_HeightCm_v1=tonumber(d.vsm.height) or 175
        md.VSM_BodyShape=tonumber(d.vsm.shape) or 0
        md.VSM_Muscular=tonumber(d.vsm.muscle) or 0
        md.VSM_Details=tostring(d.vsm.details or "")
        md.VSM_BodyModel=tostring(d.vsm.bodyModel or "original")
        md.VSM_CompanionManaged=true
    end
    pcall(function() if actor.resetModelNextFrame then actor:resetModelNextFrame() elseif actor.resetModel then actor:resetModel() end end)
    return true
end

local Window=ISCollapsableWindow:derive("TDDUPAppearanceWindow")
function Window:initialise() ISCollapsableWindow.initialise(self); self.title="TDDUP - Appearance: "..tostring(safe(function() return self.actor:getFullName() end,"NPC")) end
function Window:registerSectionControl(o)
    if not self.currentSection then return o end
    self.sectionControls=self.sectionControls or {}
    self.sectionControls[self.currentSection]=self.sectionControls[self.currentSection] or {}
    local controls=self.sectionControls[self.currentSection]
    controls[#controls+1]=o
    return o
end
function Window:label(text,x,y)
    local o=ISLabel:new(x,y+3,20,tostring(text),UIFont.Small,1,1,1,1,true)
    self:addChild(o)
    return self:registerSectionControl(o)
end
function Window:combo(key,label,opts,x,y,w)
    self:label(label,x,y)
    local c=ISComboBox:new(x+142,y,math.max(90,w-142),24,self,Window.onChanged)
    c:initialise(); c:instantiate()
    for _,e in ipairs(opts or {}) do c:addOptionWithData(e.label,e.value) end
    c.selected=(type(c.options)=="table" and #c.options>0) and 1 or 0
    self:addChild(c); self.combos[key]=c; self:registerSectionControl(c); return c
end
function Window:entry(key,label,value,x,y,w)
    self:label(label,x,y); local e=ISTextEntryBox:new(tostring(value or ""),x+142,y,w-142,24); e:initialise(); e:instantiate(); self:addChild(e); self.fields[key]=e; self:registerSectionControl(e); return e
end
function Window:createChildren()
    ISCollapsableWindow.createChildren(self)
    self.combos,self.fields={},{}
    self.sectionControls,self.tabButtons={},{}
    self.currentSection=nil

    local panelX=260
    local panelW=math.max(220,self.width-panelX-18)
    local tabW=math.floor(panelW/4)
    local tabs={{"body","Body"},{"hair","Hair"},{"beard","Beard"},{"face","Face"},{"details","Details"},{"makeup","Makeup"},{"bodyshape","Shape"},{"looks","Looks"}}
    for i,tab in ipairs(tabs) do
        local col=(i-1)%4
        local row=math.floor((i-1)/4)
        local bw=col==3 and (panelW-col*tabW) or tabW
        local btn=ISButton:new(panelX+col*tabW,34+row*28,bw-4,25,tab[2],self,Window.onTab)
        btn.tabKey=tab[1]; btn:initialise(); btn:instantiate()
        self:addChild(btn); self.tabButtons[#self.tabButtons+1]=btn
    end

    local previewH=math.max(180,math.min(330,self.height-230))
    self.preview=ISUI3DModel:new(18,72,220,previewH)
    self.preview:initialise(); self.preview:instantiate(); self:addChild(self.preview)
    pcall(function() self.preview:setState("idle"); self.preview:setDirection(IsoDirections.S); self.preview:setIsometric(false) end)
    self:label("Live NPC preview",18,72+previewH+5)
    self.previewButton=ISButton:new(18,72+previewH+30,220,26,"Refresh Preview",self,Window.onPreview)
    self.previewButton:initialise(); self.previewButton:instantiate(); self:addChild(self.previewButton)

    local x,y,w=panelX,100,panelW
    local colors=colorCatalog()
    local hair=hairCatalog(self.draft.gender)
    local faces={{label="Default face",value=""}}
    for _,e in ipairs(spnccCatalog(self.draft.gender,"face")) do faces[#faces+1]={label=e.label,value=e.value} end
    local details=spnccCatalog(self.draft.gender,"detail")
    local makeup=makeupCatalog()

    self.currentSection="body"
    self:combo("gender","Gender",{{label="Female",value="female"},{label="Male",value="male"}},x,y,w); y=y+32
    self:combo("skin","Skin tone",{{label="Tone 1",value=0},{label="Tone 2",value=1},{label="Tone 3",value=2},{label="Tone 4",value=3},{label="Tone 5",value=4}},x,y,w); y=y+32
    self:combo("muscle","Body build",{{label="Natural",value=0},{label="Lean",value=1},{label="Muscular",value=2}},x,y,w)

    self.currentSection="hair"; y=100
    self:combo("hair","Hair style",hair,x,y,w); y=y+32
    self:combo("hairColor","Hair colour",colors,x,y,w)

    self.currentSection="beard"; y=100
    self:combo("beard","Beard style",beardCatalog(),x,y,w); y=y+32
    self:combo("beardColor","Beard colour",colors,x,y,w)

    self.currentSection="face"; y=100
    self:combo("face","Face",faces,x,y,w)

    self.currentSection="details"; y=100
    self:combo("detail","Face/body detail",details,x,y,w); y=y+32
    local actionW=math.max(80,math.floor((w-150)/2))
    self.detailAdd=ISButton:new(x+142,y,actionW,24,"Add detail",self,Window.onAddDetail)
    self.detailAdd:initialise(); self.detailAdd:instantiate(); self:addChild(self.detailAdd); self:registerSectionControl(self.detailAdd)
    self.detailRemove=ISButton:new(x+150+actionW,y,math.max(80,w-150-actionW),24,"Remove last",self,Window.onRemoveDetail)
    self.detailRemove:initialise(); self.detailRemove:instantiate(); self:addChild(self.detailRemove); self:registerSectionControl(self.detailRemove)
    self.detailSummary=self:label("Selected details: none",x+142,y+32)

    self.currentSection="makeup"; y=100
    local labels={FullFace="Makeup - Full face",Eyes="Makeup - Eyes",EyesShadow="Makeup - Eye shadow",Lips="Makeup - Lips"}
    for _,cat in ipairs({"FullFace","Eyes","EyesShadow","Lips"}) do
        local opts={{label="None",value=""}}
        for _,e in ipairs(makeup[cat] or {}) do opts[#opts+1]=e end
        self:combo("makeup_"..cat,labels[cat],opts,x,y,w); y=y+32
    end

    self.currentSection="bodyshape"; y=100
    self.vsmActive=type(self.draft.vsm)=="table"
    if self.vsmActive then
        self:label("Body shape (Size Matters)",x,y); y=y+28
        self:entry("vsmHeight","Height (cm)",self.draft.vsm.height,x,y,w); y=y+32
        self:entry("vsmShape","Body shape (-100..100)",self.draft.vsm.shape,x,y,w); y=y+32
        self:entry("vsmMuscle","Body muscle (-100..100)",self.draft.vsm.muscle,x,y,w)
    else
        self:label("Size Matters body-shape integration not detected.",x,y)
    end

    self.currentSection="looks"; y=100
    self:label("Saved looks for this NPC",x,y); y=y+26
    self.looks=ISComboBox:new(x+142,y,math.max(90,w-142),24,self,Window.onLook)
    self.looks:initialise(); self.looks:instantiate(); self.looks.selected=0
    self:addChild(self.looks); self:registerSectionControl(self.looks); y=y+32
    self:entry("lookName","Preset name","",x,y,w); y=y+34
    local buttons={{"Apply",Window.onApply},{"Save Look",Window.onSave},{"Load Look",Window.onLoad},{"Delete",Window.onDelete}}
    local bw=math.max(80,math.floor((w-142-8)/2))
    for i,b in ipairs(buttons) do
        local row=math.floor((i-1)/2); local col=(i-1)%2
        local btn=ISButton:new(x+142+col*(bw+8),y+row*30,bw,26,b[1],self,b[2])
        btn:initialise(); btn:instantiate(); self:addChild(btn); self:registerSectionControl(btn)
    end

    self.status=ISLabel:new(18,self.height-64,20,"Changes are staged; Apply writes to the NPC.",UIFont.Small,1,1,1,1,true)
    self:addChild(self.status)
    self.applyMain=ISButton:new(panelX,self.height-40,130,28,"Apply to NPC",self,Window.onApply)
    self.applyMain:initialise(); self.applyMain:instantiate(); self:addChild(self.applyMain)
    self.cancelMain=ISButton:new(panelX+140,self.height-40,90,28,"Close",self,Window.onClose)
    self.cancelMain:initialise(); self.cancelMain:instantiate(); self:addChild(self.cancelMain)

    self:refreshControls()
    self:refreshLooks()
    self:refreshPreview()
    self:setTab("body")
end
function Window:setStatus(s) if self.status then self.status.name=tostring(s) end end
function Window:onTab(button) if button and button.tabKey then self:setTab(button.tabKey) end end
function Window:setTab(key)
    self.activeTab=key
    for section,items in pairs(self.sectionControls or {}) do
        local visible=section==key
        for _,control in ipairs(items) do if control and control.setVisible then control:setVisible(visible) end end
    end
    for _,button in ipairs(self.tabButtons or {}) do if button.setEnable then button:setEnable(button.tabKey~=key) end end
    self:refreshPreview()
end
function Window:readDraft()
    local d=self.draft
    for k,c in pairs(self.combos or {}) do
        local v=nil
        local selected=tonumber(c and c.selected) or 0
        if c and type(c.options)=="table" and selected>=1 and selected<=#c.options then
            v=safe(function() return c:getOptionData(selected) end,nil)
        end
        if k=="gender" then d.gender=v or d.gender elseif k=="skin" then d.skin=tonumber(v) or d.skin
        elseif k=="muscle" then d.muscle=tonumber(v) or d.muscle elseif k=="hair" then if v~=nil then d.hair=v end
        elseif k=="hairColor" and type(v)=="table" then d.hairColor=v elseif k=="beard" then if v~=nil then d.beard=v end
        elseif k=="beardColor" and type(v)=="table" then d.beardColor=v elseif k=="face" then if v~=nil then d.face=v end
        elseif string.sub(k,1,7)=="makeup_" then d.makeupByCategory=d.makeupByCategory or {}; d.makeupByCategory[string.sub(k,8)]=v or "" end
    end
    d.makeup={}
    for _,cat in ipairs({"FullFace","Eyes","EyesShadow","Lips"}) do local v=d.makeupByCategory and d.makeupByCategory[cat]; if v and v~="" then d.makeup[#d.makeup+1]=v end end
    if self.vsmActive and d.vsm then
        d.vsm.height=math.max(1,math.min(300,tonumber(self.fields.vsmHeight:getText()) or d.vsm.height))
        d.vsm.shape=math.max(-100,math.min(100,tonumber(self.fields.vsmShape:getText()) or d.vsm.shape))
        d.vsm.muscle=math.max(-100,math.min(100,tonumber(self.fields.vsmMuscle:getText()) or d.vsm.muscle))
    end
    return d
end
function Window:refreshControls()
    for k,c in pairs(self.combos) do
        local d=self.draft; local v=nil
        if k=="gender" then v=d.gender elseif k=="skin" then v=d.skin elseif k=="muscle" then v=d.muscle
        elseif k=="hair" then v=d.hair elseif k=="hairColor" then v=d.hairColor elseif k=="beard" then v=d.beard
        elseif k=="beardColor" then v=d.beardColor elseif k=="face" then v=d.face
        elseif string.sub(k,1,7)=="makeup_" then v=d.makeupByCategory and d.makeupByCategory[string.sub(k,8)] or "" end
        if type(c.options)=="table" then
            local found=0
            for i=1,#c.options do
                local ov=safe(function() return c:getOptionData(i) end,nil)
                if type(v)=="table" and type(ov)=="table" then
                    if math.abs((tonumber(v.r) or 0)-(tonumber(ov.r) or 0))<.02 and math.abs((tonumber(v.g) or 0)-(tonumber(ov.g) or 0))<.02 and math.abs((tonumber(v.b) or 0)-(tonumber(ov.b) or 0))<.02 then found=i; break end
                elseif ov==v then found=i; break end
            end
            c.selected=found
        end
    end
    self:refreshDetailSummary()
end
function Window:refreshDetailSummary()
    if self.detailSummary then self.detailSummary.name="Selected details: "..(#self.draft.details>0 and table.concat(self.draft.details,", ") or "none") end
end
function Window:refreshPreview()
    local desc=buildPreviewDesc(copyData(self:readDraft()))
    if not desc then self:setStatus("Preview unavailable: SurvivorFactory descriptor missing."); return end
    local ok,err=pcall(function() self.preview:setSurvivorDesc(desc); self.preview:setState("idle"); self.preview:setDirection(IsoDirections.S); self.preview:setIsometric(false) end)
    if not ok then self:setStatus("Preview failed: "..tostring(err)); return end
    local v=self.draft.vsm
    if v then self.preview.vsmHeightCm=v.height; self.preview.vsmBodyShape=v.shape; self.preview.vsmMuscular=v.muscle; self.preview.vsmDetails=v.details; self.preview.vsmBodyModel=v.bodyModel; self.preview.vsmMorphFemale=self.draft.gender=="female" end
end
function Window:onPreview() self:refreshPreview() end
function Window:onChanged()
    local before=self.draft.gender; self:readDraft()
    if before~=self.draft.gender then self:rebuildGenderCatalogs() end
    self:refreshPreview()
end
function Window:rebuildGenderCatalogs()
    local d=self:readDraft()
    local function fill(combo,opts,keep)
        combo:clear()
        for _,e in ipairs(opts or {}) do combo:addOptionWithData(e.label,e.value) end
        combo.selected=0
        if keep~=nil then
            for i=1,#combo.options do if combo:getOptionData(i)==keep then combo.selected=i; break end end
        end
        if combo.selected==0 and #combo.options>0 then combo.selected=1 end
    end
    fill(self.combos.hair,hairCatalog(d.gender),d.hair)
    d.hair=safe(function() return self.combos.hair:getSelectedData() end,d.hair) or ""
    local faces={{label="Default face",value=""}}; for _,e in ipairs(spnccCatalog(d.gender,"face")) do faces[#faces+1]={label=e.label,value=e.value} end
    fill(self.combos.face,faces,d.face)
    d.face=safe(function() return self.combos.face:getSelectedData() end,d.face) or ""
    fill(self.combos.detail,spnccCatalog(d.gender,"detail"),nil)
    if d.gender=="female" then d.beard=""; self.combos.beard.selected=1 end
    self:refreshPreview()
end
function Window:onAddDetail()
    local v=safe(function() return self.combos.detail:getSelectedData() end,nil)
    if not v then return end
    for _,x in ipairs(self.draft.details) do if x==v then self:setStatus("Detail already selected."); return end end
    self.draft.details[#self.draft.details+1]=v; self:refreshDetailSummary(); self:refreshPreview()
end
function Window:onRemoveDetail() if #self.draft.details>0 then table.remove(self.draft.details,#self.draft.details) end; self:refreshDetailSummary(); self:refreshPreview() end
function Window:refreshLooks()
    self.looks:clear()
    local md=actorMD(self.actor)
    local appearance=md and type(md.TDDUPAppearance)=="table" and md.TDDUPAppearance or nil
    local looks=appearance and type(appearance.looks)=="table" and appearance.looks or {}
    for _,v in ipairs(looks) do
        if type(v)=="table" and type(v.name)=="string" then self.looks:addOption(v.name) end
    end
    self.looks.selected=(#self.looks.options>0) and 1 or 0
end
function Window:onApply()
    local callOk,ok,err=pcall(applyAppearance,self.actor,copyData(self:readDraft()))
    if not callOk then
        local message="Apply failed safely: "..tostring(ok)
        print("[TDDUP Appearance] "..message)
        self:setStatus(message)
        return
    end
    if ok then
        self.draft=snapshot(self.actor); self.draft.makeupByCategory={}
        local cats=makeupCatalog()
        for _,it in ipairs(self.draft.makeup) do
            for cat,entries in pairs(cats) do for _,e in ipairs(entries) do if e.value==it then self.draft.makeupByCategory[cat]=it end end end
        end
        self:refreshControls(); self:refreshPreview(); self:setStatus("Appearance applied to NPC.")
    else self:setStatus("Apply failed: "..tostring(err)) end
end
function Window:onSave()
    local name=tostring(self.fields.lookName:getText() or ""):gsub("^%s+",""):gsub("%s+$","")
    if name=="" then self:setStatus("Enter a preset name."); return end
    if #name>40 then name=name:sub(1,40) end
    local md=actorMD(self.actor); if not md then self:setStatus("NPC ModData unavailable."); return end
    if type(md.TDDUPAppearance)~="table" then md.TDDUPAppearance={} end
    if type(md.TDDUPAppearance.looks)~="table" then md.TDDUPAppearance.looks={} end
    local looks=md.TDDUPAppearance.looks; local data=copyData(self:readDraft()); local replaced=false
    for _,v in ipairs(looks) do
        if type(v)=="table" and v.name==name then v.data=data; replaced=true; break end
    end
    if not replaced then if #looks>=A.MAX_LOOKS then self:setStatus("Maximum saved looks reached."); return end; looks[#looks+1]={name=name,data=data} end
    self:refreshLooks(); self:setStatus("Saved look: "..name)
end
function Window:onLook()
    local md=actorMD(self.actor)
    local appearance=md and type(md.TDDUPAppearance)=="table" and md.TDDUPAppearance or nil
    local looks=appearance and type(appearance.looks)=="table" and appearance.looks or {}
    local item=looks[self.looks.selected or 0]
    if type(item)~="table" or type(item.data)~="table" then return end
    self.draft=copyData(item.data); self.draft.makeupByCategory={}
    local cats=makeupCatalog()
    for _,it in ipairs(self.draft.makeup) do
        for cat,entries in pairs(cats) do
            for _,e in ipairs(entries) do if e.value==it then self.draft.makeupByCategory[cat]=it end end
        end
    end
    if self.vsmActive and self.draft.vsm then
        self.fields.vsmHeight:setText(tostring(self.draft.vsm.height))
        self.fields.vsmShape:setText(tostring(self.draft.vsm.shape))
        self.fields.vsmMuscle:setText(tostring(self.draft.vsm.muscle))
    end
    self:refreshControls(); self:refreshPreview()
    self:setStatus("Loaded "..tostring(item.name).."; Apply to NPC to commit.")
end
function Window:onLoad()
    local md=actorMD(self.actor)
    local appearance=md and type(md.TDDUPAppearance)=="table" and md.TDDUPAppearance or nil
    local looks=appearance and type(appearance.looks)=="table" and appearance.looks or {}
    local item=looks[self.looks.selected or 0]; if type(item)~="table" or type(item.data)~="table" then self:setStatus("Select a saved look."); return end
    self.draft=copyData(item.data); self.draft.makeupByCategory={}
    local cats=makeupCatalog()
    for _,it in ipairs(self.draft.makeup) do for cat,entries in pairs(cats) do for _,e in ipairs(entries) do if e.value==it then self.draft.makeupByCategory[cat]=it end end end end
    if self.vsmActive and self.draft.vsm then self.fields.vsmHeight:setText(tostring(self.draft.vsm.height)); self.fields.vsmShape:setText(tostring(self.draft.vsm.shape)); self.fields.vsmMuscle:setText(tostring(self.draft.vsm.muscle)) end
    self:refreshControls(); self:refreshPreview(); self:setStatus("Loaded "..item.name.."; press Apply.")
end
function Window:onDelete()
    local md=actorMD(self.actor)
    local appearance=md and type(md.TDDUPAppearance)=="table" and md.TDDUPAppearance or nil
    local looks=appearance and type(appearance.looks)=="table" and appearance.looks or {}
    local i=self.looks.selected or 0
    if i<1 or type(looks[i])~="table" then self:setStatus("Select a saved look."); return end
    local name=tostring(looks[i].name or "look"); table.remove(looks,i); self:refreshLooks(); self:setStatus("Deleted "..name)
end
function Window:onClose() ISCollapsableWindow.close(self); self:removeFromUIManager(); if A.instance==self then A.instance=nil end end

function A.open(actor)
    if not actor then return false end
    if A.instance then if A.instance.actor==actor then A.instance:bringToTop(); return true end; A.instance:onClose() end
    local d=snapshot(actor); if not d then return false end
    d.makeupByCategory={}
    local cats=makeupCatalog()
    for _,it in ipairs(d.makeup) do for cat,entries in pairs(cats) do for _,e in ipairs(entries) do if e.value==it then d.makeupByCategory[cat]=it end end end end
    local sw,sh=1280,800
    pcall(function() sw,sh=getCore():getScreenWidth(),getCore():getScreenHeight() end)
    sw=math.max(544,tonumber(sw) or 1280); sh=math.max(424,tonumber(sh) or 800)
    local w=math.min(980,sw-24)
    local h=math.min(720,sh-24)
    local x=math.max(0,math.floor((sw-w)/2))
    local y=math.max(0,math.floor((sh-h)/2))
    local win=Window:new(x,y,w,h)
    win.actor=actor; win.draft=copyData(d); win.draft.makeupByCategory=d.makeupByCategory; win.fields={}; win.combos={}
    win:initialise(); win:instantiate(); win:addToUIManager(); win:setVisible(true); A.instance=win
    return true
end
print("[TDDUP Appearance] loaded "..A.VERSION)
return A

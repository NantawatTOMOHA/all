require "ISUI/ISPanel"
require "ISUI/ISButton"
require "ISUI/ISScrollingListBox"
require "RPG_Client_Commands"

local Gene = require "RPG_Shared_GeneTraits"
local UI = ISPanel:derive('RPGGeneEditingUI')
UI.instance = nil

local function tr(key, fallback)
    local value = getText(key)
    if not value or value == key then return fallback end
    return value
end

function UI:new(x,y,w,h,player)
    local o = ISPanel:new(x,y,w,h)
    setmetatable(o,self);self.__index=self
    o.player=player
    o.mode='add'
    o.background=true
    o.backgroundColor={r=0.035,g=0.025,b=0.065,a=0.98}
    o.borderColor={r=0.7,g=0.36,b=0.94,a=0.95}
    o.listCache={}
    o:initialise()
    return o
end

function UI:addButton(x,y,w,text,callback)
    local b=ISButton:new(x,y,w,30,text,self,callback)
    b:initialise();b:instantiate();self:addChild(b)
    return b
end

-- Clear the *fixed viewport* every frame, independently of the scroll offset.
-- Drawing only translucent alternate/selected rows allowed text from previous
-- frames to remain visible as grey ghosted labels while scrolling in B42.
local function drawTraitListBackdrop(list)
    list:drawRectStatic(0,0,list.width,list.height,1,0.025,0.030,0.045)
    ISScrollingListBox.prerender(list)
end

-- Keep the trait icons and selection styling, but paint every row opaque.
function UI.drawTraitItem(list, y, item, alt)
    local height=(item and item.height) or list.itemheight or 30
    -- ScrollingListBox passes content-space y coordinates to the row renderer.
    local scrollY=list:getYScroll()
    if y+scrollY+height <= 0 or y+scrollY >= list.height then
        return y+height
    end
    local row=item and item.item
    local selected=list.items and list.items[list.selected]==item
    if selected then
        list:drawRect(0,y,list.width,height,1,0.26,0.16,0.35)
        list:drawRect(0,y,4,height,1,0.83,0.54,1)
    elseif alt then
        list:drawRect(0,y,list.width,height,1,0.065,0.068,0.098)
    else
        list:drawRect(0,y,list.width,height,1,0.038,0.042,0.065)
    end
    list:drawRect(0,y+height-1,list.width,1,0.65,0.18,0.15,0.24)
    if not row then return y+height end
    local iconSize=24
    local iconX=7
    local iconY=y+math.floor((height-iconSize)/2)
    if row.iconTexture then
        list:drawTextureScaled(row.iconTexture,iconX,iconY,iconSize,iconSize,1,1,1,1)
    else
        local positive=row.action=='add'
        local r,g,b=positive and 0.17 or 0.75,positive and 0.72 or 0.27,positive and 0.39 or 0.29
        list:drawRect(iconX,iconY,iconSize,iconSize,0.95,0.09,0.10,0.15)
        list:drawRect(iconX+2,iconY+2,iconSize-4,iconSize-4,0.36,r,g,b)
        list:drawText(positive and '+' or '-',iconX+8,iconY+3,r,g,b,1,UIFont.Small)
    end
    list:drawText(item.text or row.name or '',iconX+iconSize+10,y+7,0.95,0.94,1,1,UIFont.Small)
    return y+height
end

function UI:createChildren()
    if self.list then return end
    if ISPanel.createChildren then ISPanel.createChildren(self) end
    self.addTab=self:addButton(20,54,180,'+  '..tr('UI_RPG_Gene_Add','Add positive'),UI.onAdd)
    self.removeTab=self:addButton(210,54,180,'-  '..tr('UI_RPG_Gene_Remove','Remove negative'),UI.onRemove)
    self.list=ISScrollingListBox:new(20,100,self.width-40,self.height-208)
    self.list:initialise();self.list:instantiate()
    self.list.itemheight=30 -- provide room for each trait's vanilla icon
    self.list.doDrawItem=UI.drawTraitItem
    self.list.font=UIFont.Small
    self.list.backgroundColor={r=0.025,g=0.030,b=0.045,a=1}
    self.list.textColor={r=0.95,g=0.94,b=1,a=1}
    self.list.prerender=drawTraitListBackdrop
    self.list.drawBorder=true
    self:addChild(self.list)
    self.applyButton=self:addButton(20,self.height-96,self.width-160,tr('UI_RPG_Gene_Apply','Apply selection'),UI.onApply)
    self:addButton(self.width-130,self.height-96,110,tr('UI_RPG_Gene_Close','Close'),UI.onClose)
    self:refreshList()
end

function UI:onAdd()
    self.pending=false;self.mode='add';self:refreshList()
end
function UI:onRemove()
    self.pending=false;self.mode='remove';self:refreshList()
end

function UI:refreshList()
    if not self.list then return end
    self.list:clear()
    local st=(RPG_ClientState and RPG_ClientState.state) or {}
    local canEdit=type(st.nodes)=='table' and st.nodes.GeneEditing   -- 1.0.4e: no Memory Stone node any more
    if not canEdit then return end
    self.listCache={}
    local multiplayer = isMultiplayer and isMultiplayer() or false
    for _,row in ipairs(Gene.catalog(multiplayer)) do
        if row.action==self.mode then
            local owned=Gene.has(self.player,row.trait)
            local wanted=(self.mode=='add' and not owned) or (self.mode=='remove' and owned)
            if wanted and (self.mode ~= 'add' or not Gene.conflicts(self.player,row.definition)) then
                -- B42 exposes the actual vanilla icon through the trait definition.
                -- Some modded traits may have no icon: draw a +/- fallback for those.
                local texture=nil
                if row.definition and row.definition.getTexture then
                    local ok, tex=pcall(function() return row.definition:getTexture() end)
                    if ok then texture=tex end
                end
                row.iconTexture=texture
                local label=string.format('%s    [%d SP]',row.name,row.cost)
                self.list:addItem(label,row)
                self.listCache[#self.listCache+1]=row
            end
        end
    end
end

function UI:onApply()
    local idx=self.list and self.list.selected or 0
    if not idx or idx < 1 then return end
    local selected=self.list.items[idx]
    local row=selected and selected.item
    if not row then return end
    local st=(RPG_ClientState and RPG_ClientState.state) or {}
    local balance=(tonumber(st.skillPoints) or 0)-(tonumber(st.spentPoints) or 0)-(tonumber(st.geneSpentPoints) or 0)
    if balance < row.cost then return end
    if self.pending then return end
    self.pending=true
    if RPG_ClientCommands and RPG_ClientCommands.GeneEditTrait then
        RPG_ClientCommands.GeneEditTrait(self.mode,row.id)
    end
    -- Next server state acknowledges completion; no optimistic local trait edits.
end

function UI:prerender()
    ISPanel.prerender(self)
    self:drawText(tr('UI_RPG_Gene_Title','GENE EDITING'),20,15,0.82,0.58,1,1,UIFont.Medium)
    local st=(RPG_ClientState and RPG_ClientState.state) or {}
    local available=(tonumber(st.skillPoints) or 0)-(tonumber(st.spentPoints) or 0)-(tonumber(st.geneSpentPoints) or 0)
    self:drawText(tr('UI_RPG_Gene_Available','Available SP')..': '..tostring(math.max(0,available)),self.width-230,20,1,0.85,0.4,1,UIFont.Small)
    local caption=tr('UI_RPG_Gene_Warning','Only runtime-safe traits. Trait edits permanently spend SP.')
    self:drawText(caption,20,self.height-54,0.8,0.75,0.88,1,UIFont.Small)
end

function UI:update()
    ISPanel.update(self)
    local st=(RPG_ClientState and RPG_ClientState.state) or nil
    if st and st.rpgSyncSeq and st.rpgSyncSeq ~= self.lastSeq then
        self.lastSeq=st.rpgSyncSeq
        self.pending=false
        self:refreshList()
    end
end

function UI:onClose()
    self:removeFromUIManager(); UI.instance=nil
end
function UI:onKeyPress(key)
    if key == Keyboard.KEY_ESCAPE then self:onClose(); return true end
    return false
end

function UI.open(player)
    if UI.instance then UI.instance:bringToTop();return end
    player=player or getSpecificPlayer(0)
    if not player then return end
    local core=getCore()
    local w,h=720,600
    local panel=UI:new(math.floor((core:getScreenWidth()-w)/2),math.floor((core:getScreenHeight()-h)/2),w,h,player)
    panel:createChildren() -- be explicit even on game versions that don't auto-create children
    panel:addToUIManager();panel:setVisible(true)
    UI.instance=panel
end

return UI

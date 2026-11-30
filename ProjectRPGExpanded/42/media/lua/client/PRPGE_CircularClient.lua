local Words=require 'PRPGE_Words'   -- 1.0.1: Chinese line breaks
local Skin=require 'PRPGE_Skin'
local PDA=require 'PRPGE_PDA'
local Home=require 'PRPGE_PDAHome'
local RankFrames=require 'PRPGE_RankFrames'
require 'PRPGE_ProgressionClient'
local Features=require 'PRPGE_HybridFeatures'
-- v0.10.16: localized progression workspace. Original commands and game effects are retained.
local R=require 'PRPGE_CircularReflow'
local ND=require 'RPG_Client_UINodeData'
local L=require 'PRPGE_Localization'
local Model=require 'PRPGE_EffectsModel'
local LevelTable=require 'RPG_Client_LevelTable'
local Boxes=require 'PRPGE_BoxClient'
local BoxAdmin=require 'RPG_Client_BoxAdminUI'
-- The expanded template fits the shared 512-entry limit; keep the editor's
-- inherited limit message consistent without replacing its permission logic.
if BoxAdmin.onAddReward and not BoxAdmin._PRPGE_LIMIT_20 then
 local addReward=BoxAdmin.onAddReward
 BoxAdmin.onAddReward=function(self,...)
  local result=addReward(self,...)
  if self.message=='80 rewards maximum' then self.message=L.Get('BoxLimit') end
  return result
 end
 BoxAdmin._PRPGE_LIMIT_20=true
end
local A=require 'PRPGE_AscensionCore'
local Prestige=require 'PRPGE_PrestigeClient'
local PrestigePanel=require 'PRPGE_PrestigePanel'
local C=Model.COLORS
local PP=PDA.P
local theme={bg=PP.screen,card=PP.panel,line=PP.edge,text=PP.text,muted=PP.muted,accent=PP.accent}
local function clamp(n,a,b) return math.max(a,math.min(b,n)) end
local function inside(x,y,r) return r and x>=r.x and y>=r.y and x<r.x+r.w and y<r.y+r.h end
local function rect(ui,r,color,a) ui:drawRect(r.x,r.y,r.w,r.h,a or 1,color[1],color[2],color[3]) end
local function text(ui,s,x,y,col,font) ui:drawText(tostring(s),x,y,col[1],col[2],col[3],1,font or UIFont.Small) end
local function width(s,font) return getTextManager():MeasureStringX(font or UIFont.Small,tostring(s)) end
local function lineHeight() return getTextManager():MeasureStringY(UIFont.Small,'Ag')+5 end
local function wrap(s,maxWidth)
 local lines={};local line=''
 local ws,js=Words.Split(s)
 for i,word in ipairs(ws) do
  local candidate=line=='' and word or line..js[i]
  if line~='' and width(candidate)>maxWidth then lines[#lines+1]=line;line=word else line=candidate end
 end
 if line~='' then lines[#lines+1]=line end
 return lines
end
local function wrapped(ui,s,x,y,w,col)
 local lines=wrap(s,w)
 for _,line in ipairs(lines) do text(ui,line,x,y,col);y=y+lineHeight() end
 return y
end
local function pct(row) if row.display then return row.display end;return (row.sign or '+')..string.format('%g',math.floor((row.amount or 0)*10000+.5)/100)..'%' end
local function layout(self)
 local gap=14;local w,h=self.width,self.height
 local left=clamp(math.floor(w*.18),178,224)
 local right=clamp(math.floor(w*.25),260,340)
 local top=76;local bottom=62
 local mapWidth=w-left-right-gap*4
 self._layout={left={x=14,y=top,w=left,h=h-top-bottom},right={x=w-right-14,y=top,w=right,h=h-top-bottom},
  map={x=left+gap*2,y=top,w=mapWidth,h=h-top-bottom},
  footer={x=left+gap*2,y=h-bottom+10,w=mapWidth,h=38}}

 return self._layout
end
for _,id in ipairs(R.ORDER) do
 local n=R.NODES[id]
 ND.PrereqAND[id]=n.parents;ND.PrereqOR[id]=n.anyParents
 ND.BigNodeIds[id]=n.kind=='class' and n.stage==6 or n.kind=='hybrid' and n.stage==1 or nil
 ND.SpecialNodeIds[id]=n.kind=='feature' and n.main or n.kind=='class' and n.stage==12 or n.kind=='hybrid' and n.stage==6 or n.kind=='prestige' and n.stage==2 or nil
end
ND.BuildNodes=function(o)
 local nodes={{id='Start',x=0,y=0,tex=o.startNodeTex,size=1}}
 for _,id in ipairs(R.ORDER) do
  local n=R.NODES[id]
  local mixed=n.kind=='ring' and tonumber(id:sub(-2))==(n.ring==1 and 1 or n.ring==2 and 2 or 3)
  local size=(mixed or n.kind=='prestige' or n.kind=='hybrid' and n.stage~=6) and 1.30 or .96
  if n.kind=='feature' then size=n.main and 1.18 or .90 end
  if n.kind=='prestige' and n.stage==2 then size=1.90 end
  if n.kind=='class' and n.stage==1 then size=1.10 end
  nodes[#nodes+1]={id=id,x=n.x,y=n.y,tex=getTexture(n.kind=='feature' and n.image or 'media/ui/RPGSkillTreeExpanded/'..n.image) or o.startNodeTex,size=size}
 end
 return nodes
end
local function styleButton(b)
 b.backgroundColor={r=.07,g=.10,b=.14,a=1};b.backgroundColorMouseOver={r=.11,g=.19,b=.23,a=1}
 b.borderColor={r=.16,g=.26,b=.32,a=1};b.textColor={r=.82,g=.90,b=.94,a=1}
 local previousPrerender=b.prerender
 b.prerender=function(self)
  if previousPrerender then previousPrerender(self) end
  local col=(self._selected or self.mouseOver) and PP.buttonHover or PP.button
  rect(self,{x=0,y=0,w=self.width,h=self.height},col)
  self:drawRect(0,self.height-2,self.width,2,1,self.enable and PP.phosphor[1] or .12,self.enable and PP.phosphor[2] or .19,self.enable and PP.phosphor[3] or .16)
 end
 b.render=function(self)
  local title=self.title or ''
  -- Keep full translated captions in tooltips when the screen is narrow.
  if width(title)>self.width-12 then
   title=(wrap(title,self.width-24)[1] or '')..'...'
  end
  local col=self.enable and theme.text or theme.muted
  self:drawTextCentre(title,self.width/2,(self.height-getTextManager():MeasureStringY(UIFont.Small,'Ag'))/2,col[1],col[2],col[3],1,UIFont.Small)
 end
end
local function position(b,x,y,w,h)
 b:setX(x);b:setY(y);b:setWidth(w);b:setHeight(h)
end
local function makeButton(o,label,callback)
 local b=ISButton:new(0,0,80,32,label,o,callback);b:initialise();b:instantiate();styleButton(b);b._prpgeClick=callback;o:addChild(b);return b
end
local function arrange(self)
 local p=layout(self);local left=p.left;local footer=p.footer
 position(self.closeButton,self.width-114,22,100,32)
 local cardHeight=96
 position(self.resetButton,left.x+8,left.y+left.h-42,left.w-16,32)
 position(self._prestigeButton,left.x+6,self.resetButton.y-120,left.w-12,112)
 self._sidebarViewport={x=left.x,y=left.y,w=left.w,h=self._prestigeButton.y-left.y-10}
 -- v0.10.47: settings live in the PDA Settings tab and World danger has its own
 -- tab, so the tree sidebar keeps skill points, Mystery Box, prestige and reset.
 local utilities={}
 for _,b in ipairs({self.boxAdminButton,self.raidbarToggleButton,self.xpbarToggleButton,self.worldDangerButton}) do
  b._sidebarTop=true;b._prpgeShow=false
 end
 if self.worldDangerPanel and self.worldDangerPanel:isVisible() then self.worldDangerPanel:setVisible(false) end
 self._sidebarMaxScroll=math.max(0,352-self._sidebarViewport.h)
 self._sidebarScroll=clamp(self._sidebarScroll or 0,0,self._sidebarMaxScroll)
 local sy=left.y-self._sidebarScroll
 position(self.worldDangerButton,left.x+6,sy+248,left.w-12,cardHeight)
 position(self._boxRollButton,left.x+6,sy+248,left.w-12,cardHeight)
 self.worldDangerButton._sidebarTop=true;self._boxRollButton._sidebarTop=true
 for i,b in ipairs(utilities) do position(b,left.x+14,sy+486+(i-1)*30,left.w-28,24) end
 -- v0.10.48: Mystery Box and Prestige share the free sidebar height (bigger cards);
 -- the skill-point block above and the reset key below keep their size.
 local top=left.y+248;local bottom=self.resetButton.y-8;local avail=bottom-top
 if avail>=2*104+8 then
  local ch=math.floor((avail-8)/2)
  self._sidebarScroll=0;self._sidebarMaxScroll=0
  self._sidebarViewport={x=left.x,y=left.y,w=left.w,h=244}
  position(self._boxRollButton,left.x+6,top,left.w-12,ch);self._boxRollButton._sidebarTop=false
  position(self._prestigeButton,left.x+6,top+ch+8,left.w-12,ch)
 end
 position(self._totalsButton,p.right.x+14,p.right.y+60,(p.right.w-34)/2,30)
 position(self._sourcesButton,p.right.x+20+(p.right.w-34)/2,p.right.y+60,(p.right.w-34)/2,30)
 local unit=(footer.w-18)/4
 for i,b in ipairs(self._mapButtons or {}) do position(b,footer.x+(i-1)*(unit+6),footer.y,unit,32) end
 if self.worldDangerPanel then self.worldDangerPanel:setX(self:getAbsoluteX()+left.x+left.w+10);self.worldDangerPanel:setY(self:getAbsoluteY()+left.y+20) end
 self._effectsViewport={x=p.right.x+10,y=p.right.y+106,w=p.right.w-20,h=math.max(50,p.right.h-142)}
end
-- Bounds include node artwork, apex halos/nameplates and world-space padding.
local function center(self,fit)
 local m=layout(self).map
 if fit then
  local function bounds(zoom)
   local x0,y0,x1,y1=0,0,0,0
   for _,node in ipairs(self.nodes) do
    local half=128*(node.size or 1)/2
    local d=R.NODES[node.id]
    local halo=d and d.kind=='prestige' and d.stage==2
    local hw=halo and half*1.24 or half+4
    local hh=hw
    if halo then
     local fontScale=clamp(.72+zoom*.75,.76,1.35)
     hw=math.max(hw,(math.min(290,width(L.NodeTitle(node.id),UIFont.Medium)*fontScale)+20)/zoom/2)
     hh=math.max(hh,half*1.24+(getTextManager():MeasureStringY(UIFont.Medium,'Ag')*fontScale+12)/zoom)
    end
    x0=math.min(x0,node.x-hw);x1=math.max(x1,node.x+hw)
    y0=math.min(y0,node.y-(halo and half*1.24 or hh));y1=math.max(y1,node.y+hh)
   end
   return x0,y0,x1,y1
  end
  local zoom=math.min(m.w,m.h)/6000
  for _=1,8 do
   local x0,y0,x1,y1=bounds(zoom)
   zoom=math.min((m.w-36)/(x1-x0),(m.h-36)/(y1-y0))
  end
  local x0,y0,x1,y1=bounds(zoom)
  self.zoom=math.min(zoom,.8)
  self.panX=-(x0+x1)/2*self.zoom;self.panY=-(y0+y1)/2*self.zoom
  self._fitBounds={x=x0,y=y0,w=x1-x0,h=y1-y0}
 else
  -- Return to Start, at a readable overview of the innermost circle.
  self.zoom=clamp(math.min((m.w-64)/1100,(m.h-64)/1100),.12,.65)
  local start=self.nodeById.Start
  self.panX=-(start and start.x or 0)*self.zoom;self.panY=-(start and start.y or 0)*self.zoom
 end
 self._focusedClass=nil
end
local function sourceRows(self,model)
 local rows={};local groups={};local order={}
 local function add(code,source)
  if not groups[code] then groups[code]={} end
  groups[code][#groups[code]+1]=source
 end
 for _,source in ipairs(model.sources) do
  local n=R.NODES[source.id]
  if n and n.kind=='ring' then
   local sides=Model.RingSides(source.id)
   for _,side in ipairs(sides) do
    local detail={}
    if #sides==2 then detail[#detail+1]=L.Get('SharedPath')..': '..L.Class(sides[1].code)..' / '..L.Class(sides[2].code) end
    detail[#detail+1]=L.Reward(side.reward.text)
    add(side.code,{title=source.title,lines=detail,pending=source.pending})
   end
  elseif A.DEFS[source.id] then
   local owned={}
   for _,r in ipairs(A.DEFS[source.id].rewards) do
    if not owned[r.owner] then owned[r.owner]={} end
    owned[r.owner][#owned[r.owner]+1]=L.Reward(r.text)
   end
   for code,lines in pairs(owned) do add(code,{title=source.title,lines=lines,pending=false}) end
  else add(source.code,source) end
 end
 for _,code in ipairs(Model.ORDER) do if groups[code] then order[#order+1]=code end end
 for _,code in ipairs(Features.HYBRIDS) do if groups[code] then order[#order+1]=code end end
 if groups.Original then order[#order+1]='Original' end
 for _,code in ipairs(order) do
  local label=code=='R1' and L.Get('Connector') or code=='Original' and L.Get('Original') or L.Class(code)
  rows[#rows+1]={header=true,key='source_'..code,label=label,count=#groups[code],color=C[code] or theme.accent}
  if self._expanded['source_'..code] then
   for _,source in ipairs(groups[code]) do
    rows[#rows+1]={label=source.title,detail=table.concat(source.lines,'; '),color=C[code],source=source,pending=source.pending}
   end
  end
 end
 return rows
end
local function totalRows(self,model)
 local rows={}
 for _,category in ipairs({'Skills','Combat','Survival','Utility'}) do
  local group={}
  for _,row in ipairs(model.totals) do if row.category==category then group[#group+1]=row end end
  if #group>0 then
   local key='total_'..category
   rows[#rows+1]={header=true,key=key,label=L.Get(category),count=#group}
   if self._expanded[key]~=false then
    for _,row in ipairs(group) do rows[#rows+1]={label=row.label,value=pct(row),effect=row,detail=row.synced and L.Get('CurrentFactors') or L.Get('NodeContributions')} end
   end
  end
 end
 return rows
end
local function refresh(self,state)
 local signature=Model.Signature(state)..'|'..L.Get('Effects')
 if signature~=self._modelSignature then
  self._effectModel=Model.Build(state);self._modelSignature=signature
 end
 local rowsKey=signature..'|'..self._effectTab..'|'..tostring(self._expandedRevision)
 if self._rowsKey~=rowsKey then
  self._effectRows=self._effectTab=='Sources' and sourceRows(self,self._effectModel) or totalRows(self,self._effectModel);self._rowsKey=rowsKey
 end
end
local function renderEffects(self)
 local v=self._effectsViewport;local model=self._effectModel
 self._effectHits={};self._effectHover=nil
 local lh=lineHeight();local total=0
 for _,row in ipairs(self._effectRows) do
  if row._width~=v.w or row._lh~=lh then
  row._width=v.w;row._lh=lh
  row.labelLines=wrap(row.label,v.w-(row.header and 72 or row.value and 94 or 24))
  row.detailLines=row.detail and wrap(row.detail,v.w-30) or {}
  row.height=row.header and (#row.labelLines*lh+16) or (#row.labelLines+#row.detailLines)*lh+18
  end
  total=total+row.height+4
 end
 self._effectsMaxScroll=math.max(0,total-v.h)
 self._effectsScroll=clamp(self._effectsScroll or 0,0,self._effectsMaxScroll)
 local y=v.y-self._effectsScroll
 self:setStencilRect(v.x,v.y,v.w,v.h)
 for _,row in ipairs(self._effectRows) do
  local r={x=v.x+2,y=y,w=v.w-10,h=row.height}
  if y+row.height>=v.y and y<v.y+v.h then
   rect(self,r,row.header and PP.rowHeader or PP.row,.92)
   local color=row.color or theme.accent
   if row.header then
    local open=row.key:sub(1,6)=='total_' and self._expanded[row.key]~=false or self._expanded[row.key]==true
    text(self,open and '-' or '+',r.x+8,y+8,color)
    for i,line in ipairs(row.labelLines) do text(self,line,r.x+28,y+8+(i-1)*lh,theme.text) end
    text(self,tostring(row.count),r.x+r.w-30,y+8,theme.muted)
   else
    local ty=y+8
    for _,s in ipairs(row.labelLines) do text(self,s,r.x+10,ty,theme.text);ty=ty+lh end
    if row.value then self:drawTextRight(row.value,r.x+r.w-10,y+8,theme.accent[1],theme.accent[2],theme.accent[3],1,UIFont.Small) end
    for _,s in ipairs(row.detailLines) do text(self,s,r.x+10,ty,theme.muted);ty=ty+lh end
   end
   local hit={x=r.x,y=math.max(y,v.y),w=r.w,h=math.min(y+row.height,v.y+v.h)-math.max(y,v.y),row=row}
   self._effectHits[#self._effectHits+1]=hit
  end
  y=y+row.height+4
 end
 if #self._effectRows==0 then wrapped(self,model.owned==0 and L.Get('Empty') or L.Get('NoExtra'),v.x+10,v.y+16,v.w-20,theme.muted) end
 self:clearStencilRect()
 if self._effectsMaxScroll>0 then
  local handle=math.max(24,v.h*v.h/(v.h+self._effectsMaxScroll))
  local hy=v.y+(v.h-handle)*self._effectsScroll/self._effectsMaxScroll
  self:drawRect(v.x+v.w-4,hy,3,handle,1,PP.edge[1],PP.edge[2],PP.edge[3])
 end
 local mx,my=getMouseX()-self:getAbsoluteX(),getMouseY()-self:getAbsoluteY()
 for _,hit in ipairs(self._effectHits) do if inside(mx,my,hit) then self._effectHover=hit.row end end
end
local function drawLink(self,a,b,color,alpha)
 local x1,y1=self:getNodeScreenPos(a,0,0,self.zoom);local x2,y2=self:getNodeScreenPos(b,0,0,self.zoom)
 local m=self._layout.map;local dx,dy=x2-x1,y2-y1;local t0,t1=0,1
 local function edge(p,q)
  if p==0 then return q>=0 end
  local t=q/p
  if p<0 then if t>t1 then return false end;t0=math.max(t0,t)
  else if t<t0 then return false end;t1=math.min(t1,t) end
  return true
 end
 if not (edge(-dx,x1-m.x) and edge(dx,m.x+m.w-x1) and edge(-dy,y1-m.y) and edge(dy,m.y+m.h-y1)) then return end
 x2=x1+t1*dx;y2=y1+t1*dy;x1=x1+t0*dx;y1=y1+t0*dy

 self:drawLineRect(x1,y1,x2,y2,color[1],color[2],color[3],alpha)
end
local circle=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_UI_Circle.png')
local function disk(self,x,y,radius,color)
 if circle then self:drawTextureScaled(circle,x-radius,y-radius,radius*2,radius*2,1,color[1],color[2],color[3]) end
end
local function ringBadge(self,node,x,y,size,on,available)
 local sides=Model.RingSides(node.id)
 local intensity=on and 1 or available and .8 or .48
 if #sides==1 then
  local side=sides[1];local c=C[side.code]
  disk(self,x,y,size*.5,{c[1]*intensity,c[2]*intensity,c[3]*intensity})
  disk(self,x,y,size*.45,{0.0401,0.0427,0.0439})
  local tex=getTexture('media/ui/RPGSkillTreeExpanded/'..side.icon)
  if tex then self:drawTextureScaled(tex,x-size*.45,y-size*.45,size*.9,size*.9,1,intensity,intensity,intensity) end
  return
 end
 local r=size*.24;local edge=size*.44
 disk(self,x,y,size*.5,{0.0401,0.0427,0.0439})
 -- The outer rim follows the same ownership vector as the two emblems.
 for i=0,15 do
  local theta=math.pi*2*i/16
  local dx,dy=math.cos(theta),math.sin(theta)
  local side=dx*sides[1].dx+dy*sides[1].dy>=0 and sides[1] or sides[2]
  local col=C[side.code]
  local dot=math.max(.6,size*.045)
  self:drawRect(x+dx*size*.48-dot/2,y+dy*size*.48-dot/2,dot,dot,1,col[1]*intensity,col[2]*intensity,col[3]*intensity)
 end
 for _,side in ipairs(sides) do
  local col=C[side.code];local sx=x+side.dx*r;local sy=y+side.dy*r
  disk(self,sx,sy,edge*.51,{col[1]*intensity,col[2]*intensity,col[3]*intensity})
  local tex=getTexture('media/ui/RPGSkillTreeExpanded/'..side.icon)
  if tex then self:drawTextureScaled(tex,sx-edge/2,sy-edge/2,edge,edge,1,intensity,intensity,intensity) end
 end
end
local emblemOwners={}
for id,def in pairs(A.DEFS) do
 local owners={};local seen={}
 for _,r in ipairs(def.rewards) do if not seen[r.owner] then owners[#owners+1]=r;seen[r.owner]=true end end
 emblemOwners[id]=owners
end
local function motionTime(self)
 if self._prpgeMotionTime then return self._prpgeMotionTime end
 if getTimestampMs then return getTimestampMs()/1000 end
 if getTimeInMillis then return getTimeInMillis()/1000 end
 return 0
end
local apexGlow=getTexture('media/ui/RPGSkillTree/RPG_RevealGlow_Legendary.png')
local apexRing=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_PDA_Ring.png')   -- v0.10.97: the ready signal
local apexIcons={}
local function apexBadge(self,node,x,y,size,on,available)
 -- v0.10.96: a more epic emblem, only on the prestige you own: breathing glow, a shockwave every 3.2 s, two
 -- counter-rotating spark rings with trails, rising embers, a shimmering rim. Not owned (locked or ready to
 -- activate): grey and still. The same textures as before, bounded draws (at most 41 per emblem), no new engine calls.
 local def=A.DEFS[node.id];local live=on
 local time=live and motionTime(self) or 0;local phase=live and (time*1.15+(node.x or 0)*.001) or 0
 local pulse=live and (.5+.5*math.sin(phase)) or 0;local t=on and 1 or .52
 local gold={1,.77,.35};local pale={1,.92,.70}
 if live and apexGlow then
  local halo=size*(on and (1.34+.10*pulse) or (1.18+.07*pulse))
  self:drawTextureScaled(apexGlow,x-halo/2,y-halo/2,halo,halo,(on and .56 or .30)+pulse*(on and .16 or .14),1,.70,.25)
  if on then
   -- the shockwave: a glow ring rolling out and fading every 3.2 s
   local w=(time+(node.x or 0)*.0007)%3.2/3.2;local r=size*(1.0+.9*w)
   self:drawTextureScaled(apexGlow,x-r/2,y-r/2,r,r,.42*(1-w)*(1-w),1,.82,.42)
  end
 end
 local rim=on and (.82+.18*math.sin(phase*2.3)) or 1
 disk(self,x,y,size*.50,on and {.33*rim,.22*rim,.08*rim} or {0.1128,0.1200,0.1236});disk(self,x,y,size*.46,{0.0392,0.0417,0.0429})
 local key=def.track..(on and '' or '_Inactive')
 if not apexIcons[key] then apexIcons[key]=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_Apex_'..key..'.png') end
 local tex=apexIcons[key]
 if tex then self:drawTextureScaled(tex,x-size*.49,y-size*.49,size*.98,size*.98,1,t,on and .88*t or t,on and .61*t or t) end
 -- v0.10.97: ready to activate (not owned): the emblem stays grey and still, a gold ring pulses and a ripple rolls out
 if available and not on and apexRing then
  local rt=motionTime(self);local p=.5+.5*math.sin(rt*3);local r=size*(.56+.035*p)
  self:drawTextureScaled(apexRing,x-r,y-r,r*2,r*2,.55+.40*p,1,.80,.36)
  local w=rt%1.6/1.6;local r2=size*(.56+.30*w)
  self:drawTextureScaled(apexRing,x-r2,y-r2,r2*2,r2*2,.50*(1-w),1,.86,.48)
 end
 if circle and live then
  local spark=math.max(1.5,math.min(4,size*.035))
  -- inner ring: 6 sparks, each with a short fading trail
  for i=1,6 do
   for k=0,2 do
    local angle=phase*.45-k*.12+i*math.pi/3;local radius=size*(.54+.025*math.sin(phase+i))
    local s=spark*(1-k*.25);local px=x+math.cos(angle)*radius;local py=y+math.sin(angle)*radius
    self:drawTextureScaled(circle,px-s/2,py-s/2,s,s,(.50+.40*pulse)*(1-k*.32),gold[1],gold[2],gold[3])
   end
  end
  do
   -- outer ring: 10 smaller sparks turning the other way
   for i=1,10 do
    local angle=-phase*.28+i*math.pi/5;local radius=size*(.70+.03*math.sin(phase*1.7+i*.9))
    local s=spark*.7;local px=x+math.cos(angle)*radius;local py=y+math.sin(angle)*radius
    self:drawTextureScaled(circle,px-s/2,py-s/2,s,s,.25+.35*(.5+.5*math.sin(phase*2+i)),pale[1],pale[2],pale[3])
   end
   -- embers rising from below the emblem and fading
   for i=1,5 do
    local u=(time*.35+i*.2+(node.y or 0)*.0003)%1;local ex=x+math.sin(i*2.1+time*.9)*size*.28;local ey=y+size*(.42-.95*u)
    local s=spark*(1.1-.6*u);self:drawTextureScaled(circle,ex-s/2,ey-s/2,s,s,.55*(1-u),1,.62+.25*(1-u),.22)
   end
  end
 end
 local title=L.NodeTitle(node.id);local scale=clamp(.72+self.zoom*.75,.76,1.35)
 local maxWidth=math.min(290,self._layout.map.w-20);local natural=width(title,UIFont.Medium)
 scale=math.min(scale,(maxWidth-20)/math.max(1,natural))
 local tw=natural*scale;local th=getTextManager():MeasureStringY(UIFont.Medium,'Ag')*scale
 self._apexLabels[#self._apexLabels+1]={x=x-tw/2-9,y=y+size*.62,w=tw+18,h=th+12,title=title,scale=scale,pulse=pulse,node=node,on=on,ready=available and not on}
end
local function apexNames(self)
 for _,r in ipairs(self._apexLabels) do
  self:drawRect(r.x,r.y,r.w,r.h,.94,.045,.047,.061)
  local rp=r.ready and (.5+.5*math.sin(motionTime(self)*3)) or 0
  self:drawRectBorder(r.x,r.y,r.w,r.h,r.ready and .55+.45*rp or .65,(r.on or r.ready) and .77 or .24,(r.on or r.ready) and .56 or .27,(r.on or r.ready) and .24 or .30)
  if r.ready then   -- v0.10.97: "Ready to activate" under the name
   local tag=L.Get('PrestigeReadyTag');local tw=getTextManager():MeasureStringX(UIFont.Small,tag)
   self:drawRect(r.x+r.w/2-tw/2-6,r.y+r.h+2,tw+12,getTextManager():MeasureStringY(UIFont.Small,'Ag')+4,.92,.20,.14,.05)
   self:drawText(tag,r.x+r.w/2-tw/2,r.y+r.h+4,1,.80+.15*rp,.40,1,UIFont.Small)
  end
  local shine=.82+.18*r.pulse
  self:drawTextZoomed(r.title,r.x+9,r.y+4,r.scale,r.on and shine or .43,r.on and .78*shine or .46,r.on and .42*shine or .49,1,UIFont.Medium)
  local dot=r.x+4+(r.w-8)*r.pulse
  if r.on then self:drawRect(dot-2,r.y+r.h-2,4,2,.9,1,.87,.49) end
 end
end
local function ascensionBadge(self,node,x,y,size,on,available)
 local def=A.DEFS[node.id]
 if def.kind=='prestige' and def.stage==2 then return apexBadge(self,node,x,y,size,on,available) end
 local owners=emblemOwners[node.id]
 local t=on and 1 or available and .82 or .42
 disk(self,x,y,size*.5,def.kind=='prestige' and {.83*t,.61*t,.24*t} or {0.1880,0.2000,0.2060})
 disk(self,x,y,size*.45,{0.0401,0.0427,0.0439})
 for i,r in ipairs(owners) do
  local angle=-math.pi/2+(i-1)*math.pi*2/#owners
  if #owners==2 then angle=(i-1)*math.pi end
  local sx=x+math.cos(angle)*size*.22;local sy=y+math.sin(angle)*size*.22;local edge=size*.52
  local c=C[r.owner];disk(self,sx,sy,edge*.5,{c[1]*t,c[2]*t,c[3]*t})
  local tex=getTexture('media/ui/RPGSkillTreeExpanded/'..r.icon)
  if tex then self:drawTextureScaled(tex,sx-edge/2,sy-edge/2,edge,edge,1,t,t,t) end
 end
end
local featureFrame=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_UI_SpecialFrame.png')
local function featureBadge(self,node,x,y,size,on,available)
 local color=C[R.NODES[node.id].track];local t=on and 1 or available and .85 or .38
 disk(self,x,y,size*.43,{0.0533,0.0567,0.0584})
 if node.tex then self:drawTextureScaled(node.tex,x-size*.34,y-size*.34,size*.68,size*.68,1,t,t,t) end
 if featureFrame then self:drawTextureScaled(featureFrame,x-size/2,y-size/2,size,size,1,color[1]*t,color[2]*t,color[3]*t) end

end
local function renderClasses(self)
 local m=self._layout.map
 self._classNameplates={}
 -- Attach each label to a visible point on its own spoke; never pin offscreen names to an edge.
 for _,code in ipairs(Model.ORDER) do
  local color=C[code];local label=L.Class(code);local w=width(label)+20;local h=26
  for _,stage in ipairs({6}) do
   local node=self.nodeById[string.format('PRPGE_%s_%02d',code,stage)]
   local x,y,size=self:getNodeScreenPos(node,0,0,self.zoom)
   local length=math.sqrt(node.x*node.x+node.y*node.y);local dx,dy=node.x/length,node.y/length
   local clearance=size/2+14+math.abs(dy)*w/2+math.abs(dx)*h/2
   local gap=math.max(18,136*self.zoom)
   local cx=x+dx*gap-dy*clearance;local cy=y+dy*gap+dx*clearance
   local visible=x>=m.x and x<=m.x+m.w and y>=m.y and y<=m.y+m.h
   if visible then cx=clamp(cx,m.x+w/2+4,m.x+m.w-w/2-4);cy=clamp(cy,m.y+h/2+4,m.y+m.h-h/2-4) end
   local card={x=cx-w/2,y=cy-h/2,w=w,h=h,code=code,anchor=node.id}
   local valid=visible and card.x>m.x+3 and card.x+w<m.x+m.w-3 and card.y>m.y+3 and card.y+h<m.y+m.h-3
   for _,other in ipairs(self._classNameplates) do
    if card.x<other.x+other.w+4 and other.x<card.x+w+4 and card.y<other.y+other.h+4 and other.y<card.y+h+4 then valid=false end
   end
   if valid then
    self:drawLineRect(x,y,cx,cy,color[1],color[2],color[3],.75)
    rect(self,card,PP.row,.94)
    self:drawRect(card.x,card.y,3,h,1,color[1],color[2],color[3])
    self:drawTextCentre(label,cx,card.y+4,color[1],color[2],color[3],1,UIFont.Small)
    self._classNameplates[#self._classNameplates+1]=card;break
   end
  end
 end
end
local function mapRender(self)
 local m=self._layout.map;local state=self.nodeState
 self._apexLabels={}
 PDA.MapGrid(self,m)
 self:setStencilRect(m.x,m.y,m.w,m.h)
 if not self._graphLinks then
  self._graphLinks={};local seen={}
  for _,id in ipairs(R.ORDER) do
   local n=R.NODES[id]
   for _,parent in ipairs(n.parents or n.anyParents or {}) do
    local key=id<parent and id..'|'..parent or parent..'|'..id
    if self.nodeById[parent] and not seen[key] then
     seen[key]=true;local col=C[n.track] or theme.muted
     if n.kind=='ring' then
      local p=R.NODES[parent];local sides=Model.RingSides(id);local ps=Model.RingSides(parent)
      col=C[#sides==1 and sides[1].code or ps and #ps==1 and ps[1].code or p and p.track] or col
     end
     self._graphLinks[#self._graphLinks+1]={a=parent,b=id,color=col,via=n.linkVia}
    end
   end
  end
 end
 for _,link in ipairs(self._graphLinks) do
  local alpha=state[link.a] and state[link.b] and .80 or .28
  local previous=self.nodeById[link.a]
  for _,point in ipairs(link.via or {}) do drawLink(self,previous,point,link.color,alpha);previous=point end
  drawLink(self,previous,self.nodeById[link.b],link.color,alpha)
 end
 for _,node in ipairs(self.nodes) do
  local x,y=self:getNodeScreenPos(node,0,0,self.zoom)
  local _,__,size=self:getNodeScreenRect(node,0,0,self.zoom)
  if x+size/2>=m.x and x-size/2<=m.x+m.w and y+size/2>=m.y and y-size/2<=m.y+m.h then
  local on=state[node.id]==true
  local available=node.id~='Start' and not on and self:canUnlockNode(node.id)
  local def=R.NODES[node.id]
  if def and def.kind~='prestige' and node.tex then
   -- Exactly one texture per ordinary node, including mixed paths. Ownership
   -- colour is baked into its unified emblem; no class badges are overlaid.
   local tint=on and 1 or available and .80 or .43
   local emblem=RankFrames.Rank(def) and size*(RankFrames.Inner(def) or .73) or size   -- v0.10.112: fills the frame ring
   self:drawTextureScaled(node.tex,x-emblem/2,y-emblem/2,emblem,emblem,1,tint,tint,tint)
   RankFrames.Draw(self,def,x,y,size,on,available)
   -- v0.10.55: rank nodes (Proficiency / Mastery) show whether they are owned or can be bought.
   if RankFrames.Rank(def) then RankFrames.Status(self,x,y,size,on,available,C[def.track]) end
   -- v0.10.96: traders get the same round status ring, in their class colour
   if def.kind=='trader' then local code=tostring(node.id):match('^PRPGE_TR_(%u%u)$');RankFrames.Status(self,x,y,size,on,available,code and C[code] or nil) end
  elseif Features.DEFS[node.id] then featureBadge(self,node,x,y,size,on,available)
  elseif A.DEFS[node.id] then ascensionBadge(self,node,x,y,size,on,available)
  elseif def and def.kind=='ring' then ringBadge(self,node,x,y,size,on,available)
  elseif node.tex then
   local tint=on and 1 or available and .78 or .40
   self:drawTextureScaled(node.tex,x-size/2,y-size/2,size,size,1,tint,tint,tint)
  end
  if available and not RankFrames.Rank(def) and not (def and def.kind=='trader') and not (A.DEFS[node.id] and A.DEFS[node.id].kind=='prestige' and A.DEFS[node.id].stage==2) then local ac=PP.accent;self:drawRectBorder(x-size/2-2,y-size/2-2,size+4,size+4,.8,ac[1],ac[2],ac[3]) end
  end
 end
 for _,id in ipairs(R.ORDER) do
  local n=R.NODES[id]
  if n.kind=='hybrid' and n.stage==6 and self.zoom>.14 then
   local x,y=self:getNodeScreenPos({x=n.x*1.05,y=n.y*1.05},0,0,self.zoom)
   self:drawTextCentre(L.Class(n.track),x,y,theme.muted[1],theme.muted[2],theme.muted[3],1,UIFont.Small)
  end
 end
 apexNames(self)
 self:clearStencilRect()
end
local function tooltip(self,lines,mx,my,status)
 local maxWidth=math.min(360,self.width-40);local rows={}
 for _,s in ipairs(lines) do for _,line in ipairs(wrap(s,maxWidth-28)) do rows[#rows+1]=line end end
 local maxLines=math.max(2,math.floor((self.height-44)/lineHeight()))
 if #rows>maxLines then
  while #rows>maxLines do table.remove(rows) end
  rows[#rows]='...'
 end
 local h=#rows*lineHeight()+24
 local w=maxWidth;local x=clamp(mx+18,10,self.width-w-10);local y=clamp(my+18,10,self.height-h-10)
 local muted=status=='locked' or status=='noSP'
 local accent=muted and {0.5013,0.5333,0.5493} or status=='available' and {.46,.91,.65} or theme.accent
 Skin.Surface(self,x,y,w,h,accent,7)
 rect(self,{x=x+1,y=y+1,w=w-2,h=h-2},muted and {.012,.034,.024} or {.020,.058,.040})
 Skin.Decor(self,x,y,w,h,accent)
 self:drawRectBorder(x,y,w,h,1,accent[1]*.6,accent[2]*.6,accent[3]*.6)
 for i,s in ipairs(rows) do
  local color=(i==1 or i==#rows and status) and accent or muted and {.62,.66,.71} or theme.text
  text(self,s,x+14,y+10+(i-1)*lineHeight(),color)
 end
 self._lastTooltip={status=status,lines=lines}

end
-- Paint controls on the menu's foreground layer. Hidden native children cannot
-- be painted behind the custom map or intercept clicks at stale positions.
local function controls(self)
 local all={self.closeButton,self.resetButton,self.worldDangerButton,self.boxAdminButton,self.raidbarToggleButton,self.xpbarToggleButton,self._totalsButton,self._sourcesButton,self._boxRollButton,self._prestigeButton}
 for _,b in ipairs(self._mapButtons) do all[#all+1]=b end
 return all
end
local function rounded(self,x,y,w,h,r,color)
 rect(self,{x=x+r,y=y,w=w-r*2,h=h},color)
 rect(self,{x=x,y=y+r,w=w,h=h-r*2},color)
 for _,cx in ipairs({x+r,x+w-r}) do for _,cy in ipairs({y+r,y+h-r}) do disk(self,cx,cy,r,color) end end
end
-- Text centred and shrunk to fit (any language).
local function centred(self,s,cx,y,maxW,c)
 s=tostring(s or '');local w=width(s);local sc=w>maxW and maxW/math.max(1,w) or 1
 self:drawTextZoomed(s,cx-w*sc/2,y,sc,c[1],c[2],c[3],1,UIFont.Small)
end
-- PDA card: rubber rim, chassis, tinted phosphor screen, scanlines, brackets.
local function pdaCard(self,r,accent,hover,lit)
 local a=accent
 Skin.Rounded(self,r.x,r.y,r.w,r.h,12,PP.rubber,1)
 Skin.Rounded(self,r.x+2,r.y+2,r.w-4,r.h-4,10,PP.chassis,1)
 local k=lit and (hover and .20 or .12) or .05
 Skin.Rounded(self,r.x+5,r.y+5,r.w-10,r.h-10,8,{PP.screen[1]+a[1]*k,PP.screen[2]+a[2]*k,PP.screen[3]+a[3]*k},1)
 for yy=r.y+7,r.y+r.h-7,3 do self:drawRect(r.x+6,yy,r.w-12,1,.10,0,0,0) end
 self:drawRectBorder(r.x+5,r.y+5,r.w-10,r.h-10,hover and .9 or .45,a[1],a[2],a[3])
 local l=10
 for _,c in ipairs({{r.x+5,r.y+5,1,1},{r.x+r.w-5,r.y+5,-1,1},{r.x+5,r.y+r.h-5,1,-1},{r.x+r.w-5,r.y+r.h-5,-1,-1}}) do
  self:drawRect(c[3]>0 and c[1] or c[1]-l,c[4]>0 and c[2] or c[2]-2,l,2,.9,a[1],a[2],a[3])
  self:drawRect(c[3]>0 and c[1] or c[1]-2,c[4]>0 and c[2] or c[2]-l,2,l,.9,a[1],a[2],a[3])
 end
end
-- PDA key: rubber edge, phosphor body, lit bottom strip, hover glow.
local function pdaKey(self,r,hover,enabled,accent,selected)
 local a=accent or PP.phosphor
 Skin.Rounded(self,r.x,r.y,r.w,r.h,7,PP.rubber,1)
 Skin.Rounded(self,r.x+1,r.y+1,r.w-2,r.h-2,6,(hover or selected) and PP.buttonHover or PP.button,1)
 self:drawRectBorder(r.x+1,r.y+1,r.w-2,r.h-2,hover and .9 or .45,a[1]*.7,a[2]*.7,a[3]*.7)
 self:drawRect(r.x+4,r.y+r.h-3,r.w-8,2,enabled and 1 or .3,enabled and a[1] or .2,enabled and a[2] or .25,enabled and a[3] or .22)
 if hover and enabled then self:drawRect(r.x+4,r.y+3,r.w-8,1,.35,a[1],a[2],a[3]) end
end
-- PDA tabs in the header: the survivor home page first, then the skill tree.
-- v0.10.47: World danger after the tree; Settings always last.
-- 1.0.10: BANK after CONTACTS (shown only when the player switches it on in Settings > PDA TABS)
local TABS={{id='home',key='TabHome'},{id='tree',key='TabTree'},{id='danger',key='TabDanger'},{id='ops',key='TabOps'},{id='traders',key='TabTraders'},{id='contacts',key='TabContacts'},{id='bank',key='TabBank'},{id='settings',key='TabSettings'}}
local DangerPage=require 'PRPGE_PDADanger'
local SettingsPage=require 'PRPGE_PDASettings'
local Access=require 'PRPGE_PDAAccess'
-- v0.10.53: Contacts = SURVIVOR.NET mail.
local Contacts=require 'PRPGE_PDAContacts'
local Mail=require 'PRPGE_MailClient'
-- v0.10.57: Traders and Operations.
local TradersPage=require 'PRPGE_PDATraders'
local BankPage=require 'PRPGE_PDABank'   -- 1.0.9: the SURVIVOR.NET BANK (Dossier > BANK)
local OpsPage=require 'PRPGE_PDAOperations'
local TradersClient=require 'PRPGE_TradersClient'
-- v0.10.50: "news" red dot (upper left of a tab) when something new happened there:
-- skill tree = new skill points, world danger = new stage or a horde. It goes away
-- once the tab has been opened. Values start as seen when the session starts.
local News={seen={},on={}}
PRPGE_PDANews=News
local function newsValue(self,id)
 if id=='tree' then return math.floor(tonumber(self.skillPoints) or 0) end
 if id=='danger' then
  local ok,M=pcall(require,'PRPGE_StandaloneHUD')
  local d=ok and type(M)=='table' and M.DangerStatus and select(2,pcall(M.DangerStatus))
  if type(d)~='table' or not d.enabled then return 0 end
  return (tonumber(d.stage) or 1)*2+(d.phase=='active' and 1 or 0)
 end
 return nil
end
function News.Update(self)
 for _,id in ipairs({'tree','danger'}) do
  local v=newsValue(self,id)
  if v then
   local seen=News.seen[id]
   if seen==nil or v<seen or (PDA.Tab==id and not PDA.DockActive(self)) then News.seen[id]=v;seen=v end
   News.on[id]=v>seen and not Access.Blocked(id)
  end
 end
 -- v0.10.53: red dot on Contacts while there is unread mail.
 News.on.contacts=Mail.Unread()>0 and not Access.Blocked('contacts')
 -- v0.10.57: a job ready to hand in or an offer waiting for an answer.
 local ts=TradersClient.state
 -- v0.10.91: or a NEW job there (accepted from a trader, offered by mail) until Operations is opened;
 -- the jobs you had when the session started count as seen.
 local fresh=false
 if ts then
  local ids={}
  for _,m in ipairs(ts.active or {}) do ids[#ids+1]='a'..tostring(m.mid) end
  for _,m in ipairs(ts.offers or {}) do ids[#ids+1]='o'..tostring(m.mid) end
  if News.opsSeen==nil or (PDA.Tab=='ops' and not PDA.DockActive(self)) then
   News.opsSeen={};for _,id in ipairs(ids) do News.opsSeen[id]=true end
  end
  for _,id in ipairs(ids) do if not News.opsSeen[id] then fresh=true end end
 end
 -- v0.10.106: survivor missions: any update (a new mail, an ending) until Operations is opened, and while a delivery waits
 local story=false;local Mc=PRPGE_Mail
 if Mc and Mc.storySynced and Mc.story then
  local sids={};for _,x in ipairs(Mc.story) do sids[#sids+1]=tostring(x.mid)..':'..tostring(x.step)..':'..tostring(x.state)..':'..tostring(x.waiting) end
  if News.storySeen==nil or (PDA.Tab=='ops' and not PDA.DockActive(self)) then News.storySeen={};for _,id in ipairs(sids) do News.storySeen[id]=true end end
  for _,id in ipairs(sids) do if not News.storySeen[id] then story=true end end
  for _,x in ipairs(Mc.story) do if Mc.DeliveryNeed and Mc.DeliveryNeed(x) then story=true end end
 end
 local alife=News.Fresh('alife','ops',News.ALifeIds(),self)
 News.on.ops=((ts~=nil and (TradersClient.ReadyCount()>0 or fresh)) or story or alife) and not Access.Blocked('ops')
 News.on.traders=News.Fresh('traders','traders',News.TraderIds(),self) and not Access.Blocked('traders')
 local bankTab=PDA.TabShown and PDA.TabShown('bank') and not Access.Removed('bank')
 local bank=News.Fresh('bank',bankTab and 'bank' or 'home',News.BankIds(),self)
 News.on.bank=bankTab and bank or false;News.on.home=(not bankTab) and bank or false
end
-- after 1.0.10: news by fingerprints. ids = what the tab shows now; anything not seen while the tab was open is new.
News.prints={}
function News.Fresh(key,tab,ids,self)
 local seen=News.prints[key]
 if seen==nil or (PDA.Tab==tab and not PDA.DockActive(self)) then seen={};for _,id in ipairs(ids) do seen[id]=true end;News.prints[key]=seen;return false end
 for _,id in ipairs(ids) do if not seen[id] then return true end end
 return false
end
function News.ALifeIds() local out={};local JC=PRPGE_ALifeJobsClient;for _,j in ipairs(JC and JC.state and JC.state.jobs or {}) do out[#out+1]=tostring(j.id)..':'..tostring(j.st) end;return out end
function News.TraderIds()
 local out={};local st=TradersClient.state;if not (st and st.traders) then return out end
 for _,e in pairs(st.traders) do if type(e)=='table' and e.active~=false then
  local id=tostring(e.id);out[#out+1]=id..':u'..tostring(e.unlocked)..':t'..tostring(e.tier)..':c'..tostring(e.closed)..':v'..tostring(e.voucher and e.voucher.pct or '')
  if e.unlocked then local s='';for _,o in ipairs(e.sells or {}) do s=s..tostring(o.i)..',' end;out[#out+1]=id..':s'..s;for _,m in ipairs(e.board or {}) do out[#out+1]=id..':b'..tostring(m.mid) end end
 end end
 return out
end
function News.BankIds()
 local out={};local B=PRPGE_PDABank;local s=B and B.state
 if type(s)=='table' then
  for _,r in ipairs(s.req or {}) do out[#out+1]='q'..tostring(r.id or r.at or r.n) end
  if type(s.lim)=='table' then out[#out+1]='l'..#s.lim end
 end
 local Mc=PRPGE_Mail;for _,m in ipairs(Mc and Mc.inbox or {}) do if type(m)=='table' and m.sys=='Bank' and not m.r then out[#out+1]='m'..tostring(m.id) end end
 if B and B.notice and B.notice.at then out[#out+1]='n'..tostring(B.notice.at) end
 return out
end
local function spBadge(self,tab)
 local n=tab.id=='tree' and math.floor(tonumber(self.skillPoints) or 0) or 0
 if n<=0 or Access.Blocked('tree') then return nil end
 return '+'..tostring(n)
end
local TAB_ICON={danger='Danger',ops='Contract',contacts='Mail',traders='Trader',settings='Gear',home='TabHome',tree='TabTree',bank='Bank'}
local tabTex={}
local function tabIcon(id)
 local n=TAB_ICON[id];if not n then return nil end
 if tabTex[n]==nil then tabTex[n]=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_UI_Info'..n..'.png') or false end
 return tabTex[n] or nil
end
-- Two balanced lines for a long label ("ARBOL DE" / "HABILIDADES").
local function split2(s)
 local words,js=Words.Split(s)
 if #words<2 then return {s} end
 local tm=getTextManager();local best,bw=nil,math.huge
 for i=1,#words-1 do
  local a=Words.Concat(words,js,1,i);local b=Words.Concat(words,js,i+1,#words)
  local m=math.max(tm:MeasureStringX(UIFont.Small,a),tm:MeasureStringX(UIFont.Small,b))
  if m<bw then best,bw={a,b},m end
 end
 return best
end
-- v0.10.50: all tabs equal, with their labels; the layout that fits every tab is
-- chosen for all of them: one line (normal font) > one line (small) > two lines
-- (small) > icons only (only on the smallest PDA sizes).
local function tabMode(labels,avail)
 local tm=getTextManager();local function fit(w) return w<=0 and 1 or math.min(1,avail/w) end
 local worst=1
 for _,s in ipairs(labels) do worst=math.min(worst,fit(tm:MeasureStringX(UIFont.Medium,s))) end
 if worst>=.92 then return 'medium',math.min(1,worst) end
 worst=1
 for _,s in ipairs(labels) do worst=math.min(worst,fit(tm:MeasureStringX(UIFont.Small,s))) end
 if worst>=.92 then return 'small',worst end
 -- v0.10.51: always one line across the button (no two-line labels).
 if worst>=.62 then return 'small',worst end
 return 'icons',1
end
local function drawTabs(self)
 self._tabRects={}
 News.Update(self)
 local mx,my=getMouseX()-self:getAbsoluteX(),getMouseY()-self:getAbsoluteY()
 local x=20;local maxRight=PDA.Controls(self)[3].x-14;local tm=getTextManager()
 local labels={};local tabs={}
 -- v0.10.72: a feature switched off in the world settings has no tab; the PDA leaves it.
 if Access.Removed(PDA.Tab or 'home') then PDA.Tab='home' end
 -- 1.0.10: and the tabs the player switched off leave the bar (the others share its width)
 for _,tab in ipairs(TABS) do if not Access.Removed(tab.id) and (not PDA.TabShown or PDA.TabShown(tab.id)) then tabs[#tabs+1]=tab;labels[#tabs]=L.Get(tab.key) end end
 local page=PDA.DockActive(self)
 if page then
  local title,icon=PDA.ScreenTitle(self)
  tabs[#tabs+1]={id='screen',icon=icon};labels[#tabs]=title
 end
 local gap=6;local n=#tabs
 local iconW=46;local named={};for i,tab in ipairs(tabs) do if tab.id~='settings' then named[#named+1]=labels[i] end end
 local w=math.floor((maxRight-x-(n-1)*gap-iconW)/math.max(1,n-1))
 local mode,scale=tabMode(named,w-44)
 if mode=='icons' then w=math.floor((maxRight-x-(n-1)*gap)/n);iconW=w end
 self._tabMode=mode;self._tabScale=scale
 for i,tab in ipairs(tabs) do
  local iconOnly=mode=='icons' or tab.id=='settings'
  local r={x=x,y=12,w=tab.id=='settings' and iconW or w,h=42,id=tab.id,key=tab.key}
  local active=(page and 'screen' or (PDA.Tab=='bank' and not (PDA.TabShown and PDA.TabShown('bank')) and 'home') or PDA.Tab or 'home')==tab.id;local hover=inside(mx,my,r)
  local blocked=tab.id~='screen' and Access.Blocked(tab.id)
  local badge=spBadge(self,tab)
  -- Unspent skill points: the tree tab breathes (glow drawn over the tab itself).
  Skin.Rounded(self,r.x,r.y,r.w,r.h,8,PP.rubber,1)
  Skin.Rounded(self,r.x+1,r.y+1,r.w-2,r.h-2,7,active and PP.buttonHover or hover and PP.button or PP.screen,1)
  if badge then
   local k=PDA.Animated() and (.5+.5*math.sin(motionTime(self)*3.2)) or 1;local g=PP.phosphor
   Skin.Rounded(self,r.x+2,r.y+2,r.w-4,r.h-4,6,g,.10+.14*k)
   for e=0,2 do self:drawRectBorder(r.x+1+e,r.y+1+e,r.w-2-2*e,r.h-2-2*e,(.75-.22*e)*k,g[1],g[2],g[3]) end
  end
  local dim={PP.muted[1]*.78,PP.muted[2]*.78,PP.muted[3]*.78}
  local c=active and PP.accent or hover and PP.text or ((tab.locked or blocked) and dim or PP.muted)
  if active then
   self:drawRect(r.x+6,r.y+r.h-4,r.w-12,3,1,PP.phosphor[1],PP.phosphor[2],PP.phosphor[3])
   if PDA.Animated() then local k=(motionTime(self)*.6)%1;self:drawRect(r.x+6+(r.w-24)*k,r.y+r.h-4,12,3,1,.85,1,.9) end
  end
  -- Icon: left of the label, centred when only icons fit.
  local is=iconOnly and 20 or 16
  local ix=iconOnly and r.x+(r.w-is)/2 or r.x+12;local iy=r.y+(r.h-is)/2-1
  local tex=tabIcon(tab.id)
  local pulse=tab.id=='danger' and PDA.Animated() and (.75+.25*math.sin(motionTime(self)*4)) or 1
  if tex then self:drawTextureScaled(tex,ix,iy,is,is,pulse,c[1],c[2],c[3])
  elseif tab.id=='screen' then
   self:drawRectBorder(ix,iy+2,14,12,1,c[1],c[2],c[3]);self:drawRect(ix+4,iy+15,6,2,1,c[1],c[2],c[3])
   self:drawRect(ix+3,iy+5,4,4,(not PDA.Animated() or math.floor(motionTime(self)*2)%2==0) and 1 or .3,c[1],c[2],c[3])
  end
  if tab.locked and not iconOnly then
   -- Small padlock after the icon for modules not installed yet.
   self:drawRectBorder(ix+is-3,iy+is-8,6,5,1,c[1],c[2],c[3]);self:drawRect(ix+is-4,iy+is-4,8,6,1,c[1],c[2],c[3])
  end
  -- Label.
  -- The +N circle sits in the upper right corner: keep the label clear of it.
  local tx=r.x+34;local tw=r.w-38
  if (mode=='medium' or mode=='small') and not iconOnly then
   local font=mode=='medium' and UIFont.Medium or UIFont.Small
   -- One size for every tab label.
   local sc=scale
   self:drawTextZoomed(labels[i],tx+(tw-tm:MeasureStringX(font,labels[i])*sc)/2,r.y+(r.h-tm:MeasureStringY(font,'Ag')*sc)/2,sc,c[1],c[2],c[3],1,font)
  elseif mode=='two' then
   local lines=split2(labels[i]);local lh=tm:MeasureStringY(UIFont.Small,'Ag')
   local y0=r.y+(r.h-lh*#lines)/2
   local sc=1;for _,ln in ipairs(lines) do sc=math.min(sc,tw/math.max(1,tm:MeasureStringX(UIFont.Small,ln))) end
   for j,ln in ipairs(lines) do
    self:drawTextZoomed(ln,tx+(tw-tm:MeasureStringX(UIFont.Small,ln)*sc)/2,y0+(j-1)*lh,sc,c[1],c[2],c[3],1,UIFont.Small)
   end
  end
  if blocked or (tab.id~='screen' and Access.Admin() and Access.OffForSurvivors(tab.id)) then
   -- Survivors: no link (red slash). Admins: the tab works; a red OFF bar says it is hidden from survivors.
   if blocked then self:drawLineRect(r.x+8,r.y+r.h-8,r.x+r.w-8,r.y+8,1,.30,.30,.8)
   else self:drawRect(r.x+8,r.y+r.h-6,r.w-16,2,1,1,.30,.30) end
  end
  -- "+N" circle over the tree tab (upper right), never widening it.
  if badge then
   -- v0.10.51: a still circle (no pop animation).
   local d=26;local pop=0
   local cx,cy=r.x+r.w-8,r.y+1
   local g=PP.phosphor
   Skin.Rounded(self,cx-d/2-1-pop,cy-d/2-1-pop,d+2+2*pop,d+2+2*pop,(d+2+2*pop)/2,PP.rubber,1)
   Skin.Rounded(self,cx-d/2-pop,cy-d/2-pop,d+2*pop,d+2*pop,(d+2*pop)/2,g,1)
   local bw=tm:MeasureStringX(UIFont.Small,badge);local sc=math.min(1,(d-4)/math.max(1,bw))
   local bh=tm:MeasureStringY(UIFont.Small,'Ag')*sc
   self:drawTextZoomed(badge,cx-bw*sc/2,cy-bh/2,sc,PP.screen[1]*.4,PP.screen[2]*.4,PP.screen[3]*.4,1,UIFont.Small)
  end
  -- Red "news" dot (upper left).
  if tab.id~='screen' and News.on[tab.id] then
   local k=PDA.Animated() and (.75+.25*math.sin(motionTime(self)*5)) or 1
   Skin.Rounded(self,r.x-3,r.y-3,12,12,6,PP.rubber,1)
   Skin.Rounded(self,r.x-2,r.y-2,10,10,5,{1*k,.22,.22},1)
  end
  r.badge=badge;r.news=News.on[tab.id]==true
  self._tabRects[#self._tabRects+1]=r;x=x+r.w+gap
 end
 self._tabsRight=x-gap
end
local function foreground(self,mx,my)
 self._controlRects={}
 for _,b in ipairs(controls(self)) do
  b:setVisible(false)
  if b._prpgeShow~=false and ((PDA.Tab=='tree' and not PDA.DockActive(self) and not Access.Blocked('tree')) or b==self.closeButton) then
   local r={x=b.x,y=b.y,w=b.width,h=b.height,button=b}
   local hit={x=r.x,y=r.y,w=r.w,h=r.h,button=b}
   if b._sidebarTop then
    local v=self._sidebarViewport
    hit.y=math.max(r.y,v.y);hit.h=math.max(0,math.min(r.y+r.h,v.y+v.h)-hit.y)
    self:setStencilRect(v.x,v.y,v.w,v.h)
   end
   if hit.h>0 then self._controlRects[#self._controlRects+1]=hit end
   local hover=inside(mx,my,hit)
   local now=motionTime(self);local anim=PDA.Animated();local full=PDA.FX()==PDA.FX_FULL
   if b==self._boxRollButton then
    -- Mystery Box: amber screen, bobbing box, pulsing halo, orbiting sparks.
    local on=b.enable;local amber={1,.70,.26}
    pdaCard(self,r,on and amber or {.35,.30,.22},hover and on,on)
    local bob=anim and on and math.sin(now*2.4)*3 or 0;local pulse=anim and on and (.5+.5*math.sin(now*3)) or .5
    -- v0.10.45 icon: holographic wireframe crate (white, tinted here).
    local glow=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_PDA_Glow.png')
    local icon=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_UI_BoxPDA.png')
    local cx=r.x+r.w/2;local cy=r.y+r.h*(r.h>130 and .38 or .30)+bob
    local big=clamp(r.h*.56,52,150)
    local tint=on and amber or {.45,.45,.40}
    if glow and on then self:drawTextureScaled(glow,cx-big*.8,cy-big*.65,big*1.6,big*1.3,.25+.30*pulse+(hover and .2 or 0),amber[1],amber[2],amber[3]) end
    if icon then local s=big*(hover and on and 1.1 or 1);self:drawTextureScaled(icon,cx-s/2,cy-s/2,s,s,on and 1 or .55,tint[1],tint[2],tint[3]) end
    if full and on then
     for i=1,3 do
      local ang=now*1.6+i*2.094;local px=cx+math.cos(ang)*big*.58;local py=cy+math.sin(ang)*big*.23
      if circle then self:drawTextureScaled(circle,px-2,py-2,4,4,.5+.4*math.sin(now*5+i),1,.88,.5) end
     end
    end
    -- v0.10.97: the text sits right under the box, like the prestige card (capitals in the texts)
    local ty=r.h>130 and (r.y+r.h*.38)+big/2+10 or nil
    centred(self,Boxes.pending and L.Get('BoxCheck') or L.Get('BoxRoll'),cx,ty or r.y+r.h-44,r.w-16,on and {1,.86,.55} or theme.muted)
    centred(self,L.Get('BoxCost'),cx,ty and ty+22 or r.y+r.h-25,r.w-16,on and theme.text or theme.muted)
   elseif b==self._prestigeButton then
    local st=self._snapshot;local ready=require('PRPGE_Settings').Get('PrestigeEnabled') and A.HasFinal(st);local rank=A.Rank(st)
    local gold=ready and {1,.80,.34} or rank>0 and {.78,.60,.30} or {.36,.40,.37}
    pdaCard(self,r,gold,hover,ready or rank>0)
    local cx=r.x+r.w/2;local big=clamp(r.h*.50,48,140);local cy=r.y+(r.h>130 and r.h*.36 or 29)
    -- v0.10.45 crest icon: static until the first prestige; animated from rank 1.
    local alive=anim and rank>=1
    local pulse=alive and (.5+.5*math.sin(now*2.6)) or 0
    local halo=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_PDA_Glow.png')
    if halo and alive then self:drawTextureScaled(halo,cx-big*.85,cy-big*.7,big*1.7,big*1.4,.20+.35*pulse,gold[1],gold[2],gold[3]) end
    local emblem=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_UI_PrestigePDA.png')
    local es=big+(alive and big*.06*pulse or 0)
    if emblem then self:drawTextureScaled(emblem,cx-es/2,cy-es/2,es,es,1,gold[1],gold[2],gold[3]) end
    if full and alive then
     for i=1,6 do local ang=now*1.2+i*1.047;local px=cx+math.cos(ang)*big*.7;local py=cy+math.sin(ang)*big*.42
      if circle then self:drawTextureScaled(circle,px-2,py-2,4,4,.8,1,.9,.55) end end
    end
    local ty=r.h>130 and cy+big/2+10 or r.y+52
    centred(self,L.Get('Prestige')..' '..rank,cx,ty,r.w-16,gold)
    local owned=0;for id,on in pairs((st.prestige or {}).nodes or {}) do if on==true and A.DEFS[id] and A.DEFS[id].kind=='prestige' then owned=owned+1 end end
    local captionText=rank>0 and not ready and string.format(L.Get('PrestigeOwnedCard'),owned) or L.Get(ready and 'PrestigeReadyCard' or 'PrestigeLockedCard')
    for i,ln in ipairs(wrap(captionText,r.w-16)) do if i<=2 then centred(self,ln,cx,ty+22+(i-1)*16,r.w-16,ready and gold or theme.muted) end end
   elseif b==self.worldDangerButton then
    -- World Danger: warning screen with a pulsing triangle, a radar sweep and stage pips.
    local hud=require 'PRPGE_StandaloneHUD';local d=hud.WorldDanger and hud.WorldDanger() or {stage=1,enabled=true}
    local stages={{.39,.79,.51},{.83,.78,.34},{1,.65,.25},{.98,.37,.26},{.95,.24,.36}}
    local col=stages[math.max(1,math.min(5,d.stage or 1))]
    pdaCard(self,r,col,hover,true)
    local cx=r.x+r.w/2;local cy=r.y+27;local pulse=anim and (.5+.5*math.sin(now*3.2)) or .5
    if full then local sx=r.x+8+((now*.45)%1)*(r.w-16);self:drawRect(sx,r.y+7,1,r.h-14,.14,col[1],col[2],col[3]) end
    -- v0.10.45 icon: radar scope with threat blips and a warning triangle,
    -- tinted with the current stage colour; it breathes with the pulse.
    local icon=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_UI_DangerPDA.png')
    local halo=getTexture('media/ui/RPGSkillTreeExpanded/PRPGE_PDA_Glow.png')
    local s=40+(anim and 4*pulse or 0)+(hover and 4 or 0)
    if halo then self:drawTextureScaled(halo,cx-s*.9,cy-s*.8,s*1.8,s*1.6,.18+.22*pulse,col[1],col[2],col[3]) end
    if icon then self:drawTextureScaled(icon,cx-s/2,cy-s/2,s,s,1,col[1],col[2],col[3]) end
    centred(self,L.Get('WorldDanger'),cx,r.y+48,r.w-16,col)
    for i=1,5 do
     local on=d.enabled~=false and i<=(d.stage or 0);local c=stages[i]
     self:drawRect(cx-34+(i-1)*14,r.y+67,10,4,on and 1 or .25,on and c[1] or .3,on and c[2] or .3,on and c[3] or .3)
    end
    centred(self,L.Get('DangerOpen'),cx,r.y+r.h-22,r.w-16,theme.muted)
   elseif b==self._mapButtons[3] or b==self._mapButtons[4] then
    pdaKey(self,r,hover,true)
    self:drawRect(r.x+r.w/2-6,r.y+r.h/2-1,12,2,1,PP.accent[1],PP.accent[2],PP.accent[3])
    if b==self._mapButtons[4] then self:drawRect(r.x+r.w/2-1,r.y+r.h/2-6,2,12,1,PP.accent[1],PP.accent[2],PP.accent[3]) end
   elseif b==self.resetButton then
    -- Reset: red PDA key; hazard stripes slide on hover.
    pdaKey(self,r,hover,b.enable,{.85,.30,.26})
    if hover and b.enable then
     local off=anim and (now*30)%12 or 0;self:setStencilRect(r.x+3,r.y+3,r.w-6,r.h-6)
     for xx=r.x-12+off,r.x+r.w,12 do self:drawRect(xx,r.y+3,5,r.h-6,.10,1,.4,.3) end
     self:clearStencilRect()
    end
    centred(self,b.title,r.x+r.w/2,r.y+(r.h-getTextManager():MeasureStringY(UIFont.Small,'Ag'))/2,r.w-12,b.enable and {1,.75,.68} or theme.muted)
   else
    pdaKey(self,r,hover or b._selected,b.enable,nil,b._selected)
    local label=b.title or '';local col=b.enable and theme.text or theme.muted
    centred(self,label,r.x+r.w/2,r.y+(r.h-getTextManager():MeasureStringY(UIFont.Small,'Ag'))/2,r.w-12,col)
   end
   if b._sidebarTop then self:clearStencilRect() end
  end
 end
end
local function install()
 if not RPGSkillTreeUI then return false end
 local UI=RPGSkillTreeUI
 if UI._PRPGE_INTERFACE_1022 then return true end
 local oldSnapshot=UI.getStateSnapshot
 UI.getStateSnapshot=function(self,player)
  local snapshot=oldSnapshot(self,player)
  snapshot.prestige=((RPG_ClientState and RPG_ClientState.state) or {}).prestige
  return snapshot
 end
 local oldNew=UI.new
 UI.new=function(self,...)
  local o=oldNew(self,...)
  -- Only the tree is translucent; detail columns and dialogs retain contrast.
  o.backgroundColor={r=theme.bg[1],g=theme.bg[2],b=theme.bg[3],a=0}
  o.background=false;o.border=false
  o.nodes=ND.BuildNodes(o);o.nodeById={};for _,n in ipairs(o.nodes) do o.nodeById[n.id]=n end
  require('PRPGE_SettingsClient').Request(o.player or getSpecificPlayer(0))
  o._effectTab='Sources';o._effectsScroll=0;o._expanded={}
  o._prestigeButton=makeButton(o,L.Get('Prestige'),function(s) PrestigePanel.Open(s) end)   -- v0.10.92: no separate reset; choose a profession in the panel
  o._boxRollButton=makeButton(o,L.Get('BoxRoll'),function(s) Boxes.Roll(s.player or getSpecificPlayer(0)) end)
  o._totalsButton=makeButton(o,L.Get('Totals'),function(s) s._effectTab='Totals';s._effectsScroll=0 end)
  o._sourcesButton=makeButton(o,L.Get('Sources'),function(s) s._effectTab='Sources';s._effectsScroll=0 end)
  o._mapButtons={
   makeButton(o,L.Get('Fit'),function(s) center(s,true) end),
   makeButton(o,L.Get('Center'),function(s) center(s,false) end),
   makeButton(o,'-',function(s) s.zoom=clamp(s.zoom/1.2,.015,2) end),
   makeButton(o,'+',function(s) s.zoom=clamp(s.zoom*1.2,.015,2) end),
  }
  for _,b in ipairs({o.resetButton,o.closeButton,o.xpbarToggleButton,o.raidbarToggleButton,o.boxAdminButton,o.worldDangerButton}) do styleButton(b) end
  local callbacks={{o.closeButton,UI.onClickClose},{o.resetButton,UI.onClickReset},{o.worldDangerButton,UI.onClickWorldDanger},{o.boxAdminButton,function(s) require('PRPGE_SettingsPanel').Open(s.player or getSpecificPlayer(0)) end},{o.raidbarToggleButton,function(s) PDA.CycleFX();PDA.Sound('Key') end},{o.xpbarToggleButton,UI.onClickXPBarToggle}}
  for _,entry in ipairs(callbacks) do entry[1]._prpgeClick=entry[2] end
  if o.worldDangerPanel and o.removeChild and o.worldDangerPanel.addToUIManager then
   o:removeChild(o.worldDangerPanel);o.worldDangerPanel:addToUIManager();o.worldDangerPanel:setVisible(false)
  end
  for _,b in ipairs(controls(o)) do b:setVisible(false) end
  o.boxAdminButton._prpgeShow=BoxAdmin.CanEdit and BoxAdmin.CanEdit(o.player or (getSpecificPlayer and getSpecificPlayer(0)))==true
  arrange(o);center(o,false)
  return o
 end
 local oldNodeClick=UI.onNodeClicked
 UI.onNodeClicked=function(self,node,...)
  -- v0.10.97: a prestige that can be activated now opens its activation window; any other one the information
  if node and A.DEFS[node.id] and A.DEFS[node.id].kind=='prestige' then
   local st=self._snapshot or {}
   if A.CanBuy(st,node.id) or A.CanBuyLegacy(st,node.id) then PrestigePanel.OpenActivate(self,node.id) else PrestigePanel.Open(self,node.id) end
   return
  end
  local result=oldNodeClick(self,node,...);Skin.InstallNative();return result
 end
 -- Shared screen coordinates are used by the native hit rectangles as well.
 UI.getNodeScreenPos=function(self,node,_,__,zoom)
  local m=(self._layout or layout(self)).map
  local z=zoom or self.zoom
  -- 1.0.12 (the skill tree page took 8-9 ms a frame): a node's place is remembered until the view pans, zooms or resizes
  -- (asked 3-4 times a node every frame: links, node, rect, hit test); points without an id are worked out each time
  local id=node.id;local px,py=self.panX or 0,self.panY or 0;local c=self._posC
  if id then
   if not c or c.z~=z or c.px~=px or c.py~=py or c.mx~=m.x or c.my~=m.y or c.mw~=m.w or c.mh~=m.h then c={z=z,px=px,py=py,mx=m.x,my=m.y,mw=m.w,mh=m.h,v={}};self._posC=c end
   local e=c.v[id];if e then return e[1],e[2],e[3] end
  end
  local size=ND.SIZES.SMALL
  if ND.BigNodeIds[node.id] then size=ND.SIZES.BIG end
  if ND.SpecialNodeIds[node.id] then size=ND.SIZES.SPECIAL end
  local rx,ry,rs=m.x+m.w/2+px+(node.x or 0)*z,m.y+m.h/2+py+(node.y or 0)*z,size*(node.size or 1)*z*RankFrames.Size(R.NODES[node.id])
  if id and c then c.v[id]={rx,ry,rs} end
  return rx,ry,rs
 end
 -- v0.10.52: the node a click means - the closest centre within a forgiving radius.
 UI.PickNode=function(self,x,y)
  local best,bestD=nil,math.huge
  for _,node in ipairs(self.nodes or {}) do
   if node.tex or self.startNodeTex then
    local nx,ny,size=self:getNodeScreenPos(node,0,0,self.zoom)
    local d=math.sqrt((x-nx)^2+(y-ny)^2);local reach=math.max(16,size*.62)
    if d<=reach and d<bestD then best,bestD=node,d end
   end
  end
  return best
 end
 UI.getNodeScreenRect=function(self,node,cx,cy,zoom)
  local x,y,size=self:getNodeScreenPos(node,cx,cy,zoom)
  return x-size/2,y-size/2,size,size
 end
 UI.canUnlockNode=function(self,id)
  if id=='Start' then return false end
  if A.DEFS[id] and A.DEFS[id].kind=='prestige' then return A.CanBuy(self._snapshot or {},id) end
  return R.CanUnlock(id,self.nodeState or {},self.skillPoints or 0,(self._snapshot or {}).level)
 end
 UI.updateXPBarToggleTitle=function(self)
  local st=(RPG_ClientState and RPG_ClientState.state) or {};local xp=((st.ui or {}).xpbar or {})
  -- v0.10.45: the single RPG player card is the only external HUD.
  if self.xpbarToggleButton then self.xpbarToggleButton:setTitle(L.Get('PlayerHUD')..': '..L.Get(xp.visible==false and 'Off' or 'On')) end
 end
 UI.updateRaidBarToggleTitle=function(self)
  -- Reused as the PDA visual effects switch (full / reduced / off).
  local fx=PDA.FX()
  if self.raidbarToggleButton then self.raidbarToggleButton:setTitle(L.Get('PDAEffects')..': '..L.Get(fx==1 and 'FXFull' or fx==2 and 'FXReduced' or 'Off')) end
 end
 UI.updateWorldDangerToggleTitle=function(self) if self.worldDangerButton then self.worldDangerButton:setTitle(L.Get('WorldDanger')) end end
 UI.onClickWorldDanger=function(self)
  if PDA.Tab~='danger' then PDA.Tab='danger';PDA.Sound('Key');PDA.Transition(self,L.Get('TabDanger')) end
 end
 local originalAccess=UI.refreshRandomBoxEditorAccess
 UI.refreshRandomBoxEditorAccess=function(self)
  originalAccess(self)
  if self.boxAdminButton then
   self.boxAdminButton._prpgeShow=BoxAdmin.CanEdit and BoxAdmin.CanEdit(self.player or getSpecificPlayer(0))==true
   self.boxAdminButton:setTitle(L.Get('ConfigTitle'));if not self.boxAdminButton.enable then self.boxAdminButton.tooltip=L.Get('AdminRequired') end
   self.boxAdminButton._prpgeShow=false
  end
 end
 UI.onClickReset=function(self)
  local st=self:getStateSnapshot(self.player)
  if (st.resetPoints or 0)<=0 then if self.player and self.player.Say then self.player:Say(L.Get('ResetNone')) end;return end
  self._resetConfirm=true;self.isPanning=false
 end
 -- Original constructor captures the callback by value at runtime, after installation.
 UI.render=function(self)
  self:refreshRandomBoxEditorAccess()
  arrange(self)
  local state=self:getStateSnapshot(self.player)
  self._snapshot=state;self.nodeState=state.nodes;self.skillPoints=math.max(0,R.AvailableSP(state))
  refresh(self,state)
  PDA.Chassis(self);PDA.Screen(self)
  drawTabs(self)
  if PDA.DockActive(self) then
   Home.Hide(self)
   local hx,hy=getMouseX()-self:getAbsoluteX(),getMouseY()-self:getAbsoluteY()
   self:drawRect(14,65,self.width-28,1,.8,PP.edge[1],PP.edge[2],PP.edge[3])
   PDA.DrawScreen(self,hx,hy)
   self.hoveredNode=nil;foreground(self,hx,hy);PDA.Header(self,hx,hy)
   self.closeButton:setTitle(L.Get('Close'))
   PDA.Overlay(self)
   return
  end
  if Access.Blocked(PDA.Tab or 'home') then
   -- v0.10.49: switched off by the admin: the OOPS page instead of the tab.
   Home.Hide(self)
   self:drawRect(14,65,self.width-28,1,.8,PP.edge[1],PP.edge[2],PP.edge[3])
   Access.RenderOffline(self,PDA.Tab)
   local hx,hy=getMouseX()-self:getAbsoluteX(),getMouseY()-self:getAbsoluteY()
   self.hoveredNode=nil;foreground(self,hx,hy);PDA.Header(self,hx,hy)
   self.closeButton:setTitle(L.Get('Close'))
   PDA.Overlay(self)
   return
  end
  if PDA.Tab~='tree' then
   self:drawRect(14,65,self.width-28,1,.8,PP.edge[1],PP.edge[2],PP.edge[3])
   -- v0.10.51: pages taller than the screen scroll (wheel or the bar on the right).
   local need,vis=PDA.PageNeed(self,PDA.Tab);self._scroll=self._scroll or {}
   local maxS=math.max(0,need-vis);local sc=clamp(self._scroll[PDA.Tab] or 0,0,maxS)
   self._scroll[PDA.Tab]=sc;self._pageScroll=sc;self._pageMax=maxS
   self._clipTop,self._clipBot=70,76+vis
   if maxS>0 then self:setStencilRect(14,70,self.width-28,vis+8) end
   if PDA.Tab=='home' then Home.Render(self) else Home.Hide(self) end
   if PDA.Tab=='contacts' then Contacts.Render(self)
   elseif PDA.Tab=='ops' then OpsPage.Render(self)
   elseif PDA.Tab=='traders' then TradersPage.Render(self)
   elseif PDA.Tab=='danger' then DangerPage.Render(self)
   elseif PDA.Tab=='settings' then SettingsPage.Render(self)
   elseif PDA.Tab=='bank' then BankPage.Render(self) end
   if maxS>0 then
    self:clearStencilRect()
    -- Scroll bar: track and thumb in the right margin.
    local tr={x=self.width-14-PDA.SCROLL_W+2,y=76,w=PDA.SCROLL_W-4,h=vis-30}
    local th=math.max(30,tr.h*vis/need);local ty=tr.y+(tr.h-th)*(sc/maxS)
    self._scrollTrack={x=tr.x-4,y=tr.y,w=tr.w+8,h=tr.h,thumbY=ty,thumbH=th}
    Skin.Rounded(self,tr.x,tr.y,tr.w,tr.h,3,PP.row,.8)
    local mx2,my2=getMouseX()-self:getAbsoluteX(),getMouseY()-self:getAbsoluteY()
    local hot=self._scrollDrag or inside(mx2,my2,self._scrollTrack)
    Skin.Rounded(self,tr.x,ty,tr.w,th,3,hot and PP.accent or PP.edge,1)
   else self._scrollTrack=nil end
   local hx,hy=getMouseX()-self:getAbsoluteX(),getMouseY()-self:getAbsoluteY()
   self.hoveredNode=nil;foreground(self,hx,hy);PDA.Header(self,hx,hy)
   self.closeButton:setTitle(L.Get('Close'))
   PDA.Overlay(self)
   return
  end
  Home.Hide(self)
  self:drawRect(14,65,self.width-28,1,.8,PP.edge[1],PP.edge[2],PP.edge[3])
  self:drawRect(14,65,18,1,1,.48,.20,.21)
  if self._prpgeEntrance then
   local now=getTimestampMs and getTimestampMs()/1000 or getTimeInMillis and getTimeInMillis()/1000 or 0
   local t=clamp((now-self._prpgeEntrance)/.35,0,1)
   local ec=PP.accent;self:drawRect(14,64,(self.width-28)*(1-(1-t)^3),2,1-t,ec[1],ec[2],ec[3])
   if t>=1 then self._prpgeEntrance=nil end
  end
  local p=self._layout;PDA.Panel(self,p.left.x,p.left.y,p.left.w,p.left.h);PDA.Panel(self,p.right.x,p.right.y,p.right.w,p.right.h)
  mapRender(self)
  renderClasses(self)
  local boxStatus=Boxes.Status()
  if boxStatus then
   local lines=wrap(boxStatus,p.map.w-40)
   local height=#lines*lineHeight()+18
   local by=p.map.y+p.map.h-height-12
   rect(self,{x=p.map.x+12,y=by,w=p.map.w-24,h=height},PP.rowHeader,.95)
   wrapped(self,boxStatus,p.map.x+22,by+8,p.map.w-44,theme.accent)
  end
  local x=p.left.x+16;local y=p.left.y-(self._sidebarScroll or 0)
  local sv=self._sidebarViewport;self:setStencilRect(sv.x,sv.y,sv.w,sv.h)
  rect(self,{x=p.left.x+8,y=y+8,w=p.left.w-16,h=88},PP.rowHeader,.92)
  self:drawRect(p.left.x+8,y+8,3,88,1,.83,.68,.38)
  Skin.Decor(self,p.left.x+8,y+8,p.left.w-16,88,Skin.IVORY)
  text(self,L.Get('Available'),x,y+16,theme.text)
  local value=tostring(self.skillPoints);local natural=width(value,UIFont.Large)
  local fontHeight=getTextManager():MeasureStringY(UIFont.Large,'Ag')
  local scale=math.min(1.3,46/math.max(1,fontHeight),(p.left.w-36)/math.max(1,natural))
  self:drawTextZoomed(value,x,y+40,scale,theme.accent[1],theme.accent[2],theme.accent[3],1,UIFont.Large)
  local required=LevelTable.GetRequiredXP and LevelTable.GetRequiredXP(state.level or 1) or 0
  local fraction=required>0 and clamp((state.xp or 0)/required,0,1) or 1
  text(self,L.Get('Level')..' '..tostring(state.level or 1),x,y+116,theme.text,UIFont.Large)
  self:drawTextRight(string.format('%d%%',math.floor(fraction*100)),p.left.x+p.left.w-16,y+130,PP.phosphor[1],PP.phosphor[2],PP.phosphor[3],1,UIFont.Small)
  local xpLabel=string.format('%g / %g XP',state.xp or 0,required)
  self:drawTextZoomed(xpLabel,x,y+170,math.min(1,(p.left.w-32)/math.max(1,width(xpLabel))),.72,.80,.86,1,UIFont.Small)
  text(self,required>0 and string.format(L.Get('XPRemaining'),math.max(0,required-(state.xp or 0))) or L.Get('MaxLevel'),x,y+202,theme.muted)
  local barW=p.left.w-32
  self:drawRect(x,y+232,barW,8,1,.03,.10,.07)
  self:drawRect(x,y+232,barW*fraction,8,1,PP.phosphor[1],PP.phosphor[2],PP.phosphor[3])
  self:clearStencilRect()
  if self._sidebarMaxScroll>0 then
   local handle=math.max(20,sv.h*sv.h/(sv.h+self._sidebarMaxScroll))
   self:drawRect(sv.x+sv.w-5,sv.y+(sv.h-handle)*self._sidebarScroll/self._sidebarMaxScroll,3,handle,1,PP.edge[1],PP.edge[2],PP.edge[3])
  end
  local rx=p.right.x+16
  text(self,L.Get('Effects'),rx,p.right.y+16,theme.text,UIFont.Medium)
  text(self,L.Get('OwnedNodes')..': '..tostring(self._effectModel.owned),rx,p.right.y+40,theme.muted)
  renderEffects(self)
  wrapped(self,L.Get('ShowDetails'),rx,p.right.y+p.right.h-28,p.right.w-30,theme.muted)
  self.resetButton:setTitle(L.Get('Reset')..' ('..tostring(state.resetPoints or 0)..')');self.resetButton.enable=(state.resetPoints or 0)>0;self.resetButton.tooltip=L.Get('ResetTip')
  self.closeButton:setTitle(L.Get('Close'))
  self:updateXPBarToggleTitle();self:updateRaidBarToggleTitle();self:refreshRandomBoxEditorAccess();self:updateWorldDangerToggleTitle()
  self._prestigeButton.enable=A.Rank(state)>0 or require('PRPGE_Settings').Get('PrestigeEnabled') and A.HasFinal(state)
  self._prestigeButton:setTitle(L.Get('Prestige')..' '..A.Rank(state)..(A.Points(state)>0 and (' - '..A.Points(state)..' PP') or ''))   -- v0.10.92: points only if left from before
  self._totalsButton:setTitle(L.Get('Totals'));self._sourcesButton:setTitle(L.Get('Sources'))
  self._totalsButton._selected=self._effectTab=='Totals';self._sourcesButton._selected=self._effectTab=='Sources'
  self._mapButtons[1]:setTitle(L.Get('Fit'));self._mapButtons[2]:setTitle(L.Get('Center'))
  self._boxRollButton.enable=Boxes.CanRoll((RPG_ClientState and RPG_ClientState.state) or state)
  local mx,my=getMouseX()-self:getAbsoluteX(),getMouseY()-self:getAbsoluteY()
  foreground(self,mx,my)
  PDA.Header(self,mx,my)
  self.hoveredNode=nil
  if inside(mx,my,self._sidebarViewport) and inside(mx,my,{x=self._boxRollButton.x,y=self._boxRollButton.y,w=self._boxRollButton.width,h=self._boxRollButton.height}) then
   tooltip(self,{L.Get('BoxRoll'),L.Get('BoxCost'),L.Get('BoxWarning'),Boxes.message or L.Get('BoxPool')},mx,my)
  elseif inside(mx,my,{x=self.resetButton.x,y=self.resetButton.y,w=self.resetButton.width,h=self.resetButton.height}) then
   tooltip(self,{L.Get('Reset'),self.resetButton.tooltip},mx,my)
  elseif inside(mx,my,p.map) then
   local hovered=self:getNodeUnderPoint(mx,my,0,0,self.zoom)
   for _,label in ipairs(self._apexLabels or {}) do if inside(mx,my,label) then hovered=label.node;break end end
   for _,r in ipairs(self._classNameplates or {}) do if inside(mx,my,r) then hovered=nil;break end end
   self.hoveredNode=hovered
   if hovered then
    local lines=Features.DEFS[hovered.id] and Features.Lines(hovered.id,state) or L.NodeLines(hovered.id);local n=R.NODES[hovered.id]
    if n and n.kind=='ring' then
     lines={L.NodeTitle(hovered.id)}
     for _,side in ipairs(Model.RingSides(hovered.id)) do lines[#lines+1]=L.Reward(side.reward.text) end
    end
    local status
    if n then
     if n.kind=='hybrid' and n.stage==1 then lines[#lines+1]=L.Get('Both') end
     if n.kind=='class' and n.stage==12 then lines[#lines+1]=L.Get('MasteryNeedsProficiency') end   -- v0.10.92
     if self.nodeState[hovered.id] then status='owned'
     elseif self:canUnlockNode(hovered.id) then status='available'
     elseif R.CanUnlock(hovered.id,self.nodeState,1) and self.skillPoints<1 then status='noSP'
     else status='locked' end
     lines[#lines+1]=L.Get(status=='owned' and 'Purchased' or status=='available' and 'AvailableNode' or status=='noSP' and 'NoSPNode' or 'Locked')
    end
    if n and n.kind=='prestige' then
     local label=L.Get(self.nodeState[hovered.id] and 'Purchased' or (A.CanBuy(state,hovered.id) or A.CanBuyLegacy(state,hovered.id)) and 'PrestigeBuy' or 'PrestigeReach')   -- v0.10.92
     lines[#lines]=L.Get('PrestigeCost');lines[#lines+1]=L.Get('PrestigePermanent');lines[#lines+1]=label
    end
    PDA.Reticle(self,hovered)
    tooltip(self,lines,mx,my,status)
   end
  elseif self._effectHover and self._effectHover.effect then
   local row=self._effectHover.effect;local lines={row.label..' '..pct(row)}
   for i,source in ipairs(row.sources) do
    if i<=10 then lines[#lines+1]=source.title..': '..source.text end
   end
   if #row.sources>10 then lines[#lines+1]='+ '..tostring(#row.sources-10)..' '..L.Get('Sources') end
   lines[#lines+1]=row.synced and L.Get('CurrentFactors') or L.Get('Nominal')
   if row.field and string.sub(row.field,-2)=='XP' then lines[#lines+1]=L.Get('BalanceCap') end
   tooltip(self,lines,mx,my)
  end
  if self._resetConfirm then
   self:drawRect(0,0,self.width,self.height,.78,0,0,0)
   local w=math.min(440,self.width-40);local lines=wrap(L.Get('ResetConfirm'),w-40)
   local h=110+#lines*lineHeight();local x=(self.width-w)/2;local y=(self.height-h)/2
   rounded(self,x,y,w,h,16,{0.1050,0.1117,0.1150})
   Skin.Decor(self,x,y,w,h,{.48,.26,.24})
   text(self,L.Get('Reset'),x+20,y+16,theme.text,UIFont.Medium)
   wrapped(self,L.Get('ResetConfirm'),x+20,y+50,w-40,theme.muted)
   self._resetChoices={{x=x+20,y=y+h-44,w=(w-48)/2,h=30,confirm=false},{x=x+28+(w-48)/2,y=y+h-44,w=(w-48)/2,h=30,confirm=true}}
   for _,r in ipairs(self._resetChoices) do
    rounded(self,r.x,r.y,r.w,r.h,7,r.confirm and {.30,.12,.12} or {0.1504,0.1600,0.1648})
    self:drawTextCentre(L.Get(r.confirm and 'ConfirmReset' or 'Cancel'),r.x+r.w/2,r.y+6,.95,.90,.88,1,UIFont.Small)
   end
  end
  if self._prestigeOpen then PrestigePanel.Render(self,state) end
  PDA.Overlay(self)
 end
 UI.onMouseDown=function(self,x,y)
  for _,r in ipairs(self._tabRects or {}) do
   if inside(x,y,r) then
    if PDA.Tab~=r.id then PDA.Tab=r.id;PDA.Sound('Key');PDA.Transition(self,L.Get(r.key or 'TabTree')) end
    self.isPanning=false;self._pressedControl=nil;return true
   end
  end
  if Access.Blocked(PDA.Tab or 'home') then
   self._pressedControl=nil;self.isPanning=false
   for _,r in ipairs(self._controlRects or {}) do if inside(x,y,r) then self._pressedControl=r.button end end
   return true
  end
  -- Page scroll bar: drag the thumb or click the track to jump there.
  local st=PDA.Tab~='tree' and self._scrollTrack
  if st and inside(x,y,st) then
   local maxS=self._pageMax or 0
   if y<st.thumbY or y>st.thumbY+st.thumbH then
    self._scroll[PDA.Tab]=clamp((y-st.y-st.thumbH/2)/math.max(1,st.h-st.thumbH)*maxS,0,maxS)
   end
   self._scrollDrag={y=y,s=self._scroll[PDA.Tab] or 0,track=st};self.isPanning=false;return true
  end
  if PDA.Tab~='tree' and not self._prestigeOpen and not self._resetConfirm then
   self._pressedControl=nil
   if PDA.Tab=='home' and Home.Click(self,x,y) then return true end
   if PDA.Tab=='settings' and SettingsPage.Click(self,x,y) then return true end
   if PDA.Tab=='contacts' and Contacts.Click(self,x,y) then return true end
   if PDA.Tab=='traders' and TradersPage.Click(self,x,y) then return true end
   if PDA.Tab=='bank' and BankPage.Click(self,x,y) then return true end
   if PDA.Tab=='ops' and OpsPage.Click(self,x,y) then return true end
   for _,r in ipairs(self._controlRects or {}) do if inside(x,y,r) then self._pressedControl=r.button end end
   return true
  end
  if self._prestigeOpen then return PrestigePanel.Down(self,x,y) end
  if self._resetConfirm then
   self._resetPressed=nil
   for i,r in ipairs(self._resetChoices or {}) do if inside(x,y,r) then self._resetPressed=i end end
   return true
  end
  self._pressedControl=nil
  for _,r in ipairs(self._controlRects or {}) do
   if inside(x,y,r) then self.isPanning=false;self._pressedControl=r.button;return true end
  end
  for _,r in ipairs(self._classNameplates or {}) do if inside(x,y,r) then
   self._focusedClass=r.code
   local node=R.NODES['PRPGE_'..r.code..'_06'];self.zoom=math.max(.4,self.zoom)
   self.panX=-node.x*self.zoom;self.panY=-node.y*self.zoom;self.isPanning=false;return true
  end end
  if inside(x,y,self._layout.map) then self.isPanning=true;self._mouseDownX=x;self._mouseDownY=y;self._mouseMoved=false;self._dragDist=0;self._heldDX=0;self._heldDY=0;return true end
  self.isPanning=false
  if inside(x,y,self._effectsViewport) then
   for _,hit in ipairs(self._effectHits or {}) do
    if inside(x,y,hit) and hit.row.header then
     local key=hit.row.key
     local open=key:sub(1,6)=='total_' and self._expanded[key]~=false or self._expanded[key]==true
     self._expanded[key]=not open;self._expandedRevision=(self._expandedRevision or 0)+1
     return true
    end
   end
  end
  return true
 end
 UI.onMouseMove=function(self,dx,dy)
  if self._scrollDrag then
   local d=self._scrollDrag;local my=getMouseY()-self:getAbsoluteY();local maxS=self._pageMax or 0
   self._scroll[PDA.Tab]=clamp(d.s+(my-d.y)*maxS/math.max(1,d.track.h-d.track.thumbH),0,maxS);return true
  end
  if self._prestigeOpen then return true end
  if self.isPanning then
   -- v0.10.52: small trembles keep it a click; panning starts after 6 px.
   self._dragDist=(self._dragDist or 0)+math.abs(dx)+math.abs(dy)
   if not self._mouseMoved and self._dragDist<=6 then
    self._heldDX=(self._heldDX or 0)+dx;self._heldDY=(self._heldDY or 0)+dy
   else
    if not self._mouseMoved then dx=dx+(self._heldDX or 0);dy=dy+(self._heldDY or 0);self._mouseMoved=true end
    self.panX=(self.panX or 0)+dx;self.panY=(self.panY or 0)+dy
   end
  end
  return true
 end
 UI.onMouseUp=function(self,x,y)
  if self._scrollDrag then self._scrollDrag=nil;return true end
  if self._prestigeOpen then return PrestigePanel.Up(self,x,y) end
  if self._resetConfirm then
   local r=(self._resetChoices or {})[self._resetPressed or 0];self._resetPressed=nil
   if r and inside(x,y,r) then
    self._resetConfirm=false
    if r.confirm then
     local st=self:getStateSnapshot(self.player)
     if (st.resetPoints or 0)>0 and RPG_ClientCommands and RPG_ClientCommands.ResetNodes then RPG_ClientCommands.ResetNodes() end
    end
   end
   return true
  end
  local pressed=self._pressedControl;self._pressedControl=nil
  if pressed then
   self.isPanning=false
   if pressed.enable and pressed._prpgeShow~=false and (not pressed._sidebarTop or inside(x,y,self._sidebarViewport)) and inside(x,y,{x=pressed.x,y=pressed.y,w=pressed.width,h=pressed.height}) and pressed._prpgeClick then pressed._prpgeClick(self,pressed,x,y) end
   return true
  end
  local click=self.isPanning and not self._mouseMoved
  self.isPanning=false
  if click and inside(x,y,self._layout.map) then
   local node=UI.PickNode(self,x,y)
   for _,label in ipairs(self._apexLabels or {}) do if inside(x,y,label) then node=label.node;break end end
   if node then self:onNodeClicked(node) end
  end
  return true
 end
 UI.onMouseUpOutside=function(self) self._scrollDrag=nil;self.isPanning=false;self._pressedControl=nil;self._resetPressed=nil;return true end
 UI.onMouseWheel=function(self,delta)
  -- v0.10.52: a Dossier list under the mouse scrolls first, then the page (v0.10.53: mail lists too).
  if (PDA.Tab=='home' or PDA.Tab=='contacts' or PDA.Tab=='traders' or PDA.Tab=='ops' or PDA.Tab=='bank') and not Access.Blocked(PDA.Tab) then   -- v0.10.106: ops lists too
   local mx,my=getMouseX()-self:getAbsoluteX(),getMouseY()-self:getAbsoluteY()
   if Home.Wheel(self,mx,my,delta) then return true end
  end
  if PDA.Tab~='tree' and (self._pageMax or 0)>0 and not Access.Blocked(PDA.Tab) then
   self._scroll[PDA.Tab]=clamp((self._scroll[PDA.Tab] or 0)+delta*60,0,self._pageMax);return true
  end
  if PDA.Tab~='tree' or Access.Blocked('tree') then return true end
  if self._prestigeOpen then return PrestigePanel.Wheel(self,delta) end
  if self._resetConfirm then return true end
  local mx,my=getMouseX()-self:getAbsoluteX(),getMouseY()-self:getAbsoluteY()
  if inside(mx,my,self._sidebarViewport) then self._sidebarScroll=clamp((self._sidebarScroll or 0)+delta*60,0,self._sidebarMaxScroll or 0);return true end
  if inside(mx,my,self._effectsViewport) then self._effectsScroll=clamp((self._effectsScroll or 0)+delta*lineHeight()*3,0,self._effectsMaxScroll or 0);return true end
  if not inside(mx,my,self._layout.map) then return true end
  local m=self._layout.map;local old=self.zoom;local new=clamp(old*(delta>0 and .88 or 1/.88),.015,2)
  local cx=m.x+m.w/2;local cy=m.y+m.h/2
  self.panX=mx-cx-(mx-cx-(self.panX or 0))*new/old
  self.panY=my-cy-(my-cy-(self.panY or 0))*new/old
  self.zoom=new;return true
 end
 local originalClose=UI.close
 UI.close=function(self,...)
  Home.Destroy(self)
  if self.worldDangerPanel and self.worldDangerPanel.removeFromUIManager then self.worldDangerPanel:removeFromUIManager() end
  return originalClose(self,...)
 end
 UI._PRPGE_INTERFACE_1022=true
 return true
end
install()
Events.OnGameStart.Add(install)
local attempts=0
local function retry() attempts=attempts+1;if install() or attempts>600 then Events.OnTick.Remove(retry) end end
Events.OnTick.Add(retry)
require 'PRPGE_StandaloneHUD'
if not PDA.Install(RPGSkillTreeUI) then
 local tries=0
 local function late() tries=tries+1;if PDA.Install(RPGSkillTreeUI) or tries>600 then Events.OnTick.Remove(late) end end
 Events.OnTick.Add(late)
end
Skin.InstallNative()
return {Install=install,Layout=layout}

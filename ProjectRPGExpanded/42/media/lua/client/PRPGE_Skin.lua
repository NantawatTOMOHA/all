-- Presentation only. Shared palette and cached textures; no game-state writes.
-- v0.10.45: the shared palette is the PDA phosphor palette, so every RPG window
-- (prestige, settings, danger details, box editor, genes, vault, odds, reveal)
-- matches the PDA. Status/rarity/class colours are never recoloured.
local S={BG={.010,.030,.021},CARD={.016,.050,.034},EDGE={.17,.50,.34},TEXT={.84,.95,.87},MUTED={.50,.66,.57},IVORY={.62,.97,.75}}
local path='media/ui/RPGSkillTreeExpanded/'
local grain=getTexture(path..'PRPGE_Skin_Grain.png')
local scan=getTexture(path..'PRPGE_PDA_Scan.png')
local wear=getTexture(path..'PRPGE_Skin_Wear.png')
local corners={}
for _,id in ipairs({'TL','TR','BL','BR'}) do corners[id]=getTexture(path..'PRPGE_Skin_'..id..'.png') end
function S.Grain(ui,x,y,w,h,alpha)
 if grain and w>8 and h>8 then ui:drawTextureScaled(grain,x+4,y+4,w-8,h-8,alpha or .60,1,1,1) end
end
function S.Decor(ui,x,y,w,h,accent,alpha)
 if w<20 or h<16 then return end
 S.Grain(ui,x,y,w,h,alpha)
 -- Phosphor scanlines and HUD corner brackets on larger surfaces.
 -- Thin rects, never a stencil: callers may already be clipping (scroll views).
 if w>=120 and h>=60 then
  for yy=y+2,y+h-2,4 do ui:drawRect(x+1,yy,w-2,1,.12,0,0,0) end
  local e=accent or S.EDGE;local l=math.min(14,w/5,h/5)
  for _,c in ipairs({{x,y,1,1},{x+w,y,-1,1},{x,y+h,1,-1},{x+w,y+h,-1,-1}}) do
   ui:drawRect(c[3]>0 and c[1] or c[1]-l,c[4]>0 and c[2] or c[2]-2,l,2,.85,e[1],e[2],e[3])
   ui:drawRect(c[3]>0 and c[1] or c[1]-2,c[4]>0 and c[2] or c[2]-l,2,l,.85,e[1],e[2],e[3])
  end
 end
 if wear and w>=120 and h>=48 then
  local size=math.min(26,h*.35);local c=accent or S.EDGE
  ui:drawTextureScaled(wear,x+w-size-3,y+3,size,size,.24,c[1],c[2],c[3])
 end
end
function S.Rounded(ui,x,y,w,h,r,color,alpha)
 r=math.min(r,w/2,h/2);local a=alpha or 1
 -- Non-overlapping pieces keep translucent HUD corners uniformly shaded.
 ui:drawRect(x+r,y,w-2*r,h,a,color[1],color[2],color[3])
 ui:drawRect(x,y+r,r,h-2*r,a,color[1],color[2],color[3])
 ui:drawRect(x+w-r,y+r,r,h-2*r,a,color[1],color[2],color[3])
 for i,id in ipairs({'TL','TR','BL','BR'}) do
  local tex=corners[id]
  if tex then ui:drawTextureScaled(tex,x+((i==2 or i==4) and w-r or 0),y+(i>=3 and h-r or 0),r,r,a,color[1],color[2],color[3]) end
 end
end
function S.Surface(ui,x,y,w,h,accent,r)
 local edge=accent or S.EDGE;r=r or 8
 S.Rounded(ui,x,y,w,h,r,edge)
 S.Rounded(ui,x+1,y+1,w-2,h-2,math.max(1,r-1),S.CARD)
 S.Decor(ui,x,y,w,h,edge)
end
-- Recolour only neutral blue-grey chrome, never rarity/status/class colours.
local function neutral(r,g,b)
 if not r or not g or not b then return r,g,b end
 if b>r*1.12 and g>=r*.95 and g<=b+.025 and b-r<.16 and b-g<.12 and r<.55 then
  local v=(r+g+b)/3
  -- Neutral blue-grey chrome becomes PDA green-black of the same brightness.
  -- v0.10.46: and follows the PDA danger colour (identity while calm).
  if S.Recolor then return S.Recolor(v*.55,v*1.05,v*.78) end
  return v*.55,v*1.05,v*.78
 end
 return r,g,b
end
S.Neutral=neutral
local function hueKey() return math.floor((S.HueShift or 0)+.5) end
-- v0.10.49: the neutral base of every recoloured widget colour is kept, so the
-- widget is re-tinted when the danger colour changes. A colour the window's own
-- code replaced afterwards (a status colour) is left alone.
local function isNeutral(r,g,b) return r and g and b and b>r*1.12 and g>=r*.95 and g<=b+.025 and b-r<.16 and b-g<.12 and r<.55 end
local function styleWidget(w)
 if type(w)~='table' then return end
 local hk=hueKey()
 if w._PRPGE_WIDGET_29 and w._PRPGE_HUE==hk then return end
 if not w._PRPGE_WIDGET_29 then
  w._PRPGE_WIDGET_29=true;w._PRPGE_BASE={};w._PRPGE_SET={}
  for _,key in ipairs({'backgroundColor','backgroundColorMouseOver','borderColor','textColor'}) do
   local c=w[key]
   if type(c)=='table' and isNeutral(c.r,c.g,c.b) then
    local v=(c.r+c.g+c.b)/3;w._PRPGE_BASE[key]={v*.55,v*1.05,v*.78,c.a}
   end
  end
 end
 w._PRPGE_HUE=hk
 for key,b in pairs(w._PRPGE_BASE) do
  local prev=w._PRPGE_SET[key]
  if prev==nil or w[key]==prev then
   local r,g,bb=b[1],b[2],b[3];if S.Recolor then r,g,bb=S.Recolor(r,g,bb) end
   local c={r=r,g=g,b=bb,a=b[4]};w[key]=c;w._PRPGE_SET[key]=c
  end
 end
end
local function styleRoot(ui,accent)
 local hk=hueKey()
 if ui._PRPGE_ROOT_29==hk then return end
 local first=ui._PRPGE_ROOT_29==nil
 ui._PRPGE_ROOT_29=hk
 if not first and (ui.backgroundColor~=ui._PRPGE_ROOT_BG or ui.borderColor~=ui._PRPGE_ROOT_EDGE) then return end
 local alpha=ui.backgroundColor and ui.backgroundColor.a or .98
 ui.backgroundColor={r=S.BG[1],g=S.BG[2],b=S.BG[3],a=alpha}
 -- Native window accents (gene violet, vault blue...) keep their hue.
 local edge=accent or S.EDGE
 ui.borderColor={r=edge[1]*.65,g=edge[2]*.65,b=edge[3]*.65,a=.9}
 ui._PRPGE_ROOT_BG,ui._PRPGE_ROOT_EDGE=ui.backgroundColor,ui.borderColor
end
S.StyleWidget=styleWidget
S.StyleWidget=styleWidget
S.StyleWidget=styleWidget
function S.BindNative(class,accent)
 if type(class)~='table' or class._PRPGE_SKIN_29 then return false end
 class._PRPGE_SKIN_29=true
 local drawRect=class.drawRect
 if drawRect then class.drawRect=function(self,x,y,w,h,a,r,g,b)
  local nr,ng,nb=neutral(r,g,b)
  local result=drawRect(self,x,y,w,h,a,nr,ng,nb)
  if x<=2 and y<=2 and w>=self.width-4 and h>=self.height-4 and w>40 then S.Decor(self,x,y,w,h,accent) end
  return result
 end end
 local drawBorder=class.drawRectBorder
 if drawBorder then class.drawRectBorder=function(self,x,y,w,h,a,r,g,b)
  r,g,b=neutral(r,g,b);return drawBorder(self,x,y,w,h,a,r,g,b)
 end end
 local new=class.new
 if new then class.new=function(self,...)
  local o=new(self,...);styleWidget(o);styleRoot(o,accent)
  for _,child in pairs(o.children or {}) do styleWidget(child) end
  return o
 end end
 local add=class.addChild
 if add then class.addChild=function(self,child,...)
  styleWidget(child);return add(self,child,...)
 end end
 local pre=class.prerender
 if pre then class.prerender=function(self,...)
  styleWidget(self);styleRoot(self,accent)
  local hk=hueKey()
  if self._PRPGE_CHILDREN_29~=hk then
   for _,child in pairs(self.children or {}) do styleWidget(child) end
   self._PRPGE_CHILDREN_29=hk
  end
  return pre(self,...)
 end end
 return true
end
local native={
 {'RPG_Client_WorldDangerPanel',{.40,.43,.42}},
 {'RPG_Client_BoxAdminUI',{.58,.44,.24}},
 {'RPG_Client_GeneEditingUI',{.49,.40,.59}},
 {'RPG_Client_DimensionalVaultUI',{.37,.48,.57}},
 {'RPG_Client_RandomboxOddsUI',{.58,.44,.24}},
 {'RPG_Client_RandomboxRevealUI',{.58,.44,.24}},
}
function S.InstallNative()
 -- Zomboid's loader provides require, but no global package table.
 -- Cache the returned class locally; never inspect a desktop Lua registry.
 for _,entry in ipairs(native) do
  local class=entry[3]
  if not class then
   class=require(entry[1])
   if type(class)=='table' then entry[3]=class end
  end
  S.BindNative(class,entry[2])
 end
end
-- These modules normally exist by game start. Check lazy-loaded child windows
-- once per second as a fallback; never change global ISPanel/ISButton classes.
if Events then
 if Events.OnGameStart then Events.OnGameStart.Add(S.InstallNative) end
 if Events.OnTick then
  require('PRPGE_Tick').Add(function() S.InstallNative() end,60,'SkinNative')
 end
end
return S

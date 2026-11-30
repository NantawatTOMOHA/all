-- Survivor PDA 1.0.12 (user): two more FORGE tabs for clothing, shown as COMING SOON - MARROW WEAVING (clothing
-- enhancement, material Evil Marrow) and BILE STITCHING (clothing repair and bonus rerolls, material Evil Bile). The
-- page shows the material in its glowing ring, what the tab will do and a COMING SOON banner; nothing can be done yet.
if isServer and isServer() and not (isClient and isClient()) then return {} end
local G=PRPGE_PDAForge;if type(G)~='table' or not G.FX then return {} end
local PDA=require 'PRPGE_PDA'
local Skin=require 'PRPGE_Skin'
local TC=require 'PRPGE_TradersClient'
local B=require 'PRPGE_PDABank'
local U=B.U;local P=PDA.P;local FX=G.FX
local line,centre,glyph,lh,clamp=U.line,U.centre,U.glyph,U.lh,U.clamp
local light,ring,bigIcon=FX.light,FX.ring,FX.bigIcon
local function T(k,fb) return TC.T and TC.T(k,fb) or fb end
local function sub(s,k,v) local i,j=string.find(s,'['..k..']',1,true);if i then return s:sub(1,i-1)..tostring(v)..s:sub(j+1) end;return s end
local Q={}
-- the two tabs: material item, its icon, the lines of what will come
Q.PAGES={
 weave={item='Base.PRPGE_EvilMarrow',icon='Item_PRPGE_EvilMarrow',mat='Evil Marrow',col={1,.84,.25},
  d={'FS_weave_d','Enhance your clothing with Evil Marrow: it grows stronger level by level, like the weapons at the forge.'},
  pts={{'FS_weave_1','Enhancement levels for clothing, bags and armour'},{'FS_weave_2','More protection against bites, scratches and bullets'},{'FS_weave_3','Bonus stats at the highest levels'}}},
 stitch={item='Base.PRPGE_EvilBile',icon='Item_PRPGE_EvilBile',mat='Evil Bile',col={.50,.95,.35},
  d={'FS_stitch_d','Mend your clothing with Evil Bile: repair it and reroll the bonus stats it earned.'},
  pts={{'FS_stitch_1','Repair worn and torn clothing, holes included'},{'FS_stitch_2','Reroll the bonus stats of enhanced clothing'},{'FS_stitch_3','Every choice adds to the cost and to the risk'}}},
}
local tex={}
local function texOf(name)
 if tex[name]==nil then tex[name]=getTexture('media/textures/'..name..'.png') or getTexture(name) or false end
 return tex[name] or nil
end
-- the material's name as the game's own item name (its translation), else the English fallback
local names={}
local function matName(pg)
 if names[pg.item]==nil then
  local n=nil;local ok,sm=pcall(function() return getScriptManager():FindItem(pg.item) end)
  if ok and sm then local ok2,dn=pcall(function() return sm:getDisplayName() end);if ok2 and dn and dn~='' then n=dn end end
  names[pg.item]=n or pg.mat
 end
 return names[pg.item]
end
function Q.IsSoon(id) return Q.PAGES[id]~=nil end
function Q.Render(ui,area,mx,my,t,id)
 local pg=Q.PAGES[id];if not pg then return end
 local c=pg.col;t=t or 0
 PDA.Panel(ui,area.x,area.y,area.w,area.h,c)
 local lw=math.floor(area.w*.40);local cx=area.x+lw/2+12;local cy=area.y+area.h*.46
 local R=math.max(40,math.min(lw*.30,area.h*.26))
 -- the material in its slowly breathing ring
 local k=.5+.5*math.sin(t*2.2)
 light(ui,'Glow',cx,cy,R*3.0,.30+.15*k,c)
 ring(ui,cx,cy,R*.98,R*1.06,1,c,.55)
 ring(ui,cx,cy,R*1.14,R*1.17,1,c,.25)
 local tx=texOf(pg.icon);local box=math.floor(R*1.5)
 if tx then bigIcon(ui,tx,cx-box/2,cy-box/2,box,1) end
 local nm=matName(pg);centre(ui,nm,cx,cy+R*1.30,lw-24,c,UIFont.Medium)
 centre(ui,T('FS_mat','FORGE MATERIAL'),cx,cy+R*1.30+lh(UIFont.Medium)+4,lw-24,P.muted)
 -- the right side: the title, what it will do, the COMING SOON banner
 local x=area.x+lw+12;local w=area.x+area.w-x-16;local y=area.y+16
 local tb=nil;for _,v in ipairs(G.TABS) do if v.id==id then tb=v end end
 line(ui,tb and T(tb.key,tb.fb) or '',x,y,w,c,UIFont.Large);y=y+lh(UIFont.Large)+10
 y=y+U.para(ui,T(pg.d[1],pg.d[2]),x,y,w,P.text,UIFont.Small,4)+10
 for _,p2 in ipairs(pg.pts) do
  local gs=lh();glyph(ui,'Forge',x,y+1,gs,c)
  y=y+U.para(ui,T(p2[1],p2[2]),x+gs+8,y,w-gs-8,P.accent,UIFont.Small,2)+6
 end
 -- the banner, under the text and never past the panel
 local bh=lh(UIFont.Large)+lh()+28;local by=math.max(y+14,area.y+area.h-bh-20);by=math.min(by,area.y+area.h-bh-10)
 Skin.Rounded(ui,x,by,w,bh,10,{c[1]*.16,c[2]*.16,c[3]*.16},1)
 ui:drawRectBorder(x,by,w,bh,.55+.35*k,c[1],c[2],c[3])
 centre(ui,T('FS_soon','COMING SOON'),x+w/2,by+10,w-20,c,UIFont.Large)
 centre(ui,T('FS_soon_sub','This part of the forge is not open yet.'),x+w/2,by+14+lh(UIFont.Large),w-20,P.muted)
end
PRPGE_PDAForgeSoon=Q
return Q

-- Ornamental frames preserve each node's unique central ability emblem.
local F={};local path='media/ui/RPGSkillTreeExpanded/'
local textures={}
for _,rank in ipairs({'Proficiency','Mastery','HybridProficiency','HybridMastery'}) do textures[rank]=getTexture(path..'PRPGE_Rank39_'..rank..'.png') end
function F.Rank(def)
 if not def then return nil end
 if def.kind=='class' then if def.stage==6 then return 'Proficiency' elseif def.stage==12 then return 'Mastery' end end
 if def.kind=='hybrid' then if def.stage==1 then return 'HybridProficiency' elseif def.stage==6 then return 'HybridMastery' end end
end
-- v0.10.112: the node picture fills the frame's inner ring with no gap: its size as a part of the frame size,
-- so the edge of the round node art (radius .49 of its image) sits just under the inner edge of each frame.
F.INNER={Proficiency=.69,Mastery=.70,HybridProficiency=.665,HybridMastery=.61}
function F.Inner(def) local r=F.Rank(def);return r and F.INNER[r] or nil end
function F.Size(def)
 local r=F.Rank(def)
 return r=='HybridMastery' and 1.26 or r=='Mastery' and 1.17 or r=='HybridProficiency' and 1.13 or r and 1.10 or 1
end
-- v0.10.55: rank nodes skipped the square "can buy" outline of the other nodes (it
-- clashes with the ornament) and owned ones only looked a little brighter. They now
-- get a round status ring: pulsing while they can be bought, steady gold with a
-- check dot once owned.
local ring=getTexture(path..'PRPGE_PDA_Ring.png')
local gold={1,.83,.40};local lit={.46,.91,.65}
F.RING={gold=gold,lit=lit}
local function now() return (getTimestampMs and getTimestampMs() or 0)/1000 end
-- v0.10.96: color = the node's own colour (class, hybrid, trader): owned steady, can be bought a lighter pulse.
function F.Status(ui,x,y,size,on,available,color)
 if not (on or available) then return nil end
 local c=on and gold or lit
 if color then c=on and color or {color[1]*.6+.4,color[2]*.6+.4,color[3]*.6+.4} end
 local mark=color or gold
 local a=on and .95 or .55+.40*math.abs(math.sin(now()*3.2))
 local r=size*.62
 if ring then
  ui:drawTextureScaled(ring,x-r,y-r,r*2,r*2,a,c[1],c[2],c[3])
  if not on then local r2=r*(1.05+.08*math.abs(math.sin(now()*3.2)));ui:drawTextureScaled(ring,x-r2,y-r2,r2*2,r2*2,a*.45,c[1],c[2],c[3]) end
 else
  ui:drawRectBorder(x-r,y-r,r*2,r*2,a,c[1],c[2],c[3])
 end
 if on then
  local d=math.max(6,size*.16);local dx,dy=x+r*.68,y+r*.68
  ui:drawRect(dx-d/2,dy-d/2,d,d,1,.05,.10,.06)
  ui:drawRectBorder(dx-d/2,dy-d/2,d,d,1,mark[1],mark[2],mark[3])
  ui:drawRect(dx-d/4,dy-d/4,d/2,d/2,1,mark[1],mark[2],mark[3])
 end
 return on and 'owned' or 'available'
end
function F.Draw(ui,def,x,y,size,on,available)
 local rank=F.Rank(def);local tex=rank and textures[rank];if not tex then return end
 local tint=on and 1 or available and .80 or .38
 ui:drawTextureScaled(tex,x-size/2,y-size/2,size,size,1,tint,tint,tint)
end
return F

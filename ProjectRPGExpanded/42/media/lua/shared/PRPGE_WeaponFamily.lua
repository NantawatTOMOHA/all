-- v0.10.89: weapon families of Build 42.21 for the node rework.
-- Melee by the weapon's own category (axe, long blunt, short blunt, long blade, short blade, spear);
-- firearms by their script (pistols & revolvers, shotguns, precision rifles, assault rifles, carbines),
-- other mods' guns by ammunition (shells = shotgun) and hands (two-handed = rifle, else pistol).
-- Every rifle family also counts as a rifle (Marksman), so a sniper rifle gets rifle + precision damage.
if not PRPGE_Wrap then require '00_PRPGE_0Builtins' end
local W={}
W.PISTOL={['Base.Pistol']=true,['Base.Pistol2']=true,['Base.Pistol3']=true,['Base.Revolver']=true,['Base.Revolver_Long']=true,['Base.Revolver_Short']=true}
W.SHOTGUN={['Base.Shotgun']=true,['Base.ShotgunSawnoff']=true,['Base.DoubleBarrelShotgun']=true,['Base.DoubleBarrelShotgunSawnoff']=true,['Base.JS3T_Shotgun']=true}
W.SNIPER={['Base.HuntingRifle']=true,['Base.MSR7T_Rifle']=true,['Base.AssaultRifle2']=true,['Base.L94_Rifle']=true}
W.ASSAULT={['Base.AssaultRifle']=true,['Base.JS14_Rifle']=true}
W.CARBINE={['Base.TrapperCarbine']=true,['Base.L92_Carbine']=true,['Base.VarmintRifle']=true}
-- melee: weapon category -> damage field, swing field
W.MELEE={{'AXE','axeDamage','swingSave'},{'BLUNT','bluntDamage','swingSave'},{'SMALL_BLUNT','shortBluntDamage','swingSave'},
 {'LONG_BLADE','longBladeDamage','shortBladeSwingSave'},{'SMALL_BLADE','shortBladeDamage','shortBladeSwingSave'},{'SPEAR','spearDamage','swingSave'}}
local function call(o,m,...)
 local f=o and o[m];if not f then return nil end
 local ok,v=pcall(f,o,...);if ok then return v end
end
function W.IsFirearm(w)
 if not w or not w.isRanged or not call(w,'isRanged') then return false end
 if not w.getAmmoType or not w.getMagazineType then return false end
 return call(w,'getAmmoType')~=nil or call(w,'getMagazineType')~=nil
end
-- 'pistol', 'shotgun', 'sniper', 'assault', 'carbine', 'rifle' or nil
function W.Gun(w)
 if not W.IsFirearm(w) then return nil end
 local t=tostring(call(w,'getFullType') or '')
 if W.CvfeOn() then local c=W.CvfeClass(t);if c then return c end end   -- 1.0.12: Complete Vanilla Firearms Expansion's own classes
 if W.PISTOL[t] then return 'pistol' end
 if W.SHOTGUN[t] then return 'shotgun' end
 if W.SNIPER[t] then return 'sniper' end
 if W.ASSAULT[t] then return 'assault' end
 if W.CARBINE[t] then return 'carbine' end
 local c=W.cache[t];if c==nil then c=W.ModGun(w,t) or false;W.cache[t]=c end
 return c or nil
end
W.cache={}
-- 1.0.12: Complete Vanilla Firearms Expansion (ExtendedVanillaWeapons): its classes (an admin's override first)
W.CVFE={sniper='sniper',dmr='sniper',rifle='rifle',ar='assault',smg='carbine',pistol='pistol',shotgun='shotgun',autoshotgun='shotgun',mg='assault'}
function W.CvfeOn()
 if W.cvfeOn==nil then local ok,C=pcall(require,'PRPGE_Compat');W.cvfeOn=ok and type(C)=='table' and C.Active~=nil and C.Active('ExtendedVanillaWeapons')==true end
 return W.cvfeOn
end
function W.CvfeClass(t)
 local M=rawget(_G,'VFExpansion');if type(M)~='table' then return nil end
 local id=(string.gsub(t,'^Base%.',''));local cls=nil
 if type(M.Config)=='table' and M.Config.get then local ok,c=pcall(M.Config.get,'W.'..id..'.Class');if ok and c~=nil and type(M.CLASS_IDS)=='table' and M.CLASS_IDS[c] then cls=c end end
 if cls==nil and type(M.WEAPON_CLASS)=='table' then cls=M.WEAPON_CLASS[id] end
 return cls and W.CVFE[cls] or nil
end
W.XANNY={pistol='pistol',smg='carbine',shotgun='shotgun',assault='assault',carbine='carbine',battlerifle='assault',sniper='sniper',machinegun='assault'}
W.EFZ={handgun='pistol',revolver='pistol',smg='carbine',rifle='assault',battle='assault',dmr='sniper',bolt='sniper',['bolt-internal']='sniper',
 ['semi-internal']='carbine',belt='assault',shotgun='shotgun',pump='shotgun',['semi-shotgun']='shotgun',doublet='shotgun',['dual-shotgun']='shotgun',
 ['revolver-shotgun']='shotgun',['bolt-shotgun']='shotgun',['break-single']='shotgun',rocket=false,['launcher-break']=false,['launcher-revolver']=false}
W.BLAST={'rocket','grenade','40he','40inc','flare','_he_','he_round','launcher','missile','mortar','40mm'}   -- 1.0.12: 40 mm grenade rounds (Guns of Marz M79 / M203)
-- 1.0.12: Guns of Marz (GunsOfMarz / MarzGuns) has no class table: its guns by type, only while it is active
W.GOM={}
for fam,list in pairs({pistol={'M92FS','M93R','HIPOWER','P226','M1911','USP','DEAGLE','VP70M','GLOCK17','SW629','PYTHON','RHINO','MP412','COLT_SINGLE','DETECTIVE_38'},carbine={'THOMPSON','MP5','MP5SD','MP5A2','MP5K','TEC9','MAC10','CAMP_CARBINE','SKS','MINI_14','W1873','W1873_CARBINE'},assault={'M16A1','M16A2','M16A2_M203','M16A3','AR15','FNC','CAR15','XM177','FAMAS','M4A1','G36C','G36','AK74','AKS74U','ASVAL','AK47','FAL','G3','M60','BAR'},sniper={'MOSIN','M24','M1903','REMINGTON_700','MODEL_70','SVD','PSG1','M14','M1_GARAND'},rifle={'W1894','M1895','DOUBLE_DEUCE'},shotgun={'MOSSBERG_590','TRENCHGUN','REMINGTON_870','BENELLI_M4','SPAS12','STEVENS_555','DOUBLEBARREL','TOZ34','AA12','W1887'},none={'M79','M203_Weapon','CAR15_M203_Weapon'}}) do
 for _,n in ipairs(list) do W.GOM['MarzGuns.'..n]=fam~='none' and fam or false end
end
function W.GomOn()
 if W.gomOn==nil then local ok,C=pcall(require,'PRPGE_Compat');W.gomOn=ok and type(C)=='table' and C.Active~=nil and (C.Active('GunsOfMarz') or C.Active('MarzGuns'))==true end
 return W.gomOn
end
W.SHELL={'shell','12ga','20ga','10ga','16ga','410','gauge','23x75','shotgun_','dragonbreath'}   -- 1.0.12: GaelGunStore's shotgun_dragonbreath_tracer
W.ARROW={'arrow','bolt_wood','crossbow'}   -- 1.0.12: bows and crossbows (GaelGunStore's archery) are no firearm family
W.PISTOL_AMMO={['9mm']=true,['45']=true,['38']=true,['357']=true,['44']=true,['22']=true,['57x28']=true,['46x30']=true,['9x18']=true,['9x19']=true,
 ['762x25']=true,['380']=true,['10mm']=true,['40sw']=true,['32']=true,['25']=true,['30carbine']=true}
function W.PistolAmmo(ammo) local k=ammo:match('bullets_([%w]+)$');return (k~=nil and W.PISTOL_AMMO[k]==true) or ammo:find('carbine',1,true)~=nil end
-- 1.0.12 (GaelGunStore): a tracer round is its calibre (bullets_9mm_tracer = bullets_9mm); .22 LR and .50 AE are pistol rounds
W.PISTOL_AMMO['22lr']=true;W.PISTOL_AMMO['50magnum']=true
do local base=W.PistolAmmo;function W.PistolAmmo(ammo) ammo=tostring(ammo or ''):gsub('_tracer$','');return base(ammo) end end
local function has(s,list) for _,x in ipairs(list) do if s:find(x,1,true) then return true end end;return false end
W.Has=has
function W.Ammo(w) local a=call(w,'getAmmoType');if a==nil then return '' end;return tostring(a):lower() end
function W.Auto(w)
 local l=call(w,'getFireModePossibilities');if not l then return false end
 local ok,n=pcall(function() return l:size() end);if not ok then return false end
 for i=0,n-1 do local okG,m=pcall(function() return l:get(i) end);if okG and m and tostring(m):lower():find('auto',1,true) then return true end end
 return false
end
function W.Bolt(w) local r=call(w,'getWeaponReloadType');return r~=nil and tostring(r):lower():find('bolt',1,true)~=nil end
-- another mod's gun: 'pistol', 'shotgun', 'sniper', 'assault', 'carbine', 'rifle' or nil (a launcher)
-- 1.0.12: GoM Extension: Guns of Tien (and its Post-93 pack) - its guns by type, only while one of them is active
W.TIEN={}
for fam,list in pairs({pistol={'GunsOfTien.GLOCK21','MarzGuns.FIVESEVEN','GunsOfTienPost93.UCP'},carbine={'GunsOfTien.UZI','GunsOfTien.MINIUZI','GunsOfTien.MICROUZI','GunsOfTien.UZI_2H','GunsOfTien.P90','GunsOfTienPost93.P90TR','GunsOfTienPost93.PS90','GunsOfTienPost93.MP7A1','GunsOfTienPost93.MP7A2','GunsOfTienPost93.UMP45','GunsOfTienPost93.UMP9','GunsOfTienPost93.VECTOR45','GunsOfTienPost93.VECTOR9','GunsOfTienPost93.VECTORCRB','GunsOfTienPost93.VECTORSDP','GunsOfTienPost93.AUGPARA'},assault={'GunsOfTien.AUG','GunsOfTienPost93.AUGA3','GunsOfTienPost93.AUGHBAR','GunsOfTien.M249','GunsOfTien.RPD','GunsOfTien.RPK','GunsOfTien.RPK74','GunsOfTienPost93.SCARL','GunsOfTienPost93.SCARH','GunsOfTienPost93.MDR223'},sniper={'GunsOfTienPost93.MDR308'}}) do
 for _,n in ipairs(list) do W.TIEN[n]=fam end
end
function W.TienOn()
 if W.tienOn==nil then local ok,C=pcall(require,'PRPGE_Compat');W.tienOn=ok and type(C)=='table' and C.Active~=nil and (C.Active('GoMExtensionGunsOfTien') or C.Active('GoMExtensionGunsOfTienPost93'))==true end
 return W.tienOn
end
function W.ModGun(w,t)
 if W.TIEN[t]~=nil and W.TienOn() then return W.TIEN[t] end   -- 1.0.12: Guns of Tien by type
 if W.GOM[t]~=nil and W.GomOn() then return W.GOM[t] or nil end   -- 1.0.12: Guns of Marz by type
 if type(XannyArmsCore)=='table' and type(XannyArmsCore.get)=='function' then
  local ok,e=pcall(XannyArmsCore.get,'weapon',t);local f=ok and type(e)=='table' and W.XANNY[tostring(e.adsFamily or '')]
  if f then return f end
 end
 if not W.efzTried then W.efzTried=true
  local okC,C=pcall(require,'PRPGE_Compat')
  if okC and type(C)=='table' and C.Active and C.Active('EscapeFromZomboidFirearms') then local okD,D=pcall(require,'TW/Data');if okD and type(D)=='table' then W.efz=D end end
 end
 local D=W.efz
 if D and type(D.byType)=='table' and type(D.weapons)=='table' then
  local key=D.byType[t];local e=key and D.weapons[key];local k=type(e)=='table' and e.kind
  if k~=nil and W.EFZ[k]~=nil then return W.EFZ[k] or nil end
 end
 local ammo=W.Ammo(w)
 if ammo:find('cap_gun',1,true) then return call(w,'isTwoHandWeapon') and 'rifle' or 'pistol' end   -- the game's toy cap guns: as before
 if has(ammo,W.BLAST) then return nil end
 if has(ammo,W.ARROW) then return nil end   -- 1.0.12: a bow / crossbow
 if has(ammo,W.SHELL) then return 'shotgun' end
 if type(BritaB42HandgunData)=='table' and BritaB42HandgunData[t] then return 'pistol' end
 if not call(w,'isTwoHandWeapon') then return 'pistol' end
 local pistolAmmo=W.PistolAmmo(ammo)
 if W.Auto(w) or (type(BritaB42AutomaticCadenceData)=='table' and BritaB42AutomaticCadenceData[t]) then return pistolAmmo and 'carbine' or 'assault' end
 if pistolAmmo then return 'carbine' end
 if W.Bolt(w) then return 'sniper' end
 return 'rifle'
end
local function melee(w)
 if not w or not WeaponCategory or not w.isOfWeaponCategory or call(w,'isRanged') then return nil end
 if call(w,'isBareHands') then return nil end
 for _,m in ipairs(W.MELEE) do
  local cat=WeaponCategory[m[1]]
  if cat and call(w,'isOfWeaponCategory',cat) then return m end
 end
 -- (gun mods) a melee weapon of no known kind that is a sharp knife (Brita's LargeBlade knives): a short blade
 local cats=call(w,'getWeaponCategories');local none=cats~=nil and call(cats,'isEmpty')==true
 if none and ItemTag and ItemTag.SHARP_KNIFE and w.hasTag and call(w,'hasTag',ItemTag.SHARP_KNIFE) then
  for _,m in ipairs(W.MELEE) do if m[1]=='SMALL_BLADE' then return m end end
 end
end
-- The node fields that add damage to this weapon, and the cap they share.
function W.DamageFields(w)
 local g=W.Gun(w)
 if g=='pistol' then return {'pistolDamage'},'FIREARM_DAMAGE_CAP' end
 if g=='shotgun' then return {'shotgunDamage'},'FIREARM_DAMAGE_CAP' end
 if g=='rifle' then return {'rifleDamage'},'FIREARM_DAMAGE_CAP' end
 if g then return {'rifleDamage',g..'Damage'},'FIREARM_DAMAGE_CAP' end
 local m=melee(w)
 if m then return {m[2]},'MELEE_DAMAGE_CAP' end
 return nil
end
-- The endurance-saving field of this melee weapon (axes and long blunts, or blades), or nil.
function W.SwingField(w)
 local m=melee(w);return m and m[3] or nil
end
PRPGE_WeaponFamily=W
return W

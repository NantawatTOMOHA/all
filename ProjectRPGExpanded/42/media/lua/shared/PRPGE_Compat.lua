-- v0.10.111: optional support for other mods. Never a dependency: a mod's support runs only when that mod is in the
-- player's active mod list (getActivatedMods), otherwise it is skipped and ours behaves exactly as without it.
-- The list of supported mods: COMPATIBILITY.md in the release folder.
local C={KNOWN={
 MinimalSidebar='Minimal Sidebar (Auto Hide): the PDA button of the left side panel fades with the other buttons',
 KnoxInventory='Knox Inventory (Tarkov-style UI): the PDA lies flat on 2 cells with its own picture; the player HUD steps aside while the Knox screen is open',
 KnoxInventoryBeta='Knox Inventory 1.0 BETA: the same as Knox Inventory',
 INVENTORY_TETRIS='Inventory Tetris: the PDA takes 2 x 1 cells',
 ProjectALifeNPCs='Project A-Life (and its Jeem extension): its NPCs keep their own speed, health and items; killing a normal NPC gives no zombie rewards, a hostile one (bandit) double kill XP',
 Bandits='Bandits: the same for its NPCs (a companion counts as a normal NPC)',
 Bandits2='Bandits V2: the same (also found by its brain / cluster record; single-player bandit kills paid from the death)',
 GunsOfMarz='Guns of Marz (1.0.5): its ammo counts as the vanilla ammo of its calibre; with its vanilla ammo replacement on, the PDA asks for and gives its ammo',
 MarzGuns='Guns of Marz, older build: the same',
 CompanionDogs='Companion Dogs (1.0.6): a zombie killed by your companion dog gives you a share of its XP (Companion kill XP %)',
 Bridge='Stay With Me (1.0.6): its companion is an NPC, not a zombie, and her kills give you a share of their XP (Companion kill XP %)',
}}
local cache=nil
local function load()
 cache={}
 local ok,list=pcall(getActivatedMods)
 if not ok or not list then return end
 local ok2,n=pcall(function() return list:size() end)
 if not ok2 then return end
 for i=0,n-1 do
  local ok3,id=pcall(function() return list:get(i) end)
  if ok3 and id then id=tostring(id):gsub('^\\',''):gsub('^.*\\','');cache[id]=true end
 end
end
-- is a mod active (by its mod id, as in mod.info)
function C.Active(id)
 if cache==nil then load() end
 return cache[id]==true
end
function C.Reset() cache=nil;C._side=nil;C._knox=nil end
-- a sidebar auto-hide mod is running (it sets ISEquippedItem.fadeAlpha)
function C.SidebarAutoHide() if C._side==nil then C._side=C.Active('MinimalSidebar') end;return C._side end   -- 1.0.12: asked every frame
-- v0.10.113: Knox Inventory (Tarkov-style UI; the stable and the 1.0 beta ids)
function C.Knox() if C._knox==nil then C._knox=C.Active('KnoxInventory') or C.Active('KnoxInventoryBeta') end;return C._knox end
-- its full-screen inventory (or its other windows) is open
function C.KnoxOpen()
 if not C.Knox() then return false end
 if type(KnoxScreen)=='table' and (KnoxScreen.instance~=nil or KnoxScreen.building~=nil) then return true end
 -- by name: a window this Knox version does not have is skipped (a nil would stop ipairs)
 for _,n in ipairs({'KnoxTVWindow','KnoxRadioWindow','KnoxFluidWindow','KnoxStoveWindow','KnoxSettings'}) do
  local w=_G[n];if type(w)=='table' and w.instance~=nil then return true end
 end
 return false
end
-- v0.10.113: Inventory Tetris (by its mod id, or its data API when the id differs in a fork)
function C.Tetris() return C.Active('INVENTORY_TETRIS') or C.Active('InventoryTetris') or type(TetrisItemData)=='table' end
PRPGE_Compat=C
return C

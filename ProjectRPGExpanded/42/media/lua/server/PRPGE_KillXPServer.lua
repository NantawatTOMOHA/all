-- Survivor PDA 1.0.12 (user): notes the kind of every zombie a survivor kills (shared/PRPGE_KillXP.lua) so a kill paid
-- later without the zombie (the single-player kill counter, a reconciled multiplayer kill) still pays its kind's XP.
-- Runs where the zombie dies: the server, or the single-player game.
if isClient and isClient() then return {} end
local K=require 'PRPGE_KillXP'
local function onZombieDead(z)
 if not z then return end
 -- the player attacker, else (no attacker at all: multiplayer gun kills) the nearest survivor; NPC / dog kills: nobody
 local killer=K.Killer(z);if not killer then return end
 local okN,N=pcall(require,'PRPGE_NPCs');if okN and type(N)=='table' and N.IsNPC and N.IsNPC(z) then return end
 K.Note(killer,z)
end
if Events and Events.OnZombieDead then Events.OnZombieDead.Add(onZombieDead) end
return K

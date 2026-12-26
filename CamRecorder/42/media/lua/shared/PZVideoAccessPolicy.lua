require "PZVideoNetwork"
CamRecorderAccessPolicy={view=1,control=2,admin=3,owner=4}
local P=CamRecorderAccessPolicy
function P.isAdmin(player)
    if not player or (SandboxVars and SandboxVars.CamRecorder and SandboxVars.CamRecorder.AdminOverride==false) then return false end
    local level=player.getAccessLevel and tostring(player:getAccessLevel()):lower() or ""
    return level=="admin"
end
function P.rank(player,circuit)
    if P.isAdmin(player) then return 4 end
    if not player or not circuit then return 0 end
    local user=player:getUsername()
    if user==circuit.owner then return 4 end
    local role=circuit.members and circuit.members[user]
    local rank=P[role] or 0
    if circuit.faction and Faction and Faction.getPlayerFaction then
        local a,b=Faction.getPlayerFaction(circuit.owner),Faction.getPlayerFaction(player)
        if a and b and a:getName()==b:getName() then rank=math.max(rank,P[circuit.factionRole] or 1) end
    end
    if circuit.public and SandboxVars and SandboxVars.CamRecorder and SandboxVars.CamRecorder.AllowPublic==true then rank=math.max(rank,1) end
    return rank
end
function P.role(value) return value=="view" or value=="control" or value=="admin" end
function P.username(value) return type(value)=="string" and #value>=1 and #value<=64 and not value:find("[%c]") end

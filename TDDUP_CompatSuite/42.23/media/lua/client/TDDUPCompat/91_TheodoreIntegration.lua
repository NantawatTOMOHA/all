-- P16.20: optional, read-only adapter. No Theodore assets or source bundled.
require 'TDDUPCompat/95_TheodoreSpawnPolicy'
require 'TDDUPCompat/00_Core'
local C=TDDUPCompat
if C.TheodoreCareAdapter then return end
local A={}
C.TheodoreCareAdapter=A
function A.enabled()
    local G=C.TheodoreSpawnPolicy
    return G and G.providerEnabled() and not G.blocked() or false
end
function A.directControl()
    return WolfBond and WolfBond.DirectControl and WolfBond.DirectControl.active==true
end
local function flag(name)
    local f=Theodore and Theodore[name]
    if type(f)~='function' then return nil end
    local ok,v=pcall(f)
    if ok and type(v)=='boolean' then return v end
end
function A.resolve(p)
    if not A.enabled() then return nil,'Theodore integration disabled' end
    if A.directControl() then return nil,'Switch back before using Theodore childcare' end
    if not p or p~=C.getControl() or not getPlayer or getPlayer()~=p then return nil,'Original caregiver unavailable' end
    if not Theodore or type(Theodore.getBody)~='function' then return nil,'Theodore API not ready' end
    local md=C.call(p,'getModData')
    local d=md and md.Theodore
    if type(d)~='table' or d.spawned~=true or d.died==true then return nil,'Theodore is not available' end
    local ok,z=pcall(Theodore.getBody)
    if not ok or not z or C.call(z,'isDead') or not C.call(z,'getCurrentSquare') then return nil,'Theodore is not present' end
    local zd=C.call(z,'getModData')
    if not zd or zd.isTheodore~=true then return nil,'Theodore identity not confirmed' end
    return z,d
end
function A.read(p)
    local z,d=A.resolve(p)
    if not z then return nil,d end
    local n=d.needs -- do not call lazy-initializing needs() or medical APIs
    if type(n)~='table' then return nil,'Theodore needs not initialized yet' end
    local s={body=z,food=tonumber(n.food),water=tonumber(n.thirst),health=tonumber(n.health),humanity=tonumber(n.humanity),following=d.following~=false}
    if not s.food or not s.water or not s.health or not s.humanity then return nil,'Theodore needs incomplete' end
    s.bleeding=nil
    if type(d.medical)=='table' and type(d.medical.wounds)=='table' then
        s.bleeding=false
        for _,w in ipairs(d.medical.wounds) do if w.bleeding then s.bleeding=true;break end end
    end
    s.sick=type(d.sick)=='table' and flag('isSick') or nil
    s.danger=flag('inDanger')
    s.crying=flag('isCrying')
    s.missing=flag('isCryingForYou')
    s.busy=flag('isBusy')
    return s
end
function A.near(a,b,r)
    if not a or not b then return false end
    local sa,sb=C.call(a,'getCurrentSquare'),C.call(b,'getCurrentSquare')
    if not sa or not sb or a:getZ()~=b:getZ() then return false end
    -- No across-room or cross-building interaction. Outdoor actors must both be outside.
    if C.call(sa,'getBuilding')~=C.call(sb,'getBuilding') or C.call(sa,'getRoom')~=C.call(sb,'getRoom') then return false end
    local dx,dy=a:getX()-b:getX(),a:getY()-b:getY()
    return dx*dx+dy*dy<=r*r
end
function A.priority(s)
    if s.danger then return 'danger','Theodore, stay somewhere safe!' end
    if s.bleeding then return 'bleeding','Theodore, you are bleeding. We need a bandage.' end
    if s.health<40 then return 'health','Theodore, you look unwell. We need to check on you.' end
    if s.water<25 then return 'water','Theodore, you need something to drink.' end
    if s.food<25 then return 'food','Theodore, we need to get you something to eat.' end
    if s.sick then return 'sick','Theodore, you should get some rest.' end
    if s.crying or s.missing then return 'distress','Theodore, I am here with you.' end
    if s.humanity<35 then return 'low_spirits','Theodore, you are not alone.' end
    return 'well','Theodore, I am right here if you need anything.'
end
function A.describe(s)
    local str=string.format('Theodore: food %d, water %d, health %d, humanity %d',math.floor(s.food),math.floor(s.water),math.floor(s.health),math.floor(s.humanity))
    if s.bleeding then str=str..' | Bleeding' end
    if s.sick then str=str..' | Sick' end
    if s.crying or s.missing then str=str..' | Distressed' end
    if s.danger then str=str..' | Danger' end
    return str
end

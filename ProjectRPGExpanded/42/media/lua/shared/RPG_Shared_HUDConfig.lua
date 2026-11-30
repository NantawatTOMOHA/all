-- Project RPG 1.00.79: cosmetic HUD preferences only. Never accepts game state.
local Config={}
Config.KEYS={'opacity','contentOpacity','scale','locked','autoHide','hideDelay','hoverBright','visible'}
local function finite(value)
    return type(value)=='number' and value==value and value~=math.huge and value~=-math.huge
end
Config.finite=finite
function Config.clamp(value,lo,hi)
    return math.max(lo,math.min(hi,value))
end
function Config.defaults(kind)
    return {opacity=0.65,contentOpacity=1,scale=1,locked=false,
        autoHide=kind=='raid' and 'ready' or 'idle',hideDelay=15,hoverBright=true,visible=true}
end
-- Ignore invalid/unknown fields; preserve unrelated preferences and old save keys.
function Config.apply(kind,target,patch)
    if type(patch)~='table' then return false end
    local changed=false
    local ranges={opacity={0.25,1},contentOpacity={0.5,1},scale={kind=='raid' and 0.75 or 0.5,2},hideDelay={5,60}}
    for key,range in pairs(ranges) do
        if finite(patch[key]) then
            target[key]=Config.clamp(patch[key],range[1],range[2]);changed=true
        end
    end
    for _,key in ipairs({'locked','hoverBright','visible'}) do
        if type(patch[key])=='boolean' then target[key]=patch[key];changed=true end
    end
    local mode=patch.autoHide
    if mode=='off' or mode=='fixed' or (kind=='xp' and mode=='idle') or
       (kind=='raid' and (mode=='ready' or mode=='inactive')) then
        target.autoHide=mode;changed=true
    end
    return changed
end
function Config.read(kind,raw)
    local settings=Config.defaults(kind)
    Config.apply(kind,settings,raw)
    return settings
end
return Config

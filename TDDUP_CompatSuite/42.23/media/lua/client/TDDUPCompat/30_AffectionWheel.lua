-- P12 relationship routing: Kiss/Hug => PlayerGreetings, native Hold Hands => Siles stationary pose.
-- The original TDDUP Hold Hands wheel callback is preserved; add Slow Dance as its own slice.
require "TDDUPCompat/00_Core"
require "TDDUPCompat/10_Greetings"
require "TDDUPCompat/75_StationaryHands"
local C=TDDUPCompat
C.__P7LoadedModules=C.__P7LoadedModules or {}
if C.__P7LoadedModules["30_AffectionWheel"] then return end
C.__P7LoadedModules["30_AffectionWheel"]=true

local function install()
    if not C.Config.UseTDDUPAffection then return false,"affection option disabled" end
    local WBA=WolfBondAffectionBridge
    if not WBA or type(WBA.TryPlayAffectionAnimation)~="function" then
        pcall(require,"WolfBondAffectionBridge/WBA_Core")
        WBA=WolfBondAffectionBridge
    end
    if not WBA or type(WBA.TryPlayAffectionAnimation)~="function" or type(WBA.DoAffection)~="function" then
        return false,"WBA not loaded"
    end
    if WBA._TDDUPCompatP14 then return true end
    local originalAnim=WBA.TryPlayAffectionAnimation
    local originalDo=WBA.DoAffection
    -- DoAffection's vanilla fallback is intentionally bypassed for paired interactions:
    -- it says dialogue before play and awards bond even when animation is refused.
    -- For a TDDUP spouse this must be transactional: no start => NO dialogue/award.
    local function pairedGate(actor,partner,kind)
        if not actor or not partner or C.getPartner(actor)~=partner then
            return false,"The bonded spouse is unavailable"
        end
        if WBA.IsChildOrDescendant and (WBA.IsChildOrDescendant(actor) or WBA.IsChildOrDescendant(partner)) then
            return false,"This affection is for bonded adults only"
        end
        local allowed,why=WBA.CanDoAffection(actor,partner,kind)
        if not allowed then return false,tostring(why) end
        -- Fast, side-effect-free proximity/floor check BEFORE CoolSit interruption,
        -- dialogue or any mood/relationship transaction. No auto-path to the spouse.
        if C.call(actor,"getVehicle") or C.call(partner,"getVehicle") then return false,"Exit vehicle first" end
        if math.floor(actor:getZ())~=math.floor(partner:getZ()) then return false,"Different floors" end
        local dx,dy=actor:getX()-partner:getX(),actor:getY()-partner:getY()
        local gap=math.sqrt(dx*dx+dy*dy)
        local cap=kind=="hold_hands" and 1.03 or (C.Config.MaxGreetingDistance or .95)
        if gap>cap then return false,"Move closer to your spouse ("..string.format("%.2f",gap).." tiles)" end
        return true
    end
    C.pairedAffectionGate=pairedGate
    WBA.TryPlayAffectionAnimation=function(actor,partner,kind)
        local slow=C._requestSlowDance==true and kind=="hold_hands"
        local pgkind=(kind=="cheek_kiss" and "kiss") or (kind=="comfort_hug" and "hug")
        if slow then
            local md=actor and actor:getModData()
            pgkind=md and md.TDDUPCompatDanceNext=="dance2" and "dance2" or "dance"
            if not (PlayerGreetings and PlayerGreetings.KINDS and PlayerGreetings.KINDS[pgkind]) then pgkind="dance" end
        end
        if not pgkind and kind~="hold_hands" then return originalAnim(actor,partner,kind) end
        local pre,reason=pairedGate(actor,partner,kind)
        if not pre then C.trace("AFFECTION HARD REJECT: "..tostring(kind).." reason="..tostring(reason));return false end
        if kind=="hold_hands" and not slow then
            local ok,why=C.Handhold.start(actor,partner)
            if not ok then C.trace("HANDS HARD REJECT: "..tostring(why));return false end
            local action=C.active
            if action and action.kind=="siles_hands" then
                action.onSuccess=function()
                    WBA.ApplyAffectionEffects(actor,partner,"hold_hands")
                    WBA.Say(partner,WBA.GetDialogueLine("finish","hold_hands",partner,actor))
                    C.trace("HANDS BOND APPLIED after complete")
                end
            end
            return true
        end
        if not C.hasMod("PlayerGreetings") or not PlayerGreetings or not PlayerGreetings.KINDS then
            C.trace("AFFECTION HARD REJECT: PlayerGreetings missing for "..tostring(kind));return false
        end
        if C.Bedtime and C.Bedtime.active and C.Bedtime.active.spouse==partner then
            C.trace("AFFECTION HARD REJECT: bedtime owns spouse");return false
        end
        if C.AmbientRest and C.AmbientRest.active and C.AmbientRest.active.spouse==partner then
            C.AmbientRest.stop("affection takes priority")
        end
        local ok,why=C.startGreeting(pgkind,actor,partner)
        if not ok then C.trace("AFFECTION HARD REJECT: "..tostring(why).." kind="..tostring(kind));return false end
        local action=C.active
        if action and action.kind=="pg" then
            action.onSuccess=function()
                WBA.ApplyAffectionEffects(actor,partner,kind)
                WBA.Say(partner,WBA.GetDialogueLine("finish",kind,partner,actor))
                C.trace("AFFECTION COMPLETE: "..tostring(kind))
            end
        end
        if slow then
            local nextkind=pgkind=="dance" and "dance2" or "dance"
            local ma=actor:getModData();if ma then ma.TDDUPCompatDanceNext=nextkind end
            local mb=partner:getModData();if mb then mb.TDDUPCompatDanceNext=nextkind end
        end
        C.trace("AFFECTION START: "..tostring(kind).." clip="..tostring(pgkind))
        return true
    end
    WBA.DoAffection=function(actor,partner,kind)
        kind=kind or "reassure"
        if kind~="cheek_kiss" and kind~="comfort_hug" and kind~="hold_hands" then
            return originalDo(actor,partner,kind)
        end
        -- Unlike upstream WBA, do not say anything or grant fallback affection
        -- if the clip is impossible, rejected, or the partner is out of range.
        local accepted,reason=pairedGate(actor,partner,kind)
        if not accepted then
            C.trace("AFFECTION BLOCKED BEFORE DIALOGUE: "..tostring(kind).." "..tostring(reason))
            C.msg(actor,reason)
            return false
        end
        local ok=WBA.TryPlayAffectionAnimation(actor,partner,kind)
        if not ok then
            C.trace("AFFECTION BLOCKED NO AWARD: "..tostring(kind));return false
        end
        WBA.Say(actor,WBA.GetDialogueLine("start",kind,actor,partner))
        WBA.Say(partner,WBA.GetDialogueLine("reply",kind,partner,actor))
        return true
    end
    WBA._TDDUPCompatP14=true
    C.trace("AFFECTION P14: strict distance/bond gate; no rejected-action effects; paired animations")
    return true
end

-- Add PZ Relationship's native gestures to TDDUP's real Relationship radial.
-- Singleplayer spouse only; never patch PG.KINDS or globally disable third-party menus.
local GESTURES={
    shake={label="Handshake",open={"Good to see you beside me.","Right here with you."},close="Count on me."},
    bump={label="Fist Bump",open={"We've got this.","Together."},close="That's the spirit."},
    secret={label="Secret Handshake",open={"Remember our secret handshake?","Every move."},close="Still our little ritual."},
}
local function wheelGesture(data,kind)
    local p=C.getControl()
    local b=p and C.getPartner(p)
    if not p or not b then return false end
    -- StartGreeting does all side-effect-free readiness checks BEFORE play.
    local gate,reason=C.ready(p,b,C.Config.MaxGreetingDistance)
    if not gate then C.trace("WHEEL GESTURE REJECT: "..kind.." "..tostring(reason));C.msg(p,reason);return false end
    if C.AmbientRest and C.AmbientRest.active and C.AmbientRest.active.spouse==b then
        C.AmbientRest.stop("greeting takes priority")
    end
    local ok,why=C.startGreeting(kind,p,b)
    if not ok then C.trace("WHEEL GESTURE REJECT: "..kind.." "..tostring(why));C.msg(p,why or "Could not greet spouse");return false end
    local def=GESTURES[kind]
    local wba=WolfBondAffectionBridge
    if wba and type(wba.Say)=="function" then
        wba.Say(p,def.open[1]);wba.Say(b,def.open[2])
    end
    if C.active and C.active.kind=="pg" then
        local a=C.active
        a.onSuccess=function()
            -- PZ Relationship's native per-hour PG mood bonus is handled by
            -- updatePG; add TDDUP's gentle connection only after animation verifies.
            if wba and type(wba.ApplyAffectionEffects)=="function" then
                wba.ApplyAffectionEffects(p,b,"reassure")
            end
            if wba and type(wba.Say)=="function" then wba.Say(b,def.close) end
            C.trace("WHEEL GESTURE COMPLETE: "..kind.." bond applied")
        end
    end
    C.trace("WHEEL GESTURE START: "..kind)
    return true
end
-- P16.1: separate 64x64 compatibility textures (no Steam/main asset changes).
-- Falling back to the native Hold Hands texture is safe if an optional asset
-- cannot be resolved by the game's texture manager.
local ICON_PATHS = {
    hold = "media/ui/TDDUPCompatWheel/TDDUPCompat_UI_HoldHands.png",
    dance = "media/ui/TDDUPCompatWheel/TDDUPCompat_UI_SlowDance.png",
    shake = "media/ui/TDDUPCompatWheel/TDDUPCompat_UI_Handshake.png",
    bump = "media/ui/TDDUPCompatWheel/TDDUPCompat_UI_FistBump.png",
    secret = "media/ui/TDDUPCompatWheel/TDDUPCompat_UI_SecretHandshake.png",
}
local function wheelIcon(kind, fallback)
    local path = ICON_PATHS[kind]
    if not path or type(getTexture) ~= "function" then return fallback end
    local ok, texture = pcall(getTexture, path)
    if ok and texture then return texture end
    return fallback
end

local function patchWheel()
    if not C.Config.RenameWheelSlice then return end
    local cls=ISRadialMenu
    if type(cls)~="table" or type(cls.addSlice)~="function" or cls._TDDUPCompatP14 then return end
    local original=cls.addSlice
    cls.addSlice=function(self,name,icon,callback,data,...)
        if name~="Hold\nHands" or type(callback)~="function" then
            return original(self,name,icon,callback,data,...)
        end
        local result=original(self,name,wheelIcon("hold",icon),callback,data,...)
        local function danceCallback(cbData)
            local previous=C._requestSlowDance
            C._requestSlowDance=true
            local ok,value=pcall(callback,cbData or data)
            C._requestSlowDance=previous
            if not ok then C.warn("Slow Dance wheel error: "..tostring(value));return false end
            return value
        end
        original(self,"Slow\nDance",wheelIcon("dance",icon),danceCallback,data)
        if C.hasMod("PlayerGreetings") and PlayerGreetings and PlayerGreetings.KINDS then
            for _,def in ipairs({{kind="shake",name="Hand\nshake"},{kind="bump",name="Fist\nBump"},{kind="secret",name="Secret\nHandshake"}}) do
                local kind=def.kind
                original(self,def.name,wheelIcon(kind,icon),function(cbData)
                    return wheelGesture(cbData or data,kind)
                end,data)
            end
        end
        return result
    end
    cls._TDDUPCompatP14=true
    C.trace("WHEEL P16.1 ICONS: Hold Hands, Slow Dance, Handshake, Fist Bump, Secret Handshake")
end

local function attempt()
    local ok,res,why=pcall(install)
    if not ok then C.warn("affection install exception: "..tostring(res)) end
    return ok and res==true
end
local installed=attempt()
local ticks=0
Events.OnTick.Add(function()
    if installed then return end
    ticks=ticks+1
    if ticks%120==0 then installed=attempt() end
end)
if Events.OnGameStart then Events.OnGameStart.Add(function()
    installed=attempt() or installed
    local ok,err=pcall(patchWheel)
    if not ok then C.warn("wheel patch exception: "..tostring(err)) end
end) end
-- The radial class can load after the compat module, so retry until installed.
local wheelTicks=0
Events.OnTick.Add(function()
    if ISRadialMenu and ISRadialMenu._TDDUPCompatP14 then return end
    wheelTicks=wheelTicks+1
    if wheelTicks%120==0 then pcall(patchWheel) end
end)
pcall(patchWheel)

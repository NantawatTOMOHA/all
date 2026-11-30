-- v0.10.71 (Project RPG Expanded): carry weight bonus of the skill tree, applied on the client
-- that owns the player, in SP and MP, every player update.
-- Why: other mods (More Traits: every in-game minute) set the player's base carry weight
-- themselves. The author's SP watcher re-applied the bonus only every 10 ticks and the MP server
-- forced a base saved once, so the bonus flickered off and on. Here a base set by anyone else is
-- taken as the new unbuffed base right away (never multiplied twice), and the bonus goes on top.
-- The factor comes from the server (state.factors.carryWeightMul); nothing is claimed by the client.
local CW = {}
local track = require('PRPGE_PlayerTables').New('CarryWeight.track')  -- player -> {base, set} (v0.10.86: pruned)
local failed = false

local function clamp(n, lo, hi) return math.max(lo, math.min(hi, n)) end

local function factorOf(player)
    local md = player:getModData()
    -- 1.0.6: the state the server pushed last first (a multiplayer client's own mod data is the login copy)
    local ui = RPG_ClientState and RPG_ClientState.state
    local f = ui and type(ui.factors) == 'table' and ui.factors or nil
    if not f then
        local st = md and md.RPGSkillTree
        f = st and type(st.factors) == 'table' and st.factors or nil
    end
    local okC, CFD = pcall(require, 'PRPGE_ClothForgeData')   -- 1.0.12: woven clothing's carry bonus
    local cm = (okC and type(CFD) == 'table' and CFD.CarryMul) and CFD.CarryMul(player) or 1
    return clamp((tonumber(f and f.carryWeightMul) or 1) * cm, 0.1, 10), md
end

function CW.Target(base, mul) return clamp(math.floor(base * mul), 1, 100) end
-- 1.0.12 (report: a carry weight framework writes the base every update): the game's own last factor
CW.FIGHTS = 3
function CW.Delta(player, v)
    if not player.setMaxWeightDelta then return end
    local ok, d = pcall(player.getMaxWeightDelta, player)
    if ok and type(d) == 'number' and math.abs(d - v) < 1e-4 then return end
    pcall(player.setMaxWeightDelta, player, v)
end

-- 1.0.10 report: a multiplayer client copies the server's value (never builds the bonus on its own copy)
CW.srv = nil
function CW.MP() return isClient ~= nil and isClient() == true end
function CW.Apply(player)
    if failed or not player then return end
    local ok, err = pcall(function()
        if CW.MP() then
            local S = CW.srv; if not (S and S.s) then return end
            if S.d then CW.Delta(player, S.m or 1); track[player] = nil; return end   -- 1.0.12: the server's multiplier way
            if S.m0 then CW.Delta(player, 1); S.m0 = nil end
            local cur = player:getMaxWeightBase()
            if type(cur) ~= 'number' then return end
            local f = CW.mpf; if not f then f = {n = 0}; CW.mpf = f end
            if f.own then CW.Delta(player, math.max(0.1, math.min(10, S.s / math.max(1, cur)))); track[player] = nil; return end
            if cur ~= S.s then
                local t = getTimestampMs and getTimestampMs() or 0
                if f.set == S.s then
                    if not f.t0 or t - f.t0 > 60000 or t < f.t0 then f.t0 = t; f.n = 0 end
                    f.n = f.n + 1
                    if f.n >= CW.FIGHTS and player.setMaxWeightDelta then
                        f.own = true
                        print('[Survivor PDA] carry weight: another mod sets the base carry weight on this client - the server value now goes through the multiplier')
                        CW.Delta(player, math.max(0.1, math.min(10, S.s / math.max(1, cur)))); track[player] = nil; return
                    end
                end
                player:setMaxWeightBase(S.s); f.set = S.s
            end
            track[player] = nil
            return
        end
        local mul, md = factorOf(player)
        local cur = player:getMaxWeightBase()
        if type(cur) ~= 'number' then return end
        local t = track[player]
        if t and t.mode == 'delta' then CW.Delta(player, mul); return end   -- 1.0.12: the base belongs to another mod
        if math.abs(mul - 1) < 1e-6 then
            -- No carry node (or reset): give back the unbuffed base once, then leave it alone.
            if t then
                if cur == t.set and t.base ~= cur then player:setMaxWeightBase(t.base) end
                track[player] = nil
                if md then md.RPG_BaseMaxWeight = nil; md.RPG_BaseEffectiveMaxWeight = nil; md.PRPGE_CWBase = nil; md.PRPGE_CWSet = nil end
            end
            return
        end
        if not t then
            -- First time: the unbuffed base saved by an earlier session (both old paths stored it), else the current one.
            local own = md and tonumber(md.PRPGE_CWSet) == cur and tonumber(md.PRPGE_CWBase) or nil
            t = {base = clamp(math.floor(own or tonumber(md and md.RPG_BaseMaxWeight) or cur), 1, 100)}
            track[player] = t
        elseif cur ~= t.set then
            -- Someone else (a trait mod, a strength change) set a new base: that is the unbuffed value now.
            t.base = clamp(math.floor(cur), 1, 100)
            -- 1.0.12: the same value written back again and again = a mod that owns the base: the multiplier way
            local nowMs = getTimestampMs and getTimestampMs() or 0
            if t.set and t.f0 and nowMs - t.f0 <= 60000 and nowMs >= t.f0 then t.fights = (t.fights or 1) + 1 else t.fights = 1; t.f0 = nowMs end
            t.other = cur
            if t.fights >= CW.FIGHTS and player.setMaxWeightDelta then
                t.mode = 'delta'; if md then md.RPG_BaseMaxWeight = nil end
                print('[Survivor PDA] carry weight: another mod sets the base carry weight on every update - the skill tree bonus now multiplies the total (x' .. tostring(mul) .. ')')
                CW.Delta(player, mul); return
            end
        end
        if md then md.RPG_BaseMaxWeight = t.base end
        local target = CW.Target(t.base, mul)
        if cur ~= target then player:setMaxWeightBase(target) end
        t.set = target
        if md then md.PRPGE_CWBase = t.base; md.PRPGE_CWSet = target end
    end)
    if not ok then failed = true; print('[PRPGE] carry weight disabled: ' .. tostring(err)) end
end

local function onUpdate(player)
    if player and (not player.isLocalPlayer or player:isLocalPlayer()) then CW.Apply(player) end
end
if Events and Events.OnPlayerUpdate then require('PRPGE_Tick').AddPlayer(onUpdate,10,'CarryWeight') end   -- Survivor PDA 1.0.7: every 10th update
if Events and Events.OnServerCommand then Events.OnServerCommand.Add(function(m, c, a)
    if m == 'PRPGEWeight' and c == 'Base' and type(a) == 'table' and tonumber(a.s) then
        local was = CW.srv and CW.srv.d
        CW.srv = {b = tonumber(a.b), s = math.max(1, math.floor(tonumber(a.s))), d = a.d == true, m = tonumber(a.m), m0 = was and a.d ~= true or nil}   -- 1.0.12: d/m = the multiplier way
        local p = getSpecificPlayer and getSpecificPlayer(0); if p then CW.Apply(p) end
    end
end) end
-- 1.0.12 review: the bonus only through the multiplier (see the part errfix_112.py); replaces the base way above
CW.restored = {}
function CW.Unbuff(player, md, mul)
    if CW.restored[player] then return end
    CW.restored[player] = true
    local cur = player:getMaxWeightBase(); if type(cur) ~= 'number' or not md then return end
    local set, base, old = tonumber(md.PRPGE_CWSet), tonumber(md.PRPGE_CWBase), tonumber(md.RPG_BaseMaxWeight)
    if set and base and cur == set and base ~= cur then player:setMaxWeightBase(base)
    elseif old and old ~= cur and cur == CW.Target(old, mul) then player:setMaxWeightBase(old) end
    md.PRPGE_CWSet = nil; md.PRPGE_CWBase = nil; md.RPG_BaseMaxWeight = nil; md.RPG_BaseEffectiveMaxWeight = nil
end
-- (report: Evolving Traits World's Pack Mule / Hoarder lost) other mods use the same multiplier (Unified Carry Weight
-- Framework writes its whole value on creation and every game hour): a value this mod did not write is theirs, and the
-- bonus goes on top of it - never in its place
CW.share = require('PRPGE_PlayerTables').New('CarryWeight.share')
function CW.Share(player, mul)
    if not (player.getMaxWeightDelta and player.setMaxWeightDelta) then return mul end
    local s = CW.share[player]; if not s then s = {other = 1}; CW.share[player] = s end
    local ok, d = pcall(player.getMaxWeightDelta, player)
    if ok and type(d) == 'number' and d > 0 and (s.wrote == nil or math.abs(d - s.wrote) > 1e-4) then s.other = d end
    local v = math.max(0.1, math.min(20, s.other * mul))
    CW.Delta(player, v); s.wrote = v
    return v
end
function CW.Apply(player)
    if failed or not player then return end
    local ok, err = pcall(function()
        if CW.MP() then
            -- the server's multiplier; its unplain base once (an older build copied a raised base here)
            local S = CW.srv; if not (S and S.s) then return end
            if not CW.restored[player] then CW.restored[player] = true; local cur = player:getMaxWeightBase(); local b = tonumber(S.b)
                if type(cur) == 'number' and b and b >= 1 and cur ~= b then player:setMaxWeightBase(b) end end
            CW.Delta(player, S.d and (tonumber(S.m) or 1) or 1)
            return
        end
        local mul, md = factorOf(player)
        CW.Unbuff(player, md, mul)
        CW.Share(player, mul)
    end)
    if not ok then failed = true; print('[PRPGE] carry weight disabled: ' .. tostring(err)) end
end
PRPGE_CarryWeight = CW
return CW

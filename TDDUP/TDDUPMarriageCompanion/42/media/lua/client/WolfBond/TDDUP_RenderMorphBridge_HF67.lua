-- TDDUP HF67A actor-specific render morph adapter.
-- HF67A Java backend runs inside the bundled TDDUPZBFullBridge ZombieBuddy-hosted JAR.
-- Build 42.20 does not expose luajava.bindClass reliably, so this adapter uses
-- Kahlua globals injected by tddup.hf67.render.RenderMorphLuaBridge.

TDDUPRenderMorphBridge = TDDUPRenderMorphBridge or {}
local R = TDDUPRenderMorphBridge

R.VERSION = "0.2-hf67a-kahlua-render-morph"
R._error = nil

local function globalFn(name)
    local fn = rawget(_G, name)
    if type(fn) == "function" then return fn end
    return nil
end

local function safeCall(name, ...)
    local fn = globalFn(name)
    if not fn then
        R._error = tostring(name) .. " not injected"
        return false, nil, R._error
    end
    local ok, a, b = pcall(fn, ...)
    if not ok then
        R._error = tostring(a)
        return false, nil, R._error
    end
    R._error = nil
    return true, a, b
end

function R.Available()
    local ok, available, status = safeCall("TDDUPRenderMorphAvailable")
    if not ok then
        return false, R._error or "HF67A render morph globals not injected yet"
    end
    if available == true then
        return true, tostring(status or "HF67A render morph bridge ready")
    end
    return false, tostring(status or "HF67A Java render hooks are not ready")
end

function R.Status(actor)
    local ok, status = safeCall("TDDUPRenderMorphStatus", actor)
    if not ok then return false, R._error or "HF67A render morph status unavailable" end
    return true, tostring(status or "")
end

function R.SetBone(actor, boneName, scale)
    if not actor then return false end
    local ok, value = safeCall("TDDUPRenderMorphSetBone", actor, tostring(boneName or ""), tonumber(scale) or 1.0)
    return ok and value == true
end

function R.SetBoneOrdinal(actor, ordinal, scale)
    if not actor then return false end
    local ok, value = safeCall("TDDUPRenderMorphSetBoneOrdinal", actor, math.floor(tonumber(ordinal) or -1), tonumber(scale) or 1.0)
    return ok and value == true
end

function R.SetUniform(actor, scale)
    if not actor then return false end
    local ok, value = safeCall("TDDUPRenderMorphSetUniform", actor, tonumber(scale) or 1.0)
    return ok and value == true
end

function R.Clear(actor)
    if not actor then return false end
    local ok, value = safeCall("TDDUPRenderMorphClear", actor)
    return ok and value == true
end

function R.Reapply(actor)
    if not actor then return false end
    local ok, value = safeCall("TDDUPRenderMorphReapply", actor)
    return ok and value == true
end

function R.GetBoneIndex(actor, boneName)
    if not actor then return -1 end
    local ok, value = safeCall("TDDUPRenderMorphGetBoneIndex", actor, tostring(boneName or ""))
    return ok and (tonumber(value) or -1) or -1
end

function R.HasProfile(actor)
    if not actor then return false end
    local ok, value = safeCall("TDDUPRenderMorphHasProfile", actor)
    return ok and value == true
end

function R.DesiredBoneCount(actor)
    if not actor then return 0 end
    local ok, value = safeCall("TDDUPRenderMorphDesiredBoneCount", actor)
    return ok and (tonumber(value) or 0) or 0
end

function R.LastAppliedBoneCount(actor)
    if not actor then return 0 end
    local ok, value = safeCall("TDDUPRenderMorphLastAppliedBoneCount", actor)
    return ok and (tonumber(value) or 0) or 0
end

print("[TDDUP HF67A RenderMorphLua] loaded " .. R.VERSION .. " provider=kahlua_globals")
return R

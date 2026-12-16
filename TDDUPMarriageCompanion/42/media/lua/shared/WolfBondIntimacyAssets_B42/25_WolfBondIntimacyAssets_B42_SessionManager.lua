-- 25_WolfBondIntimacyAssets_B42_SessionManager.lua
-- WolfForge v2.0. Eventless owner-token overlay session manager.

WolfBondIntimacyAssets_B42 = WolfBondIntimacyAssets_B42 or {}
WolfBondIntimacy = WolfBondIntimacy or {}

local API = WolfBondIntimacyAssets_B42
local function log(msg) print("[WolfBondIntimacyAssets_B42] session manager v2.0 " .. tostring(msg)) end

local Manager = API.SessionManager or {}
API.SessionManager = Manager
Manager.VERSION = "v2.0"
Manager.enabled = true
Manager.autoTrigger = false
Manager.tickLoops = false
Manager.requests = Manager.requests or {}
Manager.nextId = tonumber(Manager.nextId) or 0
Manager.currentToken = Manager.currentToken

local function safeCall(fn, ...)
    if type(fn) ~= "function" then return false end
    local ok, result = pcall(fn, ...)
    if ok then return result end
    log("safeCall failed err=" .. tostring(result))
    return false
end

local function count()
    local n = 0
    for _, _ in pairs(Manager.requests) do n = n + 1 end
    return n
end

local function makeToken(owner, sceneId)
    Manager.nextId = (tonumber(Manager.nextId) or 0) + 1
    return tostring(owner or "unknown") .. ":" .. tostring(sceneId or "generic_private") .. ":" .. tostring(Manager.nextId)
end

local function choose()
    local chosenToken, chosen = nil, nil
    for token, req in pairs(Manager.requests) do
        if req and req.active ~= false then
            if not chosen or (tonumber(req.priority) or 0) >= (tonumber(chosen.priority) or 0) then
                chosenToken, chosen = token, req
            end
        end
    end
    return chosenToken, chosen
end

local function beginFor(token, req)
    if not req then return false end
    Manager.currentToken = token
    local opts = type(req.opts) == "table" and req.opts or {}
    opts.owner = req.owner
    if API.beginSceneType then return safeCall(API.beginSceneType, req.sceneId or "generic_private", req.actorA, req.actorB, opts) end
    if API.beginScene then return safeCall(API.beginScene, req.sceneId or "generic_private", req.actorA, req.actorB, opts) end
    if API.showOverlay then return safeCall(API.showOverlay) end
    return false
end

function Manager.refresh()
    local token, req = choose()
    if token and req then return beginFor(token, req) end
    Manager.currentToken = nil
    if API.endScene then return safeCall(API.endScene, "session_manager_no_requests") end
    if API.hideOverlay then return safeCall(API.hideOverlay) end
    return false
end

function Manager.request(sceneId, owner, actorA, actorB, opts)
    sceneId = sceneId or "generic_private"
    owner = owner or "unknown"
    opts = type(opts) == "table" and opts or {}
    local token = opts.token or makeToken(owner, sceneId)
    Manager.requests[token] = {
        token=token, sceneId=sceneId, owner=owner,
        actorA=actorA, actorB=actorB, opts=opts,
        priority=tonumber(opts.priority) or 0, active=true,
    }
    log("request token=" .. tostring(token) .. " owner=" .. tostring(owner) .. " sceneId=" .. tostring(sceneId) .. " count=" .. tostring(count()))
    Manager.refresh()
    return token
end

function Manager.release(tokenOrOwner)
    if tokenOrOwner == nil then tokenOrOwner = "manual_context_menu" end
    local removed = 0
    if Manager.requests[tokenOrOwner] then
        Manager.requests[tokenOrOwner] = nil
        removed = removed + 1
    else
        for token, req in pairs(Manager.requests) do
            if req and req.owner == tokenOrOwner then
                Manager.requests[token] = nil
                removed = removed + 1
            end
        end
    end
    log("release key=" .. tostring(tokenOrOwner) .. " removed=" .. tostring(removed) .. " remaining=" .. tostring(count()))
    Manager.refresh()
    return removed
end

function Manager.clear(reason)
    Manager.requests = {}
    Manager.currentToken = nil
    log("clear reason=" .. tostring(reason or "manual") .. " remaining=0")
    if API.endScene then return safeCall(API.endScene, reason or "session_manager_clear") end
    if API.hideOverlay then return safeCall(API.hideOverlay) end
    return true
end

function Manager.getRequests()
    local out = {}
    for token, req in pairs(Manager.requests) do
        out[#out + 1] = { token=token, owner=req.owner, sceneId=req.sceneId, priority=req.priority, active=req.active }
    end
    table.sort(out, function(a,b) return tostring(a.token) < tostring(b.token) end)
    return out
end

function Manager.printRequests()
    local list = Manager.getRequests()
    log("requests count=" .. tostring(#list) .. " currentToken=" .. tostring(Manager.currentToken))
    for _, req in ipairs(list) do
        log("request token=" .. tostring(req.token) .. " owner=" .. tostring(req.owner) .. " sceneId=" .. tostring(req.sceneId) .. " priority=" .. tostring(req.priority))
    end
    return list
end

function Manager.status()
    return { version=Manager.VERSION, enabled=true, autoTrigger=false, tickLoops=false, currentToken=Manager.currentToken, requestCount=count(), requests=Manager.getRequests() }
end

function API.requestOverlay(sceneId, owner, actorA, actorB, opts) return Manager.request(sceneId, owner, actorA, actorB, opts) end
function API.releaseOverlay(tokenOrOwner) return Manager.release(tokenOrOwner) end
function API.clearOverlayRequests(reason) return Manager.clear(reason) end
function API.getOverlayRequests() return Manager.getRequests() end
function API.printOverlayRequests() return Manager.printRequests() end
function API.getOverlaySessionStatus() return Manager.status() end

WolfBondIntimacy.OverlaySessionManager = Manager
WolfBondIntimacy.requestPrivacyOverlay = API.requestOverlay
WolfBondIntimacy.releasePrivacyOverlay = API.releaseOverlay
WolfBondIntimacy.clearPrivacyOverlayRequests = API.clearOverlayRequests

log("loaded; owner-token request/release API ready autoTrigger=false tickLoops=false")
return Manager

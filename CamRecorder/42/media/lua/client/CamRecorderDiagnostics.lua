-- One-shot startup diagnostics for the compiled Java bridge.
-- This is intentionally read-only: it never changes mod approvals or recording state.
local function javaModStatus()
    if not ZombieBuddy or type(ZombieBuddy.getJavaModStatus)~="function" then
        return "ZombieBuddy API unavailable"
    end
    local ok,status=pcall(ZombieBuddy.getJavaModStatus,"CamRecorder")
    if not ok then return "status query failed: "..tostring(status) end
    if type(status)~="table" then return "not reported by ZombieBuddy" end
    if status.loaded==true then return "loaded" end
    return "not loaded: "..tostring(status.reason or "no reason reported")
end

local function apiStatus(api,name)
    if api==nil then return "missing" end
    local ok,value=pcall(function()
        if type(api.status)=="function" then return api.status() end
        return "present (no status method)"
    end)
    return ok and tostring(value) or (name.." status error: "..tostring(value))
end

local function report()
    print("[CamRecorder][diagnostic] Java mod: "..javaModStatus())
    print("[CamRecorder][diagnostic] VideoLab: "..apiStatus(VideoLab,"VideoLab"))
    print("[CamRecorder][diagnostic] FixedProbe: "..apiStatus(FixedProbe,"FixedProbe"))
    print("[CamRecorder][diagnostic] Runtime side: client="..tostring(isClient and isClient() or false)
        ..", server="..tostring(isServer and isServer() or false))
end

if Events and Events.OnGameStart then
    Events.OnGameStart.Add(report)
end

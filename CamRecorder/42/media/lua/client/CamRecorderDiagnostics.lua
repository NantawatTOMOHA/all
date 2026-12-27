-- One-shot startup diagnostics for the compiled Java bridge.
-- This is intentionally read-only: it never changes mod approvals or recording state.
local function javaModStatus()
    if not ZombieBuddy then return "ZombieBuddy API unavailable" end
    local statusFn=ZombieBuddy.getJavaModStatus
    if statusFn==nil then return "ZombieBuddy status API unavailable" end
    local ok,status=pcall(function() return statusFn("CamRecorder") end)
    if not ok then return "status query failed: "..tostring(status) end
    if type(status)~="table" then return "not reported by ZombieBuddy" end
    if status.loaded==true then return "loaded" end
    return "not loaded: "..tostring(status.reason or "no reason reported")
end

local function apiStatus(api,name)
    if api==nil then return "missing" end
    local statusFn=api.status
    if statusFn==nil then return name.." status API unavailable" end
    local ok,value=pcall(function() return statusFn() end)
    return ok and tostring(value) or (name.." status error: "..tostring(value))
end

local function sandboxStatus()
    if not SandboxVars then return "SandboxVars unavailable" end
    if SandboxVars.CamRecorder then return "CamRecorder" end
    if SandboxVars.PZVideoLab then return "PZVideoLab (legacy fallback)" end
    return "no CamRecorder/PZVideoLab table"
end

local function report()
    print("[CamRecorder][diagnostic] Java mod: "..javaModStatus())
    print("[CamRecorder][diagnostic] VideoLab: "..apiStatus(VideoLab,"VideoLab"))
    print("[CamRecorder][diagnostic] FixedProbe: "..apiStatus(FixedProbe,"FixedProbe"))
    print("[CamRecorder][diagnostic] Sandbox config: "..sandboxStatus())
    print("[CamRecorder][diagnostic] Runtime side: client="..tostring(isClient and isClient() or false)
        ..", server="..tostring(isServer and isServer() or false))
end

if Events and Events.OnGameStart then
    Events.OnGameStart.Add(report)
end

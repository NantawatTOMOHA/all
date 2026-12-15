-- TDDUP_QuietConsole.lua
-- v28hy-perf01 + HF12: low-allocation quiet-console filter with user controls.
--
-- The filter only suppresses routine TDDUP/WolfBond print() chatter. Real
-- diagnostics (ERROR/WARN/Exception/Crash/missing/nil-value patterns) are
-- always forwarded. HF09 exposes the existing runtime switch through both
-- Sandbox Options and PZAPI Mod Options without changing the hot-path design.

TDDUP = TDDUP or {}
TDDUP.Console = TDDUP.Console or {}

if not TDDUP.Console.v28hyPerfQuietFilterInstalled then
    TDDUP.Console.v28hyPerfQuietFilterInstalled = true
    TDDUP.Console.originalPrint = TDDUP.Console.originalPrint or print

    local originalPrint = TDDUP.Console.originalPrint

    local function startsWith(s, prefix)
        return type(s) == "string" and string.sub(s, 1, string.len(prefix)) == prefix
    end

    local function boolLike(value)
        if value == true or value == 1 or value == "1" then return true end
        if value == false or value == 0 or value == "0" then return false end
        if type(value) == "string" then
            local s = string.lower(value)
            if s == "true" or s == "yes" or s == "on" or s == "enabled" then return true end
            if s == "false" or s == "no" or s == "off" or s == "disabled" then return false end
        end
        return nil
    end

    local function sandboxNoiseSuppressionDefault()
        if not SandboxVars then return true end

        local sv = SandboxVars.TDDUP
            or SandboxVars.TDDUPMarriageCompanion
            or SandboxVars.TillDeathDoUsPart
            or SandboxVars.MarriageCompanion
            or SandboxVars.WolfBond

        local value = nil
        if type(sv) == "table" then
            value = sv.ConsoleNoiseSuppression
        end
        if value == nil and SandboxVars.TDDUPConsoleNoiseSuppression ~= nil then
            value = SandboxVars.TDDUPConsoleNoiseSuppression
        end
        if value == nil and SandboxVars.MarriageCompanionConsoleNoiseSuppression ~= nil then
            value = SandboxVars.MarriageCompanionConsoleNoiseSuppression
        end

        local parsed = boolLike(value)
        if parsed == nil then return true end
        return parsed
    end

    function TDDUP.Console.getSandboxNoiseSuppressionDefault()
        return sandboxNoiseSuppressionDefault()
    end

    function TDDUP.Console.refreshNoiseSuppression()
        local override = boolLike(TDDUP.Console.clientNoiseSuppressionOverride)
        if override ~= nil then
            TDDUP.Console.quietConsole = override
        else
            TDDUP.Console.quietConsole = sandboxNoiseSuppressionDefault()
        end
        return TDDUP.Console.quietConsole ~= false
    end

    function TDDUP.Console.setNoiseSuppressionClientOverride(value)
        if value == nil or value == "default" or value == "save" or value == "save_default" then
            TDDUP.Console.clientNoiseSuppressionOverride = nil
        else
            local parsed = boolLike(value)
            TDDUP.Console.clientNoiseSuppressionOverride = parsed
        end
        return TDDUP.Console.refreshNoiseSuppression()
    end

    function TDDUP.Console.isNoiseSuppressionEnabled()
        return TDDUP.Console.quietConsole ~= false
    end

    TDDUP.Console.refreshNoiseSuppression()

    local function isRoutinePrefix(s)
        if type(s) ~= "string" then return false end
        return startsWith(s, "[TDDUP")
            or startsWith(s, "TDDUP")
            or startsWith(s, "[WolfBond")
            or startsWith(s, "WolfBond_")
            or startsWith(s, "[WolfCompanion")
            or startsWith(s, "WolfCompanion")
    end

    local function isDiagnosticString(s)
        if type(s) ~= "string" then return false end
        -- Preserve real diagnostics without allocating a lowercase copy.
        return string.find(s, "ERROR", 1, true) ~= nil
            or string.find(s, "Error", 1, true) ~= nil
            or string.find(s, "error", 1, true) ~= nil
            or string.find(s, "WARN", 1, true) ~= nil
            or string.find(s, "Warn", 1, true) ~= nil
            or string.find(s, "warn", 1, true) ~= nil
            or string.find(s, "Exception", 1, true) ~= nil
            or string.find(s, "exception", 1, true) ~= nil
            or string.find(s, "Traceback", 1, true) ~= nil
            or string.find(s, "traceback", 1, true) ~= nil
            or string.find(s, "FAILED", 1, true) ~= nil
            or string.find(s, "Failed", 1, true) ~= nil
            or string.find(s, "failed", 1, true) ~= nil
            or string.find(s, "CRASH", 1, true) ~= nil
            or string.find(s, "Crash", 1, true) ~= nil
            or string.find(s, "crash", 1, true) ~= nil
            or string.find(s, "nil value", 1, true) ~= nil
            or string.find(s, "attempt to", 1, true) ~= nil
            or string.find(s, "MISSING", 1, true) ~= nil
            or string.find(s, "Missing", 1, true) ~= nil
            or string.find(s, "missing", 1, true) ~= nil
    end

    local function shouldKeepMarker(s)
        return startsWith(s, "[TDDUPQuietConsole] active")
            or startsWith(s, "[TDDUP v28hs] active-core loader")
    end

    function TDDUP.Console.shouldSuppressRoutineLine(message)
        if TDDUP.Console.quietConsole == false then return false end
        if type(message) ~= "string" then return false end
        if not isRoutinePrefix(message) then return false end
        if shouldKeepMarker(message) or isDiagnosticString(message) then return false end
        return true
    end

    -- Preserve the original call arity without packing arguments into a table.
    local function forward(a, b, c, d, e, f, g, h)
        if h ~= nil then return originalPrint(a, b, c, d, e, f, g, h) end
        if g ~= nil then return originalPrint(a, b, c, d, e, f, g) end
        if f ~= nil then return originalPrint(a, b, c, d, e, f) end
        if e ~= nil then return originalPrint(a, b, c, d, e) end
        if d ~= nil then return originalPrint(a, b, c, d) end
        if c ~= nil then return originalPrint(a, b, c) end
        if b ~= nil then return originalPrint(a, b) end
        return originalPrint(a)
    end

    print = function(a, b, c, d, e, f, g, h)
        if TDDUP.Console.quietConsole == false or not isRoutinePrefix(a) then
            return forward(a, b, c, d, e, f, g, h)
        end

        if shouldKeepMarker(a)
                or isDiagnosticString(a)
                or isDiagnosticString(b)
                or isDiagnosticString(c)
                or isDiagnosticString(d)
                or isDiagnosticString(e)
                or isDiagnosticString(f)
                or isDiagnosticString(g)
                or isDiagnosticString(h) then
            return forward(a, b, c, d, e, f, g, h)
        end

        return
    end

    local function refreshQuietConsoleSetting()
        TDDUP.Console.refreshNoiseSuppression()
    end
    if Events and Events.OnGameStart then Events.OnGameStart.Add(refreshQuietConsoleSetting) end
    if Events and Events.OnLoad then Events.OnLoad.Add(refreshQuietConsoleSetting) end
    if Events and Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(refreshQuietConsoleSetting) end
    originalPrint("[TDDUPQuietConsole] active v1.1.0-streamlined householdCommands=true legacyHealthState=false autonomousRelax=false errorsWarningsPreserved=true")
end

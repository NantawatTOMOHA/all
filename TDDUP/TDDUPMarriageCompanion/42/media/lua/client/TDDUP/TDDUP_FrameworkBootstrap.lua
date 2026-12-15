-- TDDUP Framework Bootstrap
-- Refreshes the TDDUP-owned registry after the older WolfBond modules load.

require "TDDUP/TDDUP_FrameworkRegistry"

TTDUP = TDDUP
local R = TDDUP and TDDUP.Frameworks or nil

local function refresh(reason)
    if R and type(R.Refresh) == "function" then
        return R.Refresh(reason)
    end
    return nil
end

refresh("clientModuleLoad")

if Events and Events.OnGameStart then
    Events.OnGameStart.Add(function() refresh("OnGameStart") end)
end

if Events and Events.OnCreatePlayer then
    Events.OnCreatePlayer.Add(function() refresh("OnCreatePlayer") end)
end

print("[TDDUPFrameworkBootstrap] loaded " .. tostring(R and R.VERSION or "unknown") .. "; framework aliases refresh on startup")



-- HF28 integrated Workshop baseline marker.
TDDUP = TDDUP or {}
TDDUP.HF28 = TDDUP.HF28 or {}
TDDUP.HF28.VERSION = "HF28-single-tdddup-sandbox-namespace-42.20"
TDDUP.HF28.PACKAGING = "short-root+integrated-runtime+single-proven-sandbox-page"
TDDUP.HF28.ROOT = "TDDUP_HF28"

local function hf28Value(t, key)
    if type(t) ~= "table" then return "missing" end
    local v = t[key]
    if v == nil then return "nil" end
    return tostring(v)
end

function TDDUP_HF28_SandboxStatus()
    local sv = SandboxVars or {}
    local t = sv.TDDUP
    print("[TDDUP HF28 Sandbox]"
        .. " tdddupTable=" .. tostring(type(t) == "table")
        .. " pregnancy=" .. hf28Value(t, "PregnancyEnabled")
        .. " lactation=" .. hf28Value(t, "LactationEnabled")
        .. " infants=" .. hf28Value(t, "InfantsEnabled")
        .. " children=" .. hf28Value(t, "ChildrenEnabled")
        .. " startMode=" .. hf28Value(t, "RelationshipStartMode")
        .. " radioMode=" .. hf28Value(t, "RadioRelationshipMode"))
    return t
end

function TDDUP_HF28_Status()
    local wb = WolfBond or {}
    local pd = wb.PairedDialogue
    local mood = TDDUPMoodArc or (TDDUP and TDDUP.MoodArc)
    print("[TDDUP HF28]"
        .. " version=" .. tostring(TDDUP.HF28.VERSION)
        .. " pairedDialogue=" .. tostring(pd and pd.version or "missing")
        .. " moodArc=" .. tostring(mood and (mood.VERSION or mood.version) or "unknown")
        .. " familyControls=" .. tostring(TDDUPFamilyControls ~= nil)
        .. " parenthoodBridge=" .. tostring(TDDUPParenthoodBridge ~= nil))
    return TDDUP.HF28
end

function TDDUP_HF24_Status() return TDDUP_HF28_Status() end
function TDDUP_HF25_Status() return TDDUP_HF28_Status() end
function TDDUP_HF26_Status() return TDDUP_HF28_Status() end
function TDDUP_HF27_Status() return TDDUP_HF28_Status() end
function TDDUP_HF27_SandboxStatus() return TDDUP_HF28_SandboxStatus() end

TDDUP.HF35 = TDDUP.HF35 or {
    VERSION = "HF35-mmz-retired-attraction-42.20",
    PACKAGING = "integrated-direct-morph+relationship-attraction",
    ROOT = "TDDUP_HF35",
}
function TDDUP_HF35_Status()
    print("[TDDUP HF35]"
        .. " version=" .. tostring(TDDUP.HF35.VERSION)
        .. " visualMorph=" .. tostring(TDDUP.VisualMorph ~= nil)
        .. " attraction=" .. tostring(WolfBond and WolfBond.AttractionSystem ~= nil)
        .. " familyControls=" .. tostring(TDDUPFamilyControls ~= nil))
    return TDDUP.HF35
end
print("[TDDUP HF35] integrated baseline active; MMZ/MGT retired; direct pregnancy/child morph and attraction owner enabled")



pcall(require, "WolfBond/WolfBond_AttractionSystem")
pcall(require, "WolfBondChildhood/WBC_ChildMorph")

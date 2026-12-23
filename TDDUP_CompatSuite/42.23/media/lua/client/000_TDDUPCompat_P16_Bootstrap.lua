-- Always-visible bootstrap. One Lua file at media/lua/client root, version 42.23.
-- Other modules are idempotent if PZ auto-scans nested Lua as well.
local report=TDDUP and TDDUP.Console and TDDUP.Console.originalPrint or print
report("[CompatSuite 42.23 Release] BOOTSTRAP START")
require "TDDUPCompat/05_NPCProtection"
local policyOK,policyErr=pcall(require,"TDDUPCompat/95_TheodoreSpawnPolicy")
if not policyOK then report("[CompatSuite 42.23 Release] Spawn policy load failed: "..tostring(policyErr)) end
local ok,err=pcall(require,"TDDUPCompat/90_Menu")
if not ok then
    report("[CompatSuite 42.23 Release] BOOTSTRAP FAILED: "..tostring(err))
else
    report("[CompatSuite 42.23 Release] BOOTSTRAP READY")
end
if Events and Events.OnGameStart then
    Events.OnGameStart.Add(function()
        local wheel=WolfCompanion and WolfCompanion.CommandWheel or nil
        report("[CompatSuite 42.23 Release] WHEEL CHECK split="..tostring(wheel and type(wheel.openFarm)=="function" and type(wheel.openHousehold)=="function")
            .." flatVersion="..tostring(wheel and wheel.flatVersion))
    end)
end

-- Optional RV bridge has an independent loader; it cannot block the other integrations.
local rvOK,rvErr=pcall(require,"TDDUPCompat/85_RVInterior")
if not rvOK then report("[CompatSuite 42.23 Release] RV bridge load failed: "..tostring(rvErr)) end

-- Independent optional dialogue provider.
local lwOK,lwErr=pcall(require,"TDDUPCompat/86_LivingWorldDialogue")
if not lwOK then report("[CompatSuite 42.23 Release] Living World load failed: "..tostring(lwErr)) end

local civilOK,civilErr=pcall(require,"TDDUPCompat/87_CivilianLife")
if not civilOK then report("[CompatSuite 42.23 Release] Civilian Life load failed: "..tostring(civilErr)) end

if Events and Events.OnGameStart then Events.OnGameStart.Add(function()
    local e=WolfBond and WolfBond.DialogueExtension
    report("[CompatSuite 42.23 Release] VERIFY livingWorld="..tostring(e and e.livingWorldInstalled==true).." civilian="..tostring(e and e.civilianInstalled==true).." BTF="..tostring(BTF~=nil))
end) end

local socialOK,socialErr=pcall(require,"TDDUPCompat/88_LivingWorldSocial")
if not socialOK then report("[CompatSuite 42.23 Release] Social load failed: "..tostring(socialErr)) end

local continuityOK,continuityErr=pcall(require,"TDDUPCompat/89_LivingWorldContinuity")
if not continuityOK then report("[CompatSuite 42.23 Release] Continuity load failed: "..tostring(continuityErr)) end

-- Optional Theodore integration; independent of other providers.
local tcOK,tcErr=pcall(require,'TDDUPCompat/93_TheodoreCommands')
if not tcOK then report('[CompatSuite 42.23 Release] Theodore care load failed: '..tostring(tcErr)) end

local tfOK,tfErr=pcall(require,'TDDUPCompat/94_TheodoreFamilyPresence')
if not tfOK then report('[CompatSuite 42.23 Release] Theodore family presence load failed: '..tostring(tfErr)) end

local tsOK,tsErr=pcall(require,'TDDUPCompat/98_TheodoreSwapContinuity')
if not tsOK then report('[CompatSuite 42.23 Release] Theodore swap continuity load failed: '..tostring(tsErr)) end

local diagOK,diagErr=pcall(require,'TDDUPCompat/99_ChildCareDiagnostics')
if not diagOK then report('[CompatSuite 42.23 Release] Diagnostic load failed: '..tostring(diagErr)) end

-- Read-only compatibility diagnostic; existing timed childcare diagnostic remains independent.
local migrationOK,migrationErr=pcall(require,"TDDUPCompat/RC4_MigrationDiagnostics")
if not migrationOK then report("[CompatSuite 42.23 Release] Migration diagnostic load failed: "..tostring(migrationErr)) end

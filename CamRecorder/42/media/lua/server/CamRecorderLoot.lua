-- Explicit B42 container lists. Values are loot weights, not percentages.
-- Never inherit CameraFilm weights: police evidence film entries reach 200.
CamRecorderLoot = {}
local L = CamRecorderLoot
L.multiplier = 1.15 -- Small +15% increase, same container lists and rarity order.
local normal = "CamRecorder.VideoCameraNormal"
local digital = "CamRecorder.VideoCameraPrototype"
local security = "CamRecorder.SecurityCamera"
local cable = "CamRecorder.RcaCablePrototype"
local m16 = "CamRecorder.VideoMemoryPrototype"
local m32 = "CamRecorder.VideoMemory32"
local m64 = "CamRecorder.VideoMemory64"
local function kit(a,b,c,d,e,f,g)
    return {normal,a*.8,digital,b*.8,security,c,cable,d,m16,e,m32,f,m64,g}
end
L.entries = {
    CameraStoreDisplayCase=kit(5,2,0,1,2,1,.15),
    CameraStoreShelves=kit(2,.7,0,2,4,2,.25),
    ElectronicStoreMisc=kit(4,1.5,1,5,3,1.5,.2),
    ElectronicStoreCases=kit(1,.4,0,1,1,.5,.08),
    ElectronicStoreAppliances=kit(.4,.15,.4,2,.5,.15,0),
    ElectronicStoreComputers=kit(0,.2,0,1,1,.5,.1),
    ElectronicStoreMusic=kit(.2,.08,0,2,.3,.1,0),
    CrateElectronics=kit(1,.3,2,3,1,.4,.05),
    CrateCameraFilm=kit(0,0,0,0,1,.3,.03),
    ElectricianTools=kit(0,0,.3,.5,0,0,0),
    OfficeDesk=kit(0,0,.05,.1,.1,.03,0),
    PoliceDesk=kit(.15,.05,0,.05,.5,.15,.005),
    PoliceEvidence=kit(.1,.03,0,.05,.5,.15,.005),
    PoliceFileBox=kit(0,0,0,0,.2,.05,.002),
    PoliceStorageMechanics=kit(.1,.03,.4,.2,.3,.1,.005),
    LivingRoomShelf=kit(.25,.025,0,.3,.15,.03,0),
    LivingRoomSideTable=kit(.15,.015,0,.2,.1,.02,0),
    LivingRoomShelfClassy=kit(.4,.15,0,.4,.25,.1,.005),
    LivingRoomSideTableClassy=kit(.3,.1,0,.3,.2,.08,.005),
    BedroomDresserClassy=kit(.2,.1,0,.1,.2,.08,.005),
    BedroomSidetableClassy=kit(.15,.08,0,.1,.15,.05,.003),
    WardrobeClassy=kit(.15,.08,0,0,.1,.04,.003),
    OfficeDeskHome=kit(.15,.03,0,.2,.15,.04,0),
    OfficeDeskHomeClassy=kit(.2,.1,0,.2,.2,.08,.005),
    Photographer=kit(2,.5,0,.5,2,.6,.05),
}
local applied=setmetatable({},{__mode="k"})
function L.apply()
    local lists=ProceduralDistributions and ProceduralDistributions.list
    if not lists then return end
    for name,extra in pairs(L.entries) do
        local distribution=lists[name]
        local items=distribution and distribution.items
        if type(items)=="table" and not applied[items] then
            applied[items]=true
            local existing={}
            for i=1,#items-1,2 do existing[items[i]]=true end
            for i=1,#extra-1,2 do
                if extra[i+1]>0 and not existing[extra[i]] then
                    items[#items+1]=extra[i];items[#items+1]=extra[i+1]*L.multiplier
                    existing[extra[i]]=true
                end
            end
        end
    end
end
Events.OnPreDistributionMerge.Add(L.apply)
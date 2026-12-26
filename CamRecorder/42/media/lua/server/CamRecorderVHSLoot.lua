CamRecorderVHSLoot={}
local done=setmetatable({},{__mode="k"})
function CamRecorderVHSLoot.apply()
    local lists=ProceduralDistributions and ProceduralDistributions.list
    if not lists then return end
    for name,d in pairs(lists) do
        local items=d.items
        if type(items)=="table" and not done[items] then
            done[items]=true
            local film=name:find("VHS",1,true) or name:find("VideoStore",1,true) or name=="HomeCinemaFilm"
            local camera=name:find("CameraStore",1,true) or name=="ElectronicStoreMisc"
            local home=name=="LivingRoomShelf" or name=="LivingRoomShelfClassy"
            if film or camera or home then
                local existing={}
                for i=1,#items-1,2 do existing[items[i]]=true end
                local function add(id,weight)
                    if not existing[id] then items[#items+1]=id;items[#items+1]=weight;existing[id]=true end
                end
                add("CamRecorder.BlankVHS",film and 8 or camera and 4 or .5)
                if camera or home then
                    -- Basic VHS-C > advanced VHS > basic digital > advanced digital.
                    -- Weights, not percentages; keep cameras in their existing containers.
                    add("CamRecorder.VideoCameraVHSPreview",camera and 5 or .5)
                    add("CamRecorder.VideoCameraVHSCPreview",camera and 8 or .8)
                end
            end
        end
    end
end
Events.OnPreDistributionMerge.Add(CamRecorderVHSLoot.apply)

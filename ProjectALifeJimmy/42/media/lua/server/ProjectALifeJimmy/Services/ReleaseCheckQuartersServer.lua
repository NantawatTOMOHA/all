-- Release check 0.8.1, the server's facts for quarters areas (Features/BaseAreas: a quarters area dragged out, area.drawn):
-- "rc_quarters_area" answers the client's verdicts (client Services/ReleaseCheckQuarters.lua) through the release check's
-- question (ReleaseCheckServer.lua S.answer looks it up in RCS.facts).
require "ProjectALifeJimmy/Core"
require "ProjectALifeJimmy/Services/ReleaseCheckServer"
local J = ProjectALifeJimmy
local RCS = J.ReleaseCheckServer

-- Your nearest base's quarters areas and who lives in them: { base (its name, or nil with no base of yours), rule
-- (J.bedRule), areas = { { id, name, beds (its saved count, nil before one), final, x1, y1, x2, y2 } }, residents =
-- { { name, room (a quarters area's id, or nil), bed = { x, y, z } or nil } } }.
function RCS.facts.rc_quarters_area(player)
    local out = { rule = J.bedRule(), areas = {}, residents = {} }
    local base = RCS.baseFor(player)
    local B, R = J.BaseAreas, J.Residents
    if base == nil or B == nil then return out end
    out.base = tostring(base.name)
    local beds = type(base.areaBeds) == "table" and base.areaBeds or {}
    local final = type(base.areaFinal) == "table" and base.areaFinal or {}
    for _, a in ipairs(B.quartersOf(base.id)) do
        if a.drawn == true then
            out.areas[#out.areas + 1] = { id = a.id, name = B.quartersName(a), beds = tonumber(beds[a.id]), final = final[a.id] == true,
                x1 = a.x1, y1 = a.y1, x2 = a.x2, y2 = a.y2 }
        end
    end
    for _, record in ipairs(R and type(R.residents) == "function" and R.residents(base.id) or {}) do
        local res = R.residentOf(record) or {}
        local bed = type(res.bed) == "table" and tonumber(res.bed.x) and { x = res.bed.x, y = res.bed.y, z = tonumber(res.bed.z) or 0 } or nil
        out.residents[#out.residents + 1] = { name = J.nameOf(record, tostring(record.uid)), room = res.room, bed = bed }
    end
    return out
end

return RCS

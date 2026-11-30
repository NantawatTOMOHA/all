ProjectALife = ProjectALife or {}

if ProjectALife.RadioReserved ~= nil then return ProjectALife.RadioReserved end

local Reserved = {
    version = 1,
    vanillaUuid = "EMRG-711984",
    vanillaLow = 88000,
    vanillaHigh = 108000,
    step = 200,
    stateKey = "ProjectALifeRadioFreq_v1",
    entries = {
        {
            key = "knox",
            uuid = "PAL-KNOX-1993",
            name = "Knox County Radio",
            category = "Radio",
            frequency = 99600,
            alternates = {},
            low = 88000,
            high = 108000,
            option = "Radio_KnoxFrequency",
            gate = { sandbox = "Radio_KnoxCounty" },
            label = "99.6",
        },
        {
            key = "field",
            uuid = "PAL-FIELD-4410",
            name = "Field Band",
            category = "Amateur",
            frequency = 143400,
            alternates = { 141600, 139800, 137200, 133400, 129800 },
            low = 75000,
            high = 150000,
            gate = { experiment = "radio_director" },
        },
    },
}
ProjectALife.RadioReserved = Reserved

function Reserved.entry(key)
    for _, row in ipairs(Reserved.entries) do
        if row.key == key then return row end
    end
    return nil
end

function Reserved.byUuid(uuid)
    for _, row in ipairs(Reserved.entries) do
        if row.uuid == uuid then return row end
    end
    return nil
end

function Reserved.sequence(key)
    local row = Reserved.entry(key)
    if row == nil then return {} end
    local list = { row.frequency }
    for _, value in ipairs(row.alternates) do list[#list + 1] = value end
    return list
end

return Reserved

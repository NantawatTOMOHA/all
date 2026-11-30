require "ProjectALife/Factions/ALifeFollowB"
require "ProjectALife/Factions/ALifeFollowBLines"
require "ProjectALife/Decisions/ALifeFactionEncounters"

ProjectALife = ProjectALife or {}

local FB = ProjectALife.FollowB
local D = ProjectALife.FollowBData
local FT = ProjectALife.FactionTalk
local E = ProjectALife.FactionEncounters

local V = { metrics = { picks = 0, byTemplate = {} } }
ProjectALife.FollowBEncounters = V

function V.templateOf(record)
    local memory = type(record) == "table" and type(record.memory) == "table" and record.memory or nil
    if memory == nil then return nil end
    local kind = memory.encounterKind
    if kind ~= nil and D.templateKinds[kind] ~= nil then return D.templateKinds[kind] end
    if memory.visit ~= nil or memory.guest ~= nil then return "visitor" end
    return nil
end

function V.allows(variant, group)
    for _, name in ipairs(variant.groups) do
        if name == group then return true end
    end
    return false
end

function V.pick(template, group, ctx)
    local list = D.templates[template]
    if list == nil then return nil end
    local open, total = {}, 0
    for _, variant in ipairs(list) do
        if V.allows(variant, group) and FT.variantGate(variant.gate, ctx) then
            local specific = 1
            for _ in pairs(variant.gate) do specific = specific + 1 end
            local weight = (tonumber(variant.weight) or 1) * specific
            open[#open + 1] = { variant = variant, weight = weight }
            total = total + weight
        end
    end
    if #open == 0 then return nil end
    local draw = (tonumber(ctx.draw) or FT.hash(tostring(ctx.seed or "") .. template .. tostring(group))) % total
    for _, entry in ipairs(open) do
        draw = draw - entry.weight
        if draw < 0 then return entry.variant end
    end
    return open[#open].variant
end

function V.install()
    if V.installed then return false end
    V.installed = true
    local context = E.context
    E.context = function(actor, shell, player)
        local base, info = context(actor, shell, player)
        if type(base) == "table" and FB.on("followb_templates") then base.template = V.templateOf(actor) end
        return base, info
    end
    local pickVariant = FT.pickVariant
    FT.pickVariant = function(group, ctx)
        if type(ctx) == "table" and ctx.template ~= nil and FB.on("followb_templates") then
            local variant = V.pick(ctx.template, group, ctx)
            if variant ~= nil then
                V.metrics.picks = V.metrics.picks + 1
                V.metrics.byTemplate[ctx.template] = (V.metrics.byTemplate[ctx.template] or 0) + 1
                return variant
            end
        end
        return pickVariant(group, ctx)
    end
    return true
end

function V.qaLine()
    local parts = {}
    for name, count in pairs(V.metrics.byTemplate) do parts[#parts + 1] = name .. "=" .. tostring(count) end
    table.sort(parts)
    return "[ALIFE-QA] FollowBEncounters: picks=" .. V.metrics.picks .. "{" .. table.concat(parts, ",") .. "}"
end

V.install()

return V

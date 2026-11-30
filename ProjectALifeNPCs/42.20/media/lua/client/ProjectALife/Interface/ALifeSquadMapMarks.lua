require "ProjectALife/Interface/ALifeSquadMapIcons"
require "ProjectALife/UI2/ALifeUI2Theme"

ProjectALife = ProjectALife or {}
if ProjectALife.SquadMapMarks then return ProjectALife.SquadMapMarks end

local Marks = {
    minPx = 12,
    maxPx = 22,
    liteAbove = 60,
    tiers = { { 0.15, 12 }, { 0.3, 14 }, { 0.6, 18 } },
    cache = {},
    metrics = { built = 0, drawn = 0 },
    blocRoles = {
        civilian = "settler", family = "settler", worker = "settler", federation = "settler",
        military = "military", law = "law", rescue = "medical", medical = "medical",
        crime = "raider", club = "raider", gang = "raider", raider = "raider", prison = "raider", elite = "elite",
    },
    groupRoles = {
        civilian = "settler", military = "military", law = "law", medical = "medical", crime = "raider", elite = "elite", unknown = "unknown",
    },
    order = { "law", "military", "raider", "medical", "settler", "church", "companion", "elite", "outpost", "stronghold", "unknown" },
    palette = {
        friendly = { 0.36, 0.78, 0.98 },
        neutral = { 0.96, 0.85, 0.58 },
        careful = { 1.00, 0.76, 0.24 },
        hostile = { 1.00, 0.31, 0.29 },
        companion = { 0.12, 0.96, 0.80 },
        steel = { 0.56, 0.69, 0.90 },
        church = { 0.99, 0.70, 0.84 },
        unknown = { 0.66, 0.68, 0.70 },
    },
    polys = {},
    details = {},
}
ProjectALife.SquadMapMarks = Marks

function Marks.star(cx, cy, outer, inner, points)
    local list = {}
    for i = 0, points * 2 - 1 do
        local radius = (i % 2 == 0) and outer or inner
        local angle = -math.pi / 2 + i * math.pi / points
        list[#list + 1] = { cx + radius * math.cos(angle), cy + radius * math.sin(angle) }
    end
    return list
end

function Marks.circle(radius, steps)
    local list = {}
    for i = 0, steps - 1 do
        local angle = i * 2 * math.pi / steps
        list[#list + 1] = { radius * math.cos(angle), radius * math.sin(angle) }
    end
    return list
end

Marks.polys.law = { { -0.85, -0.9 }, { 0.85, -0.9 }, { 0.85, 0.15 }, { 0, 0.98 }, { -0.85, 0.15 } }
Marks.details.law = { Marks.star(0, -0.18, 0.5, 0.2, 5) }
Marks.polys.military = { { -0.92, -0.55 }, { 0, -1 }, { 0.92, -0.55 }, { 0.92, 0.5 }, { 0, 0.98 }, { -0.92, 0.5 } }
Marks.details.military = { Marks.star(0, -0.02, 0.56, 0.24, 5) }
Marks.polys.raider = { { -0.82, -0.2 }, { -0.56, -0.9 }, { 0.56, -0.9 }, { 0.82, -0.2 }, { 0.56, 0.2 }, { 0.42, 0.92 }, { -0.42, 0.92 }, { -0.56, 0.2 } }
Marks.details.raider = {
    { { -0.62, -0.38 }, { -0.12, -0.38 }, { -0.34, 0.1 } },
    { { 0.62, -0.38 }, { 0.12, -0.38 }, { 0.34, 0.1 } },
    { { -0.1, 0.3 }, { 0.1, 0.3 }, { 0, 0.58 } },
}
Marks.polys.medical = {
    { -0.32, -0.95 }, { 0.32, -0.95 }, { 0.32, -0.32 }, { 0.95, -0.32 }, { 0.95, 0.32 }, { 0.32, 0.32 },
    { 0.32, 0.95 }, { -0.32, 0.95 }, { -0.32, 0.32 }, { -0.95, 0.32 }, { -0.95, -0.32 }, { -0.32, -0.32 },
}
Marks.polys.church = {
    { -0.26, -0.98 }, { 0.26, -0.98 }, { 0.26, -0.5 }, { 0.82, -0.5 }, { 0.82, 0.04 }, { 0.26, 0.04 },
    { 0.26, 0.98 }, { -0.26, 0.98 }, { -0.26, 0.04 }, { -0.82, 0.04 }, { -0.82, -0.5 }, { -0.26, -0.5 },
}
Marks.polys.settler = { { 0, -0.98 }, { 0.98, -0.12 }, { 0.72, -0.12 }, { 0.72, 0.92 }, { -0.72, 0.92 }, { -0.72, -0.12 }, { -0.98, -0.12 } }
Marks.details.settler = { { { -0.2, 0.2 }, { 0.2, 0.2 }, { 0.2, 0.92 }, { -0.2, 0.92 } } }
Marks.polys.companion = {
    { 0, 0.98 }, { -0.98, -0.08 }, { -0.98, -0.52 }, { -0.66, -0.92 }, { -0.26, -0.92 }, { 0, -0.56 },
    { 0.26, -0.92 }, { 0.66, -0.92 }, { 0.98, -0.52 }, { 0.98, -0.08 },
}
Marks.polys.elite = { { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 } }
Marks.details.elite = { { { -0.22, -0.22 }, { 0.22, -0.22 }, { 0.22, 0.22 }, { -0.22, 0.22 } } }
Marks.polys.unknown = Marks.circle(0.92, 16)
Marks.details.unknown = { Marks.circle(0.3, 10) }
Marks.polys.outpost = {
    { -0.96, -0.96 }, { -0.3, -0.96 }, { -0.3, -0.6 }, { 0.3, -0.6 }, { 0.3, -0.96 }, { 0.96, -0.96 },
    { 0.96, 0.96 }, { -0.96, 0.96 },
}
Marks.details.outpost = { { { -0.42, -0.1 }, { 0.42, -0.1 }, { 0.42, 0.5 }, { -0.42, 0.5 } } }
Marks.polys.stronghold = {
    { -1, -1 }, { -0.5, -1 }, { -0.5, -0.7 }, { -0.2, -0.7 }, { -0.2, -1 }, { 0.2, -1 }, { 0.2, -0.7 }, { 0.5, -0.7 },
    { 0.5, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 },
}
Marks.details.stronghold = {
    { { -0.62, -0.38 }, { 0.62, -0.38 }, { 0.62, 0.62 }, { -0.62, 0.62 } },
}

function Marks.inside(poly, x, y)
    local hit = false
    local count = #poly
    local j = count
    for i = 1, count do
        local a, b = poly[i], poly[j]
        if (a[2] > y) ~= (b[2] > y) and x < (b[1] - a[1]) * (y - a[2]) / (b[2] - a[2]) + a[1] then hit = not hit end
        j = i
    end
    return hit
end

function Marks.paintRole(grid, size, role)
    local body = Marks.polys[role] or Marks.polys.unknown
    local details = Marks.details[role]
    local half = size / 2
    for y = 0, size - 1 do
        local py = (y + 0.5 - half) / half
        for x = 0, size - 1 do
            local px = (x + 0.5 - half) / half
            if Marks.inside(body, px, py) then
                local mark = "#"
                if details ~= nil and size >= 14 then
                    for i = 1, #details do
                        if Marks.inside(details[i], px, py) then mark = "o" end
                    end
                end
                grid[y * size + x] = mark
            end
        end
    end
end

function Marks.sprite(role, size)
    size = math.max(Marks.minPx, math.min(Marks.maxPx, math.floor(tonumber(size) or Marks.minPx)))
    local key = role .. ":" .. size
    local built = Marks.cache[key]
    if built ~= nil then return built end
    local grid = {}
    Marks.paintRole(grid, size, role)
    local icons = ProjectALife.SquadMapIcons
    built = icons.runsOf(grid, size)
    built.size = size
    built.count = #built.sil + #built.body + #built.detail
    Marks.cache[key] = built
    Marks.metrics.built = Marks.metrics.built + 1
    return built
end

function Marks.sizeFor(scale, members)
    scale = tonumber(scale) or 1
    local size = 20
    for i = 1, #Marks.tiers do
        if scale < Marks.tiers[i][1] then size = Marks.tiers[i][2] break end
    end
    if (tonumber(members) or 1) >= 5 then size = size + 2 end
    return math.max(Marks.minPx, math.min(Marks.maxPx, size))
end

function Marks.extent(size)
    return math.floor(size / 2) + 2
end

function Marks.shade(color, factor)
    return { color[1] * factor, color[2] * factor, color[3] * factor, r = color[1] * factor, g = color[2] * factor, b = color[3] * factor }
end

function Marks.tone(source)
    return { source[1], source[2], source[3], r = source[1], g = source[2], b = source[3] }
end

function Marks.refresh()
    local theme = ProjectALife.UI2Theme
    local c = type(theme) == "table" and type(theme.skin) == "function" and theme.skin("misc") or nil
    local out = Marks.colors
    if out == nil then
        out = {}
        for name, value in pairs(Marks.palette) do out[name] = Marks.tone(value) end
        Marks.colors = out
    end
    if c ~= nil then
        local risky, important = c.optRisky, c.optImportant
        local hostile, careful = out.hostile, out.careful
        if risky ~= nil then hostile[1], hostile[2], hostile[3], hostile.r, hostile.g, hostile.b = risky.r, risky.g, risky.b, risky.r, risky.g, risky.b end
        if important ~= nil then careful[1], careful[2], careful[3], careful.r, careful.g, careful.b = important.r, important.g, important.b, important.r, important.g, important.b end
    end
    return out
end
Marks.refresh()

function Marks.roleFor(row, group)
    local cached = row.mapRole
    if cached ~= nil then return cached end
    local role
    local label = string.lower(tostring(row.label or ""))
    local faction = string.lower(tostring(row.factionId or ""))
    if row.outpost == true then
        if string.find(label, "stronghold", 1, true) ~= nil or string.find(faction, "stronghold", 1, true) ~= nil then role = "stronghold"
        else role = "outpost" end
    elseif string.find(faction, "companion", 1, true) ~= nil or label == "companions" then
        role = "companion"
    elseif string.find(faction, "church", 1, true) ~= nil or string.find(label, "church", 1, true) ~= nil then
        role = "church"
    else
        local bloc = type(row.bloc) == "string" and string.lower(row.bloc) or nil
        role = bloc ~= nil and Marks.blocRoles[bloc] or nil
        if role == nil then role = Marks.groupRoles[group or "unknown"] or "unknown" end
    end
    row.mapRole = role
    return role
end

function Marks.colorFor(row, role, relation)
    local colors = Marks.colors
    if role == "companion" then return colors.companion end
    if role == "church" then return colors.church end
    if relation == "hostile" then return colors.hostile end
    if role == "law" or role == "military" then return colors.steel end
    if relation == "friendly" then return colors.friendly end
    if relation == "careful" then return colors.careful end
    if role == "raider" then return colors.hostile end
    if role == "unknown" and relation == "neutral" then return colors.neutral end
    return colors.neutral
end

function Marks.groupColor(group)
    local colors = Marks.colors
    if group == "law" or group == "military" then return colors.steel end
    if group == "crime" then return colors.hostile end
    if group == "medical" then return colors.church end
    if group == "civilian" then return colors.friendly end
    if group == "elite" then return colors.careful end
    return colors.neutral
end

Marks.texPad = 3
Marks.texSets = {}

function Marks.texSet(role, tier)
    local byRole = Marks.texSets[role]
    if byRole == nil then
        byRole = {}
        Marks.texSets[role] = byRole
    end
    local set = byRole[tier]
    if set == nil then
        local icons = ProjectALife.SquadMapIcons
        local base = role .. "_" .. tostring(tier)
        local o, f = icons.texture(base .. "_o"), icons.texture(base .. "_f")
        set = (o ~= nil and f ~= nil) and { o = o, f = f } or false
        byRole[tier] = set
    end
    return set or nil
end

function Marks.draw(panel, role, size, cx, cy, color, live, tones, alpha)
    local icons = ProjectALife.SquadMapIcons
    alpha = alpha or 1
    if icons.useTextures ~= false and type(panel.drawTextureScaled) == "function" then
        local tier = size <= 16 and 16 or 24
        local set = Marks.texSet(role, tier)
        if set ~= nil then
            icons.drawTex(panel, set, size, cx, cy, color, tones, (live and 1 or 0.82) * alpha, tier + Marks.texPad * 2, tier)
            Marks.metrics.drawn = Marks.metrics.drawn + 1
            return 2
        end
    end
    local built = Marks.sprite(role, size)
    local lite = Marks.lite == true
    if not lite then icons.softShadow(panel, cx, cy, size, 0.3 * alpha, tones.black) end
    icons.paint(panel, built.sil, cx, cy, 0.96 * alpha, tones.ink)
    icons.paint(panel, built.body, cx, cy, (live and 1 or 0.82) * alpha, color)
    if not lite then icons.paint(panel, built.detail, cx, cy, 0.92 * alpha, tones.ink) end
    Marks.metrics.drawn = Marks.metrics.drawn + 1
    return built.count
end

return Marks

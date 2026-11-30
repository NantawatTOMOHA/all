ProjectALife = ProjectALife or {}
if ProjectALife.SquadMapGlyphs then return ProjectALife.SquadMapGlyphs end

local Glyphs = {
    forms = {
        civilian = "circle", medical = "circle", unknown = "circle",
        military = "square", elite = "square", crime = "square",
        law = "diamond",
    },
    sprites = {
        car = { "...####..", "..######.", "#########", "#########", ".oo...oo.", ".oo...oo." },
        parked = { "...####..", "..######.", "#########", "#########", ".oo...oo.", ".oo...oo.", "#########" },
        abandoned = { "...####..", "..######.", "#########", "#########", ".oo...oo.", ".oo...oo." },
        heli = { "##########", "....##....", ".######..#", "########.#", "..oooooo.." },
        cross = { "#...#", ".#.#.", "..#..", ".#.#.", "#...#" },
        task = { "#######", "#.....#", "#.###.#", "#.###.#", "#.###.#", "#.....#", "#######" },
        now = { "..#....", "..##...", "..###..", "..####.", "..###..", "..##...", "..#...." },
        dest = { ".......", "...#...", "....#..", "#######", "....#..", "...#...", "......." },
        home = { "...#...", "..###..", ".#####.", "#######", ".##.##.", ".##.##.", ".##.##." },
        eta = { ".#####.", "#..#..#", "#..#..#", "#..###.", "#.....#", "#.....#", ".#####." },
        bloc = { "...#...", "..###..", ".#####.", "#######", ".#####.", "..###..", "...#..." },
        census = { ".##.##.", ".##.##.", "#######", "#######", "..#.#..", "..#.#..", "......." },
        disk = { "######.", "#.##.##", "#.##.##", "#.....#", "#.###.#", "#.###.#", "#######" },
        foot = { "..##...", "..##...", ".####..", "#.##.#.", "..##...", ".#..#..", "#....#." },
        alert = { "...#...", "...#...", "...#...", "...#...", ".......", "...#...", "......." },
        route = { "......##", ".....###", "....##.#", "...##..#", "..##....", ".##.....", "##......" },
    },
    runCache = {},
}
ProjectALife.SquadMapGlyphs = Glyphs

function Glyphs.formOf(group)
    return Glyphs.forms[group] or "circle"
end

function Glyphs.runs(name)
    local cached = Glyphs.runCache[name]
    if cached ~= nil then return cached end
    local rows = Glyphs.sprites[name]
    local runs = {}
    if rows ~= nil then
        for rowIndex = 1, #rows do
            local row = rows[rowIndex]
            local column = 1
            while column <= #row do
                local kind = string.sub(row, column, column)
                if kind == "." then
                    column = column + 1
                else
                    local last = column
                    while last < #row and string.sub(row, last + 1, last + 1) == kind do last = last + 1 end
                    runs[#runs + 1] = { column - 1, rowIndex - 1, last - column + 1, kind == "o" }
                    column = last + 1
                end
            end
        end
    end
    Glyphs.runCache[name] = runs
    return runs
end

function Glyphs.size(name)
    local rows = Glyphs.sprites[name]
    if rows == nil then return 0, 0 end
    return #rows[1], #rows
end

function Glyphs.sprite(panel, name, x, y, main, accent, alpha)
    local runs = Glyphs.runs(name)
    for index = 1, #runs do
        local run = runs[index]
        local tone = run[4] and accent or main
        panel:drawRect(x + run[1], y + run[2], run[3], 1, alpha, tone[1], tone[2], tone[3])
    end
    return #runs
end

function Glyphs.vehicleSprite(state)
    if state == "car" then return "car" end
    if state == "parked" then return "parked" end
    if state == "abandoned" then return "abandoned" end
    if state == "heli" then return "heli" end
    return nil
end

function Glyphs.vehicleText(state)
    if state == "car" then return "In a car" end
    if state == "parked" then return "Has a vehicle (parked)" end
    if state == "abandoned" then return "Left its vehicle behind" end
    if state == "heli" then return "In a helicopter" end
    return nil
end

function Glyphs.drawVehicle(panel, state, x, y, tones)
    local name = Glyphs.vehicleSprite(state)
    if name == nil then return 0 end
    local width, height = Glyphs.size(name)
    panel:drawRect(x - 1, y - 1, width + 2, height + 2, 0.62, tones.ink[1], tones.ink[2], tones.ink[3])
    local main, alpha = tones.text, 1
    if state == "parked" then main, alpha = tones.dim, 0.95 end
    if state == "abandoned" then main, alpha = tones.faint, 0.7 end
    if state == "heli" then main = tones.accent end
    if state == "car" then main = tones.amber end
    local count = Glyphs.sprite(panel, name, x, y, main, tones.ink, alpha)
    if state == "abandoned" then
        local crossW, crossH = Glyphs.size("cross")
        count = count + Glyphs.sprite(panel, "cross", x + math.floor((width - crossW) / 2),
            y + math.floor((height - crossH) / 2), tones.red, tones.ink, 1)
    end
    return count
end

return Glyphs

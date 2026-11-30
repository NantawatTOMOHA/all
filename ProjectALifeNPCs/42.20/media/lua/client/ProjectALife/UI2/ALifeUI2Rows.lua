ProjectALife = ProjectALife or {}

local Rows = { maxLines = 2, textGap = 14, rule = 6, tagGap = 5, minText = 80, ellipsis = "..." }
ProjectALife.UI2Rows = Rows

function Rows.padding(px)
    return px(12)
end

function Rows.badgeWidth(px, fontH)
    return math.max(px(22), fontH)
end

function Rows.snap(value)
    return math.floor((tonumber(value) or 0) + 0.5)
end

function Rows.fit(opts, str, width)
    str = tostring(str or "")
    if opts.measure(str) <= width then return str end
    local low, high = 0, #str
    while low < high do
        local middle = math.ceil((low + high) / 2)
        if opts.measure(string.sub(str, 1, middle) .. Rows.ellipsis) <= width then low = middle else high = middle - 1 end
    end
    return string.sub(str, 1, low) .. Rows.ellipsis
end

function Rows.wrap(opts, str, width)
    local lines, line = {}, ""
    for word in string.gmatch(tostring(str or ""), "%S+") do
        local trial = line == "" and word or (line .. " " .. word)
        if line ~= "" and opts.measure(trial) > width then
            lines[#lines + 1] = line
            line = word
        else
            line = trial
        end
    end
    if line ~= "" then lines[#lines + 1] = line end
    if #lines == 0 then lines[1] = "" end
    local limit = opts.maxLines or Rows.maxLines
    if #lines > limit then
        local rest = table.concat(lines, " ", limit)
        for index = #lines, limit, -1 do lines[index] = nil end
        lines[limit] = rest
    end
    for index = 1, #lines do
        if opts.measure(lines[index]) > width then lines[index] = Rows.fit(opts, lines[index], width) end
    end
    return lines
end

function Rows.tagColumn(rows, opts)
    local widest = 0
    for _, row in ipairs(rows) do
        local sum, count = 0, 0
        for _, chip in ipairs(row.chips or {}) do
            sum = sum + opts.tagWidth(chip.label)
            count = count + 1
        end
        if count > 1 then sum = sum + (count - 1) * (opts.tagGap or Rows.tagGap) end
        if sum > widest then widest = sum end
    end
    return widest
end

function Rows.layout(rows, width, opts)
    local snap = Rows.snap
    local pad, badge = snap(opts.pad), snap(opts.badge)
    local fontH, lineGap = snap(opts.fontH), opts.lineGap or 2
    local lineH = fontH + lineGap
    local tagGap = opts.tagGap or Rows.tagGap
    local gap = snap(opts.gap or 0)
    local vpad = snap(opts.vpad or 9)
    local width = snap(width)
    local tagCol = Rows.tagColumn(rows, opts)
    local leadX = pad + badge + (opts.textGap or Rows.textGap)
    local leadCol = 0
    for _, row in ipairs(rows) do
        if row.lead ~= nil and row.lead ~= "" then
            local w = snap(opts.leadMeasure(row.lead)) + (opts.leadGap or 10)
            if w > leadCol then leadCol = w end
        end
    end
    local textX = leadX + leadCol
    local right = width - pad
    local textW = right - textX - (tagCol > 0 and (tagCol + tagGap) or 0)
    if textW < Rows.minText then textW = Rows.minText end
    local out = { rows = {}, width = width, pad = pad, badge = badge, textX = textX, textW = textW, tagColumn = tagCol,
        tagLeft = right - tagCol, leadCol = leadCol }
    local y = 0
    for index, row in ipairs(rows) do
        local lines = Rows.wrap(opts, row.label, textW)
        local blockH = #lines * lineH - lineGap
        local h = math.max(snap(opts.minH or 0), blockH + vpad * 2)
        if opts.snapH ~= nil then h = math.ceil(h / opts.snapH) * opts.snapH end
        local glyphY = math.floor((h - fontH) / 2)
        local place = { index = index, x = 0, y = y, w = width, h = h, lines = lines, lineH = lineH,
            num = { x = pad + math.floor(badge / 2), y = glyphY },
            box = { x = pad, y = math.floor((h - badge) / 2), w = badge, h = badge },
            rule = { x = pad + badge + Rows.rule, y = Rows.rule, w = 1, h = math.max(0, h - Rows.rule * 2) },
            text = { x = textX, y = math.floor((h - blockH) / 2), w = textW },
            tags = {} }
        if row.lead ~= nil and row.lead ~= "" then
            place.lead = { x = leadX, y = math.floor((h - snap(opts.leadH or fontH)) / 2), label = row.lead }
        end
        local cx = right
        local tagH = snap(opts.tagH or fontH)
        for ci = #(row.chips or {}), 1, -1 do
            local chip = row.chips[ci]
            local w = snap(opts.tagWidth(chip.label))
            cx = cx - w
            place.tags[ci] = { x = cx, y = math.floor((h - tagH) / 2), w = w, h = tagH, label = chip.label, kind = chip.kind }
            cx = cx - tagGap
        end
        out.rows[index] = place
        y = y + h + gap
    end
    out.height = y
    return out
end

function Rows.options(spec)
    return {
        pad = spec.pad, badge = spec.badge, fontH = spec.fontH, minH = spec.minH, gap = spec.gap, vpad = spec.vpad,
        tagH = spec.tagH, measure = spec.measure, tagWidth = spec.tagWidth or function() return 0 end,
        maxLines = spec.maxLines or Rows.maxLines, leadMeasure = spec.leadMeasure or function() return 0 end,
        leadH = spec.leadH, leadGap = spec.leadGap, lineGap = spec.lineGap, textGap = spec.textGap, tagGap = spec.tagGap, snapH = spec.snapH,
    }
end

return Rows

ProjectALife = ProjectALife or {}

local Format = {
    tag = "[ALIFE-BUILD] ",
    header = "-- A-Life blueprint. Paste unchanged into ALifeBlueprintData.lua.",
    build = "42.20",
    clipboardBytes = 8000000,
    writeChunk = 200,
    maxReadLines = 200,
    reasons = {
        nothing_saved = "Nothing captured yet.",
        too_big = "The blueprint is too big for the clipboard. Use Save to file.",
        no_clipboard = "This game build has no clipboard access. Use Save to file.",
        clipboard_failed = "The game refused the clipboard. Use Save to file.",
        no_file_writer = "This game build cannot write files.",
        open_failed = "The game could not create the file.",
        write_failed = "The game could not finish writing the file.",
        no_file_reader = "This game build cannot read files.",
        no_free_name = "No free file name. Delete old alife_bp files.",
        no_folder_path = "The game did not tell where its folder is.",
        no_folder_opener = "This computer cannot open the folder from the game.",
        folder_failed = "The folder could not be opened.",
    },
    maxName = 40,
    maxStems = 999,
    fallbackName = "build",
    indexFile = "alife_bp_index.txt",
    maxIndex = 200,
    formatVersion = 1,
    maxRecordLine = 4000,
    loadCheck = 100,
}
ProjectALife.BuilderFormat = Format

function Format.int(value)
    return string.format("%d", math.floor(tonumber(value) or 0))
end

function Format.one(value)
    return string.format("%.1f", tonumber(value) or 0)
end

function Format.trim(text)
    text = string.gsub(text, "0+$", "")
    if string.sub(text, #text, #text) == "." then text = text .. "0" end
    return text
end

function Format.number(value)
    value = tonumber(value)
    if value == nil or value ~= value or value == math.huge or value == -math.huge then return nil end
    if value == math.floor(value) then return Format.int(value) end
    return Format.trim(string.format("%.2f", value))
end

function Format.safe(text)
    return type(text) == "string" and string.find(text, "[\"\\\r\n]") == nil
end

function Format.quote(text)
    if not Format.safe(text) then return nil end
    return "\"" .. text .. "\""
end

function Format.clean(text, limit)
    text = tostring(text or "")
    text = string.gsub(text, "[\"\\\r\n\t]", " ")
    text = string.gsub(text, "^%s+", "")
    text = string.gsub(text, "%s+$", "")
    limit = limit or 80
    if #text > limit then text = string.sub(text, 1, limit) end
    return text
end

function Format.raw(text)
    return { raw = text }
end

function Format.value(value)
    local kind = type(value)
    if kind == "string" then return Format.quote(value) end
    if kind == "number" then return Format.number(value) end
    if kind == "boolean" then
        if value then return "true" end
        return "false"
    end
    if kind == "table" and type(value.raw) == "string" then return value.raw end
    return nil
end

function Format.put(list, key, value)
    if value ~= nil then
        list[#list + 1] = key
        list[#list + 1] = value
    end
    return list
end

function Format.join(list)
    local parts = {}
    for index = 1, #list - 1, 2 do
        local text = Format.value(list[index + 1])
        if text == nil then return nil, list[index] end
        parts[#parts + 1] = list[index] .. " = " .. text
    end
    return table.concat(parts, ", ")
end

function Format.record(list)
    local body, bad = Format.join(list)
    if body == nil then return nil, bad end
    return "{ " .. body .. " }"
end

function Format.xyz(x, y, z)
    return Format.int(x) .. "," .. Format.int(y) .. "," .. Format.int(z)
end

function Format.opt(value)
    if value == nil then return "-" end
    return tostring(value)
end

function Format.sanitize(name)
    local text = string.lower(tostring(name or ""))
    text = string.gsub(text, "[^a-z0-9_]", "_")
    text = string.gsub(text, "__+", "_")
    text = string.gsub(text, "^_+", "")
    if #text > Format.maxName then text = string.sub(text, 1, Format.maxName) end
    text = string.gsub(text, "_+$", "")
    if text == "" then text = Format.fallbackName end
    return text
end

function Format.fileNames(stem)
    return "alife_bp_" .. stem .. ".txt", "alife_bplog_" .. stem .. ".txt"
end

function Format.exists(name)
    local ok, reader = pcall(getFileReader, name, false)
    if not ok then return true end
    if reader == nil then return false end
    if type(reader.close) == "function" then pcall(reader.close, reader) end
    return true
end

function Format.uniqueStem(base)
    if type(getFileReader) ~= "function" then return nil, "no_file_reader" end
    for index = 1, Format.maxStems do
        local stem = base
        if index > 1 then stem = base .. "_" .. Format.int(index) end
        local blueprint, log = Format.fileNames(stem)
        if not Format.exists(blueprint) and not Format.exists(log) then return stem end
    end
    return nil, "no_free_name"
end

function Format.writeAll(writer, lines)
    local step = Format.writeChunk
    local chunk = {}
    for index = 1, #lines do
        chunk[#chunk + 1] = lines[index]
        if #chunk >= step or index == #lines then
            writer:write(table.concat(chunk, "\n") .. "\n")
            chunk = {}
        end
    end
end

function Format.writeLines(name, lines)
    if type(getFileWriter) ~= "function" then return false, "no_file_writer" end
    local ok, writer = pcall(getFileWriter, name, true, false)
    if not ok or writer == nil or type(writer.write) ~= "function" then return false, "open_failed" end
    local written = pcall(Format.writeAll, writer, lines)
    if type(writer.close) == "function" then pcall(writer.close, writer) end
    if not written then return false, "write_failed" end
    return true
end

function Format.readLines(name, limit)
    if type(getFileReader) ~= "function" then return nil end
    local ok, reader = pcall(getFileReader, name, false)
    if not ok or reader == nil or type(reader.readLine) ~= "function" then return nil end
    limit = limit or Format.maxReadLines
    local lines = {}
    local cut = false
    while true do
        local good, line = pcall(reader.readLine, reader)
        if not good or line == nil then break end
        if #lines >= limit then
            cut = true
            break
        end
        lines[#lines + 1] = line
    end
    if type(reader.close) == "function" then pcall(reader.close, reader) end
    return lines, cut
end

function Format.console(lines)
    for index = 1, #lines do print(lines[index]) end
end

function Format.setClipboard(text)
    if type(text) ~= "string" or text == "" then return false, "nothing_saved" end
    if #text > Format.clipboardBytes then return false, "too_big" end
    if Clipboard == nil or type(Clipboard.setClipboard) ~= "function" then return false, "no_clipboard" end
    if not pcall(Clipboard.setClipboard, text) then return false, "clipboard_failed" end
    return true
end

function Format.copy(text)
    return Format.setClipboard(text)
end

function Format.separator()
    if type(getFileSeparator) == "function" then
        local ok, sep = pcall(getFileSeparator)
        if ok and type(sep) == "string" and sep ~= "" then return sep end
    end
    return "/"
end

function Format.luaDir()
    if type(getMyDocumentFolder) ~= "function" then return nil end
    local ok, base = pcall(getMyDocumentFolder)
    if not ok or type(base) ~= "string" or base == "" then return nil end
    return base .. Format.separator() .. "Lua"
end

function Format.filePath(name)
    local dir = Format.luaDir()
    if dir == nil then return nil end
    return dir .. Format.separator() .. name
end

function Format.openFolder()
    local dir = Format.luaDir()
    if dir == nil then return false, "no_folder_path" end
    if type(showFolderInDesktop) ~= "function" then return false, "no_folder_opener" end
    if type(isDesktopOpenSupported) == "function" then
        local ok, supported = pcall(isDesktopOpenSupported)
        if ok and supported == false then return false, "no_folder_opener" end
    end
    if not pcall(showFolderInDesktop, dir) then return false, "folder_failed" end
    return true, dir
end

function Format.reason(code)
    local text = Format.reasons[code]
    if text ~= nil then return text end
    return tostring(code)
end

function Format.headerLine(list)
    local body = Format.join(list)
    if body == nil then return nil end
    return "    " .. body .. ","
end

function Format.tableLine(name, list)
    local body = Format.record(list)
    if body == nil then return nil end
    return "    " .. name .. " = " .. body .. ","
end

function Format.blueprint(cap)
    local spec, ext, fp, counts, options = cap.spec, cap.extent, cap.footprint, cap.counts, cap.options
    local lines = { Format.header }
    if counts.unloaded > 0 then
        lines[#lines + 1] = "-- WARNING: " .. Format.int(counts.unloaded)
            .. " squares were not loaded when this was captured."
        local parts = cap.unloadedList or {}
        for index = 1, math.min(#parts, 6) do
            local c = parts[index]
            lines[#lines + 1] = "-- unloaded part " .. Format.int(c.x1) .. "," .. Format.int(c.y1) .. ".." .. Format.int(c.x2)
                .. "," .. Format.int(c.y2) .. ": " .. Format.int(c.squares) .. " squares"
        end
    end
    lines[#lines + 1] = "ProjectALife.Blueprints.add({"
    lines[#lines + 1] = Format.headerLine({ "format", 1, "id", spec.stem, "revision", 1, "label", spec.label })
    lines[#lines + 1] = Format.headerLine({ "author", spec.author, "captured", spec.captured, "build", Format.build })
    lines[#lines + 1] = Format.tableLine("source", { "x1", spec.x1, "y1", spec.y1, "x2", spec.x2, "y2", spec.y2,
        "z1", spec.z1, "z2", spec.z2 })
    lines[#lines + 1] = Format.tableLine("anchor", { "x", spec.ax, "y", spec.ay, "z", spec.az, "front", spec.front })
    lines[#lines + 1] = Format.tableLine("extent", { "dx1", ext.dx1, "dy1", ext.dy1, "dx2", ext.dx2, "dy2", ext.dy2,
        "dz1", ext.dz1, "dz2", ext.dz2 })
    lines[#lines + 1] = Format.tableLine("footprint", { "w", fp.w, "h", fp.h })
    lines[#lines + 1] = Format.tableLine("options", { "ground", options.ground, "nature", options.nature,
        "items", options.items })
    lines[#lines + 1] = Format.tableLine("counts", { "rows", #cap.rows, "markers", #cap.markers,
        "skipped", counts.skipped, "lossy", counts.lossy, "playerBuilt", counts.built })
    lines[#lines + 1] = "    rows = {"
    for index = 1, #cap.rows do lines[#lines + 1] = "        " .. cap.rows[index] .. "," end
    lines[#lines + 1] = "    },"
    lines[#lines + 1] = "    markers = {"
    for index = 1, #cap.markers do lines[#lines + 1] = "        " .. cap.markers[index] .. "," end
    lines[#lines + 1] = "    },"
    lines[#lines + 1] = "})"
    return lines
end

function Format.skipTo(text, pos)
    local _, last = string.find(text, "^[%s,]*", pos)
    return last + 1
end

function Format.readValue(text, pos, key)
    local char = string.sub(text, pos, pos)
    if char == "\"" then
        local close = string.find(text, "\"", pos + 1, true)
        if close == nil then return nil, "unfinished text for " .. key end
        return string.sub(text, pos + 1, close - 1), close + 1
    end
    local word = string.match(text, "^%a+", pos)
    if word == "true" then return true, pos + 4 end
    if word == "false" then return false, pos + 5 end
    local first, last = string.find(text, "^-?%d+%.?%d*", pos)
    if first == nil then return nil, "a value was expected for " .. key end
    local number = tonumber(string.sub(text, first, last))
    if number == nil then return nil, "bad number for " .. key end
    return number, last + 1
end

function Format.readPairs(text, pos)
    local out = {}
    local length = #text
    pos = pos or 1
    while true do
        pos = Format.skipTo(text, pos)
        if pos > length then return out, pos, false end
        if string.sub(text, pos, pos) == "}" then return out, pos, true end
        local first, last = string.find(text, "^[%a_][%w_]*", pos)
        if first == nil then return nil, "a key was expected at column " .. Format.int(pos) end
        local key = string.sub(text, first, last)
        local _, after = string.find(text, "^%s*=%s*", last + 1)
        if after == nil then return nil, "'=' expected after " .. key end
        local value, nextPos = Format.readValue(text, after + 1, key)
        if value == nil then return nil, nextPos end
        out[key] = value
        pos = nextPos
    end
end

function Format.readRecord(text)
    local start = string.find(text, "{", 1, true)
    if start == nil then return nil, "no record found" end
    local record, pos, closed = Format.readPairs(text, start + 1)
    if record == nil then return nil, pos end
    if not closed then return nil, "record is not closed" end
    return record
end

function Format.trimLine(line)
    line = tostring(line or "")
    line = string.gsub(line, "^%s+", "")
    line = string.gsub(line, "%s+$", "")
    return line
end

function Format.cleanOffsets(record)
    local keys = { "dx", "dy", "dz" }
    for index = 1, #keys do
        local value = record[keys[index]]
        if type(value) ~= "number" or value ~= math.floor(value) or value < -1000 or value > 1000 then return false end
    end
    return true
end

function Format.measure(bp, errors)
    local box = nil
    local ops = {}
    for index = 1, #bp.rows do
        local row = bp.rows[index]
        if type(row.op) ~= "string" or not Format.cleanOffsets(row) then
            errors[#errors + 1] = "row " .. Format.int(index) .. " has no op or bad offsets"
            if #errors >= 10 then break end
        else
            ops[row.op] = (ops[row.op] or 0) + 1
            if box == nil then
                box = { dx1 = row.dx, dx2 = row.dx, dy1 = row.dy, dy2 = row.dy, dz1 = row.dz, dz2 = row.dz }
            else
                box.dx1, box.dx2 = math.min(box.dx1, row.dx), math.max(box.dx2, row.dx)
                box.dy1, box.dy2 = math.min(box.dy1, row.dy), math.max(box.dy2, row.dy)
                box.dz1, box.dz2 = math.min(box.dz1, row.dz), math.max(box.dz2, row.dz)
            end
        end
    end
    bp.ops = ops
    bp.box = box
    if box ~= nil then
        bp.w, bp.h, bp.floors = box.dx2 - box.dx1 + 1, box.dy2 - box.dy1 + 1, box.dz2 - box.dz1 + 1
    else
        bp.w, bp.h, bp.floors = 0, 0, 0
    end
end

function Format.parseLine(bp, state, line, number, errors)
    if state == "start" then
        if line == "ProjectALife.Blueprints.add({" then return "header" end
        errors[#errors + 1] = "line " .. Format.int(number) .. ": this is not a blueprint file"
        return "failed"
    end
    if state == "header" then
        if line == "})" then return "done" end
        local section = string.match(line, "^(%a+)%s*=%s*{%s*$")
        if section == "rows" or section == "markers" then return section end
        local name = string.match(line, "^(%a[%w_]*)%s*=%s*{")
        if name ~= nil then
            local record, why = Format.readRecord(line)
            if record == nil then
                errors[#errors + 1] = "line " .. Format.int(number) .. ": " .. tostring(why)
            else
                bp[name] = record
            end
            return state
        end
        local values, why = Format.readPairs(line, 1)
        if values == nil then
            errors[#errors + 1] = "line " .. Format.int(number) .. ": " .. tostring(why)
            return state
        end
        for key, value in pairs(values) do bp[key] = value end
        return state
    end
    if line == "}," or line == "}" then return "header" end
    local record, why = Format.readRecord(line)
    if record == nil then
        errors[#errors + 1] = "line " .. Format.int(number) .. ": " .. tostring(why)
        return state
    end
    local list = bp.rows
    if state == "markers" then list = bp.markers end
    list[#list + 1] = record
    return state
end

function Format.sumStart()
    return { h = 5381, bytes = 0 }
end

function Format.sumAdd(sum, line)
    local modulus = 2147483629
    local size = #line
    sum.bytes = sum.bytes + size + 1
    local h = (sum.h * 33 + size) % modulus
    if size > 0 then
        h = (h * 33 + string.byte(line, 1)) % modulus
        h = (h * 33 + string.byte(line, math.floor((size + 1) / 2))) % modulus
        h = (h * 33 + string.byte(line, size)) % modulus
    end
    sum.h = h
end

function Format.sumDone(sum)
    return "bp" .. Format.int(sum.h) .. "x" .. Format.int(sum.bytes)
end

function Format.checksum(lines)
    local sum = Format.sumStart()
    for index = 1, #lines do Format.sumAdd(sum, lines[index]) end
    return Format.sumDone(sum)
end

function Format.newParser(strict)
    return {
        strict = strict == true, bp = { rows = {}, markers = {}, warnings = {}, unloaded = 0 }, errors = {}, state = "start", number = 0,
        sum = Format.sumStart(),
    }
end

function Format.fail(parser, text)
    parser.errors[#parser.errors + 1] = text
    parser.state = "failed"
end

function Format.feed(parser, raw)
    local limits = ProjectALife.BuilderLimits
    raw = tostring(raw or "")
    parser.number = parser.number + 1
    Format.sumAdd(parser.sum, raw)
    if parser.state == "failed" or parser.state == "done" then return parser.state end
    if limits ~= nil and parser.number > limits.maxLines then
        Format.fail(parser, "the file has too many lines")
        return parser.state
    end
    local line = Format.trimLine(raw)
    if #line > Format.maxRecordLine then
        Format.fail(parser, "line " .. Format.int(parser.number) .. " is too long")
        return parser.state
    end
    if line ~= "" then
        if string.sub(line, 1, 2) == "--" then
            local count = string.match(line, "^%-%- WARNING: (%d+) squares were not loaded")
            if count ~= nil then parser.bp.unloaded = tonumber(count) or 0 end
        else
            parser.state = Format.parseLine(parser.bp, parser.state, line, parser.number, parser.errors)
        end
    end
    if #parser.errors >= (parser.strict and 1 or 10) then parser.state = "failed" end
    return parser.state
end

function Format.finish(parser)
    local limits = ProjectALife.BuilderLimits
    local bp, errors = parser.bp, parser.errors
    if parser.number == 0 then return nil, { "the file is empty" } end
    if parser.state ~= "done" and #errors == 0 then errors[#errors + 1] = "the file ends early; was the copy cut off?" end
    if bp.format ~= Format.formatVersion then
        if bp.format == nil then
            errors[#errors + 1] = "no format number"
        else
            errors[#errors + 1] = "format " .. tostring(bp.format) .. " is not supported (this build reads format "
                .. Format.int(Format.formatVersion) .. ")"
        end
    end
    if type(bp.id) ~= "string" or bp.id == "" then errors[#errors + 1] = "no id" end
    if #errors == 0 then Format.measure(bp, errors) end
    if limits ~= nil and #bp.rows > limits.maxRows then errors[#errors + 1] = "too many rows" end
    if #errors > 0 then return nil, errors end
    if type(bp.counts) == "table" and bp.counts.rows ~= nil and bp.counts.rows ~= #bp.rows then
        bp.warnings[#bp.warnings + 1] = "the header says " .. Format.int(bp.counts.rows) .. " rows but the file has "
            .. Format.int(#bp.rows)
    end
    return bp, nil, Format.sumDone(parser.sum)
end

function Format.parse(lines)
    if type(lines) ~= "table" or #lines == 0 then return nil, { "the file is empty" } end
    local parser = Format.newParser()
    for index = 1, #lines do Format.feed(parser, lines[index]) end
    return Format.finish(parser)
end

function Format.openLoader(stem)
    if type(stem) ~= "string" or string.find(stem, "^[a-z0-9_]+$") == nil then return nil, { "bad file name" } end
    local name = Format.fileNames(stem)
    if type(getFileReader) ~= "function" then return nil, { "this game build cannot read files" } end
    local ok, reader = pcall(getFileReader, name, false)
    if not ok or reader == nil or type(reader.readLine) ~= "function" then
        return nil, { "there is no file " .. name .. " in the Zomboid/Lua folder" }
    end
    return { reader = reader, parser = Format.newParser(), lines = {}, stem = stem, done = false }
end

function Format.closeLoader(loader)
    if type(loader.reader.close) == "function" then pcall(loader.reader.close, loader.reader) end
    local bp, errors, key = Format.finish(loader.parser)
    loader.bp, loader.errors, loader.key, loader.done = bp, errors, key, true
    if bp ~= nil then
        bp.stem = loader.stem
        bp.lines = loader.lines
    end
end

function Format.loadStep(loader, budgetMs, now)
    if loader.done then return true end
    local deadline = nil
    if budgetMs ~= nil and now ~= nil then deadline = now() + budgetMs end
    local count = 0
    while true do
        local good, line = pcall(loader.reader.readLine, loader.reader)
        if not good or line == nil then
            Format.closeLoader(loader)
            return true
        end
        loader.lines[#loader.lines + 1] = line
        if Format.feed(loader.parser, line) == "failed" then
            Format.closeLoader(loader)
            return true
        end
        count = count + 1
        if deadline ~= nil and count % Format.loadCheck == 0 and now() >= deadline then return false end
    end
end

function Format.readBlueprint(stem)
    local loader, errors = Format.openLoader(stem)
    if loader == nil then return nil, errors end
    Format.loadStep(loader, nil, nil)
    return loader.bp, loader.errors
end

function Format.indexList()
    local lines = Format.readLines(Format.indexFile, Format.maxIndex)
    local stems = {}
    if lines == nil then return stems end
    for index = 1, #lines do
        local stem = Format.trimLine(lines[index])
        if stem ~= "" and string.find(stem, "^[a-z0-9_]+$") ~= nil and #stem <= Format.maxName + 8 then
            stems[#stems + 1] = stem
        end
    end
    return stems
end

function Format.indexAdd(stem)
    local stems = Format.indexList()
    for index = 1, #stems do
        if stems[index] == stem then return true end
    end
    stems[#stems + 1] = stem
    while #stems > Format.maxIndex do table.remove(stems, 1) end
    return Format.writeLines(Format.indexFile, stems)
end

return Format

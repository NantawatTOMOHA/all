require "ProjectALife/Compat/ALifeModCompat"

ProjectALife = ProjectALife or {}

local Check = { last = nil, metrics = { runs = 0 }, required = {
    "media/scripts/ProjectALifeAnnouncer.txt", "media/sandbox-options.txt" },
    control = "media/lua/shared/ProjectALife/Compat/ALifeModCompat.lua", cap = 5 }
ProjectALife.ServerCheck = Check

local function text(value)
    return tostring(value == nil and "" or value)
end

function Check.plural(count, word)
    return tostring(count) .. " " .. word .. (count == 1 and "" or "s")
end

function Check.diagnose(facts)
    local out = {}
    local function add(id, level, line, fix) out[#out + 1] = { id = id, level = level, text = line, fix = fix } end
    local own = facts.ownIds or {}
    if #own == 0 then
        add("no_own", "error", "No A-Life mod id is enabled", "Enable ProjectALifeNPCs in the server's Mods list")
    elseif #own > 1 then
        add("two_builds", "error", "Two A-Life builds are enabled: " .. table.concat(own, ", "), "Enable only one of them")
    end
    for _, file in ipairs(facts.files or {}) do
        if file.found ~= true then
            add("file_missing", "error", "A mod file is missing: " .. text(file.path),
                "Verify or reinstall the workshop item; delete any old version folder inside the mod")
        end
    end
    local rows = facts.rows or {}
    if facts.vars == nil then
        add("vars_missing", "warn", "The server has no A-Life sandbox values yet, defaults are used",
            "Open the sandbox settings once, or add the ALife block to the server's SandboxVars file")
    else
        local missing, bad = {}, {}
        for _, row in ipairs(rows) do
            local value = facts.vars[row.key]
            if value == nil then
                missing[#missing + 1] = row.key
            elseif row.kind == "boolean" then
                if type(value) ~= "boolean" then bad[#bad + 1] = row.key .. " = " .. text(value) .. " (true or false)" end
            else
                local number = tonumber(value)
                local limit = row.kind == "enum" and 1 or row.min
                local top = row.kind == "enum" and row.values or row.max
                if number == nil or number ~= number then
                    bad[#bad + 1] = row.key .. " = " .. text(value) .. " (a number)"
                elseif (limit ~= nil and number < limit) or (top ~= nil and number > top) then
                    bad[#bad + 1] = row.key .. " = " .. text(value) .. " (allowed " .. text(limit) .. " to " .. text(top) .. ")"
                end
            end
        end
        table.sort(missing)
        table.sort(bad)
        for index = 1, math.min(#bad, Check.cap) do
            add("option_range", "error", "Option out of range: " .. bad[index], "Fix it in the server's sandbox settings")
        end
        if #bad > Check.cap then
            add("option_range_more", "error", tostring(#bad - Check.cap) .. " more options are out of range", "See the server log")
        end
        if #rows > 0 and #missing * 5 > #rows then
            add("options_unset", "warn", tostring(#missing) .. " of " .. tostring(#rows) .. " options are not in the server's sandbox file, defaults are used",
                "Open the sandbox settings once and save it")
        end
    end
    local notes = 0
    for _, line in ipairs(facts.compat or {}) do
        if string.find(line, "-> incompatible", 1, true) ~= nil then
            if #out < 40 then add("mod_clash", "error", string.sub(line, 1, 170), "Disable that mod or remove its A-Life files") end
        else
            notes = notes + 1
        end
    end
    if notes > 0 then add("mod_notes", "warn", Check.plural(notes, "mod note") .. " in the log (partial or unsupported support)", "Search the log for [A-Life] compat") end
    return out
end

function Check.verdict(findings)
    local verdict = "OK"
    for _, finding in ipairs(findings or {}) do
        if finding.level == "error" then return "ERROR" end
        if finding.level == "warn" then verdict = "WARN" end
    end
    return verdict
end

function Check.collect()
    local facts = { side = "single", ownIds = {}, files = nil, compat = {}, rows = {} }
    if type(isServer) == "function" and isServer() == true then facts.side = "dedicated"
    elseif type(isClient) == "function" and isClient() == true then facts.side = "client" end
    local compat = ProjectALife.ModCompat
    local seen = {}
    if type(compat) == "table" and type(compat.activeSet) == "function" then
        for id in pairs(compat.activeSet()) do
            local low = string.lower(id)
            if compat.isOwn(id) and not seen[low] then
                seen[low] = true
                facts.ownIds[#facts.ownIds + 1] = id
            end
        end
        table.sort(facts.ownIds)
        if type(compat.report) == "function" then
            local ok, lines = pcall(compat.report)
            if ok and type(lines) == "table" then facts.compat = lines end
        end
        local first = facts.ownIds[1]
        if first ~= nil and type(getModFileReader) == "function" and type(compat.shipsFile) == "function" then
            if compat.shipsFile(first, Check.control) then
                facts.files = {}
                for _, path in ipairs(Check.required) do facts.files[#facts.files + 1] = { path = path, found = compat.shipsFile(first, path) } end
            end
        end
    end
    local version = ProjectALife.Version
    if type(version) == "table" and type(version.number) == "function" then
        local ok, value = pcall(version.number)
        if ok then facts.version = value end
    end
    local catalog = ProjectALife.Catalog
    if type(catalog) == "table" then facts.build = catalog.BUILD_STAMP end
    facts.vars = type(SandboxVars) == "table" and type(SandboxVars.ALife) == "table" and SandboxVars.ALife or nil
    local data = ProjectALife.AdminSettingsData
    if type(data) == "table" and type(data.rows) == "table" then facts.rows = data.rows end
    return facts
end

function Check.summary(facts, findings)
    local found, total = 0, 0
    for _, file in ipairs(facts.files or {}) do
        total = total + 1
        if file.found == true then found = found + 1 end
    end
    local missing = 0
    for _, row in ipairs(facts.rows or {}) do
        if facts.vars == nil or facts.vars[row.key] == nil then missing = missing + 1 end
    end
    local errors = 0
    for _, finding in ipairs(findings) do if finding.level == "error" then errors = errors + 1 end end
    return "verdict=" .. Check.verdict(findings) .. " mod=" .. table.concat(facts.ownIds or {}, "+") .. " version=" .. text(facts.version)
        .. " build=" .. text(facts.build) .. " side=" .. facts.side
        .. " files=" .. (facts.files == nil and "unknown" or (tostring(found) .. "/" .. tostring(total)))
        .. " options=" .. tostring(#(facts.rows or {}) - missing) .. "/" .. tostring(#(facts.rows or {})) .. " errors=" .. tostring(errors)
end

function Check.run()
    Check.metrics.runs = Check.metrics.runs + 1
    local facts = Check.collect()
    local findings = Check.diagnose(facts)
    Check.last = { verdict = Check.verdict(findings), findings = findings, summary = Check.summary(facts, findings) }
    print("[ALIFE-SERVER] " .. Check.last.summary)
    for _, finding in ipairs(findings) do
        print("[ALIFE-SERVER] " .. string.upper(finding.level) .. " " .. finding.text .. " -> " .. finding.fix)
    end
    return Check.last
end

function Check.snapshot()
    local last = Check.last
    if last == nil then return nil end
    local rows = {}
    for index = 1, math.min(#last.findings, 6) do
        local finding = last.findings[index]
        rows[index] = { level = finding.level, text = finding.text, fix = finding.fix }
    end
    return { verdict = last.verdict, count = #last.findings, rows = rows }
end

function Check.onStart()
    if Check.last ~= nil then return Check.last end
    return Check.run()
end

if type(Events) == "table" then
    for _, name in ipairs({ "OnGameStart", "OnServerStarted" }) do
        local event = Events[name]
        if event ~= nil and type(event.Add) == "function" then event.Add(Check.onStart) end
    end
end

return Check

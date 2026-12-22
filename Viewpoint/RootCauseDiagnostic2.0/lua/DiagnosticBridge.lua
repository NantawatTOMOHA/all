-- Optional marker bridge. This file does not hook or replace game functions.
-- Call Emit from a separately reviewed Viewpoint integration at a known call site.
local DiagnosticBridge = {}

function DiagnosticBridge.Emit(kind, fields)
    local parts = { "[VP-DIAG-LUA]", tostring(kind or "UNKNOWN") }
    if type(fields) == "table" then
        for k, v in pairs(fields) do
            table.insert(parts, tostring(k) .. "=" .. tostring(v))
        end
    end
    print(table.concat(parts, " | "))
end

return DiagnosticBridge

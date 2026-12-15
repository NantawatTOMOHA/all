-- Reserved provider slot.
-- M1 intentionally does not guess RealismV4/RSF internals.
local Provider = { id="RSF", priority=300 }

function Provider.Available()
    return false, "RSF adapter not implemented in M1; no API assumptions made"
end

function Provider.Apply(character, profile)
    return false, "RSF adapter unavailable"
end

function Provider.Clear(character)
    return true, "nothing owned"
end

function Provider.Reapply(character)
    return false, "RSF adapter unavailable"
end

function Provider.Status(character)
    return "RSF adapter not implemented in M1"
end

return Provider

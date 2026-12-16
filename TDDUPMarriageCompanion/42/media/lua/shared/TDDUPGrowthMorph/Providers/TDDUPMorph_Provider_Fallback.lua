local Provider = { id="fallback", priority=0 }

function Provider.Available()
    return true, "safe visual fallback"
end

function Provider.Apply(character, profile)
    return true, {
        provider="fallback",
        trueMorphAvailable=false,
        reason="No supported morph backend. Character left at normal model scale.",
    }
end

function Provider.Clear(character)
    return true, {provider="fallback"}
end

function Provider.Reapply(character)
    return true, {provider="fallback"}
end

function Provider.Status(character)
    return "fallback: no model mutation"
end

return Provider

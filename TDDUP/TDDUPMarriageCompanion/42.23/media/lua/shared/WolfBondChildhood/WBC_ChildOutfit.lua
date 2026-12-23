-- WolfBondChildhood Child Outfit Defaults
-- WolfForge v1_10d18p14: consolidated child outfit + presentation shell dressing.
--
-- Safety:
--   * cosmetic clothing only
--   * no pathing
--   * no combat
--   * no animation ownership
--   * no WolfCompanion registration
--   * no child actor lifecycle promotion

WolfBondChildhood = WolfBondChildhood or {}
WolfBondChildhood.ChildOutfit = WolfBondChildhood.ChildOutfit or {}

local Outfit = WolfBondChildhood.ChildOutfit
Outfit.VERSION = "v1_10d18p14-hf67g3i-player-managed-clothing"

Outfit.DEFAULT = {
    outfitId = "wolfbond_child_onsie_mechanic_coveralls",
    label = "WolfBond Child Onsie / Mechanic Coveralls",
    onesieItem = "WolfBond.Child_Onsie_MechanicCoveralls",
    coverallFallback = "Base.Boilersuit",
    socksItem = "Base.Socks_Ankle",
    socksFallback = "Base.Socks_Long",
    shoesItem = "Base.Shoes_Sandals",
}

local function println(msg)
    if WolfBond and WolfBond.Config and WolfBond.Config.childOutfitDebug == true then
        print("[WolfBondChildOutfit] " .. tostring(msg))
    end
end

local function safe(label, fn, fallback)
    local ok, a, b, c = pcall(fn)
    if ok then
        if a == nil then return fallback end
        return a, b, c
    end
    if WolfBond and WolfBond.Config and WolfBond.Config.childOutfitDebug == true then
        print("[WolfBondChildOutfit] safe failed " .. tostring(label) .. " err=" .. tostring(a))
    end
    return fallback
end

local function getModDataSafe(obj)
    if not obj or not obj.getModData then return nil end
    return safe("obj:getModData", function() return obj:getModData() end, nil)
end

local function copyOutfit()
    local d = Outfit.DEFAULT
    return {
        version = Outfit.VERSION,
        outfitId = d.outfitId,
        label = d.label,
        onesieItem = d.onesieItem,
        coverallFallback = d.coverallFallback,
        socksItem = d.socksItem,
        socksFallback = d.socksFallback,
        shoesItem = d.shoesItem,
        profileSeeded = true,
        profileOnlyUntilShell = true,
        noAdultContent = true,
    }
end

function Outfit.ApplyDefaults(record, opts)
    if not record then return nil, "missing_record" end
    opts = opts or {}

    record.childOutfit = record.childOutfit or copyOutfit()
    record.childOutfit.version = Outfit.VERSION
    record.childOutfit.outfitId = record.childOutfit.outfitId or Outfit.DEFAULT.outfitId
    record.childOutfit.label = record.childOutfit.label or Outfit.DEFAULT.label
    record.childOutfit.onesieItem = record.childOutfit.onesieItem or Outfit.DEFAULT.onesieItem
    record.childOutfit.coverallFallback = record.childOutfit.coverallFallback or Outfit.DEFAULT.coverallFallback
    record.childOutfit.socksItem = record.childOutfit.socksItem or Outfit.DEFAULT.socksItem
    record.childOutfit.socksFallback = record.childOutfit.socksFallback or Outfit.DEFAULT.socksFallback
    record.childOutfit.shoesItem = record.childOutfit.shoesItem or Outfit.DEFAULT.shoesItem
    record.childOutfit.profileSeeded = true
    record.childOutfit.profileOnlyUntilShell = true
    record.childOutfit.noAdultContent = true
    record.childOutfit.reason = tostring(opts.reason or record.childOutfit.reason or "child_outfit_defaults")

    record.noAdultContent = true
    record.descendant = true
    record.familyRole = "child"
    record.childSafetyCensor = true
    record.childActorCreated = false
    return record, "ok"
end

local function getInventory(shell)
    if not shell or not shell.getInventory then return nil end
    return safe("shell:getInventory", function() return shell:getInventory() end, nil)
end

local function addItemFallback(inv, candidates)
    if not inv or not inv.AddItem then return nil, "missing_inventory" end
    for _, fullType in ipairs(candidates or {}) do
        if fullType and tostring(fullType) ~= "" then
            local item = safe("inv:AddItem " .. tostring(fullType), function() return inv:AddItem(tostring(fullType)) end, nil)
            if item then return item, tostring(fullType) end
        end
    end
    return nil, "all_failed"
end

local function wear(shell, item)
    if not shell or not item then return false, "missing_shell_or_item" end
    if not shell.setWornItem then return false, "setWornItem_unavailable" end
    local bodyLocation = item.getBodyLocation and safe("item:getBodyLocation", function() return item:getBodyLocation() end, nil) or nil
    if not bodyLocation then return false, "item_missing_body_location" end
    safe("shell:setWornItem", function() shell:setWornItem(bodyLocation, item) end, nil)
    return true, tostring(bodyLocation)
end

local function tintKidCoveralls(item)
    if not item or not item.getVisual or not ImmutableColor or not ImmutableColor.new then return false end
    local visual = safe("item:getVisual", function() return item:getVisual() end, nil)
    if not visual or not visual.setTint then return false end
    -- Muted mechanic-coverall blue/gray.  Cosmetic only.
    local color = safe("ImmutableColor.new", function() return ImmutableColor.new(0.36, 0.49, 0.58, 1.0) end, nil)
    if color then
        safe("visual:setTint", function() visual:setTint(color) end, nil)
        return true
    end
    return false
end

function Outfit.DressShell(shell, record, opts)
    if not shell then return false, "missing_shell" end
    opts = opts or {}

    record = record or {}
    local managed = record.childOutfit and record.childOutfit.playerManaged == true
    if managed == true and opts.forceDefault ~= true then
        local wornCount = 0
        safe("shell:getWornItems playerManaged", function()
            local worn = shell:getWornItems()
            if worn and worn.size then wornCount = tonumber(worn:size()) or 0 end
        end, nil)
        if wornCount > 0 then
            local md = getModDataSafe(shell)
            if md then
                md.WolfBondChildOutfitApplied = true
                md.WolfBondChildOutfitPlayerManaged = true
            end
            return true, "player_managed_outfit_preserved", { playerManaged = true, wornCount = wornCount }
        end
    end

    Outfit.ApplyDefaults(record, { reason = tostring(opts.reason or "dress_shell") })

    local md = getModDataSafe(shell)
    if md and md.WolfBondChildOutfitApplied == true and opts.force ~= true then
        return true, "already_dressed"
    end

    local inv = getInventory(shell)
    if not inv then return false, "missing_inventory" end

    local outfit = record.childOutfit or Outfit.DEFAULT
    local worn = {}

    local onesie, onesieType = addItemFallback(inv, {
        outfit.onesieItem or Outfit.DEFAULT.onesieItem,
        outfit.coverallFallback or Outfit.DEFAULT.coverallFallback,
        "Base.Boilersuit",
    })
    if onesie then
        tintKidCoveralls(onesie)
        local ok, loc = wear(shell, onesie)
        worn.onesie = tostring(onesieType)
        worn.onesieLocation = tostring(loc)
    end

    local socks, socksType = addItemFallback(inv, {
        outfit.socksItem or Outfit.DEFAULT.socksItem,
        outfit.socksFallback or Outfit.DEFAULT.socksFallback,
        "Base.Socks_Ankle",
        "Base.Socks_Long",
    })
    if socks then
        local ok, loc = wear(shell, socks)
        worn.socks = tostring(socksType)
        worn.socksLocation = tostring(loc)
    end

    local shoes, shoesType = addItemFallback(inv, {
        outfit.shoesItem or Outfit.DEFAULT.shoesItem,
        "Base.Shoes_Sandals",
    })
    if shoes then
        local ok, loc = wear(shell, shoes)
        worn.shoes = tostring(shoesType)
        worn.shoesLocation = tostring(loc)
    end

    if shell.resetModel then safe("shell:resetModel", function() shell:resetModel() end, nil) end

    if md then
        md.WolfBondChildOutfitApplied = true
        md.WolfBondChildOutfitVersion = Outfit.VERSION
        md.WolfBondChildOutfitId = tostring((record.childOutfit and record.childOutfit.outfitId) or Outfit.DEFAULT.outfitId)
        md.WolfBondChildOnsieItem = tostring(worn.onesie or "")
        md.WolfBondChildSocksItem = tostring(worn.socks or "")
        md.WolfBondChildShoesItem = tostring(worn.shoes or "")
    end

    if record then
        record.childOutfit = record.childOutfit or copyOutfit()
        record.childOutfit.shellDressed = true
        record.childOutfit.shellDressedVersion = Outfit.VERSION
        record.childOutfit.lastAppliedOnsie = tostring(worn.onesie or "")
        record.childOutfit.lastAppliedSocks = tostring(worn.socks or "")
        record.childOutfit.lastAppliedShoes = tostring(worn.shoes or "")
    end

    println("dressed child shell childId=" .. tostring(record and record.childId)
        .. " onesie=" .. tostring(worn.onesie)
        .. " socks=" .. tostring(worn.socks)
        .. " shoes=" .. tostring(worn.shoes))

    return true, "dressed", worn
end

function WolfBondChildhood.ApplyChildOutfitDefaults(record, opts)
    return Outfit.ApplyDefaults(record, opts)
end

function WolfBondChildhood.DressChildPresentationShell(shell, record, opts)
    return Outfit.DressShell(shell, record, opts)
end

print("[WolfBondChildOutfit] loaded " .. tostring(Outfit.VERSION) .. " cosmeticOnly=true outfit=onsie-coveralls+socks+sandals")
return Outfit

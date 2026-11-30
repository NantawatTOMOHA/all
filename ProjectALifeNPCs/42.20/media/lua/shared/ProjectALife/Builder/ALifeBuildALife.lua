require "ProjectALife/Builder/ALifeBuildFormat"

ProjectALife = ProjectALife or {}

local ALife = {
    multiplayerNote = "note multiplayer client: full NPC and site data needs single player or the host's server"
        .. " console; this log lists only the A-Life tags and bodies this client can see",
}
ProjectALife.BuilderALife = ALife

function ALife.singlePlayer()
    if type(isClient) == "function" and isClient() then return false end
    if type(isServer) == "function" and isServer() then return false end
    return true
end

function ALife.line(ctx, text)
    ctx.alifeLines[#ctx.alifeLines + 1] = ProjectALife.BuilderFormat.tag .. "alife " .. text
    ctx.counts.alife = ctx.counts.alife + 1
end

function ALife.note(ctx, text)
    ctx.alifeLines[#ctx.alifeLines + 1] = ProjectALife.BuilderFormat.tag .. text
end

function ALife.root()
    if type(ProjectALife) == "table" then return ProjectALife end
    return nil
end

function ALife.d(ctx, x, y, z)
    return "d=" .. ProjectALife.BuilderFormat.xyz(math.floor(x) - ctx.ax, math.floor(y) - ctx.ay, math.floor(z) - ctx.az)
end

function ALife.inside(ctx, x, y, z)
    return x >= ctx.x1 and x < ctx.x2 + 1 and y >= ctx.y1 and y < ctx.y2 + 1
        and math.floor(z) >= ctx.z1 and math.floor(z) <= ctx.z2
end

function ALife.crosses(ctx, bounds)
    if type(bounds) ~= "table" then return false end
    local x1, y1 = tonumber(bounds.x1), tonumber(bounds.y1)
    local x2, y2 = tonumber(bounds.x2), tonumber(bounds.y2)
    if x1 == nil or y1 == nil or x2 == nil or y2 == nil then return false end
    return x1 <= ctx.x2 and x2 >= ctx.x1 and y1 <= ctx.y2 and y2 >= ctx.y1
end

function ALife.point(value)
    local Format = ProjectALife.BuilderFormat
    if type(value) ~= "table" or tonumber(value.x) == nil or tonumber(value.y) == nil then return "-" end
    local text = Format.one(value.x) .. "," .. Format.one(value.y)
    if tonumber(value.z) ~= nil then text = text .. "," .. Format.int(value.z) end
    return text
end

function ALife.count(list)
    if type(list) ~= "table" then return 0 end
    return #list
end

function ALife.client()
    return type(isClient) == "function" and isClient() == true
end

function ALife.prepare(ctx)
    if not ALife.singlePlayer() then
        ctx.registries = false
        if ALife.client() and ctx.spec ~= nil and ctx.spec.sync ~= true then
            ctx.remote = { state = "wait" }
        else
            ALife.note(ctx, ALife.multiplayerNote)
        end
        return
    end
    ctx.registries = true
    local root = ALife.root()
    if root == nil or root.OutpostRegistry == nil then
        ALife.note(ctx, "note ProjectALife is not loaded; no registry data")
        return
    end
    ALife.sites(ctx, root.OutpostRegistry)
end

function ALife.collect(region, maxLines, maxProps)
    local ctx = {
        x1 = region.x1, y1 = region.y1, x2 = region.x2, y2 = region.y2, z1 = region.z1, z2 = region.z2,
        ax = region.ax, ay = region.ay, az = region.az, registries = true, alifeLines = {}, propIndex = {},
        counts = { alife = 0 },
    }
    local root = ALife.root()
    if root == nil or root.OutpostRegistry == nil then
        ALife.note(ctx, "note ProjectALife is not loaded on the server; no registry data")
    else
        ALife.sites(ctx, root.OutpostRegistry)
        ALife.npcs(ctx)
    end
    local lines, props, notes = {}, {}, 0
    for index = 1, math.min(#ctx.alifeLines, maxLines or 600) do
        lines[index] = string.sub(ctx.alifeLines[index], 1, 600)
    end
    if #ctx.alifeLines > #lines then
        notes = #ctx.alifeLines - #lines
        lines[#lines + 1] = ProjectALife.BuilderFormat.tag .. "note " .. ProjectALife.BuilderFormat.int(notes)
            .. " more server lines were cut"
    end
    for key, site in pairs(ctx.propIndex) do
        if #props >= (maxProps or 4000) then break end
        props[#props + 1] = key .. "|" .. tostring(site)
    end
    return lines, props, notes
end

function ALife.merge(ctx, body)
    local remote = ctx.remote
    if remote == nil then return false end
    if type(body) ~= "table" or body.ok ~= true then
        remote.state = "failed"
        local why = type(body) == "table" and body.reason or "no answer"
        ALife.note(ctx, "note the server gave no A-Life data: " .. tostring(why))
        return false
    end
    remote.state = "done"
    ctx.registries = true
    local lines = type(body.lines) == "table" and body.lines or {}
    for index = 1, math.min(#lines, 700) do
        if type(lines[index]) == "string" then
            ctx.alifeLines[#ctx.alifeLines + 1] = lines[index]
            if string.find(lines[index], "alife ", 1, true) ~= nil then ctx.counts.alife = ctx.counts.alife + 1 end
        end
    end
    local props = type(body.props) == "table" and body.props or {}
    for index = 1, math.min(#props, 4000) do
        local text = props[index]
        if type(text) == "string" then
            local key, site = string.match(text, "^(.*)|([^|]*)$")
            if key ~= nil then ctx.propIndex[key] = site end
        end
    end
    return true
end

function ALife.timeout(ctx)
    local remote = ctx.remote
    if remote == nil or remote.state ~= "wait" then return end
    remote.state = "timeout"
    ALife.note(ctx, "note the server did not answer in time; no A-Life data in this log")
end

function ALife.sites(ctx, registry)
    if type(registry) ~= "table" or type(registry.list) ~= "function" then
        ALife.note(ctx, "note outpost registry not present")
        return
    end
    if registry.storage == nil then
        ALife.note(ctx, "note outpost registry not started yet; no site data")
        return
    end
    local ok, sites = pcall(registry.list)
    if not ok or type(sites) ~= "table" then
        ALife.note(ctx, "note outpost registry list failed: " .. tostring(sites))
        return
    end
    for index = 1, #sites do
        local site = sites[index]
        if type(site) == "table" and ALife.crosses(ctx, site.bounds) then ALife.site(ctx, registry, site) end
    end
end

function ALife.site(ctx, registry, site)
    local Format = ProjectALife.BuilderFormat
    local b = site.bounds
    local entrance = "-"
    if type(site.mainEntrance) == "table" then
        entrance = ALife.point(site.mainEntrance) .. "," .. Format.opt(site.mainEntrance.side)
    end
    local x, y = tonumber(site.x) or 0, tonumber(site.y) or 0
    ALife.line(ctx, "site id=" .. Format.opt(site.id) .. " preset=" .. Format.opt(site.presetId)
        .. " state=" .. Format.opt(site.state) .. " at=" .. Format.int(x) .. "," .. Format.int(y)
        .. " " .. ALife.d(ctx, x, y, tonumber(b.z) or 0)
        .. " bounds=" .. Format.int(b.x1) .. "," .. Format.int(b.y1) .. ".." .. Format.int(b.x2) .. ","
        .. Format.int(b.y2) .. "," .. Format.int(b.z or 0)
        .. " entrance=" .. entrance .. " posts=" .. Format.int(ALife.count(site.posts))
        .. " props=" .. Format.int(site.propCount or 0) .. " radio=" .. ALife.point(site.radio)
        .. " vehicles=" .. Format.int(ALife.count(site.vehicles))
        .. " containers=" .. Format.int(ALife.count(site.containers)))
    local posts = type(site.posts) == "table" and site.posts or {}
    for index = 1, #posts do
        local post = posts[index]
        if type(post) == "table" and tonumber(post.x) ~= nil and tonumber(post.y) ~= nil then
            ALife.line(ctx, "post site=" .. Format.opt(site.id) .. " #" .. Format.int(index)
                .. " at=" .. ALife.point({ x = post.x, y = post.y, z = post.z or 0 })
                .. " " .. ALife.d(ctx, post.x, post.y, tonumber(post.z) or 0)
                .. " role=" .. Format.opt(post.role) .. " conduct=" .. Format.opt(post.conduct)
                .. " face=" .. ALife.point(post.face))
        end
    end
    if type(registry.propsOf) ~= "function" then return end
    local ok, props = pcall(registry.propsOf, site.id)
    if not ok or type(props) ~= "table" then return end
    for index = 1, #props do ALife.prop(ctx, site.id, props[index]) end
end

function ALife.prop(ctx, siteId, prop)
    local Format = ProjectALife.BuilderFormat
    if type(prop) ~= "table" or tonumber(prop.x) == nil or tonumber(prop.y) == nil then return end
    local x, y, z = tonumber(prop.x), tonumber(prop.y), tonumber(prop.z) or 0
    local key = Format.xyz(x, y, z) .. ":" .. tostring(prop.sprite or prop.class or "?")
    ctx.propIndex[key] = siteId
    if not ALife.inside(ctx, x, y, z) then return end
    ALife.line(ctx, "prop site=" .. Format.opt(siteId) .. " op=" .. Format.opt(prop.op) .. " at=" .. Format.xyz(x, y, z)
        .. " " .. ALife.d(ctx, x, y, z) .. " sprite=" .. Format.opt(prop.sprite or prop.class))
end

function ALife.propSite(ctx, x, y, z, name, class)
    local base = ProjectALife.BuilderFormat.xyz(x, y, z) .. ":"
    local site = nil
    if name ~= nil then site = ctx.propIndex[base .. name] end
    if site == nil and class ~= nil then site = ctx.propIndex[base .. class] end
    return site
end

function ALife.objectTag(ctx, object, name, x, y, z, class)
    local Format = ProjectALife.BuilderFormat
    if object == nil or type(object.hasModData) ~= "function" or not object:hasModData() then return nil end
    if type(object.getModData) ~= "function" then return nil end
    local data = object:getModData()
    if type(data) ~= "table" then return nil end
    local label = nil
    local where = " at=" .. Format.xyz(x, y, z) .. " " .. ALife.d(ctx, x, y, z) .. " sprite=" .. Format.opt(name)
    if data.ProjectALife_Setpiece ~= nil or data.ProjectALifeSceneKey ~= nil or data.ProjectALifeSceneKind ~= nil then
        ALife.line(ctx, "scene key=" .. Format.opt(data.ProjectALifeSceneKey) .. " kind="
            .. Format.opt(data.ProjectALifeSceneKind) .. " class=" .. Format.opt(class) .. where)
        label = "scene:" .. Format.opt(data.ProjectALifeSceneKey)
    end
    local site, tag = nil, nil
    if data.ProjectALifeRadioSite ~= nil then
        site, tag = data.ProjectALifeRadioSite, "radio"
    elseif data.ProjectALifeOutpostSite ~= nil then
        site, tag = data.ProjectALifeOutpostSite, "outpost"
    elseif data.ProjectALifeOutpostVehicleSite ~= nil or data.ProjectALifeOutpostVehicle ~= nil then
        site, tag = data.ProjectALifeOutpostVehicleSite, "vehicle"
    end
    if tag ~= nil then
        ALife.line(ctx, "tag site=" .. Format.opt(site) .. " tag=" .. tag .. " class=" .. Format.opt(class) .. where)
        label = Format.opt(site)
    end
    return label
end

function ALife.bodyIdentity(body)
    if body == nil then return nil end
    if type(body.hasModData) == "function" and body:hasModData() and type(body.getModData) == "function" then
        local data = body:getModData()
        if type(data) == "table" and (data.ProjectALifeOwned == true or data.ProjectALifeActor == true
                or type(data.ProjectALifeUID) == "string") then
            return tostring(data.ProjectALifeUID or "?"), "tag"
        end
    end
    local root = ALife.root()
    local client = root ~= nil and root.AnimationClient or nil
    if type(client) == "table" and type(client.announcedIdentity) == "function" and type(body.getOnlineID) == "function" then
        local ok, uid = pcall(client.announcedIdentity, body:getOnlineID())
        if ok and type(uid) == "string" then return uid, "announced" end
    end
    return nil
end

function ALife.livePosition(bindings, uid)
    if bindings == nil or uid == nil then return nil end
    local binding = bindings[uid]
    local shell = type(binding) == "table" and binding.shell or nil
    if shell == nil or type(shell.getX) ~= "function" or type(shell.getCurrentSquare) ~= "function" then return nil end
    if shell:getCurrentSquare() == nil then return nil end
    return shell:getX(), shell:getY(), shell:getZ()
end

function ALife.npcs(ctx)
    if ctx.registries ~= true or ctx.remote ~= nil then return end
    local root = ALife.root()
    local registry = root ~= nil and root.ActorRegistry or nil
    if type(registry) ~= "table" or type(registry.order) ~= "table" or type(registry.records) ~= "table" then
        ALife.note(ctx, "note actor registry not present")
        return
    end
    local watchdog = root.Watchdog
    local bindings = nil
    if type(watchdog) == "table" and type(watchdog.bindings) == "table" then bindings = watchdog.bindings end
    for index = 1, #registry.order do
        local record = registry.records[registry.order[index]]
        if type(record) == "table" and record.lifecycle ~= "dead" then ALife.npc(ctx, record, bindings) end
    end
end

function ALife.npc(ctx, record, bindings)
    local Format = ProjectALife.BuilderFormat
    local x, y, z = ALife.livePosition(bindings, record.uid)
    local source = "live"
    if x == nil then
        local placed = record.worldPosition
        if type(placed) == "table" then x, y, z = tonumber(placed.x), tonumber(placed.y), tonumber(placed.z) or 0 end
        source = "checkpoint"
    end
    if x == nil or y == nil or not ALife.inside(ctx, x, y, z) then return end
    local m = record.memory
    if type(m) ~= "table" then m = {} end
    local hold = "0"
    if m.holdPost == true then hold = "1" end
    ALife.line(ctx, "npc uid=" .. Format.opt(record.uid) .. " at=" .. Format.one(x) .. "," .. Format.one(y) .. ","
        .. Format.int(z) .. " (" .. source .. ") " .. ALife.d(ctx, x, y, z)
        .. " lifecycle=" .. Format.opt(record.lifecycle) .. " profile=" .. Format.opt(record.profileId)
        .. " faction=" .. Format.opt(record.factionId) .. " group=" .. Format.opt(m.groupId)
        .. " site=" .. Format.opt(m.outpostId) .. " squad=" .. Format.opt(m.outpostSquadId or m.squadId)
        .. " encounter=" .. Format.opt(m.encounter) .. " post=" .. ALife.point(m.garrisonPost)
        .. " role=" .. Format.opt(m.stanceRole) .. " face=" .. ALife.point(m.stanceFace) .. " hold=" .. hold)
end

return ALife

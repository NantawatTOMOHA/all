local MOD_ID   = "SmartZOptimizer"
local MOD_NAME = "Smart Z Optimizer"

local options = PZAPI.ModOptions:create(MOD_ID, MOD_NAME)

-- SmartZOptimizer options
options:addTickBox("Enable",        "Enable Smart Z Optimizer",           true,  "Zombie LOD and weather particle optimization")
options:addSlider( "ParticlePct",   "Weather Particle Render %", 50, 100, 1, 100, "Reduce weather particle count (100=off, 50=half)")
options:addTickBox("EnableOpenCL",  "Enable OpenCL Weather Acceleration", false, "GPU-accelerated weather noise (requires OpenCL GPU)")
options:addTickBox("EnableMetrics", "Enable Performance Metrics",         false, "Print LOD and particle metrics to console every 300 frames")
options:addTickBox("ActiveChaseLOD", "Enable Active Chase LOD (experimental)", false, "Stagger non-sprinting targeted zombies in pathing states; combat/lunge states remain full-rate")

-- CorpseNoScan options
options:addTickBox("ExcludeCorpse",  "Exclude Corpse Containers",           true,  "Remove dead body containers from craft/build recipe scanning (restart required)")
options:addKeyBind("CorpseToggleKey","Corpse Scan Right-Click Toggle",  Keyboard.KEY_L, "Toggle corpse exclusion from right-click craft menu in-game")

-- Runtime toggle flag for right-click menu (Lua-only, updated by key in-game)
local contextMenuSkip = true

options.apply = function(self)
    local javaRef = rawget(_G, "SmartZOptimizer")
    if not javaRef then
        print("[SmartZOptimizer] apply: class not available")
        return
    end
    -- ActiveChaseLOD is an experimental UI option, but the checked-in Java
    -- source does not expose setActiveChaseLOD(). Treat it as optional so a
    -- missing/failed experimental setter cannot abort the core settings below.
    local chaseSetter = javaRef.setActiveChaseLOD
    if chaseSetter then
        local chaseOk, chaseErr = pcall(chaseSetter, self:getOption("ActiveChaseLOD"):getValue())
        if not chaseOk then
            print("[SmartZOptimizer] ActiveChaseLOD unavailable: " .. tostring(chaseErr))
        end
    else
        print("[SmartZOptimizer] ActiveChaseLOD is not implemented by the loaded Java build; skipping this option.")
    end

    local ok, err = pcall(function()
        javaRef.setEnableMetrics(self:getOption("EnableMetrics"):getValue())
        javaRef.setParticlePercent(self:getOption("ParticlePct"):getValue())
        javaRef.setEnabled(self:getOption("Enable"):getValue())
        javaRef.setOpenCLEnabled(self:getOption("EnableOpenCL"):getValue())
    end)
    if not ok then print("[SmartZOptimizer] apply error: " .. tostring(err)) end

    -- Sync Java corpse scan flag from mod option (restart required to take effect)
    local bridge = rawget(_G, "CorpseNoScanBridge")
    if bridge then
        local ok2, err2 = pcall(function()
            bridge.setSkipCorpseScan(self:getOption("ExcludeCorpse"):getValue())
        end)
        if not ok2 then print("[SmartZOptimizer] corpse bridge error: " .. tostring(err2)) end
    end
end

local function displayOpenCLStatus()
    local player = getSpecificPlayer(0)
    local javaRef = rawget(_G, "SmartZOptimizer")
    if not player or not javaRef then return end

    local avOk, avail   = pcall(function() return javaRef.isOpenCLAvailable() end)
    local devOk, devName = pcall(function() return javaRef.getOpenCLDeviceName() end)

    local msg
    if avOk and avail then
        local name = (devOk and type(devName) == "string" and #devName > 0)
                     and devName or "Unknown Device"
        msg = "[OpenCL] " .. name .. " - Active"
    else
        msg = "[OpenCL] Not available"
    end
    player:Say(msg)
    print("[SmartZOptimizer] " .. msg)
end

Events.OnGameBoot.Add(function()
    PZAPI.ModOptions:load()
    options:apply()
    -- Initialize Lua-side context menu flag from mod option
    contextMenuSkip = options:getOption("ExcludeCorpse"):getValue()
    print("[SmartZOptimizer] OnGameBoot: settings applied.")
end)

Events.OnGameStart.Add(function()
    -- OpenCL status display (180 ticks ~3s after game start)
    local delay = 180
    local function waitAndDisplay()
        delay = delay - 1
        if delay <= 0 then
            Events.OnTick.Remove(waitAndDisplay)
            displayOpenCLStatus()
        end
    end
    Events.OnTick.Add(waitAndDisplay)

    -- CorpseNoScan: filter dead body containers from crafting menu scan
    local _originalGetContainers = ISInventoryPaneContextMenu.getContainers
    if _originalGetContainers then
        ISInventoryPaneContextMenu.getContainers = function(playerObj)
            local containers = _originalGetContainers(playerObj)
            if not options:getOption("ExcludeCorpse"):getValue() then
                return containers
            end
            local i = containers:size() - 1
            while i >= 0 do
                local c = containers:get(i)
                if c and instanceof(c:getParent(), "IsoDeadBody") then
                    containers:remove(i)
                end
                i = i - 1
            end
            return containers
        end
    end

    -- CorpseNoScan: suppress right-click craft menu for items in dead bodies
    -- contextMenuSkip is toggled by key in-game (independent of mod option)
    local _originalAddCraftMenu = ISInventoryPaneContextMenu.addNewCraftingDynamicalContextMenu
    if _originalAddCraftMenu then
        ISInventoryPaneContextMenu.addNewCraftingDynamicalContextMenu = function(item, context, recipe, player, containerList)
            if contextMenuSkip and item then
                local container = item:getContainer()
                if container and instanceof(container:getParent(), "IsoDeadBody") then
                    return
                end
            end
            _originalAddCraftMenu(item, context, recipe, player, containerList)
        end
    end
end)

-- In-game key toggle: right-click menu only
Events.OnKeyPressed.Add(function(key)
    if not getPlayer() then return end
    local toggleKey = options:getOption("CorpseToggleKey"):getValue()
    if key ~= toggleKey then return end

    contextMenuSkip = not contextMenuSkip

    local player = getSpecificPlayer(0)
    if player then
        local msg = contextMenuSkip
            and "Corpse Scan: OFF"
            or  "Corpse Scan: ON"
        player:setHaloNote(msg)
    end
end)

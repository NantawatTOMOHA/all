-- Project Viewpoint: Visible Construction - addon pro Viewpoint (1a pessoa).
--
-- Problema: em 1a pessoa o cursor de construcao segue o MOUSE (projecao
-- isometrica), nao para onde o jogador olha, e o "fantasma" da peca e desenhado
-- so na visao isometrica -- fica invisivel.
--
-- Este mod nao inclui nem modifica nada do Viewpoint: so usa a API publica dele
-- (Viewpoint.Mouse.worldX/worldY = ponto do mundo na mira em 1a pessoa; nil
-- fora da 1a pessoa).
--   1. Troca o DoTileBuilding do jogo (evento OnDoTileBuilding2, que posiciona
--      o cursor e constroi no clique) por uma versao que, em 1a pessoa, usa o
--      tile da mira.
--   2. Mostra a peca: um objeto temporario SO NESTE PC no tile da mira, com o
--      sprite da construcao (verde = pode construir, vermelho = nao pode). Entra
--      direto na lista de objetos do quadrado (sem AddTileObject: nao recalcula
--      comodo, nao vai pra rede) e sai assim que o cursor muda ou some; nunca
--      fica no save.

local GHOST_NAME = "ViewpointConstructionGhost"
-- placa no chao embaixo da peca: o Viewpoint troca cada tile por um modelo 3D e
-- ignora tinta/destaque, entao a cor vem de modelos proprios (tools/build_art.py)
local MARKER_VALID = "viewpointconstruction_01_0"
local MARKER_INVALID = "viewpointconstruction_01_1"
local MANIFEST = "media/voxel-studio/viewpointconstruction.properties"

-- registra os modelos das placas na API publica do Viewpoint
local registered = false
local function registerModels()
    if registered or not Viewpoint or not Viewpoint.ModelPacks then return end
    local ok, res = pcall(Viewpoint.ModelPacks.register, "ViewpointConstruction", MANIFEST)
    if ok and res then
        registered = true
    elseif not ok then
        print("[Visible Construction] Viewpoint: " .. tostring(res))
    end
end
Events.OnGameBoot.Add(registerModels)
Events.OnGameStart.Add(registerModels)
registerModels()

-- ---------------------------------------------------------------------------
-- Para onde o jogador olha (API publica do Viewpoint)
-- ---------------------------------------------------------------------------

--- Ponto exato (com casas decimais) do mundo na mira, ou nil.
local function lookAt()
    local m = Viewpoint and Viewpoint.Mouse
    if not m or not m.worldX or not m.worldY then return nil end
    local ok, wx, wy = pcall(function() return m.worldX(), m.worldY() end)
    if not ok or not wx or not wy then return nil end
    return wx, wy
end

-- ---------------------------------------------------------------------------
-- Fantasma da peca
-- ---------------------------------------------------------------------------

local ghosts = {}      -- objetos temporarios atuais
local ghostKey = nil   -- "x,y,z,sprite,valido" do que esta mostrado
local touched = false  -- o DoTileBuilding rodou neste frame?

local function removeGhosts()
    for _, g in ipairs(ghosts) do
        -- remove pelo OBJETO (remove(int) e remove(Object) existem; com numero o
        -- Lua pode escolher o errado)
        if g.world then g.sq:getWorldObjects():remove(g.obj) end
        if g.sq:getObjects():remove(g.obj) then
            g.sq:invalidateRenderChunkLevel(FBORenderChunk.DIRTY_OBJECT_REMOVE)
        end
    end
    ghosts = {}
    ghostKey = nil
end

local function addGhost(sq, spriteName, valid)
    if not sq or not spriteName or spriteName == "" or not getSprite(spriteName) then return end
    local obj = IsoObject.new(sq, spriteName, GHOST_NAME)
    if valid then
        obj:setCustomColor(0.4, 1, 0.4, 0.75)
    else
        obj:setCustomColor(1, 0.35, 0.35, 0.75)
    end
    -- o desenho do Viewpoint pode ignorar a tinta: destaque tambem
    if valid then obj:setHighlightColor(0.3, 1, 0.3, 1) else obj:setHighlightColor(1, 0.25, 0.25, 1) end
    obj:setHighlighted(true, false)
    obj:setAlphaAndTarget(0.75)
    sq:getObjects():add(obj)
    sq:invalidateRenderChunkLevel(FBORenderChunk.DIRTY_OBJECT_ADD)
    table.insert(ghosts, { sq = sq, obj = obj })
end

--- Sprites da peca: construcoes de varios tiles (ISBuildIsoEntity) tem a
--- "face" com um sprite por tile; as outras, um sprite so. Outros mods podem
--- dar a lista pronta com item:vcGhostSprites(x, y, z).
local function pieceSprites(item, x, y, z)
    -- gancho pra cursores de outros mods: item:vcGhostSprites(x, y, z) devolve
    -- { {x, y, z, sprite}, ... } (ex.: elevador de carros do Knox Performance)
    if item.vcGhostSprites then
        local ok, custom = pcall(item.vcGhostSprites, item, x, y, z)
        if ok and type(custom) == "table" then return custom end
    end
    local list = {}
    local face = item.getFace and item:getFace()
    if face then
        for zz = 0, face:getzLayers() - 1 do
            for xx = 0, face:getWidth() - 1 do
                for yy = 0, face:getHeight() - 1 do
                    local info = face:getTileInfo(xx, yy, zz)
                    local name = info and info:getSpriteName()
                    if name then table.insert(list, { x + xx, y + yy, z + zz, name }) end
                end
            end
        end
    end
    if #list == 0 then
        local name = item.getSprite and item:getSprite()
        if type(name) == "string" then table.insert(list, { x, y, z, name }) end
    end
    return list
end

local function showGhost(item, x, y, z)
    local ok, list = pcall(pieceSprites, item, x, y, z)
    if not ok then list = {} end
    local valid = item.canBeBuild == true
    local key = x .. "," .. y .. "," .. z .. "," .. tostring(valid)
    for _, p in ipairs(list) do key = key .. "," .. p[4] end
    if key == ghostKey then return end
    removeGhosts()
    ghostKey = key
    local marked = {}
    for _, p in ipairs(list) do
        local sq = getCell():getGridSquare(p[1], p[2], p[3])
        addGhost(sq, p[4], valid)
        -- placa verde/vermelha no chao de cada tile da peca (nivel de baixo)
        local mk = p[1] .. "," .. p[2]
        if p[3] == z and not marked[mk] then
            marked[mk] = true
            addGhost(sq, valid and MARKER_VALID or MARKER_INVALID, valid)
        end
    end
end

--- Móveis (ISMoveableCursor -- pegar, colocar, girar, desmontar): o jogo
--- desenha a prévia com RenderGhostTileColor, que só existe na isométrica.
---   colocar/girar: fantasma do móvel na posição/rotação nova (móvel de vários
---     tiles -- sofá, cama -- um fantasma por tile, como renderSpriteGrid);
---   pegar/desmontar/etc.: o móvel já está ali, só a placa verde/vermelha.
--- Válido = item.canCreate (o canBeBuild do móvel só diz se há alvo).
local function showMoveableGhost(item, z)
    local sq = item.currentSquare or item.square
    if not sq then
        if #ghosts > 0 then removeGhosts() end
        return
    end
    local x, y = sq:getX(), sq:getY()
    local valid = item.canCreate == true
    local mode = ISMoveableCursor.mode[item.player] or ""
    local list = {}
    local cur, orig = item.currentMoveProps, item.origMoveProps
    if item.objectSprite and (mode == "place" or mode == "rotate") then
        if cur and orig and cur.isMultiSprite and orig.isMultiSprite then
            local origGrid = orig.sprite:getSpriteGrid()
            local xo = origGrid:getSpriteGridPosX(orig.sprite)
            local yo = origGrid:getSpriteGridPosY(orig.sprite)
            local grid = cur.sprite:getSpriteGrid()
            for gx = 0, grid:getWidth() - 1 do
                for gy = 0, grid:getHeight() - 1 do
                    local spr = grid:getSprite(gx, gy)
                    if spr then table.insert(list, { x - xo + gx, y - yo + gy, z, spr:getName() }) end
                end
            end
        else
            table.insert(list, { x, y, z, item.objectSprite:getName() })
        end
    end
    local key = mode .. "|" .. x .. "," .. y .. "," .. z .. "," .. tostring(valid)
    for _, p in ipairs(list) do key = key .. "," .. p[1] .. "," .. p[2] .. "," .. p[4] end
    if key == ghostKey then return end
    removeGhosts()
    ghostKey = key
    local marked = {}
    local yOffset = tonumber(item.yOffset) or 0
    for _, p in ipairs(list) do
        local gsq = getCell():getGridSquare(p[1], p[2], p[3])
        addGhost(gsq, p[4], valid)
        -- móvel em cima de mesa/balcão: sobe junto (se o desenho respeitar)
        local g = ghosts[#ghosts]
        if g and g.sq == gsq and yOffset ~= 0 then pcall(function() g.obj:setRenderYOffset(yOffset) end) end
        local mk = p[1] .. "," .. p[2]
        if not marked[mk] then
            marked[mk] = true
            addGhost(gsq, valid and MARKER_VALID or MARKER_INVALID, valid)
        end
    end
    if #list == 0 then addGhost(sq, valid and MARKER_VALID or MARKER_INVALID, valid) end
end

-- ---------------------------------------------------------------------------
-- Cursor de construcao na mira
-- ---------------------------------------------------------------------------

local original
local AHEAD = 2          -- modo camera: tiles a frente do personagem
local FP_AFTER_TICKS = 3 -- frames sem o jogo rodar o cursor = 1a pessoa
local gameRan = false    -- o jogo rodou o cursor (visao isometrica) neste frame?
local idleTicks = 0
local fpActive = false   -- o mod está conduzindo o cursor (1a pessoa)?

--- Ponto alvo em 1a pessoa: a mira do Viewpoint no modo mouse; no modo camera
--- (a API nao devolve nada) o personagem gira junto com a camera, entao vale o
--- ponto AHEAD tiles a frente dele.
local function firstPersonPoint(player)
    local lx, ly = lookAt()
    if lx then return lx, ly end
    local fx, fy = player:getForwardDirectionX(), player:getForwardDirectionY()
    return player:getX() + fx * AHEAD, player:getY() + fy * AHEAD
end

--- A peca fica na BORDA do tile? "N" (borda norte: parede/cerca/muro virado
--- pro norte), "W" (borda oeste) ou nil (ocupa o tile: movel, chao...).
local EDGE_FLAGS = {
    N = { "WallN", "collideN", "WindowN", "DoorWallN", "HoppableN", "WallNTrans" },
    W = { "WallW", "collideW", "WindowW", "DoorWallW", "HoppableW", "WallWTrans" },
}
local function edgeOf(item)
    local ok, list = pcall(pieceSprites, item, 0, 0, 0)
    local name = ok and list[1] and list[1][4]
    local sprite = name and getSprite(name)
    local props = sprite and sprite:getProperties()
    if not props then return nil end
    for _, dir in ipairs({ "N", "W" }) do
        for _, flag in ipairs(EDGE_FLAGS[dir]) do
            if IsoFlagType[flag] and props:has(IsoFlagType[flag]) then return dir end
        end
    end
    return nil
end

--- Tile alvo. Parede/cerca: encaixa na BORDA mais proxima da mira (a linha do
--- grid mais perto), nao no tile onde a mira cai -- senao, com a mira perto
--- da linha, a peca pula de um lado pro outro e nao da pra alinhar uma cerca.
--- Borda norte do tile (x, y) = linha y; borda oeste = linha x.
--- O tile só tem chão/paredes (nada pra pegar)?
local function emptySquare(sq)
    local objects = sq:getObjects()
    for i = 0, objects:size() - 1 do
        local o = objects:get(i)
        if not (o:isFloor() or o == sq:getWall(true) or o == sq:getWall(false) or o:getName() == GHOST_NAME) then
            return false
        end
    end
    return true
end

local function hasSurface(sq)
    local objects = sq:getObjects()
    for i = 0, objects:size() - 1 do
        local o = objects:get(i)
        local sprite = o:getSprite()
        local props = sprite and sprite:getProperties()
        if props and (props:has("Surface") or props:has("IsTable")) and o:getName() ~= GHOST_NAME then return true end
    end
    return false
end

--- Móvel: pegar algo EM CIMA de mesa/balcão. A API do Viewpoint só dá o ponto
--- no CHÃO onde a mira cai (Viewpoint.Mouse: worldX/worldY, sem altura): mirando
--- no tampo, esse ponto fica atrás da mesa. Se o tile da mira está vazio,
--- volta pela linha da mira em direção ao jogador (até SURFACE_BACK tiles) e
--- usa o primeiro tile com superfície.
local SURFACE_BACK = 2
local function surfaceTarget(player, px, py, z)
    local sq = getCell():getGridSquare(math.floor(px), math.floor(py), z)
    if not sq or not emptySquare(sq) then return px, py end
    local dx, dy = player:getX() - px, player:getY() - py
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 0.01 then return px, py end
    dx, dy = dx / len, dy / len
    local step = 0.25
    local d = step
    while d <= math.min(SURFACE_BACK, len) do
        local cx, cy = px + dx * d, py + dy * d
        local c = getCell():getGridSquare(math.floor(cx), math.floor(cy), z)
        if c and hasSurface(c) then return cx, cy end
        d = d + step
    end
    return px, py
end

local function firstPersonTarget(player, item)
    local px, py = firstPersonPoint(player)
    if item.getMoveableMode then
        local mode = ISMoveableCursor.mode[item.player]
        if mode == "pickup" or mode == "scrap" or mode == "repair" then
            px, py = surfaceTarget(player, px, py, math.floor(player:getZ()))
        end
    end
    local edge = edgeOf(item)
    if edge == "N" then return math.floor(px), math.floor(py + 0.5) end
    if edge == "W" then return math.floor(px + 0.5), math.floor(py) end
    return math.floor(px), math.floor(py)
end

--- Chamado pelo jogo (so na visao isometrica): repassa sem mexer.
local function gameDoTileBuilding(item, isRender, x, y, z, square)
    gameRan = true
    original(item, isRender, x, y, z, square)
end

--- Tira os fantasmas da lista do quadrado SEM redesenhar (so pra checagem do
--- jogo nao enxergar a peca falsa como obstaculo) e devolve depois.
local function detach()
    for _, g in ipairs(ghosts) do
        if g.world then g.sq:getWorldObjects():remove(g.obj) end
        g.sq:getObjects():remove(g.obj)
    end
end
local function attach()
    for _, g in ipairs(ghosts) do
        g.sq:getObjects():add(g.obj)
        if g.world then g.sq:getWorldObjects():add(g.obj) end
    end
end

-- ---------------------------------------------------------------------------
-- Colocar item do inventario no chao/mesa (ISPlace3DItemCursor)
-- ---------------------------------------------------------------------------
-- No jogo, quem decide o ponto exato, a altura da superficie e a rotacao e
-- renderOpaqueObjectsInWorld -- que le o mouse NA TELA e so roda no desenho
-- isometrico. Em 1a pessoa o mod faz essa parte com a mira e mostra uma
-- copia do item no lugar (so neste PC).

local function isPlaceItemCursor(item)
    return ISPlace3DItemCursor ~= nil and item.render3DItemRot ~= nil and item.items ~= nil
end

--- Quadrado de onde o item sai (pro jogador ir buscar antes), igual ao jogo.
local function itemSquareOf(v)
    local sq = v:getWorldItem() and v:getWorldItem():getSquare() or nil
    local container = v:getOutermostContainer()
    if container then
        if container:getParent() and container:getParent() ~= getPlayer() then sq = container:getParent():getSquare() end
        if container:getContainingItem() and container:getContainingItem():getWorldItem() then
            sq = container:getContainingItem():getWorldItem():getSquare()
        end
        if container:getVehiclePart() then return nil end
    end
    return sq
end

--- Cópia do item pra prévia: UMA por item colocado, com a cor do original
--- (bolsa/roupa sorteiam a cor ao nascer -- recriar a cada passo fazia a cor
--- piscar; relato de jogador na Workshop).
local function ghostCopy(item, first)
    if item.vcCopy and item.vcCopyOf == first then return item.vcCopy end
    local copy = instanceItem(first:getFullType())
    if not copy then return nil end
    copy:getModData().vcGhost = true
    pcall(function() copy:setColor(first:getColor()) end)
    pcall(function() copy:copyClothing(first) end)
    local visual, source = copy:getVisual(), first:getVisual()
    if visual and source then pcall(function() visual:copyFrom(source) end) end
    item.vcCopy, item.vcCopyOf = copy, first
    return copy
end

local function placeItemGhost(item, sq, valid)
    local first = item.items[1]
    local rot = item:clamp(item.render3DItemRot)
    local xo, yo, zo = item.render3DItemXOffset, item.render3DItemYOffset, item.render3DItemZOffset
    -- mesmo tile, mesma cor da placa, mesmo item: só move/gira a prévia que já existe
    local key = "place|" .. sq:getX() .. "," .. sq:getY() .. "," .. sq:getZ() .. "|" .. tostring(valid)
        .. "|" .. tostring(first and first:getID())
    if key == ghostKey then
        local g = ghosts[#ghosts]
        if g and g.world then
            pcall(function()
                g.obj:getItem():setWorldZRotation(rot)
                g.obj:setOffset(xo, yo, zo)
                sq:invalidateRenderChunkLevel(FBORenderChunk.DIRTY_OBJECT_ADD)
            end)
        end
        return
    end
    removeGhosts()
    ghostKey = key
    addGhost(sq, valid and MARKER_VALID or MARKER_INVALID, valid)
    if not first then return end
    -- Bolsa/mochila/pochete: SEM cópia 3D, só a marcação do tile. A cópia de
    -- um container é um container novo e vazio no chão, no mesmo tile da
    -- original -- relato na Workshop: mochila cheia colocada e pega depois
    -- voltou vazia (testado também com pochete).
    if instanceof(first, "InventoryContainer") then return end
    pcall(function()
        local copy = ghostCopy(item, first)
        if not copy then return end
        pcall(function() copy:setWorldZRotation(rot) end)
        local obj = IsoWorldInventoryObject.new(copy, sq, xo, yo, zo)
        obj:getModData().vcGhost = true
        -- O Viewpoint desenha item solto a partir da lista de itens do chao
        -- (getWorldObjects) -- so na lista de objetos ele nao aparecia. A
        -- copia nao da pra pegar (ISInventoryTransferAction recusa, abaixo) e
        -- sai das listas durante as checagens do jogo (detach/attach).
        sq:getObjects():add(obj)
        sq:getWorldObjects():add(obj)
        sq:invalidateRenderChunkLevel(FBORenderChunk.DIRTY_OBJECT_ADD)
        table.insert(ghosts, { sq = sq, obj = obj, world = true })
    end)
end

-- A prévia só anda quando a mira sai AIM_HOLD tiles de onde ela está: corta
-- o tremido da mira e o "efeito em cadeia" (a mira do Viewpoint batia na
-- própria prévia, puxava o ponto pra perto, a prévia andava... -- relato:
-- "fica tentando ir pro cursor várias vezes por segundo").
local AIM_HOLD = 0.3

local function placeItemCursor(player, item)
    local px, py = firstPersonPoint(player)
    local z = math.floor(player:getZ())
    local hold = item.vcAim
    if hold and hold.z == z then
        local dx, dy = px - hold.x, py - hold.y
        if dx * dx + dy * dy < AIM_HOLD * AIM_HOLD then
            px, py = hold.x, hold.y
        else
            hold.x, hold.y = px, py
        end
    else
        item.vcAim = { x = px, y = py, z = z }
    end
    pcall(item.checkRotateKey, item)
    pcall(item.checkSelectSurfaceKey, item)
    -- botao apertado: o item fica preso no tile do clique (igual ao jogo)
    if player:isBuildButtonDown() then
        if not item.keepOnSquare then
            item.keepOnSquare = true
            item.keepOnSquareX, item.keepOnSquareY = math.floor(px), math.floor(py)
        end
    else
        item.keepOnSquare = false
    end
    if item.keepOnSquare then
        px = math.max(item.keepOnSquareX + 0.05, math.min(item.keepOnSquareX + 0.95, px))
        py = math.max(item.keepOnSquareY + 0.05, math.min(item.keepOnSquareY + 0.95, py))
    end
    detach()
    local sq = getCell():getGridSquare(math.floor(px), math.floor(py), z)
    if sq then
        item.render3DItemXOffset = px - sq:getX()
        item.render3DItemYOffset = py - sq:getY()
        item.render3DItemZOffset = item:getSurface(sq)
        if sq:HasStairs() or sq:hasSlopedSurface() then
            item.render3DItemZOffset = sq:getApparentZ(item.render3DItemXOffset, item.render3DItemYOffset)
        end
        item.selectedSqDrop = sq
        item.xJoypad, item.yJoypad, item.zJoypad = sq:getX(), sq:getY(), z -- controle (ver firstPersonCursor)
        if item.items[1] then item.itemSq = itemSquareOf(item.items[1]) end
    end
    original(item, true, math.floor(px), math.floor(py), z, sq)
    attach()
    touched = true
    if sq and getCell():getDrag(player:getPlayerNum()) == item then
        local ok, valid = pcall(item.isValid, item, sq)
        placeItemGhost(item, sq, ok and valid == true)
    end
end

local function isMoveableCursor(item)
    return ISMoveableCursor ~= nil and item.getMoveableMode ~= nil
end

local function firstPersonCursor(player, item)
    if isPlaceItemCursor(item) then return placeItemCursor(player, item) end
    local x, y
    if player:isBuildButtonDown() and item.square then
        -- Botão apertado: o jogo gira a peça conforme a mira se afasta do tile
        -- clicado (rotateMouse, o "arrastar pra girar" da isométrica). Em 1a
        -- pessoa a mira treme no clique e a peça girava sozinha -- aqui ela fica
        -- presa no tile do clique; girar só no R (pedido do Joux, Discord).
        x, y = item.square:getX(), item.square:getY()
    else
        x, y = firstPersonTarget(player, item)
    end
    local z = math.floor(player:getZ())
    -- controle: o botão de construir usa o cursor do controle (xJoypad...),
    -- não o mouse -- fica sempre no tile da prévia (relato: com controle
    -- construía perto do personagem, não onde a prévia estava)
    item.xJoypad, item.yJoypad, item.zJoypad = x, y, z
    detach()
    original(item, true, x, y, z, getCell():getGridSquare(x, y, z))
    attach()
    touched = true
    if isMoveableCursor(item) then
        pcall(showMoveableGhost, item, z)
        return
    end
    local sq = item.square
    if sq then showGhost(item, sq:getX(), sq:getY(), sq:getZ()) end
end

--- O DoTileBuilding do jogo fica em media/lua/server, que carrega DEPOIS dos
--- arquivos de cliente: a troca e feita no inicio do jogo.
local function install()
    if original or not DoTileBuilding then return end
    original = DoTileBuilding
    Events.OnDoTileBuilding2.Remove(original)
    Events.OnDoTileBuilding2.Add(gameDoTileBuilding)
end

install()
Events.OnGameStart.Add(install)

-- Em 1a pessoa o jogo NAO roda o cursor de construcao (ele vive dentro do
-- desenho isometrico do mapa, que o Viewpoint substitui): com uma construcao
-- escolhida (getDrag) e o jogo parado ha alguns frames, o mod conduz o cursor.
-- Diagnóstico (relato: "não funciona e não tem erro no log"): com uma
-- construção escolhida por 2 s, escreve UMA vez no console.txt o estado de
-- cada condição -- o jogador manda a linha "[Visible Construction] diag".
local diag = { item = nil, ticks = 0, gameFrames = 0, done = false }
local function diagnose(player)
    local drag = player and getCell():getDrag(player:getPlayerNum())
    if drag ~= diag.item then
        diag.item, diag.ticks, diag.gameFrames, diag.done = drag, 0, 0, false
    end
    if not drag or diag.done then return end
    diag.ticks = diag.ticks + 1
    if gameRan then diag.gameFrames = diag.gameFrames + 1 end
    if diag.ticks < 120 then return end
    diag.done = true
    local lx = lookAt()
    print(string.format("[Visible Construction] diag: cursor=%s viewpoint=%s mira=%s troca=%s"
        .. " global_trocado_por_outro_mod=%s cursor_do_jogo_rodou=%d/120 fp=%s",
        tostring(drag.Type), tostring(Viewpoint ~= nil), tostring(lx ~= nil), tostring(original ~= nil),
        tostring(original ~= nil and DoTileBuilding ~= original), diag.gameFrames, tostring(fpActive)))
end

Events.OnTick.Add(function()
    local player = getPlayer()
    pcall(diagnose, player)
    local item = player and original and Viewpoint and getCell():getDrag(player:getPlayerNum())
    if item and not gameRan then
        idleTicks = idleTicks + 1
        fpActive = idleTicks >= FP_AFTER_TICKS
        if fpActive then firstPersonCursor(player, item) end
    else
        idleTicks = 0
        fpActive = false
    end
    -- cursor sumiu (cancelou, construiu, saiu da 1a pessoa): tira o fantasma
    if not touched and #ghosts > 0 then removeGhosts() end
    touched = false
    gameRan = false
end)

-- ---------------------------------------------------------------------------
-- Tecla de girar (Opções > Mods > Visible Construction)
-- ---------------------------------------------------------------------------
-- O jogo usa a MESMA tecla ("Girar construção", R) pra girar a peça e pra
-- coisas do inventário. Aqui dá pra escolher outra só pra girar a peça: se
-- for diferente da do jogo, a do jogo deixa de girar peças (sobra pro
-- inventário) e a nova gira (pedido do Joux, Discord).

local options = nil
if PZAPI and PZAPI.ModOptions then
    options = PZAPI.ModOptions:create("ViewpointConstruction", "Visible Construction")
    options:addKeyBind("rotateKey", getText("IGUI_VC_OptRotate"), Keyboard.KEY_R, getText("IGUI_VC_OptRotateTip"))
end

local function rotateKeyOption()
    local opt = options and options:getOption("rotateKey")
    return opt and opt:getValue() or Keyboard.KEY_R
end

local function gameRotateKey() return getCore():getKey(KeybindId.ROTATE_BUILDING) end

--- A tecla do jogo ainda gira peça? (só se o jogador não escolheu outra)
local function customRotate() return rotateKeyOption() ~= gameRotateKey() end

local rotating = false -- a chamada de girar veio deste mod

--- Envolve rotateKey de uma classe de cursor: com tecla própria escolhida, a
--- tecla do jogo não gira mais a peça.
--- O mod cuida da tecla desta peça? Tecla própria escolhida; ou móvel em 1a
--- pessoa (no jogo o R do móvel só ALTERNA o objeto, e girar é segurar e
--- arrastar o mouse -- que em 1a pessoa não aponta pra nada).
local function modHandles(item)
    return customRotate() or (fpActive and item.getMoveableMode ~= nil)
end

local function guardRotate(class)
    if not class or not class.rotateKey or class.vcRotateGuard then return end
    class.vcRotateGuard = true
    local orig = class.rotateKey
    class.rotateKey = function(self, key, joypad)
        if not rotating and not joypad and modHandles(self) and getCore():isKey(KeybindId.ROTATE_BUILDING, key) then
            return
        end
        return orig(self, key, joypad)
    end
end

--- Girar móvel arrastando: usa a posição do mouse NA TELA (isométrica). Em 1a
--- pessoa isso girava o móvel sozinho no clique -- desligado; gira na tecla.
local function guardRotateMouse(class)
    if not class or not class.rotateMouse or class.vcMouseGuard then return end
    class.vcMouseGuard = true
    local orig = class.rotateMouse
    class.rotateMouse = function(self, x, y)
        if fpActive then return end
        return orig(self, x, y)
    end
end

--- Colocar item: o jogo le a tecla "Girar construcao" SEGURADA (isKeyDown)
--- -- com tecla propria, usa a do mod.
local function guardPlaceRotate(class)
    if not class or not class.checkRotateKey or class.vcPlaceGuard then return end
    class.vcPlaceGuard = true
    local orig = class.checkRotateKey
    class.checkRotateKey = function(self)
        if customRotate() and self.chr and self.chr:getPlayerNum() == 0 and self.chr:getJoypadBind() == -1 then
            return self:handleRotate(isKeyDown(rotateKeyOption()), isShiftKeyDown())
        end
        return orig(self)
    end
end

local function installRotate()
    guardRotate(ISBuildingObject)
    guardRotate(ISBuildIsoEntity)
    guardRotate(ISMoveableCursor)
    guardRotate(ISDestroyCursor)
    guardRotateMouse(ISMoveableCursor)
    guardPlaceRotate(ISPlace3DItemCursor)
end
installRotate()
Events.OnGameStart.Add(installRotate)

--- Móvel: colocar -> gira o móvel (Shift: troca o móvel, o que o R fazia);
--- modo girar -> gira; pegar/desmontar/consertar -> alterna o objeto do tile.
local function rotateMoveable(item, playerNum)
    local mode = ISMoveableCursor.mode[playerNum]
    if mode == "place" and not isShiftKeyDown() then
        pcall(item.rotateWhilePlacing, item)
    elseif mode == "rotate" then
        pcall(item.rotateKey, item, 0, true)
    else
        pcall(item.rotateKey, item, gameRotateKey())
    end
end

Events.OnKeyPressed.Add(function(key)
    if key ~= rotateKeyOption() then return end
    local player = getPlayer()
    local item = player and getCell() and getCell():getDrag(player:getPlayerNum())
    if not item or not item.rotateKey or not modHandles(item) then return end
    rotating = true
    if item.getMoveableMode then
        rotateMoveable(item, player:getPlayerNum())
    else
        pcall(item.rotateKey, item, gameRotateKey())
    end
    rotating = false
end)

-- A copia do item (previa do "Colocar") nunca pode ser pega: senao seria um
-- jeito de duplicar item.
local function isGhostItem(item)
    return item ~= nil and item:hasModData() and item:getModData().vcGhost == true
end
local function guardTransfer()
    if not ISInventoryTransferAction or ISInventoryTransferAction.vcGhostGuard then return end
    ISInventoryTransferAction.vcGhostGuard = true
    local orig = ISInventoryTransferAction.isValid
    function ISInventoryTransferAction:isValid()
        if isGhostItem(self.item) then return false end
        return orig(self)
    end
end
local function guardGrab()
    if not ISGrabItemAction or ISGrabItemAction.vcGhostGuard then return end
    ISGrabItemAction.vcGhostGuard = true
    local orig = ISGrabItemAction.isValid
    function ISGrabItemAction:isValid()
        local w = self.item
        if w and w.getItem and isGhostItem(w:getItem()) then return false end
        return orig(self)
    end
end
guardTransfer()
guardGrab()
Events.OnGameStart.Add(guardTransfer)
Events.OnGameStart.Add(guardGrab)

-- nunca deixa fantasma no save
Events.OnSave.Add(removeGhosts)
Events.LoadGridsquare.Add(function(sq)
    local objects = sq:getObjects()
    for i = objects:size() - 1, 0, -1 do
        local o = objects:get(i)
        if o:getName() == GHOST_NAME or (o:hasModData() and o:getModData().vcGhost) then
            if instanceof(o, "IsoWorldInventoryObject") then sq:getWorldObjects():remove(o) end
            objects:remove(o)
        end
    end
end)

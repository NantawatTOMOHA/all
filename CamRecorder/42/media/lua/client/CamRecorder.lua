require "CamRecorderEscape"
require "ISUI/ISPanel"
require "ISUI/ISButton"
require "ISUI/ISComboBox"
require "PZVideoLocale"
require "CamRecorderDiagnostics"

local panel
local aimPanel
local widths = {240, 480, 720}
local fovs = {45, 60, 75}
local brightnesses = {100, 30}
local durations = {10, 60, 300, 900}
local ranges = {8, 16, 24, 32, 40}
local function saveDevicePose()
    if PZVideoDevices then PZVideoDevices.savePose() end
end
local function startTest(mode, fps)
    if not VideoLab then return end
    if getGameSpeed() == 0 then
        panel.notice = "Quita la pausa, espera un segundo y vuelve a iniciar."
        return
    end
    panel.notice = nil
    VideoLab.startSized(mode, fps, widths[panel.resolution.selected])
end
local LabPanel = ISPanel:derive("CamRecorderPanel")

function LabPanel:prerender()
    ISPanel.prerender(self)
    self:drawText(CamRecorderText("MulticameraTitle"), 12, 10, 1, 1, 1, 1, UIFont.Medium)
    self:drawText("Arriba: vista del jugador, 30 s. Abajo: duracion fija seleccionable. Sin audio.", 12, 42, .8, .85, .9, 1, UIFont.Small)
    local status = VideoLab and VideoLab.status() or "Java no disponible: revisar aprobacion de ZombieBuddy y console.txt"
    self:drawText("Resolucion jugador y fija (siguiente prueba):", 12, 78, .8, .85, .9, 1, UIFont.Small)
    self:drawText(tostring(self.notice or status), 12, 185, 1, .85, .5, 1, UIFont.Small)
    self:drawText("Ruta exacta de resultados: boton Ruta en console.txt", 12, 215, .8, .85, .9, 1, UIFont.Small)
    self:drawText("Cierra el panel durante la prueba. Clic derecho para abrirlo de nuevo.", 12, 238, .8, .85, .9, 1, UIFont.Small)
    self:drawText("Angulo vertical de la fija (siguiente prueba):", 12, 353, .8, .85, .9, 1, UIFont.Small)
    self:drawText("Brillo nocturno (dia siempre 100%):", 12, 393, .8, .85, .9, 1, UIFont.Small)
    self:drawText("Duracion en segundos reales (siguiente prueba):", 12, 433, .8, .85, .9, 1, UIFont.Small)
    self:drawText("Compresion MP4 al terminar (se guarda):", 12, 473, .8, .85, .9, 1, UIFont.Small)
    self:drawText(FixedProbe and FixedProbe.status() or "Integracion fija no disponible", 12, 515, 1, .85, .5, 1, UIFont.Small)
    self:drawText("Alcance (siguiente prueba):", 12, 625, .8, .85, .9, 1, UIFont.Small)
    self:drawText("Maximo: 720x540 / 10 FPS. Alcance experimental abajo; misma planta.", 12, 542, .8, .85, .9, 1, UIFont.Small)
end

local function addButton(p, x, y, width, text, callback)
    local b = ISButton:new(x, y, width, 26, text, p, callback)
    b:initialise(); p:addChild(b)
end

local function updatePreview()
    if FixedProbe and getGameSpeed()>0 then
        FixedProbe.setRange(ranges[panel.range.selected]); FixedProbe.setResolution(widths[panel.resolution.selected]); FixedProbe.setFov(fovs[panel.fov.selected]); FixedProbe.setBrightness(brightnesses[panel.brightness.selected])
        FixedProbe.snapshot(getGameTime():getWorldAgeHours())
    end
end
local function startLive(fps)
    if FixedProbe then
        panel.liveFps=fps
        FixedProbe.setRange(ranges[panel.range.selected]); FixedProbe.setResolution(widths[panel.resolution.selected]); FixedProbe.setFov(fovs[panel.fov.selected]); FixedProbe.setBrightness(brightnesses[panel.brightness.selected])
        FixedProbe.startLivePreview(fps)
    end
end
local AimPanel=ISPanel:derive("CamRecorderAimPanel")
function AimPanel:prerender()
    ISPanel.prerender(self)
    self:drawText("Encuadrar camara fija",12,10,1,1,1,1,UIFont.Medium)
    self:drawText(FixedProbe.aimStatus(),12,128,.85,.9,1,1,UIFont.Small)
    FixedProbe.touchLivePreview()
    self:drawText(FixedProbe.livePreviewStatus(),12,153,1,.85,.5,1,UIFont.Small)
    local texture=FixedProbe.previewTexture()
    self:drawRect(12,180,480,360,1,0,0,0)
    if texture then self:drawTextureScaled(texture,12,180,480,360,1,1,1,1) end
    local memory=FixedProbe.memoryStatus()
    self:drawText(memory~="" and memory or "Giro/altura en directo. Al grabar comparte sus capturas y bloquea ajustes.",12,550,.8,.85,.9,1,UIFont.Small)
    self:drawText("Alcance/FOV/resolucion: panel principal. La imagen directa no se guarda en disco.",12,620,.8,.85,.9,1,UIFont.Small)
end
local function openAimPanel()
    if aimPanel then aimPanel:setVisible(true);aimPanel:bringToTop();startLive(panel.liveFps or 5);return end
    aimPanel=AimPanel:new(120,65,680,650)
    aimPanel:initialise();aimPanel.moveWithMouse=true
    aimPanel.backgroundColor={r=.06,g=.08,b=.1,a=.98}
    local function adjust(yaw,pitch,height)
        if FixedProbe.adjustAim(yaw,pitch,height) then saveDevicePose() end
    end
    addButton(aimPanel,12,45,150,"Izquierda 5 grados",function() adjust(-5,0,0) end)
    addButton(aimPanel,172,45,150,"Derecha 5 grados",function() adjust(5,0,0) end)
    addButton(aimPanel,332,45,150,"Mirar arriba 5 grados",function() adjust(0,5,0) end)
    addButton(aimPanel,492,45,160,"Mirar abajo 5 grados",function() adjust(0,-5,0) end)
    addButton(aimPanel,12,85,100,"Altura +0.1",function() adjust(0,0,.1) end)
    addButton(aimPanel,122,85,100,"Altura -0.1",function() adjust(0,0,-.1) end)
    addButton(aimPanel,232,85,100,"Restablecer",function() if FixedProbe.resetAim() then saveDevicePose() end end)
    addButton(aimPanel,342,85,170,"Foto manual",updatePreview)
    addButton(aimPanel,522,85,130,"Cerrar encuadre",function() FixedProbe.stopLivePreview();aimPanel:setVisible(false) end)
    addButton(aimPanel,12,580,190,"Directo 2 FPS",function() startLive(2) end)
    addButton(aimPanel,212,580,190,"Directo 5 FPS",function() startLive(5) end)
    addButton(aimPanel,412,580,240,"Detener directo",function() FixedProbe.stopLivePreview() end)
    CamRecorderEscape.attach(aimPanel,function(p) FixedProbe.stopLivePreview();p:setVisible(false) end)
    aimPanel:addToUIManager()
    startLive(panel.liveFps or 5)
end

local function openPanel()
    if panel then panel:setVisible(true); panel:bringToTop(); return end
    panel = LabPanel:new(70, 80, 780, 670)
    panel:initialise(); panel.moveWithMouse = true
    panel.backgroundColor = {r=.06, g=.08, b=.1, a=.96}
    panel.resolution = ISComboBox:new(350, 72, 360, 26, panel, function(_,combo)
        if FixedProbe and widths[combo.selected] then FixedProbe.setResolution(widths[combo.selected]) end
    end)
    panel.resolution:initialise()
    panel.resolution:addOption("240x180 - comparar con pruebas anteriores")
    panel.resolution:addOption("480x360 - recomendado")
    panel.resolution:addOption("720x540 - mas detalle")
    panel.resolution.selected = 2
    panel:addChild(panel.resolution)
    addButton(panel, 12, 118, 180, "Referencia 30s", function() startTest("baseline", 2) end)
    addButton(panel, 202, 118, 180, "Grabar 2 FPS", function() startTest("capture", 2) end)
    addButton(panel, 392, 118, 180, "Grabar 5 FPS", function() startTest("capture", 5) end)
    addButton(panel, 12, 151, 180, "Detener", function()
        if VideoLab then VideoLab.stop() end
        if FixedProbe then FixedProbe.stop() end
    end)
    addButton(panel, 202, 151, 180, "Ruta en console.txt", function()
        if VideoLab then print("[CamRecorder] Jugador: " .. tostring(VideoLab.folder())) end
        if FixedProbe then print("[CamRecorder] Fija: " .. tostring(FixedProbe.folder())) end
    end)
    addButton(panel, 392, 151, 180, "Cerrar panel", function() panel:setVisible(false) end)
    addButton(panel, 12, 275, 240, "1. Fijar camara aqui", function()
        if FixedProbe and getGameSpeed() > 0 then FixedProbe.setHere() end
    end)
    addButton(panel, 262, 275, 240, "2. Imagen desde camara fija", function()
        if FixedProbe and getGameSpeed() > 0 then
            FixedProbe.setRange(ranges[panel.range.selected]); FixedProbe.setResolution(widths[panel.resolution.selected]); FixedProbe.setFov(fovs[panel.fov.selected]); FixedProbe.setBrightness(brightnesses[panel.brightness.selected]); FixedProbe.snapshot(getGameTime():getWorldAgeHours())
        end
    end)
    addButton(panel, 12, 310, 240, "Grabar fija 2 FPS", function()
        if FixedProbe and getGameSpeed() > 0 then
            FixedProbe.setRange(ranges[panel.range.selected]); FixedProbe.setResolution(widths[panel.resolution.selected]); FixedProbe.setFov(fovs[panel.fov.selected]); FixedProbe.setBrightness(brightnesses[panel.brightness.selected]); FixedProbe.recordTimed(getGameTime():getWorldAgeHours(),2,durations[panel.duration.selected],false)
        end
    end)
    addButton(panel, 262, 310, 240, "Grabar fija 5 FPS", function()
        if FixedProbe and getGameSpeed() > 0 then
            FixedProbe.setRange(ranges[panel.range.selected]); FixedProbe.setResolution(widths[panel.resolution.selected]); FixedProbe.setFov(fovs[panel.fov.selected]); FixedProbe.setBrightness(brightnesses[panel.brightness.selected]); FixedProbe.recordTimed(getGameTime():getWorldAgeHours(),5,durations[panel.duration.selected],false)
        end
    end)
    addButton(panel, 512, 310, 240, "Detener grabacion fija", function() if FixedProbe then FixedProbe.stop() end end)
    panel.fov=ISComboBox:new(350,347,260,26,panel,function(_,combo)
        if FixedProbe and fovs[combo.selected] then FixedProbe.setFov(fovs[combo.selected]);saveDevicePose() end
    end)
    panel.fov:initialise()
    panel.fov:addOption("45 grados - cerrado")
    panel.fov:addOption("60 grados - intermedio")
    panel.fov:addOption("75 grados - amplio")
    panel.fov.selected=2
    panel:addChild(panel.fov)
    panel.brightness=ISComboBox:new(350,387,260,26,panel,function(_,combo)
        if FixedProbe and brightnesses[combo.selected] then FixedProbe.setBrightness(brightnesses[combo.selected]) end
    end)
    panel.brightness:initialise()
    panel.brightness:addOption("100% - sin ajuste")
    panel.brightness:addOption("Solo noche: hasta 30%")
    panel.brightness.selected=2
    panel:addChild(panel.brightness)
    panel.duration=ISComboBox:new(390,427,220,26,panel,nil)
    panel.duration:initialise()
    panel.duration:addOption("10 s - prueba corta")
    panel.duration:addOption("1 minuto")
    panel.duration:addOption("5 minutos")
    panel.duration:addOption("15 minutos")
    panel.duration.selected=2
    panel:addChild(panel.duration)
    panel.compression=ISComboBox:new(350,467,400,26,panel,function(target,combo)
        if RecordingSettings and not RecordingSettings.setCompressionIndex(combo.selected) then
            target.notice=RecordingSettings.status()
        end
    end)
    panel.compression:initialise()
    panel.compression:addOption("BAJA compresion - mayor calidad (CRF 23)")
    panel.compression:addOption("Intermedia - predeterminada (CRF 28)")
    panel.compression:addOption("ALTA compresion - menor archivo (CRF 32)")
    panel.compression.selected=RecordingSettings and RecordingSettings.compressionIndex() or 2
    panel:addChild(panel.compression)
    addButton(panel, 512, 275, 240, "Referencia fija (sin captura)", function()
        if FixedProbe and getGameSpeed()>0 then
            FixedProbe.setRange(ranges[panel.range.selected]); FixedProbe.setResolution(widths[panel.resolution.selected]); FixedProbe.setFov(fovs[panel.fov.selected]); FixedProbe.recordTimed(getGameTime():getWorldAgeHours(),5,durations[panel.duration.selected],true)
        end
    end)
    addButton(panel, 12, 578, 360, "Cobertura 1 min / 5 FPS (salir y volver)", function()
        if FixedProbe and getGameSpeed()>0 then
            FixedProbe.setRange(ranges[panel.range.selected]); FixedProbe.setResolution(widths[panel.resolution.selected]); FixedProbe.setFov(fovs[panel.fov.selected]); FixedProbe.setBrightness(brightnesses[panel.brightness.selected]); FixedProbe.recordCoverage(getGameTime():getWorldAgeHours(),5,60)
        end
    end)
    addButton(panel,390,578,360,"Ajustar encuadre / previsualizar",openAimPanel)
    panel.range=ISComboBox:new(390,620,360,26,panel,function(_,combo)
        if FixedProbe and ranges[combo.selected] then FixedProbe.setRange(ranges[combo.selected]) end
    end)
    panel.range:initialise()
    for _,distance in ipairs(ranges) do panel.range:addOption(tostring(distance) .. " casillas - observador a camara") end
    panel.range.selected=5
    panel:addChild(panel.range)
    CamRecorderEscape.attach(panel,function(p) p:setVisible(false) end)
    panel:addToUIManager()
end

CamRecorderUI={}
function CamRecorderUI.openDevice(fov,aim)
    openPanel()
    panel.fov.selected=fov==45 and 1 or fov==75 and 3 or 2
    FixedProbe.setFov(fov)
    if aim then openAimPanel() end
end
function CamRecorderUI.recordDevice(fps)
    if not panel then openPanel() end
    if getGameSpeed()==0 then return false end
    local camera=PZVideoDevices and PZVideoDevices.current and PZVideoDevices.current()
    if camera and CamRecorderNet and not CamRecorderNet.acquire(camera) then
        panel.notice=CamRecorderText("ServerLease")
        return false
    end
    FixedProbe.setRange(ranges[panel.range.selected]);FixedProbe.setResolution(widths[panel.resolution.selected]);FixedProbe.setFov(fovs[panel.fov.selected]);FixedProbe.setBrightness(brightnesses[panel.brightness.selected])
    saveDevicePose()
    return FixedProbe.recordCoverage(getGameTime():getWorldAgeHours(),fps,60)
end

Events.OnTick.Add(function()
    if VideoLab and getPlayer() then VideoLab.heartbeat(getGameTime():getWorldAgeHours()) end
end)















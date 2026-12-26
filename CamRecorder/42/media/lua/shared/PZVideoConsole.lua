require "PZVideoNetwork"

CamRecorderConsole={}
local C=CamRecorderConsole
local N=CamRecorderNet
C.linkRange=4
C.maxCameras=32

-- Direct camera bindings are independent of the nearby alarm-output devices.
function C.cameras(computer)
    local md=computer:getModData()
    if type(md.pzVideoConsoleCameras)~="table" then md.pzVideoConsoleCameras={version=1,assignments={}} end
    local d=md.pzVideoConsoleCameras
    if type(d.assignments)~="table" then d.assignments={} end
    return d
end

function C.cameraSlot(computer,id)
    local assignments=C.cameras(computer).assignments
    for slot=1,C.maxCameras do if assignments[slot]==id then return slot end end
end

function C.bindCamera(computer,id,enabled)
    local assignments=C.cameras(computer).assignments
    local slot=C.cameraSlot(computer,id)
    if not enabled then
        if slot then assignments[slot]=nil;computer:transmitModData() end
        return true
    end
    if slot then return true end
    for i=1,C.maxCameras do
        if not assignments[i] then assignments[i]=id;computer:transmitModData();return true end
    end
    return false
end

function C.matches(object)
    local sprite=object and object.getSprite and object:getSprite()
    local name=sprite and sprite:getName() or ""
    return name:match("^appliances_com_01_7[2-5]$")~=nil
end

function C.square(object)
    local square=object and object:getSquare()
    if square and getCell():getGridSquare(square:getX(),square:getY(),square:getZ())==square
        and square:getObjects():contains(object) then return square end
end

function C.closeEnough(computer,display)
    local pc,screen=C.square(computer),C.square(display)
    return pc and screen and pc:getZ()==screen:getZ()
        and (pc:getX()-screen:getX())^2+(pc:getY()-screen:getY())^2<=C.linkRange^2
end

function C.displayRange()
    local options=SandboxVars and (SandboxVars.CamRecorder or SandboxVars.PZVideoLab) or {}
    return ({3,6,12})[options.DisplayDistance or 2] or 6
end

function C.available(computer,player,range)
    local q=C.matches(computer) and C.square(computer)
    return q and player and math.abs(player:getZ()-q:getZ())<1
        and (player:getX()-q:getX()-.5)^2+(player:getY()-q:getY()-.5)^2<=(range or 3)^2
        and (q:haveElectricity() or q:hasGridPower()) or false
end

function C.enabled(computer)
    return computer:getModData().pzVideoConsoleEnabled~=false
end

function C.canUse(computer,player,range)
    return C.available(computer,player,range) and C.enabled(computer)
end

function C.memory(computer)
    local movable=computer:getModData().movableData
    return movable and movable.camRecorderConsoleMemory
end

function C.setMemory(computer,memory)
    local md=computer:getModData()
    md.movableData=md.movableData or {}
    md.movableData.camRecorderConsoleMemory=memory
end

function C.canRead(computer,player,range)
    local memory=computer and C.memory(computer)
    return memory and C.canUse(computer,player,range)
        and (not memory.owner or memory.owner==player:getUsername()) or false
end

function C.setPower(computer,enabled)
    local md=computer:getModData()
    if md.pzVideoConsoleEnabled==enabled then return end
    md.pzVideoConsoleEnabled=enabled
    computer:transmitModData()
end

function C.linked(computer,display)
    if not C.closeEnough(computer,display) then return false end
    local id=computer:getModData().pzVideoConsoleId
    local data=display:getModData().pzVideoTerminal
    return N.validId(id) and data and data.consoleId==id or false
end

function C.scan(computer,visit)
    local anchor=C.square(computer)
    if not anchor then return end
    local cell=getCell()
    local range=C.linkRange
    for dx=-range,range do for dy=-range,range do
        if dx*dx+dy*dy<=range*range then
            local q=cell:getGridSquare(anchor:getX()+dx,anchor:getY()+dy,anchor:getZ())
            local objects=q and q:getObjects()
            if objects then for i=0,objects:size()-1 do visit(objects:get(i)) end end
        end
    end end
end

function C.packet(args,computer)
    if computer then
        local q=computer:getSquare()
        args.pcX=q:getX();args.pcY=q:getY();args.pcZ=q:getZ();args.pcIndex=computer:getObjectIndex()
    end
    return args
end

function C.resolve(player,display,args,requireLink,range)
    local x,y,z=N.integer(args.pcX,-1000000,1000000),N.integer(args.pcY,-1000000,1000000),N.integer(args.pcZ,-32,32)
    local index=N.integer(args.pcIndex,0,1024)
    if not x or not y or not z or not index then return nil end
    local q=getCell():getGridSquare(x,y,z)
    local objects=q and q:getObjects()
    local pc=objects and index<objects:size() and objects:get(index)
    if not display then return C.available(pc,player,range) and pc or nil end
    if C.canUse(pc,player) and C.closeEnough(pc,display) and (not requireLink or C.linked(pc,display)) then return pc end
end

function C.setLink(computer,display,enabled)
    local md=computer:getModData()
    local target=display:getModData()
    if enabled then
        if not N.validId(md.pzVideoConsoleId) then md.pzVideoConsoleId=getRandomUUID();computer:transmitModData() end
        target.pzVideoTerminal=target.pzVideoTerminal or {version=1,assignments={}}
        target.pzVideoTerminal.consoleId=md.pzVideoConsoleId
        local outputs=md.pzVideoConsoleOutputs
        if type(outputs)=="table" then
            for _,key in ipairs({"alarmSound","alarmVisual"}) do
                if type(outputs[key])=="boolean" then target.pzVideoTerminal[key]=outputs[key] end
            end
        end
    elseif C.linked(computer,display) then
        target.pzVideoTerminal.consoleId=nil
    else return false end
    display:transmitModData()
    return true
end

function C.rememberOutput(computer,key,enabled)
    if not computer or (key~="alarmSound" and key~="alarmVisual") then return end
    local md=computer:getModData()
    if type(md.pzVideoConsoleOutputs)~="table" then md.pzVideoConsoleOutputs={} end
    if md.pzVideoConsoleOutputs[key]==enabled then return end
    md.pzVideoConsoleOutputs[key]=enabled
    computer:transmitModData()
end

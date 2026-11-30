local Route=require "ProjectALife/Driving/ALifeDrivingRoute"
local Presets={maxPresets=100,maxName=60,files={"alife_driving_routes_1.txt","alife_driving_routes_2.txt"}}
ProjectALife.DrivingPresets=Presets

local Codec=require "ProjectALife/Driving/ALifeDrivingRouteLibrary"
Presets.name,Presets.encode,Presets.decode=Codec.name,Codec.encode,Codec.decode

local function read(path)
    local reader
    local ok,text=pcall(function()
        reader=getFileReader(path,false)
        if not reader then return nil end
        local lines,bytes={},0
        while true do
            local line=reader:readLine()
            if not line then break end
            bytes=bytes+#line+1
            if bytes>200000 or #lines>2202 then error("Preset file exceeds limits") end
            lines[#lines+1]=line
        end
        return table.concat(lines,"\n").."\n"
    end)
    if reader then pcall(function() reader:close() end) end
    if not ok then return nil,"Could not read route presets." end
    return text
end

function Presets.load()
    if Presets.items then return Presets.items,Presets.error end
    local best,sequence,slot,damaged=nil,0,nil,false
    for i,path in ipairs(Presets.files) do
        local text,err=read(path)
        local items,seq=Presets.decode(text)
        if items and seq>sequence then best,sequence,slot=items,seq,i end
        if err or text and not items then damaged=true end
    end
    Presets.items,Presets.sequence,Presets.slot=best or {},sequence,slot
    Presets.error=damaged and not best and "Route preset files could not be read. Existing files have been kept; saving is disabled." or nil
    Presets.notice=damaged and best and "Recovered the last valid route preset library." or nil
    return Presets.items,Presets.error
end

function Presets.find(name)
    local items=Presets.load()
    for index,item in ipairs(items) do
        if type(name)=="string" and item.name:lower()==name:lower() then return item,index end
    end
end

function Presets.commit(items)
    if Presets.error then return nil,Presets.error end
    local sequence=(Presets.sequence or 0)+1
    local slot=Presets.slot==1 and 2 or 1
    local text=Presets.encode(items,sequence)
    local writer
    local ok=pcall(function()
        writer=getFileWriter(Presets.files[slot],true,false)
        if not writer then error("No writer") end
        writer:write(text)
        writer:close()
        writer=nil
    end)
    if writer then pcall(function() writer:close() end) end
    if not ok or read(Presets.files[slot])~=text then return nil,"Could not save route presets. The previous library is kept." end
    Presets.items,Presets.sequence,Presets.slot=items,sequence,slot
    return true
end

function Presets.save(name,points,replace)
    local items,err=Presets.load()
    if err then return nil,err end
    name,err=Presets.name(name)
    if not name then return nil,err end
    local copy
    copy,err=Route.copy(points)
    if not copy then return nil,err end
    local existing,index=Presets.find(name)
    if existing and not replace then return nil,"A preset with this name exists. Use Update saved preset." end
    if replace and not existing then return nil,"Select an existing preset to update." end
    if not existing and #items>=Presets.maxPresets then return nil,"The library holds 100 presets. Delete one before adding another." end
    local nextItems={}
    for i,item in ipairs(items) do nextItems[i]=item end
    nextItems[index or #nextItems+1]={name=existing and existing.name or name,points=copy}
    table.sort(nextItems,function(a,b) return a.name:lower()<b.name:lower() end)
    return Presets.commit(nextItems)
end

function Presets.remove(name)
    local items,err=Presets.load()
    if err then return nil,err end
    local existing,index=Presets.find(name)
    if not existing then return nil,"Select a saved preset first." end
    local nextItems={}
    for i,item in ipairs(items) do if i~=index then nextItems[#nextItems+1]=item end end
    return Presets.commit(nextItems)
end

function Presets.route(name)
    local item=Presets.find(name)
    if not item then return nil,"Select a saved preset first." end
    return Route.copy(item.points)
end

return Presets

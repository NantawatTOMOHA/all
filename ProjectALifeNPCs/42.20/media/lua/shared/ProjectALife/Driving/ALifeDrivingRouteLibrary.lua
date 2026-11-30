local Route=require "ProjectALife/Driving/ALifeDrivingRoute"
local Presets={maxPresets=100,maxName=60,maxBytes=200000,chunkBytes=8000,maxChunks=32}

function Presets.split(text)
    local chunks,lines,size={},{},0
    for line in text:gmatch("[^\n]*\n") do
        if size+#line>Presets.chunkBytes then chunks[#chunks+1]=table.concat(lines) lines,size={},0 end
        lines[#lines+1]=line size=size+#line
    end
    if size>0 then chunks[#chunks+1]=table.concat(lines) end
    return chunks
end

function Presets.name(value)
    if type(value)~="string" then return nil,"Enter a preset name." end
    local name=value:match("^%s*(.-)%s*$")
    if name=="" then return nil,"Enter a preset name." end
    if #name>Presets.maxName or name:find("[%c]") then return nil,"Use a name up to 60 characters, without line breaks." end
    return name
end

local function checksum(text)
    local sum=0
    for i=1,#text do sum=(sum*31+text:byte(i))%2147483647 end
    return string.format("%.0f",sum)
end

function Presets.encode(items,sequence)
    local out={"ALIFE_ROUTES 1 "..sequence.." "..#items}
    for _,item in ipairs(items) do
        out[#out+1]="R "..#item.points.." "..item.name
        for _,p in ipairs(item.points) do
            out[#out+1]=string.format("P %.17g %.17g %s",p.x,p.y,p.kind=="dismount" and "D" or "F")
        end
    end
    local body=table.concat(out,"\n").."\n"
    return body.."END "..checksum(body).."\n"
end

function Presets.decode(text)
    if type(text)~="string" or #text>200000 then return end
    local body,check=text:match("^(.*\n)END (%d+)\n$")
    if not body or checksum(body)~=check then return end
    local lines={}
    for line in body:gmatch("([^\n]+)\n") do lines[#lines+1]=line end
    local sequence,count=(lines[1] or ""):match("^ALIFE_ROUTES 1 (%d+) (%d+)$")
    sequence,count=tonumber(sequence),tonumber(count)
    if not sequence or sequence<1 or sequence>1000000000 or not count or count>Presets.maxPresets then return end
    local items,names,index={},{},2
    for _=1,count do
        local size,name=(lines[index] or ""):match("^R (%d+) (.+)$")
        size=tonumber(size)
        if not name or not size or size<1 or size>Route.maxPoints then return end
        if Presets.name(name)~=name or names[name:lower()] then return end
        names[name:lower()]=true
        local points={}
        for i=1,size do
            local x,y,kind=(lines[index+i] or ""):match("^P (%S+) (%S+) ([DF])$")
            if not kind then return end
            points[i]={x=tonumber(x),y=tonumber(y),kind=kind=="D" and "dismount" or nil}
        end
        points=Route.copy(points)
        if not points then return end
        items[#items+1]={name=name,points=points}
        index=index+size+1
    end
    if index~=#lines+1 then return end
    return items,sequence
end

return Presets

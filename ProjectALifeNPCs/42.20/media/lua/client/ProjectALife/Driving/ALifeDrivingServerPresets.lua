local Codec=require "ProjectALife/Driving/ALifeDrivingRouteLibrary"
local Route=require "ProjectALife/Driving/ALifeDrivingRoute"
local R={items={},protocol=1,serial=0,changed=0}
ProjectALife.DrivingServerPresets=R

function R.available()
    return type(isClient)=="function" and isClient()
end

function R.reset()
    R.items,R.revision,R.epoch,R.pending={},nil,nil,nil
    R.ready,R.canEdit,R.dirty,R.error,R.notice=false,false,false,nil,nil
    R.wanted,R.selected=nil,nil
    R.changed=R.changed+1
end

function R.load() return R.items,R.error end
function R.find(name)
    for _,item in ipairs(R.items) do
        if type(name)=="string" and item.name:lower()==name:lower() then return item end
    end
end
function R.route(name)
    if not R.ready or R.pending or R.dirty then return nil,"Wait for the server route library to refresh." end
    local item=R.find(name)
    if not item then return nil,"Select a server route first." end
    return Route.copy(item.points)
end

function R.request(action,name,points)
    if not R.available() then return nil,"Server routes are available when connected to a hosted or dedicated server." end
    if R.pending then return nil,"Waiting for the server route library." end
    if action~="list" and (not R.ready or R.dirty or not R.canEdit) then return nil,"Refresh server routes. Only server admins can change this library." end
    local player=getSpecificPlayer(0)
    if not player then return nil,"Wait for your player to load." end
    R.serial=R.serial+1
    local id=tostring(R.serial)
    R.pending={request=id,at=getTimestampMs(),parts={},action=action,name=name}
    R.selected=nil
    R.error,R.notice,R.dirty=nil,"Waiting for server...",false
    R.changed=R.changed+1
    local ok=pcall(sendClientCommand,player,"ALifeDrivingRoutes","request",{request=id,action=action,
        name=name,points=points,epoch=R.epoch,revision=R.revision,protocol=R.protocol,version=ProjectALife.DrivingDemo.version})
    if not ok then R.pending=nil R.ready=false R.error="Could not contact the server. Refresh to check whether your change was saved." return nil,R.error end
    return true
end

function R.save(name,points,replace)
    local clean,err=Codec.name(name)
    if not clean then return nil,err end
    local copy
    copy,err=Route.copy(points)
    if not copy then return nil,err end
    return R.request(replace and "update" or "save",clean,copy)
end
function R.remove(name) return R.request("delete",name) end

function R.poll()
    if R.pending and getTimestampMs()-R.pending.at>10000 then
        R.pending=nil R.ready=false R.dirty=false
        R.error="Server reply timed out. Refresh to check whether your change was saved."
        R.changed=R.changed+1
    elseif R.dirty and not R.pending then R.request("list") end
end

function R.receive(module,command,args)
    if module~="ALifeDrivingRoutes" or not R.available() or type(args)~="table" then return end
    if command=="changed" then
        if args.epoch==R.epoch and type(args.revision)=="number" and args.revision>(R.revision or 0) then
            R.dirty=true R.wanted=math.max(R.wanted or 0,args.revision)
        end
        return
    end
    local pending=R.pending
    if not pending or args.request~=pending.request then return end
    if command=="error" then
        R.pending=nil R.ready=false R.error=type(args.message)=="string" and args.message:sub(1,600) or "Server route request failed."
        R.changed=R.changed+1 return
    end
    if command~="library" or type(args.epoch)~="string" or #args.epoch>64
            or type(args.text)~="string" or #args.text>Codec.chunkBytes
            or not Route.finite(args.count) or args.count~=math.floor(args.count) or args.count<1 or args.count>Codec.maxChunks
            or not Route.finite(args.index) or args.index~=math.floor(args.index) or args.index<1 or args.index>args.count then return end
    if pending.count and (args.count~=pending.count or args.epoch~=pending.epoch) then return end
    pending.count,pending.epoch=args.count,args.epoch
    pending.parts[args.index]=args.text
    for i=1,args.count do if not pending.parts[i] then return end end
    local items,revision=Codec.decode(table.concat(pending.parts))
    if not items then R.pending=nil R.ready=false R.error="Invalid server route library. Refresh to retry." R.changed=R.changed+1 return end
    if R.epoch~=args.epoch then R.wanted=nil end
    R.items,R.revision,R.epoch,R.pending=items,revision,args.epoch,nil
    R.ready,R.canEdit,R.error=true,args.canEdit==true,nil
    R.dirty=(R.wanted or 0)>revision
    R.notice=type(args.message)=="string" and args.message:sub(1,600) or "Server routes loaded. Shared with other clients in this world."
    R.selected=args.ok==true and pending.name or nil
    R.changed=R.changed+1
end

if Events then
    Events.OnServerCommand.Add(R.receive)
    Events.OnDisconnect.Add(R.reset)
end
return R

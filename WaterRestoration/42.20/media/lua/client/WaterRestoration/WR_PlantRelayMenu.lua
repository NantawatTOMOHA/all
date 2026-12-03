require "WaterRestoration/WR_PlantElectricity"
-- Internal power relays must never appear as portable generators in menus.
local function filter(context)
    local remove={}
    for _,option in ipairs(context.options or {}) do
        local internal=WR.PlantElectricity.isRelay(option.target)
        for i=1,10 do
            local value=option["param"..i]
            if WR.PlantElectricity.isRelay(value) then
                internal=true;break
            end
        end
        if not internal and option.subOption then
            local menu=context:getSubMenu(option.subOption)
            if menu and filter(menu)>0 and #menu.options==0 then internal=true end
        end
        if internal then remove[#remove+1]=option end
    end
    for _,option in ipairs(remove) do
        -- Labels such as "Information" may also belong to another generator.
        -- Give this specific option a temporary unique label before removal.
        option.name="__WR_INTERNAL_RELAY_"..tostring(option)
        context:removeOptionByName(option.name)
    end
    return #remove
end
Events.OnFillWorldObjectContextMenu.Add(function(index,context)
    filter(context)
end)

-- The piece of furniture "table of the base" in the world: its entity is in scripts/PlagueGenetics_entities.txt.
local TableObject = { NAME = "PG_BaseTable" } -- the game gives the object the name of its entity

-- The tile of a table on that square, or nil.
function TableObject.on(square)
    local objects = square:getObjects()
    for i = 0, objects:size() - 1 do
        local object = objects:get(i)
        if object:getName() == TableObject.NAME then return object end
    end
    return nil
end

-- Where the table is: the square of its main tile. While the other tile is not loaded, the one given stands for it.
function TableObject.place(object)
    local square = (object:getMasterObject() or object):getSquare()
    return { x = square:getX(), y = square:getY(), z = square:getZ() }
end

return TableObject

-- Whole tables: copying and comparing. Pure.
local Tables = {}

function Tables.copy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = Tables.copy(v) end
    return out
end

function Tables.same(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for k, v in pairs(a) do if not Tables.same(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end

-- Whether a list has that value.
function Tables.has(list, value)
    for i = 1, #list do if list[i] == value then return true end end
    return false
end

return Tables
